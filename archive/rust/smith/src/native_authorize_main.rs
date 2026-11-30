//! Human-owner authorization envelope for the bounded native Rune experiment.

use clap::{Parser, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    fs::{self, OpenOptions},
    io::Write,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

const FORMAT: &str = "rune.native-authorization-request.v1";
const DECISION: &str = "continue-bounded-experiment";
const SIGNATURE_NAMESPACE: &str = "rune.native.authorization.v1";
const SIGNATURE_VERIFIER: &str = "/usr/bin/ssh-keygen";

#[derive(Parser)]
#[command(name = "smith-native-authorize-spike")]
struct Cli {
    #[command(subcommand)]
    command: AuthorizationCommand,
}

#[derive(Subcommand)]
enum AuthorizationCommand {
    Prepare(CommonPrepare),
    Verify {
        #[command(flatten)]
        common: CommonPrepare,
        #[arg(long)]
        request: PathBuf,
        #[arg(long)]
        signature: PathBuf,
    },
}

#[derive(clap::Args)]
struct CommonPrepare {
    #[arg(long)]
    source: PathBuf,
    #[arg(long)]
    scry: PathBuf,
    #[arg(long)]
    typed_ir: PathBuf,
    #[arg(long)]
    emitter: PathBuf,
    #[arg(long)]
    execution_ir: PathBuf,
    #[arg(long)]
    object: PathBuf,
    #[arg(long)]
    manifest: PathBuf,
    #[arg(long)]
    verifier: PathBuf,
    #[arg(long)]
    runner: PathBuf,
    #[arg(long)]
    continuation_verifier: PathBuf,
    #[arg(long)]
    continuation: PathBuf,
    #[arg(long)]
    qualification: PathBuf,
    #[arg(long)]
    trust_policy: PathBuf,
    #[arg(long)]
    sponsor_identity: String,
    #[arg(long)]
    output: Option<PathBuf>,
}

#[derive(Deserialize)]
struct Manifest {
    target: String,
    machine: String,
    source_sha256: String,
    scry_sha256: String,
    typed_ir_sha256: String,
    emitter_sha256: String,
    execution_ir_sha256: String,
    object_sha256: String,
}

#[derive(Deserialize)]
struct ContinuationEnvelope {
    payload: ContinuationPayload,
    envelope_sha256: String,
}

#[derive(Deserialize)]
struct ContinuationPayload {
    target: String,
    machine: String,
    source_sha256: String,
    execution_ir_sha256: String,
    object_sha256: String,
    runner_sha256: String,
    verifier_sha256: String,
    sequence: u64,
}

#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
struct AuthorizationPayload {
    format: String,
    version: u32,
    decision: String,
    sponsor_identity: String,
    target: String,
    machine: String,
    source_sha256: String,
    scry_sha256: String,
    typed_ir_sha256: String,
    emitter_sha256: String,
    execution_ir_sha256: String,
    object_sha256: String,
    manifest_sha256: String,
    artifact_verifier_sha256: String,
    runner_sha256: String,
    continuation_verifier_sha256: String,
    signature_verifier_sha256: String,
    authorization_tool_sha256: String,
    continuation_file_sha256: String,
    continuation_envelope_sha256: String,
    continuation_sequence: u64,
    qualification_sha256: String,
    trust_policy_sha256: String,
}

#[derive(Deserialize, Serialize)]
struct AuthorizationRequest {
    payload: AuthorizationPayload,
    request_sha256: String,
}

fn main() {
    let result = match Cli::parse().command {
        AuthorizationCommand::Prepare(common) => prepare(&common),
        AuthorizationCommand::Verify {
            common,
            request,
            signature,
        } => verify(&common, &request, &signature),
    };
    if let Err(error) = result {
        eprintln!("smith-native-authorize-spike: refused: {error}");
        std::process::exit(2);
    }
}

fn prepare(common: &CommonPrepare) -> Result<(), String> {
    let output = common
        .output
        .as_deref()
        .ok_or("prepare requires --output")?;
    let payload = qualified_payload(common)?;
    let request = request(payload)?;
    write_durable_new(output, &request)?;
    println!(
        "{}",
        serde_json::to_string_pretty(&json!({
            "status": "prepared-unsigned",
            "request_sha256": request.request_sha256,
            "decision": DECISION,
            "sponsor_identity": common.sponsor_identity,
            "signature_namespace": SIGNATURE_NAMESPACE,
            "boundary": "not authorized until the exact request is signed by an identity admitted by the bound external trust policy"
        }))
        .unwrap()
    );
    Ok(())
}

fn verify(common: &CommonPrepare, request_path: &Path, signature: &Path) -> Result<(), String> {
    if common.output.is_some() {
        return Err("verify does not accept --output".into());
    }
    let request_bytes = fs::read(request_path)
        .map_err(|error| format!("read request {}: {error}", request_path.display()))?;
    verify_ssh_signature(
        &common.trust_policy,
        &common.sponsor_identity,
        signature,
        &request_bytes,
    )?;
    let signed: AuthorizationRequest = serde_json::from_slice(&request_bytes)
        .map_err(|error| format!("decode signed request: {error}"))?;
    verify_request_digest(&signed)?;
    let expected = qualified_payload(common)?;
    if signed.payload != expected {
        return Err("signed request does not match the live qualified lineage and policy".into());
    }
    println!(
        "{}",
        serde_json::to_string_pretty(&json!({
            "status": "owner-authorized",
            "decision": signed.payload.decision,
            "sponsor_identity": signed.payload.sponsor_identity,
            "request_sha256": signed.request_sha256,
            "trust_policy_sha256": signed.payload.trust_policy_sha256,
            "signature_namespace": SIGNATURE_NAMESPACE,
            "boundary": "authorization to continue this bounded experiment only; not Smith admission, effect settlement, production rollout, or proof of correctness"
        }))
        .unwrap()
    );
    Ok(())
}

fn qualified_payload(common: &CommonPrepare) -> Result<AuthorizationPayload, String> {
    if common.sponsor_identity.trim().is_empty()
        || common.sponsor_identity.contains(char::is_whitespace)
    {
        return Err("sponsor identity must be one nonempty token".into());
    }
    let before = live_digests(common)?;
    run(
        &common.verifier,
        &[common.object.as_path(), common.manifest.as_path()],
        "artifact verifier",
    )?;
    run(
        &common.continuation_verifier,
        &[
            Path::new("verify"),
            Path::new("--object"),
            common.object.as_path(),
            Path::new("--manifest"),
            common.manifest.as_path(),
            Path::new("--verifier"),
            common.verifier.as_path(),
            Path::new("--runner"),
            common.runner.as_path(),
            Path::new("--continuation"),
            common.continuation.as_path(),
        ],
        "continuation verifier",
    )?;
    let after = live_digests(common)?;
    if before != after {
        return Err("qualified inputs changed while verification was running".into());
    }

    let manifest: Manifest = read_json(&common.manifest, "manifest")?;
    let continuation: ContinuationEnvelope = read_json(&common.continuation, "continuation")?;
    verify_qualification(
        &common.qualification,
        &after.object,
        &manifest.execution_ir_sha256,
    )?;
    if manifest.source_sha256 != after.source
        || manifest.scry_sha256 != after.scry
        || manifest.typed_ir_sha256 != after.typed_ir
        || manifest.emitter_sha256 != after.emitter
        || manifest.execution_ir_sha256 != after.execution_ir
        || manifest.object_sha256 != after.object
        || continuation.payload.target != manifest.target
        || continuation.payload.machine != manifest.machine
        || continuation.payload.source_sha256 != manifest.source_sha256
        || continuation.payload.execution_ir_sha256 != manifest.execution_ir_sha256
        || continuation.payload.object_sha256 != after.object
        || continuation.payload.runner_sha256 != after.runner
        || continuation.payload.verifier_sha256 != after.artifact_verifier
    {
        return Err("continuation, manifest, and live artifact lineage do not join".into());
    }

    Ok(AuthorizationPayload {
        format: FORMAT.into(),
        version: 1,
        decision: DECISION.into(),
        sponsor_identity: common.sponsor_identity.clone(),
        target: manifest.target,
        machine: manifest.machine,
        source_sha256: manifest.source_sha256,
        scry_sha256: manifest.scry_sha256,
        typed_ir_sha256: manifest.typed_ir_sha256,
        emitter_sha256: manifest.emitter_sha256,
        execution_ir_sha256: manifest.execution_ir_sha256,
        object_sha256: after.object,
        manifest_sha256: after.manifest,
        artifact_verifier_sha256: after.artifact_verifier,
        runner_sha256: after.runner,
        continuation_verifier_sha256: after.continuation_verifier,
        signature_verifier_sha256: after.signature_verifier,
        authorization_tool_sha256: after.authorization_tool,
        continuation_file_sha256: after.continuation,
        continuation_envelope_sha256: continuation.envelope_sha256,
        continuation_sequence: continuation.payload.sequence,
        qualification_sha256: after.qualification,
        trust_policy_sha256: after.trust_policy,
    })
}

#[derive(PartialEq)]
struct LiveDigests {
    source: String,
    scry: String,
    typed_ir: String,
    emitter: String,
    execution_ir: String,
    object: String,
    manifest: String,
    artifact_verifier: String,
    runner: String,
    continuation_verifier: String,
    signature_verifier: String,
    authorization_tool: String,
    continuation: String,
    qualification: String,
    trust_policy: String,
}

fn live_digests(common: &CommonPrepare) -> Result<LiveDigests, String> {
    let authorization_tool = std::env::current_exe()
        .map_err(|error| format!("resolve running authorization tool: {error}"))?;
    Ok(LiveDigests {
        source: sha256_file(&common.source)?,
        scry: sha256_file(&common.scry)?,
        typed_ir: sha256_file(&common.typed_ir)?,
        emitter: sha256_file(&common.emitter)?,
        execution_ir: sha256_file(&common.execution_ir)?,
        object: sha256_file(&common.object)?,
        manifest: sha256_file(&common.manifest)?,
        artifact_verifier: sha256_file(&common.verifier)?,
        runner: sha256_file(&common.runner)?,
        continuation_verifier: sha256_file(&common.continuation_verifier)?,
        signature_verifier: sha256_file(Path::new(SIGNATURE_VERIFIER))?,
        authorization_tool: sha256_file(&authorization_tool)?,
        continuation: sha256_file(&common.continuation)?,
        qualification: sha256_file(&common.qualification)?,
        trust_policy: sha256_file(&common.trust_policy)?,
    })
}

fn verify_qualification(
    path: &Path,
    object_sha256: &str,
    execution_ir_sha256: &str,
) -> Result<(), String> {
    let value: Value = read_json(path, "qualification")?;
    if value.get("status").and_then(Value::as_str) != Some("trust-closure-qualified")
        || value.get("object_sha256").and_then(Value::as_str) != Some(object_sha256)
        || value.get("execution_ir_sha256").and_then(Value::as_str) != Some(execution_ir_sha256)
    {
        return Err("qualification status or lineage does not match the live artifact".into());
    }
    let checks = value
        .get("checks")
        .and_then(Value::as_object)
        .ok_or("qualification checks are absent")?;
    for name in [
        "non_executable_fabric",
        "independent_verifier",
        "verifier_rejects_rehashed_structural_mutation",
        "durable_two_step_continuation",
        "terminal_refusal_writes_no_checkpoint",
        "denied_obligation_is_observable",
        "overwrite_refused",
        "tampered_envelope_refused",
        "foreign_runner_refused",
        "telemetry_failure_does_not_control_checkpoint",
        "observations_are_content_free",
        "observations_match_verified_fabric",
    ] {
        if checks.get(name).and_then(Value::as_bool) != Some(true) {
            return Err(format!("qualification check {name} is absent or false"));
        }
    }
    Ok(())
}

fn request(payload: AuthorizationPayload) -> Result<AuthorizationRequest, String> {
    let bytes = serde_json::to_vec(&payload).map_err(|error| error.to_string())?;
    Ok(AuthorizationRequest {
        payload,
        request_sha256: sha256(&bytes),
    })
}

fn verify_request_digest(request: &AuthorizationRequest) -> Result<(), String> {
    let bytes = serde_json::to_vec(&request.payload).map_err(|error| error.to_string())?;
    if request.request_sha256 != sha256(&bytes) {
        return Err("authorization request digest is invalid".into());
    }
    Ok(())
}

fn verify_ssh_signature(
    trust_policy: &Path,
    identity: &str,
    signature: &Path,
    request: &[u8],
) -> Result<(), String> {
    let mut child = Command::new(SIGNATURE_VERIFIER)
        .args(["-Y", "verify", "-f"])
        .arg(trust_policy)
        .args(["-I", identity, "-n", SIGNATURE_NAMESPACE, "-s"])
        .arg(signature)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|error| format!("start ssh signature verifier: {error}"))?;
    child
        .stdin
        .take()
        .ok_or("ssh signature verifier stdin unavailable")?
        .write_all(request)
        .map_err(|error| format!("write signed request to verifier: {error}"))?;
    let output = child
        .wait_with_output()
        .map_err(|error| format!("wait for ssh signature verifier: {error}"))?;
    if !output.status.success() {
        return Err(format!(
            "owner signature is not admitted by the bound trust policy: {}",
            String::from_utf8_lossy(&output.stderr).trim()
        ));
    }
    Ok(())
}

