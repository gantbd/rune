//! First deterministic slice of the Rune authoring boundary.
//!
//! Reads one bounded JSON request from stdin. It either returns typed questions
//! or a canonical machine candidate plus exact Scry validation identities. It
//! does not invoke a model, accept a caller-selected tool path, write a
//! workspace file, approve a design, or publish the candidate.

#[allow(dead_code)]
mod generated {
    include!("generated.inc.rs");
}

use generated::{
    RuneAuthoringAdvanced, RuneAuthoringCandidate, RuneAuthoringChooser, RuneAuthoringEvaluator,
    RuneAuthoringObligation, RuneAuthoringObservation, RuneAuthoringObserver, RuneAuthoringSignal,
    RuneAuthoringState,
};
use serde_json::{json, Map, Value};
use sha2::{Digest, Sha256};
use std::collections::BTreeSet;
use std::fs;
use std::io::{self, Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::thread;
use std::time::{Duration, Instant};

const MAX_REQUEST_BYTES: usize = 256 * 1024;
const MAX_SCRY_IR_BYTES: usize = 4 * 1024 * 1024;
const MAX_SCRY_DIAGNOSTIC_BYTES: usize = 64 * 1024;
const MAX_SCRY_EXECUTABLE_BYTES: u64 = 64 * 1024 * 1024;
const MAX_SMITH_OUTPUT_BYTES: usize = 8 * 1024 * 1024;
const MAX_TOOL_EXECUTABLE_BYTES: u64 = 256 * 1024 * 1024;
const SCRY_TIMEOUT: Duration = Duration::from_secs(5);
const SMITH_TIMEOUT: Duration = Duration::from_secs(30);
const BOUNDARY: &str = "canonical candidate construction, exact Scry validation, and private target-verified Smith projection only; no model inference, caller-selected tool path, workspace mutation, task mutation, approval, publication, or rollout authority";

#[derive(Clone, Debug)]
struct Rosetta {
    intent: String,
    values: Vec<String>,
    outcomes: Vec<String>,
    who: String,
    what: String,
    when: String,
    where_: String,
    why: String,
    how: String,
    extent: String,
    examples: Vec<String>,
}

#[derive(Clone, Debug)]
struct State {
    name: String,
    context: Vec<String>,
    rosetta: Rosetta,
}

#[derive(Clone, Debug)]
struct Edge {
    from: String,
    to: String,
    signal: String,
    rosetta: Rosetta,
    precondition: String,
}

#[derive(Clone, Debug)]
struct Signal {
    name: String,
    rosetta: Rosetta,
}

#[derive(Clone, Debug)]
struct Machine {
    name: String,
    rosetta: Rosetta,
    initial: String,
    states: Vec<State>,
    edges: Vec<Edge>,
    signals: Vec<Signal>,
}

#[derive(Clone, Debug)]
struct Question {
    path: String,
    category: String,
    question: String,
}

#[derive(Debug)]
struct Refusal {
    path: String,
    reason: String,
}

fn main() {
    let code = match run() {
        Ok(code) => code,
        Err(refusal) => {
            println!(
                "{}",
                serde_json::to_string_pretty(&json!({
                    "version": 1,
                    "status": "refused",
                    "path": refusal.path,
                    "reason": refusal.reason,
                    "boundary": BOUNDARY,
                }))
                .expect("refusal JSON")
            );
            2
        }
    };
    std::process::exit(code);
}

fn run() -> Result<i32, Refusal> {
    if std::env::args_os().len() != 1 {
        return Err(refusal(
            "$",
            "rune-author accepts no arguments; send one JSON request on stdin",
        ));
    }
    let mut bytes = Vec::new();
    io::stdin()
        .take((MAX_REQUEST_BYTES + 1) as u64)
        .read_to_end(&mut bytes)
        .map_err(|error| refusal("$", format!("read stdin: {error}")))?;
    if bytes.len() > MAX_REQUEST_BYTES {
        return Err(refusal("$", "request exceeds 256 KiB"));
    }
    let request: Value = serde_json::from_slice(&bytes)
        .map_err(|error| refusal("$", format!("invalid JSON: {error}")))?;
    let request_sha256 = sha256(&bytes);
    let constructed = prepare(&request, &request_sha256)?;
    let (validated, code) = if constructed["status"] == "candidate_constructed" {
        validate_with_scry(constructed)?
    } else {
        (constructed, 0)
    };
    let (outcome, code) = if code == 0 && validated["status"] == "candidate_validated" {
        project_with_smith(validated)?
    } else {
        (validated, code)
    };
    println!(
        "{}",
        serde_json::to_string_pretty(&outcome).expect("result JSON")
    );
    Ok(code)
}

fn prepare(request: &Value, request_sha256: &str) -> Result<Value, Refusal> {
    let root = closed_object(
        request,
        "$",
        &[
            "version",
            "dialect",
            "review",
            "holes",
            "machine",
            "projection",
        ],
    )?;
    if root.get("version").and_then(Value::as_u64) != Some(1) {
        return Err(refusal("$.version", "version must be 1"));
    }
    let dialect = closed_object(
        required(root, "dialect", "$")?,
        "$.dialect",
        &["kind", "version"],
    )?;
    if text(dialect, "kind") != Some("machine")
        || dialect.get("version").and_then(Value::as_u64) != Some(1)
    {
        return Err(refusal(
            "$.dialect",
            "only machine dialect version 1 is admitted",
        ));
    }
    if text(root, "projection") != Some("rust") {
        return Err(refusal(
            "$.projection",
            "only the rust projection is admitted in version 1",
        ));
    }

    let mut questions = explicit_questions(root.get("holes"))?;
    review_questions(root.get("review"), &mut questions)?;
    let machine = parse_machine(root.get("machine"), &mut questions)?;
    topology_questions(machine.as_ref(), &mut questions);

    if !questions.is_empty() {
        let advanced = advance(
            RuneAuthoringState::INITIAL,
            RuneAuthoringSignal::ClarificationRequired,
        )?;
        return Ok(json!({
            "version": 1,
            "status": "questions_pending",
            "request_sha256": request_sha256,
            "machine_state": state_name(advanced.state),
            "signal": signal_name(advanced.signal),
            "questions": questions.iter().map(question_json).collect::<Vec<_>>(),
            "boundary": BOUNDARY,
        }));
    }

    let machine = machine.ok_or_else(|| refusal("$.machine", "machine is required"))?;
    let admitted = advance(
        RuneAuthoringState::INITIAL,
        RuneAuthoringSignal::ReviewedIntentAdmitted,
    )?;
    let constructed = advance(
        admitted.state,
        RuneAuthoringSignal::SyntaxCandidateConstructed,
    )?;
    let rendered = render_machine(&machine);
    let candidate = smith::fmt::format_source(&rendered).map_err(|error| {
        refusal(
            "$.machine",
            format!("Smith canonicalization refused: {error}"),
        )
    })?;
    Ok(json!({
        "version": 1,
        "status": "candidate_constructed",
        "request_sha256": request_sha256,
        "candidate_sha256": sha256(candidate.as_bytes()),
        "machine_state": state_name(constructed.state),
        "signal": signal_name(constructed.signal),
        "candidate": candidate,
        "next_action": "require exact-byte Scry validation before any projection",
        "boundary": BOUNDARY,
    }))
}

fn validate_with_scry(constructed: Value) -> Result<(Value, i32), Refusal> {
    let candidate = constructed["candidate"]
        .as_str()
        .ok_or_else(|| refusal("$.candidate", "constructed candidate is absent"))?;
    let candidate_sha256 = constructed["candidate_sha256"].as_str().ok_or_else(|| {
        refusal(
            "$.candidate_sha256",
            "constructed candidate identity is absent",
        )
    })?;
    if sha256(candidate.as_bytes()) != candidate_sha256 {
        return Err(refusal(
            "$.candidate",
            "constructed candidate bytes do not match their retained identity",
        ));
    }

    let scry = deployment_scry_path()?;
    let scry_sha256 = executable_identity(&scry)?;
    let result = run_scry(&scry, candidate.as_bytes())?;
    if !result.success {
        let refused = advance(
            RuneAuthoringState::CandidateConstructed,
            RuneAuthoringSignal::ScryRefusalRecorded,
        )?;
        return Ok((
            json!({
                "version": 1,
                "status": "scry_refused",
                "request_sha256": constructed["request_sha256"],
                "candidate_sha256": candidate_sha256,
                "machine_state": state_name(refused.state),
                "signal": signal_name(refused.signal),
                "scry_sha256": scry_sha256,
                "exit_code": result.exit_code,
                "diagnostic": result.diagnostic,
                "timed_out": result.timed_out,
                "next_action": "correct the reviewed request or qualify the Rune toolchain; do not delete obligations or retry unchanged input",
                "boundary": BOUNDARY,
            }),
            3,
        ));
    }

    let ir = String::from_utf8(result.stdout)
        .map_err(|_| refusal("$.typed_ir", "Scry returned non-UTF-8 typed IR"))?;
    if !ir.starts_with("(actor ") || !ir.contains("(rune-source") {
        return Err(refusal(
            "$.typed_ir",
            "Scry success did not return closed actor IR with authoritative rune-source",
        ));
    }
    let validated = advance(
        RuneAuthoringState::CandidateConstructed,
        RuneAuthoringSignal::ScryValidationRecorded,
    )?;
    Ok((
        json!({
            "version": 1,
            "status": "candidate_validated",
            "request_sha256": constructed["request_sha256"],
            "canonical_source_sha256": candidate_sha256,
            "scry_ir_transport_sha256": sha256(ir.as_bytes()),
            "scry_sha256": scry_sha256,
            "machine_state": state_name(validated.state),
            "signal": signal_name(validated.signal),
            "canonical_candidate": candidate,
            "typed_ir": ir,
            "diagnostic": result.diagnostic,
            "next_action": "require complete Smith compatibility and private target verification before review",
            "boundary": BOUNDARY,
        }),
        0,
    ))
}

fn project_with_smith(validated: Value) -> Result<(Value, i32), Refusal> {
    let candidate = validated["canonical_candidate"].as_str().ok_or_else(|| {
        refusal(
            "$.canonical_candidate",
            "validated canonical candidate is absent",
        )
    })?;
    let source_sha256 = validated["canonical_source_sha256"]
        .as_str()
        .ok_or_else(|| {
            refusal(
                "$.canonical_source_sha256",
                "validated source identity is absent",
            )
        })?;
    if sha256(candidate.as_bytes()) != source_sha256 {
        return Err(refusal(
            "$.canonical_candidate",
            "validated canonical bytes do not match their retained identity",
        ));
    }

    let scry = deployment_scry_path()?;
    let smith = deployment_smith_path()?;
    let rustc = deployment_rustc_path()?;
    let scry_sha256 = executable_identity(&scry)?;
    let smith_sha256 = executable_identity(&smith)?;
    let rustc_sha256 = executable_identity(&rustc)?;
    let tool_path = rustc.parent().ok_or_else(|| {
        refusal(
            "$toolchain.rustc",
            "deployment rustc has no parent directory",
        )
    })?;
    let scry_text = scry
        .to_str()
        .ok_or_else(|| refusal("$toolchain.scry", "deployment Scry path is not UTF-8"))?;

    let compatibility_args = vec![
        "compatibility".to_owned(),
        "-".to_owned(),
        "--target".to_owned(),
        "rust".to_owned(),
        "--scry".to_owned(),
        scry_text.to_owned(),
    ];
    let compatibility = run_bounded_tool(
        "Smith compatibility",
        &smith,
        &compatibility_args,
        candidate.as_bytes(),
        SMITH_TIMEOUT,
        MAX_SCRY_DIAGNOSTIC_BYTES,
        MAX_SCRY_DIAGNOSTIC_BYTES,
        Some(tool_path),
    )?;
    let compatibility_json: Value =
        serde_json::from_slice(&compatibility.stdout).map_err(|error| {
            refusal(
                "$toolchain.smith",
                format!("parse Smith compatibility evidence: {error}"),
            )
        })?;
    let compatible = compatibility.success
        && compatibility_json["status"] == "complete"
        && compatibility_json["unsupported"]
            .as_array()
            .is_some_and(Vec::is_empty);
    if !compatible {
        return projection_refusal(
            &validated,
            source_sha256,
            &scry_sha256,
            &smith_sha256,
            &rustc_sha256,
            "compatibility",
            compatibility,
            Some(compatibility_json),
        );
    }

    let compile_args = vec![
        "compile".to_owned(),
        "-".to_owned(),
        "--target".to_owned(),
        "rust".to_owned(),
        "--scry".to_owned(),
        scry_text.to_owned(),
    ];
    let projection = run_bounded_tool(
        "Smith projection",
        &smith,
        &compile_args,
        candidate.as_bytes(),
        SMITH_TIMEOUT,
        MAX_SMITH_OUTPUT_BYTES,
        MAX_SCRY_DIAGNOSTIC_BYTES,
        Some(tool_path),
    )?;
    if !projection.success {
        return projection_refusal(
            &validated,
            source_sha256,
            &scry_sha256,
            &smith_sha256,
            &rustc_sha256,
            "projection",
            projection,
            Some(compatibility_json),
        );
    }
    let generated = String::from_utf8(projection.stdout)
        .map_err(|_| refusal("$.projection", "Smith returned non-UTF-8 Rust"))?;
    let generated_source = generated_lineage(&generated, "source_sha256")?;
    let generated_ir = generated_lineage(&generated, "typed_ir_sha256")?;
    let generated_smith = generated_lineage(&generated, "smith_sha256")?;
    if generated_source != source_sha256 || generated_smith != smith_sha256 {
        return Err(refusal(
            "$.projection.lineage",
            "Smith-generated lineage does not match exact canonical source and running compiler identities",
        ));
    }

    let qualified = advance(
        RuneAuthoringState::CandidateValidated,
        RuneAuthoringSignal::ProjectionPrepared,
    )?;
    Ok((
        json!({
            "version": 1,
            "status": "projection_qualified",
            "request_sha256": validated["request_sha256"],
            "canonical_source_sha256": source_sha256,
            "scry_ir_transport_sha256": validated["scry_ir_transport_sha256"],
            "typed_ir_sha256": generated_ir,
            "scry_sha256": scry_sha256,
            "smith_sha256": smith_sha256,
            "rustc_sha256": rustc_sha256,
            "projection_sha256": sha256(generated.as_bytes()),
            "machine_state": state_name(qualified.state),
            "signal": signal_name(qualified.signal),
            "compatibility": compatibility_json,
            "canonical_candidate": candidate,
            "typed_ir": validated["typed_ir"],
            "projection": generated,
            "diagnostics": {
                "scry": validated["diagnostic"],
                "smith_compatibility": compatibility.diagnostic,
                "smith_projection": projection.diagnostic,
            },
            "next_action": "present the exact private packet for human review; publication requires a separately authorized revision-bound Vellum change set",
            "boundary": BOUNDARY,
        }),
        0,
    ))
}

fn projection_refusal(
    validated: &Value,
    source_sha256: &str,
    scry_sha256: &str,
    smith_sha256: &str,
    rustc_sha256: &str,
    stage: &str,
    result: ToolResult,
    compatibility: Option<Value>,
) -> Result<(Value, i32), Refusal> {
    let refused = advance(
        RuneAuthoringState::CandidateValidated,
        RuneAuthoringSignal::ProjectionRefusalRecorded,
    )?;
    Ok((
        json!({
            "version": 1,
            "status": "smith_refused",
            "stage": stage,
            "request_sha256": validated["request_sha256"],
            "canonical_source_sha256": source_sha256,
            "scry_ir_transport_sha256": validated["scry_ir_transport_sha256"],
            "scry_sha256": scry_sha256,
            "smith_sha256": smith_sha256,
            "rustc_sha256": rustc_sha256,
            "machine_state": state_name(refused.state),
            "signal": signal_name(refused.signal),
            "exit_code": result.exit_code,
            "diagnostic": result.diagnostic,
            "timed_out": result.timed_out,
            "compatibility": compatibility,
            "next_action": "implement and qualify the missing target capability or submit an accountable design revision; do not remove source obligations to obtain output",
            "boundary": BOUNDARY,
        }),
        4,
    ))
}

fn generated_lineage(generated: &str, field: &str) -> Result<String, Refusal> {
    let prefix = format!("{field}: \"");
    let line = generated
        .lines()
        .find(|line| line.trim_start().starts_with(&prefix))
        .ok_or_else(|| {
            refusal(
                "$.projection.lineage",
                format!("generated Rust omits {field}"),
            )
        })?;
    let value = line
        .trim()
        .strip_prefix(&prefix)
        .and_then(|value| value.strip_suffix("\","))
        .ok_or_else(|| {
            refusal(
                "$.projection.lineage",
                format!("generated Rust has malformed {field}"),
            )
        })?;
    if !valid_digest(value) {
        return Err(refusal(
            "$.projection.lineage",
            format!("generated Rust has invalid {field}"),
        ));
    }
    Ok(value.to_owned())
}

fn valid_digest(value: &str) -> bool {
    value.len() == 71
        && value.starts_with("sha256:")
        && value[7..]
            .bytes()
            .all(|byte| byte.is_ascii_hexdigit() && !byte.is_ascii_uppercase())
}

struct ToolResult {
    success: bool,
    exit_code: Option<i32>,
    stdout: Vec<u8>,
    diagnostic: String,
    timed_out: bool,
}

fn deployment_scry_path() -> Result<PathBuf, Refusal> {
    let configured = std::env::var_os("RUNE_AUTHOR_SCRY")
        .map(PathBuf::from)
        .unwrap_or_else(|| Path::new(env!("CARGO_MANIFEST_DIR")).join("../../../bin/scry"));
    let path = configured.canonicalize().map_err(|error| {
        refusal(
            "$toolchain.scry",
            format!("resolve deployment Scry: {error}"),
        )
    })?;
    let metadata = fs::metadata(&path).map_err(|error| {
        refusal(
            "$toolchain.scry",
            format!("inspect deployment Scry: {error}"),
        )
    })?;
    if !metadata.is_file() || metadata.len() == 0 || metadata.len() > MAX_SCRY_EXECUTABLE_BYTES {
        return Err(refusal(
            "$toolchain.scry",
            "deployment Scry must be a non-empty regular file no larger than 64 MiB",
        ));
    }
    Ok(path)
}

fn deployment_smith_path() -> Result<PathBuf, Refusal> {
    let configured = std::env::var_os("RUNE_AUTHOR_SMITH")
        .map(PathBuf::from)
        .unwrap_or_else(|| Path::new(env!("CARGO_MANIFEST_DIR")).join("../target/debug/smith"));
    deployment_executable(configured, "$toolchain.smith", MAX_TOOL_EXECUTABLE_BYTES)
}

fn deployment_rustc_path() -> Result<PathBuf, Refusal> {
    let configured = std::env::var_os("RUNE_AUTHOR_RUSTC").ok_or_else(|| {
        refusal(
            "$toolchain.rustc",
            "RUNE_AUTHOR_RUSTC must name the deployment-owned real rustc used for target verification",
        )
    })?;
    let path = deployment_executable(
        PathBuf::from(configured),
        "$toolchain.rustc",
        MAX_TOOL_EXECUTABLE_BYTES,
    )?;
    if path.file_name().and_then(|name| name.to_str()) != Some("rustc") {
        return Err(refusal(
            "$toolchain.rustc",
            "deployment rustc path must end in rustc so Smith's closed PATH resolves the admitted verifier",
        ));
    }
    Ok(path)
}

fn deployment_executable(path: PathBuf, field: &str, max_bytes: u64) -> Result<PathBuf, Refusal> {
    let path = path
        .canonicalize()
        .map_err(|error| refusal(field, format!("resolve deployment executable: {error}")))?;
    let metadata = fs::metadata(&path)
        .map_err(|error| refusal(field, format!("inspect deployment executable: {error}")))?;
    if !metadata.is_file() || metadata.len() == 0 || metadata.len() > max_bytes {
        return Err(refusal(
            field,
            format!("deployment executable must be a non-empty regular file no larger than {max_bytes} bytes"),
        ));
    }
    Ok(path)
}

fn executable_identity(path: &Path) -> Result<String, Refusal> {
    let bytes = fs::read(path).map_err(|error| {
        refusal(
            "$toolchain",
            format!("read deployment executable identity: {error}"),
        )
    })?;
    Ok(sha256(&bytes))
}

fn run_scry(path: &Path, source: &[u8]) -> Result<ToolResult, Refusal> {
    run_bounded_tool(
        "Scry",
        path,
        &["-".to_owned()],
        source,
        SCRY_TIMEOUT,
        MAX_SCRY_IR_BYTES,
        MAX_SCRY_DIAGNOSTIC_BYTES,
        None,
    )
}

fn run_bounded_tool(
    label: &str,
    path: &Path,
    args: &[String],
    source: &[u8],
    timeout: Duration,
    stdout_limit: usize,
    stderr_limit: usize,
    tool_path: Option<&Path>,
) -> Result<ToolResult, Refusal> {
    let mut command = Command::new(path);
    command
        .args(args)
        .env_clear()
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    if let Some(tool_path) = tool_path {
        command.env("PATH", tool_path);
    }
    let mut child = command
        .spawn()
        .map_err(|error| refusal("$toolchain", format!("start deployment {label}: {error}")))?;

    let mut stdin = child.stdin.take().ok_or_else(|| {
        refusal(
            "$toolchain",
            format!("deployment {label} stdin is unavailable"),
        )
    })?;
    stdin.write_all(source).map_err(|error| {
        refusal(
            "$toolchain",
            format!("write exact candidate to {label}: {error}"),
        )
    })?;
    drop(stdin);

    let stdout = child.stdout.take().ok_or_else(|| {
        refusal(
            "$toolchain",
            format!("deployment {label} stdout is unavailable"),
        )
    })?;
    let stderr = child.stderr.take().ok_or_else(|| {
        refusal(
            "$toolchain",
            format!("deployment {label} stderr is unavailable"),
        )
    })?;
    let stdout_reader = thread::spawn(move || bounded_read(stdout, stdout_limit));
    let stderr_reader = thread::spawn(move || bounded_read(stderr, stderr_limit));

    let deadline = Instant::now() + timeout;
    let (status, timed_out) = loop {
        match child.try_wait().map_err(|error| {
            refusal("$toolchain", format!("observe deployment {label}: {error}"))
        })? {
            Some(status) => break (status, false),
            None if Instant::now() >= deadline => {
                child.kill().map_err(|error| {
                    refusal("$toolchain", format!("stop timed-out {label}: {error}"))
                })?;
                let status = child.wait().map_err(|error| {
                    refusal("$toolchain", format!("reap timed-out {label}: {error}"))
                })?;
                break (status, true);
            }
            None => thread::sleep(Duration::from_millis(5)),
        }
    };
    let stdout = stdout_reader
        .join()
        .map_err(|_| refusal("$toolchain", format!("{label} stdout reader panicked")))??;
    let stderr = stderr_reader
        .join()
        .map_err(|_| refusal("$toolchain", format!("{label} stderr reader panicked")))??;
    let diagnostic = String::from_utf8_lossy(&stderr).into_owned();
    Ok(ToolResult {
        success: status.success() && !timed_out,
        exit_code: status.code(),
        stdout,
        diagnostic,
        timed_out,
    })
}

fn bounded_read(input: impl Read, limit: usize) -> Result<Vec<u8>, Refusal> {
    let mut bytes = Vec::new();
    input
        .take((limit + 1) as u64)
        .read_to_end(&mut bytes)
        .map_err(|error| refusal("$toolchain", format!("read bounded tool output: {error}")))?;
    if bytes.len() > limit {
        return Err(refusal(
            "$toolchain",
            "tool output exceeded its bounded channel",
        ));
    }
    Ok(bytes)
}

fn explicit_questions(value: Option<&Value>) -> Result<Vec<Question>, Refusal> {
    let Some(value) = value else {
        return Ok(vec![question("$.holes", "completeness", "Which semantic holes remain unresolved? Supply an explicit array, including an empty one.")]);
    };
    let array = value
        .as_array()
        .ok_or_else(|| refusal("$.holes", "holes must be an array"))?;
    array
        .iter()
        .enumerate()
        .map(|(index, value)| {
            let path = format!("$.holes[{index}]");
            let object = closed_object(value, &path, &["path", "category", "question"])?;
            Ok(Question {
                path: required_text(object, "path", &path)?.to_owned(),
                category: required_text(object, "category", &path)?.to_owned(),
                question: required_text(object, "question", &path)?.to_owned(),
            })
        })
        .collect()
}

fn review_questions(value: Option<&Value>, questions: &mut Vec<Question>) -> Result<(), Refusal> {
    let Some(value) = value else {
        questions.push(question(
            "$.review",
            "authority",
            "Who reviewed this exact request, and what was the ensemble-fit answer?",
        ));
        return Ok(());
    };
    let object = closed_object(
        value,
        "$.review",
        &["human", "ensemble_fit", "evidence", "dissent"],
    )?;
    missing_text(
        object,
        "human",
        "$.review.human",
        "authority",
        "Which accountable human reviewed this exact request?",
        questions,
    );
    match text(object, "ensemble_fit") {
        Some("yes") => {}
        Some("no" | "contested") => questions.push(question(
            "$.review.ensemble_fit",
            "ensemble",
            "What must change before this ensemble is fit for this exact design?",
        )),
        Some(_) => {
            return Err(refusal(
                "$.review.ensemble_fit",
                "ensemble_fit must be yes, no, or contested",
            ))
        }
        None => questions.push(question(
            "$.review.ensemble_fit",
            "ensemble",
            "Do we have the right ensemble: yes, no, or contested?",
        )),
    }
    string_array(object.get("evidence"), "$.review.evidence", questions, true)?;
    string_array(object.get("dissent"), "$.review.dissent", questions, false)?;
    Ok(())
}

fn parse_machine(
    value: Option<&Value>,
    questions: &mut Vec<Question>,
) -> Result<Option<Machine>, Refusal> {
    let Some(value) = value else {
        questions.push(question(
            "$.machine",
            "topology",
            "What machine topology should be authored?",
        ));
        return Ok(None);
    };
    let object = closed_object(
        value,
        "$.machine",
        &["name", "rosetta", "initial", "states", "edges", "signals"],
    )?;
    let name = required_semantic_text(
        object,
        "name",
        "$.machine.name",
        "identity",
        "What is the machine name?",
        questions,
    );
    let rosetta = parse_rosetta(object.get("rosetta"), "$.machine.rosetta", questions)?;
    let initial = required_semantic_text(
        object,
        "initial",
        "$.machine.initial",
        "topology",
        "Which state is initial?",
        questions,
    );
    let states = parse_states(object.get("states"), questions)?;
    let edges = parse_edges(object.get("edges"), questions)?;
    let signals = parse_signals(object.get("signals"), questions)?;
    match (name, rosetta, initial, states, edges, signals) {
        (Some(name), Some(rosetta), Some(initial), Some(states), Some(edges), Some(signals)) => {
            Ok(Some(Machine {
                name,
                rosetta,
                initial,
                states,
                edges,
                signals,
            }))
        }
        _ => Ok(None),
    }
}

fn parse_states(
    value: Option<&Value>,
    questions: &mut Vec<Question>,
) -> Result<Option<Vec<State>>, Refusal> {
    let Some(array) = semantic_array(
        value,
        "$.machine.states",
        "topology",
        "Which states belong to the machine?",
        questions,
    )?
    else {
        return Ok(None);
    };
    let mut states = Vec::new();
    for (index, value) in array.iter().enumerate() {
        let path = format!("$.machine.states[{index}]");
        let object = closed_object(value, &path, &["name", "context", "rosetta"])?;
        let name = required_semantic_text(
            object,
            "name",
            &format!("{path}.name"),
            "identity",
            "What is this state's name?",
            questions,
        );
        let context = optional_string_array(object.get("context"), &format!("{path}.context"))?;
        let rosetta = parse_rosetta(object.get("rosetta"), &format!("{path}.rosetta"), questions)?;
        if let (Some(name), Some(rosetta)) = (name, rosetta) {
            states.push(State {
                name,
                context,
                rosetta,
            });
        }
    }
    Ok(Some(states))
}

fn parse_edges(
    value: Option<&Value>,
    questions: &mut Vec<Question>,
) -> Result<Option<Vec<Edge>>, Refusal> {
    let Some(array) = semantic_array(
        value,
        "$.machine.edges",
        "topology",
        "Which transitions belong to the machine?",
        questions,
    )?
    else {
        return Ok(None);
    };
    let mut edges = Vec::new();
    for (index, value) in array.iter().enumerate() {
        let path = format!("$.machine.edges[{index}]");
        let object = closed_object(
            value,
            &path,
            &["from", "to", "signal", "rosetta", "precondition"],
        )?;
        let from = required_semantic_text(
            object,
            "from",
            &format!("{path}.from"),
            "topology",
            "Which state does this edge leave?",
            questions,
        );
        let to = required_semantic_text(
            object,
            "to",
            &format!("{path}.to"),
            "topology",
            "Which state does this edge enter?",
            questions,
        );
        let signal = required_semantic_text(
            object,
            "signal",
            &format!("{path}.signal"),
            "topology",
            "Which signal does this edge emit?",
            questions,
        );
        let precondition = required_semantic_text(
            object,
            "precondition",
            &format!("{path}.precondition"),
            "authority",
            "What must be true before this transition?",
            questions,
        );
        let rosetta = parse_rosetta(object.get("rosetta"), &format!("{path}.rosetta"), questions)?;
        if let (Some(from), Some(to), Some(signal), Some(precondition), Some(rosetta)) =
            (from, to, signal, precondition, rosetta)
        {
            edges.push(Edge {
                from,
                to,
                signal,
                rosetta,
                precondition,
            });
        }
    }
    Ok(Some(edges))
}

fn parse_signals(
    value: Option<&Value>,
    questions: &mut Vec<Question>,
) -> Result<Option<Vec<Signal>>, Refusal> {
    let Some(array) = semantic_array(
        value,
        "$.machine.signals",
        "topology",
        "Which emitted signals belong to the machine?",
        questions,
    )?
    else {
        return Ok(None);
    };
    let mut signals = Vec::new();
    for (index, value) in array.iter().enumerate() {
        let path = format!("$.machine.signals[{index}]");
        let object = closed_object(value, &path, &["name", "rosetta"])?;
        let name = required_semantic_text(
            object,
            "name",
            &format!("{path}.name"),
            "identity",
            "What is this signal's name?",
            questions,
        );
        let rosetta = parse_rosetta(object.get("rosetta"), &format!("{path}.rosetta"), questions)?;
        if let (Some(name), Some(rosetta)) = (name, rosetta) {
            signals.push(Signal { name, rosetta });
        }
    }
    Ok(Some(signals))
}

fn parse_rosetta(
    value: Option<&Value>,
    path: &str,
    questions: &mut Vec<Question>,
) -> Result<Option<Rosetta>, Refusal> {
    let Some(value) = value else {
        questions.push(question(
            path,
            "rosetta",
            "What reviewed Rosetta applies here?",
        ));
        return Ok(None);
    };
    let object = closed_object(
        value,
        path,
        &[
            "intent", "values", "outcomes", "who", "what", "when", "where", "why", "how", "extent",
            "examples",
        ],
    )?;
    let field = |name: &str, prompt: &str, questions: &mut Vec<Question>| {
        required_semantic_text(
            object,
            name,
            &format!("{path}.{name}"),
            "rosetta",
            prompt,
            questions,
        )
    };
    let intent = field("intent", "What is the intent?", questions);
    let who = field("who", "Who owns or participates in this?", questions);
    let what = field("what", "What is in scope?", questions);
    let when = field("when", "When does this apply?", questions);
    let where_ = field("where", "Where does this apply?", questions);
    let why = field("why", "Why is this necessary?", questions);
    let how = field("how", "How is the outcome obtained?", questions);
    let extent = field(
        "extent",
        "What is the explicit extent and non-scope?",
        questions,
    );
    let values = semantic_strings(
        object.get("values"),
        &format!("{path}.values"),
        "Which values govern this?",
        questions,
    )?;
    let outcomes = semantic_strings(
        object.get("outcomes"),
        &format!("{path}.outcomes"),
        "Which observable outcomes must hold?",
        questions,
    )?;
    let examples = semantic_strings(
        object.get("examples"),
        &format!("{path}.examples"),
        "Which concrete examples ground this?",
        questions,
    )?;
    match (
        intent, values, outcomes, who, what, when, where_, why, how, extent, examples,
    ) {
        (
            Some(intent),
            Some(values),
            Some(outcomes),
            Some(who),
            Some(what),
            Some(when),
            Some(where_),
            Some(why),
            Some(how),
            Some(extent),
            Some(examples),
        ) => Ok(Some(Rosetta {
            intent,
            values,
            outcomes,
            who,
            what,
            when,
            where_,
            why,
            how,
            extent,
            examples,
        })),
        _ => Ok(None),
    }
}

fn topology_questions(machine: Option<&Machine>, questions: &mut Vec<Question>) {
    let Some(machine) = machine else { return };
    let mut names = BTreeSet::new();
    for (index, state) in machine.states.iter().enumerate() {
        if !atom(&state.name) {
            questions.push(question(
                format!("$.machine.states[{index}].name"),
                "syntax",
                "Use a lowercase Rune atom containing only letters, digits, and hyphens.",
            ));
        }
        if !names.insert(state.name.as_str()) {
            questions.push(question(
                format!("$.machine.states[{index}].name"),
                "topology",
                "Choose a unique state name.",
            ));
        }
    }
    if !names.contains(machine.initial.as_str()) {
        questions.push(question(
            "$.machine.initial",
            "topology",
            "Choose an initial state present in states.",
        ));
    }
    let signal_names: BTreeSet<&str> = machine
        .signals
        .iter()
        .map(|signal| signal.name.as_str())
        .collect();
    for (index, edge) in machine.edges.iter().enumerate() {
        if !names.contains(edge.from.as_str()) {
            questions.push(question(
                format!("$.machine.edges[{index}].from"),
                "topology",
                "Choose a source present in states.",
            ));
        }
        if !names.contains(edge.to.as_str()) {
            questions.push(question(
                format!("$.machine.edges[{index}].to"),
                "topology",
                "Choose a destination present in states.",
            ));
        }
        if !signal_names.contains(edge.signal.as_str()) {
            questions.push(question(
                format!("$.machine.edges[{index}].signal"),
                "topology",
                "Declare the emitted signal in signals.",
            ));
        }
    }
    if !atom(&machine.name) {
        questions.push(question(
            "$.machine.name",
            "syntax",
            "Use a lowercase Rune atom containing only letters, digits, and hyphens.",
        ));
    }
}

fn render_machine(machine: &Machine) -> String {
    let mut out = format!("(machine {}\n", machine.name);
    render_rosetta(&mut out, &machine.rosetta, "  ");
    out.push_str(&format!("  (initial {})\n", machine.initial));
    for state in &machine.states {
        out.push_str(&format!("  (state {}\n", state.name));
        if !state.context.is_empty() {
            out.push_str(&format!("    (context {})\n", state.context.join(" ")));
        }
        render_rosetta(&mut out, &state.rosetta, "    ");
        out.push_str("  )\n");
    }
    for edge in &machine.edges {
        out.push_str(&format!(
            "  (edge (from {}) (to {}) (emit {})\n",
            edge.from, edge.to, edge.signal
        ));
        render_rosetta(&mut out, &edge.rosetta, "    ");
        out.push_str(&format!(
            "    (precondition {}))\n",
            quoted(&edge.precondition)
        ));
    }
    for signal in &machine.signals {
        out.push_str(&format!("  (signal {}\n", signal.name));
        render_rosetta(&mut out, &signal.rosetta, "    ");
        out.push_str("  )\n");
    }
    out.push_str(")\n");
    out
}

fn render_rosetta(out: &mut String, value: &Rosetta, indent: &str) {
    out.push_str(&format!("{indent}(rosetta\n"));
    out.push_str(&format!("{indent}  (intent {})\n", quoted(&value.intent)));
    out.push_str(&format!("{indent}  (values {})\n", value.values.join(" ")));
    out.push_str(&format!(
        "{indent}  (outcomes {})\n",
        value
            .outcomes
            .iter()
            .map(|item| quoted(item))
            .collect::<Vec<_>>()
            .join(" ")
    ));
    for (name, text) in [
        ("who", &value.who),
        ("what", &value.what),
        ("when", &value.when),
        ("where", &value.where_),
        ("why", &value.why),
        ("how", &value.how),
        ("extent", &value.extent),
    ] {
        out.push_str(&format!("{indent}  ({name} {})\n", quoted(text)));
    }
    out.push_str(&format!(
        "{indent}  (examples {}))\n",
        value
            .examples
            .iter()
            .map(|item| quoted(item))
            .collect::<Vec<_>>()
            .join(" ")
    ));
}

struct Gate {
    signal: RuneAuthoringSignal,
}
impl RuneAuthoringEvaluator for Gate {
    fn evaluate(&mut self, obligation: &RuneAuthoringObligation) -> bool {
        signal_name(self.signal) == pascal_to_kebab(obligation.signal)
    }
}
impl RuneAuthoringChooser for Gate {
    fn choose(
        &mut self,
        _state: RuneAuthoringState,
        eligible: &[RuneAuthoringCandidate],
    ) -> Option<usize> {
        (!eligible.is_empty()).then_some(0)
    }
}
impl RuneAuthoringObserver for Gate {
    fn observe(&mut self, _observation: &RuneAuthoringObservation) {}
}

fn advance(
    state: RuneAuthoringState,
    signal: RuneAuthoringSignal,
) -> Result<RuneAuthoringAdvanced, Refusal> {
    let mut gate = Gate { signal };
    let mut chooser = Gate { signal };
    let mut observer = Gate { signal };
    state
        .advance(&mut gate, &mut chooser, &mut observer)
        .map_err(|value| {
            refusal(
                "$",
                format!("forged controller refused {signal:?}: {value:?}"),
            )
        })
}

fn state_name(value: RuneAuthoringState) -> &'static str {
    match value {
        RuneAuthoringState::RequestReceived => "request_received",
        RuneAuthoringState::QuestionsPending => "questions_pending",
        RuneAuthoringState::RosettaReviewed => "rosetta_reviewed",
        RuneAuthoringState::CandidateConstructed => "candidate_constructed",
        RuneAuthoringState::CandidateValidated => "candidate_validated",
        RuneAuthoringState::ProjectionQualified => "projection_qualified",
        RuneAuthoringState::Refused => "refused",
    }
}
fn signal_name(value: RuneAuthoringSignal) -> &'static str {
    match value {
        RuneAuthoringSignal::ClarificationReceived => "clarification-received",
        RuneAuthoringSignal::ClarificationRequired => "clarification-required",
        RuneAuthoringSignal::LoweringRefused => "lowering-refused",
        RuneAuthoringSignal::ProjectionPrepared => "projection-prepared",
        RuneAuthoringSignal::ProjectionRefusalRecorded => "projection-refusal-recorded",
        RuneAuthoringSignal::ReviewedIntentAdmitted => "reviewed-intent-admitted",
        RuneAuthoringSignal::ScryRefusalRecorded => "scry-refusal-recorded",
        RuneAuthoringSignal::ScryValidationRecorded => "scry-validation-recorded",
        RuneAuthoringSignal::SyntaxCandidateConstructed => "syntax-candidate-constructed",
    }
}