fn run(program: &Path, args: &[&Path], label: &str) -> Result<(), String> {
    let output = Command::new(program)
        .args(args)
        .output()
        .map_err(|error| format!("start {label} {}: {error}", program.display()))?;
    if !output.status.success() {
        return Err(format!(
            "{label} refused: {}",
            String::from_utf8_lossy(&output.stderr).trim()
        ));
    }
    Ok(())
}

fn read_json<T: for<'de> Deserialize<'de>>(path: &Path, label: &str) -> Result<T, String> {
    let bytes =
        fs::read(path).map_err(|error| format!("read {label} {}: {error}", path.display()))?;
    serde_json::from_slice(&bytes).map_err(|error| format!("decode {label}: {error}"))
}

fn sha256_file(path: &Path) -> Result<String, String> {
    fs::read(path)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| format!("read {}: {error}", path.display()))
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}

fn write_durable_new(path: &Path, value: &AuthorizationRequest) -> Result<(), String> {
    if path.exists() {
        return Err(format!("output already exists: {}", path.display()));
    }
    let parent = path.parent().ok_or("output has no parent directory")?;
    let name = path
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or("invalid output name")?;
    let temporary = parent.join(format!(".{name}.{}.tmp", std::process::id()));
    let result = (|| {
        let mut file = OpenOptions::new()
            .create_new(true)
            .write(true)
            .open(&temporary)
            .map_err(|error| format!("create temporary request: {error}"))?;
        let mut bytes = serde_json::to_vec_pretty(value).map_err(|error| error.to_string())?;
        bytes.push(b'\n');
        file.write_all(&bytes)
            .map_err(|error| format!("write temporary request: {error}"))?;
        file.sync_all()
            .map_err(|error| format!("sync temporary request: {error}"))?;
        fs::hard_link(&temporary, path)
            .map_err(|error| format!("publish request without overwrite: {error}"))?;
        fs::File::open(parent)
            .and_then(|directory| directory.sync_all())
            .map_err(|error| format!("sync request directory: {error}"))?;
        Ok(())
    })();
    let _ = fs::remove_file(&temporary);
    result
}