fn closed_object<'a>(
    value: &'a Value,
    path: &str,
    allowed: &[&str],
) -> Result<&'a Map<String, Value>, Refusal> {
    let object = value
        .as_object()
        .ok_or_else(|| refusal(path, "expected object"))?;
    for key in object.keys() {
        if !allowed.contains(&key.as_str()) {
            return Err(refusal(format!("{path}.{key}"), "unknown field"));
        }
    }
    Ok(object)
}
fn required<'a>(
    object: &'a Map<String, Value>,
    key: &str,
    path: &str,
) -> Result<&'a Value, Refusal> {
    object
        .get(key)
        .ok_or_else(|| refusal(format!("{path}.{key}"), "required field is absent"))
}
fn required_text<'a>(
    object: &'a Map<String, Value>,
    key: &str,
    path: &str,
) -> Result<&'a str, Refusal> {
    object
        .get(key)
        .and_then(Value::as_str)
        .filter(|value| !value.is_empty())
        .ok_or_else(|| refusal(format!("{path}.{key}"), "expected non-empty string"))
}
fn text<'a>(object: &'a Map<String, Value>, key: &str) -> Option<&'a str> {
    object
        .get(key)
        .and_then(Value::as_str)
        .filter(|value| !value.is_empty())
}
fn required_semantic_text(
    object: &Map<String, Value>,
    key: &str,
    path: &str,
    category: &str,
    prompt: &str,
    questions: &mut Vec<Question>,
) -> Option<String> {
    match text(object, key) {
        Some(value) => Some(value.to_owned()),
        None => {
            questions.push(question(path, category, prompt));
            None
        }
    }
}
fn missing_text(
    object: &Map<String, Value>,
    key: &str,
    path: &str,
    category: &str,
    prompt: &str,
    questions: &mut Vec<Question>,
) {
    if text(object, key).is_none() {
        questions.push(question(path, category, prompt));
    }
}
fn semantic_array<'a>(
    value: Option<&'a Value>,
    path: &str,
    category: &str,
    prompt: &str,
    questions: &mut Vec<Question>,
) -> Result<Option<&'a Vec<Value>>, Refusal> {
    match value {
        None => {
            questions.push(question(path, category, prompt));
            Ok(None)
        }
        Some(value) => value
            .as_array()
            .map(Some)
            .ok_or_else(|| refusal(path, "expected array")),
    }
}
fn semantic_strings(
    value: Option<&Value>,
    path: &str,
    prompt: &str,
    questions: &mut Vec<Question>,
) -> Result<Option<Vec<String>>, Refusal> {
    let Some(array) = semantic_array(value, path, "rosetta", prompt, questions)? else {
        return Ok(None);
    };
    if array.is_empty() {
        questions.push(question(path, "rosetta", prompt));
        return Ok(None);
    }
    Ok(Some(
        array
            .iter()
            .enumerate()
            .map(|(index, value)| {
                value
                    .as_str()
                    .filter(|text| !text.is_empty())
                    .map(str::to_owned)
                    .ok_or_else(|| refusal(format!("{path}[{index}]"), "expected non-empty string"))
            })
            .collect::<Result<_, _>>()?,
    ))
}
fn optional_string_array(value: Option<&Value>, path: &str) -> Result<Vec<String>, Refusal> {
    match value {
        None => Ok(Vec::new()),
        Some(value) => value
            .as_array()
            .ok_or_else(|| refusal(path, "expected array"))?
            .iter()
            .enumerate()
            .map(|(index, value)| {
                value
                    .as_str()
                    .filter(|text| atom(text))
                    .map(str::to_owned)
                    .ok_or_else(|| refusal(format!("{path}[{index}]"), "expected Rune atom"))
            })
            .collect(),
    }
}
fn string_array(
    value: Option<&Value>,
    path: &str,
    questions: &mut Vec<Question>,
    required_nonempty: bool,
) -> Result<Vec<String>, Refusal> {
    let Some(value) = value else {
        if required_nonempty {
            questions.push(question(
                path,
                "evidence",
                "Which exact evidence identities ground the review?",
            ));
        }
        return Ok(Vec::new());
    };
    let array = value
        .as_array()
        .ok_or_else(|| refusal(path, "expected array"))?;
    if required_nonempty && array.is_empty() {
        questions.push(question(
            path,
            "evidence",
            "Which exact evidence identities ground the review?",
        ));
    }
    array
        .iter()
        .enumerate()
        .map(|(index, value)| {
            value
                .as_str()
                .filter(|text| !text.is_empty())
                .map(str::to_owned)
                .ok_or_else(|| refusal(format!("{path}[{index}]"), "expected non-empty string"))
        })
        .collect()
}
fn question(
    path: impl Into<String>,
    category: impl Into<String>,
    text: impl Into<String>,
) -> Question {
    Question {
        path: path.into(),
        category: category.into(),
        question: text.into(),
    }
}
fn question_json(value: &Question) -> Value {
    json!({"path": value.path, "category": value.category, "question": value.question})
}
fn refusal(path: impl Into<String>, reason: impl Into<String>) -> Refusal {
    Refusal {
        path: path.into(),
        reason: reason.into(),
    }
}
fn atom(value: &str) -> bool {
    !value.is_empty()
        && value.bytes().enumerate().all(|(index, byte)| {
            byte.is_ascii_lowercase()
                || byte.is_ascii_digit() && index > 0
                || byte == b'-' && index > 0
        })
}
fn quoted(value: &str) -> String {
    serde_json::to_string(value).expect("string JSON")
}
fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}
fn pascal_to_kebab(value: &str) -> &'static str {
    match value {
        "ClarificationReceived" => "clarification-received",
        "ClarificationRequired" => "clarification-required",
        "LoweringRefused" => "lowering-refused",
        "ProjectionPrepared" => "projection-prepared",
        "ProjectionRefusalRecorded" => "projection-refusal-recorded",
        "ReviewedIntentAdmitted" => "reviewed-intent-admitted",
        "ScryRefusalRecorded" => "scry-refusal-recorded",
        "ScryValidationRecorded" => "scry-validation-recorded",
        "SyntaxCandidateConstructed" => "syntax-candidate-constructed",
        _ => "unknown",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn incomplete_request_returns_typed_questions_through_forged_controller() {
        let result = prepare(
            &json!({"version":1,"dialect":{"kind":"machine","version":1},"projection":"rust"}),
            "sha256:test",
        )
        .unwrap();
        assert_eq!(result["status"], "questions_pending");
        assert_eq!(result["machine_state"], "questions_pending");
        assert!(result["questions"]
            .as_array()
            .unwrap()
            .iter()
            .any(|item| item["path"] == "$.review"));
        assert!(result.get("candidate").is_none());
    }

    #[test]
    fn unknown_field_refuses_closed_schema() {
        let error = prepare(&json!({"version":1,"dialect":{"kind":"machine","version":1},"projection":"rust","invented":true}), "sha256:test").unwrap_err();
        assert_eq!(error.path, "$.invented");
    }

    #[test]
    fn reviewed_request_constructs_candidate_through_forged_controller() {
        let request: Value =
            serde_json::from_str(include_str!("../test/complete-request.json")).unwrap();
        let result = prepare(&request, "sha256:test").unwrap();
        assert_eq!(result["status"], "candidate_constructed");
        assert_eq!(result["machine_state"], "candidate_constructed");
        assert_eq!(result["signal"], "syntax-candidate-constructed");
        assert!(result["candidate"]
            .as_str()
            .unwrap()
            .starts_with("(machine one\n"));
        assert!(result["candidate_sha256"]
            .as_str()
            .unwrap()
            .starts_with("sha256:"));
    }
}
