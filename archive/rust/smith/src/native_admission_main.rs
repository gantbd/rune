//! Closed human admission envelope for the bounded native Smith target.

use clap::{Args, Parser, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeMap,
    fs::{self, OpenOptions},
    io::Write,
    path::{Component, Path, PathBuf},
    process::{Command, Stdio},
};

const FORMAT: &str = "rune.native-smith-admission-request.v1";
const REVIEW_FORMAT: &str = "rune.native-smith-admission-review.v1";
const ADMIT_DECISION: &str = "admit-bounded-native-smith-target";
const RETURN_DECISION: &str = "return-for-remediation";
const SIGNATURE_NAMESPACE: &str = "rune.native.smith-admission.v1";
const SIGNATURE_VERIFIER: &str = "/usr/bin/ssh-keygen";
const MAX_JSON_BYTES: u64 = 64 * 1024;
const PACKET_FILES: [&str; 13] = [
    "build-environment-verification.json",
    "build-environment.json",
    "bundle-verification.json",
    "ledger/00000000000000000000.json",
    "native-smith-admission.machine.rune",
    "native-smith-admission.sexp",
    "qualification-allowed-signers",
    "qualification-bundle.rnb",
    "release-qualification.json",
    "review.json",
    "revoked-keys",
    "transparency-record.json",
    "transparency-verification.json",
];

#[derive(Parser)]
#[command(name = "smith-native-admission-spike")]
struct Cli {
    #[command(subcommand)]
    command: AdmissionCommand,
}

#[derive(Subcommand)]
enum AdmissionCommand {
    Prepare {
        #[command(flatten)]
        common: Common,
        #[arg(long)]
        decision: String,
        #[arg(long)]
        output: PathBuf,
    },
    Verify {
        #[command(flatten)]
        common: Common,
        #[arg(long)]
        request: PathBuf,
        #[arg(long)]
        signature: PathBuf,
    },
}

#[derive(Args)]
struct Common {
    #[arg(long)]
    review: PathBuf,
    #[arg(long)]
    checksums: PathBuf,
    #[arg(long)]
    trust_policy: PathBuf,
    #[arg(long)]
    revocation_policy: PathBuf,
    #[arg(long)]
    sponsor_identity: String,
}

#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
struct AdmissionPayload {
    format: String,
    version: u32,
    decision: String,
    production_rollout_authorized: bool,
    sponsor_identity: String,
    candidate_commit: String,
    review_sha256: String,
    packet_checksums_sha256: String,
    machine_sha256: String,
    typed_ir_sha256: String,
    qualification_bundle_sha256: String,
    build_environment_evidence_sha256: String,
    transparency_head_sha256: String,
    trust_policy_sha256: String,
    revocation_policy_sha256: String,
    signature_verifier_sha256: String,
    admission_tool_sha256: String,
}

#[derive(Deserialize, Serialize)]
struct AdmissionRequest {
    payload: AdmissionPayload,
    request_sha256: String,
}

struct ReviewFacts {
    candidate_commit: String,
    machine_sha256: String,
    typed_ir_sha256: String,
    bundle_sha256: String,
    build_environment_evidence_sha256: String,
    transparency_head_sha256: String,
}

fn main() {
    let result = match Cli::parse().command {
        AdmissionCommand::Prepare {
            common,
            decision,
            output,
        } => prepare(&common, &decision, &output),
        AdmissionCommand::Verify {
            common,
            request,
            signature,
        } => verify(&common, &request, &signature),
    };
    if let Err(error) = result {
        eprintln!("smith-native-admission-spike: refused: {error}");
        std::process::exit(2);
    }
}

fn prepare(common: &Common, decision: &str, output: &Path) -> Result<(), String> {
    require_decision(decision)?;
    let request = request(qualified_payload(common, decision)?)?;
    write_durable_new(output, &request)?;
    let boundary = match decision {
        ADMIT_DECISION => "the exact human signature may admit this bounded Smith target only; it cannot authorize production rollout or excluded semantics",
        RETURN_DECISION => "the exact human signature records return for remediation; it cannot admit the target or authorize production rollout or excluded semantics",
        _ => return Err("prepared request contains an unknown decision".into()),
    };
    println!(
        "{}",
        serde_json::to_string_pretty(&json!({
            "status": "prepared-unsigned",
            "decision": decision,
            "production_rollout_authorized": false,
            "sponsor_identity": common.sponsor_identity,
            "request_sha256": request.request_sha256,
            "signature_namespace": SIGNATURE_NAMESPACE,
            "boundary": boundary
        }))
        .unwrap()
    );
    Ok(())
}

fn verify(common: &Common, request_path: &Path, signature: &Path) -> Result<(), String> {
    let request_bytes = read_regular_bounded(request_path, MAX_JSON_BYTES, "request")?;
    let signature_inputs_before = live_inputs(common)?;
    verify_signature(common, signature, &request_bytes)?;
    let signature_inputs_after = live_inputs(common)?;
    if signature_inputs_before != signature_inputs_after {
        return Err("review packet or policy changed during signature verification".into());
    }
    let signed: AdmissionRequest = serde_json::from_slice(&request_bytes)
        .map_err(|error| format!("decode signed admission request: {error}"))?;
    verify_request_digest(&signed)?;
    let expected = qualified_payload(common, &signed.payload.decision)?;
    if expected.trust_policy_sha256 != signature_inputs_after.trust_policy
        || expected.revocation_policy_sha256 != signature_inputs_after.revocation_policy
    {
        return Err("trust or revocation policy changed after signature verification".into());
    }
    if signed.payload != expected {
        return Err("signed request does not match the live review packet and policies".into());
    }
    let (status, boundary) = match signed.payload.decision.as_str() {
        ADMIT_DECISION => (
            "bounded-smith-target-admitted",
            "bounded non-production Smith admission only; production rollout, effects, authority settlement, invoked children, choice, and cross-platform claims remain unauthorized",
        ),
        RETURN_DECISION => (
            "smith-admission-returned",
            "the candidate is not admitted; remediation and a new accountable review are required before any bounded use or rollout",
        ),
        _ => return Err("signed request contains an unknown decision".into()),
    };
    println!(
        "{}",
        serde_json::to_string_pretty(&json!({
            "status": status,
            "decision": signed.payload.decision,
            "production_rollout_authorized": false,
            "sponsor_identity": signed.payload.sponsor_identity,
            "candidate_commit": signed.payload.candidate_commit,
            "request_sha256": signed.request_sha256,
            "signature_namespace": SIGNATURE_NAMESPACE,
            "boundary": boundary
        }))
        .unwrap()
    );
    Ok(())
}

fn qualified_payload(common: &Common, decision: &str) -> Result<AdmissionPayload, String> {
    require_decision(decision)?;
    validate_identity(&common.sponsor_identity)?;
    let before = live_inputs(common)?;
    verify_packet_checksums(&common.review, &common.checksums)?;
    let review = validate_review(&common.review)?;
    let after = live_inputs(common)?;
    if before != after {
        return Err("review packet or policy changed while admission was prepared".into());
    }
    Ok(AdmissionPayload {
        format: FORMAT.into(),
        version: 1,
        decision: decision.into(),
        production_rollout_authorized: false,
        sponsor_identity: common.sponsor_identity.clone(),
        candidate_commit: review.candidate_commit,
        review_sha256: after.review,
        packet_checksums_sha256: after.checksums,
        machine_sha256: review.machine_sha256,
        typed_ir_sha256: review.typed_ir_sha256,
        qualification_bundle_sha256: review.bundle_sha256,
        build_environment_evidence_sha256: review.build_environment_evidence_sha256,
        transparency_head_sha256: review.transparency_head_sha256,
        trust_policy_sha256: after.trust_policy,
        revocation_policy_sha256: after.revocation_policy,
        signature_verifier_sha256: after.signature_verifier,
        admission_tool_sha256: after.admission_tool,
    })
}

#[derive(PartialEq)]
struct LiveInputs {
    review: String,
    checksums: String,
    trust_policy: String,
    revocation_policy: String,
    signature_verifier: String,
    admission_tool: String,
}

fn live_inputs(common: &Common) -> Result<LiveInputs, String> {
    for (path, label) in [
        (&common.review, "review"),
        (&common.checksums, "checksums"),
        (&common.trust_policy, "trust policy"),
        (&common.revocation_policy, "revocation policy"),
    ] {
        require_regular(path, label)?;
    }
    let admission_tool = std::env::current_exe()
        .map_err(|error| format!("resolve running admission tool: {error}"))?;
    Ok(LiveInputs {
        review: sha256_file(&common.review)?,
        checksums: sha256_file(&common.checksums)?,
        trust_policy: sha256_file(&common.trust_policy)?,
        revocation_policy: sha256_file(&common.revocation_policy)?,
        signature_verifier: sha256_file(Path::new(SIGNATURE_VERIFIER))?,
        admission_tool: sha256_file(&admission_tool)?,
    })
}

fn validate_review(path: &Path) -> Result<ReviewFacts, String> {
    let bytes = read_regular_bounded(path, MAX_JSON_BYTES, "review")?;
    let value: Value = serde_json::from_slice(&bytes)
        .map_err(|error| format!("decode admission review: {error}"))?;
    if value.get("format").and_then(Value::as_str) != Some(REVIEW_FORMAT)
        || value.get("status").and_then(Value::as_str) != Some("pending-human-sponsor")
        || value
            .pointer("/qualification/full_command")
            .and_then(Value::as_str)
            != Some("make test-native-aot-spike")
        || value
            .pointer("/qualification/passed")
            .and_then(Value::as_bool)
            != Some(true)
        || value
            .pointer("/qualification/semantic_outcomes")
            .and_then(Value::as_u64)
            != Some(64)
        || value
            .pointer("/qualification/reproducible_artifacts")
            .and_then(Value::as_u64)
            != Some(10)
        || value
            .pointer("/qualification/unsupported_semantics_emit_zero_files")
            .and_then(Value::as_bool)
            != Some(true)
        || value.pointer("/bundle/signer_kind").and_then(Value::as_str)
            != Some("ephemeral-qualification-identity")
        || value
            .pointer("/bundle/accountable_sponsor_signature")
            .and_then(Value::as_bool)
            != Some(false)
        || value
            .pointer("/build_environment/clean_committed_tree")
            .and_then(Value::as_bool)
            != Some(true)
        || value
            .pointer("/build_environment/hermetic")
            .and_then(Value::as_bool)
            != Some(false)
        || value
            .pointer("/build_environment/retained_dependency_count")
            .and_then(Value::as_u64)
            != Some(5)
        || value
            .pointer("/transparency/checkpointed_outside_ledger")
            .and_then(Value::as_bool)
            != Some(true)
        || value
            .pointer("/transparency/publicly_witnessed")
            .and_then(Value::as_bool)
            != Some(false)
        || value
            .get("production_rollout_authorized")
            .and_then(Value::as_bool)
            != Some(false)
    {
        return Err("review packet violates the bounded admission profile".into());
    }
    require_exact_strings(
        &value,
        "allowed_decisions",
        &[ADMIT_DECISION, RETURN_DECISION],
    )?;
    require_exact_strings(
        &value,
        "excluded_semantics",
        &[
            "effects",
            "authority settlement",
            "invoked children",
            "choice",
            "cross-platform claims",
        ],
    )?;
    let gaps = value
        .get("known_gaps")
        .and_then(Value::as_array)
        .ok_or("review packet known_gaps are absent")?;
    if gaps.len() < 4
        || gaps
            .iter()
            .any(|gap| gap.as_str().is_none_or(str::is_empty))
    {
        return Err("review packet does not retain the known gaps".into());
    }
    Ok(ReviewFacts {
        candidate_commit: required_commit(&value, "candidate_commit")?,
        machine_sha256: required_digest(&value, "/machine_sha256")?,
        typed_ir_sha256: required_digest(&value, "/typed_ir_sha256")?,
        bundle_sha256: required_digest(&value, "/bundle/sha256")?,
        build_environment_evidence_sha256: required_digest(
            &value,
            "/build_environment/evidence_sha256",
        )?,
        transparency_head_sha256: required_digest(&value, "/transparency/head_sha256")?,
    })
}

fn require_exact_strings(value: &Value, key: &str, expected: &[&str]) -> Result<(), String> {
    let actual = value
        .get(key)
        .and_then(Value::as_array)
        .ok_or_else(|| format!("review packet {key} is absent"))?;
    if actual.len() != expected.len()
        || actual
            .iter()
            .zip(expected)
            .any(|(actual, expected)| actual.as_str() != Some(expected))
    {
        return Err(format!(
            "review packet {key} differs from the closed profile"
        ));
    }
    Ok(())
}

fn required_commit(value: &Value, key: &str) -> Result<String, String> {
    value
        .get(key)
        .and_then(Value::as_str)
        .filter(|value| valid_commit(value))
        .map(str::to_owned)
        .ok_or_else(|| format!("review packet {key} is invalid"))
}

fn required_digest(value: &Value, pointer: &str) -> Result<String, String> {
    value
        .pointer(pointer)
        .and_then(Value::as_str)
        .filter(|value| valid_digest(value))
        .map(str::to_owned)
        .ok_or_else(|| format!("review packet {pointer} is invalid"))
}

fn verify_packet_checksums(review: &Path, checksums: &Path) -> Result<(), String> {
    let root = checksums
        .parent()
        .ok_or("packet checksums path has no parent")?;
    if review != root.join("review.json") {
        return Err("review must be the review.json beside packet checksums".into());
    }
    let bytes = read_regular_bounded(checksums, MAX_JSON_BYTES, "packet checksums")?;
    let text = std::str::from_utf8(&bytes).map_err(|_| "packet checksums are not UTF-8")?;
    let mut entries = BTreeMap::new();
    for line in text.lines() {
        let (digest, name) = line
            .split_once("  ")
            .ok_or("packet checksum line is malformed")?;
        if !valid_hex_digest(digest) || !valid_relative_name(name) {
            return Err("packet checksum identity is malformed".into());
        }
        if entries.insert(name.to_owned(), digest.to_owned()).is_some() {
            return Err("packet checksums contain a duplicate path".into());
        }
    }
    if entries.len() != PACKET_FILES.len() || entries.keys().map(String::as_str).ne(PACKET_FILES) {
        return Err("packet checksums do not match the closed admission schema".into());
    }
    for (name, expected) in entries {
        let path = root.join(&name);
        require_regular(&path, &format!("packet entry {name}"))?;
        if sha256_file(&path)?.trim_start_matches("sha256:") != expected {
            return Err(format!("packet entry {name} does not match its checksum"));
        }
    }
    Ok(())
}

fn valid_relative_name(name: &str) -> bool {
    !name.is_empty()
        && Path::new(name)
            .components()
            .all(|component| matches!(component, Component::Normal(_)))
}

fn request(payload: AdmissionPayload) -> Result<AdmissionRequest, String> {
    let bytes = serde_json::to_vec(&payload).map_err(|error| error.to_string())?;
    Ok(AdmissionRequest {
        payload,
        request_sha256: sha256(&bytes),
    })
}

fn verify_request_digest(request: &AdmissionRequest) -> Result<(), String> {
    if request.payload.format != FORMAT
        || request.payload.version != 1
        || request.payload.production_rollout_authorized
        || !valid_digest(&request.request_sha256)
    {
        return Err("admission request violates the closed decision profile".into());
    }
    require_decision(&request.payload.decision)?;
    let bytes = serde_json::to_vec(&request.payload).map_err(|error| error.to_string())?;
    if request.request_sha256 != sha256(&bytes) {
        return Err("admission request self-digest is invalid".into());
    }
    Ok(())
}

fn require_decision(decision: &str) -> Result<(), String> {
    if matches!(decision, ADMIT_DECISION | RETURN_DECISION) {
        Ok(())
    } else {
        Err("decision must be admit-bounded-native-smith-target or return-for-remediation".into())
    }
}

fn verify_signature(common: &Common, signature: &Path, request: &[u8]) -> Result<(), String> {
    require_regular(signature, "signature")?;
    let mut child = Command::new(SIGNATURE_VERIFIER)
        .args(["-Y", "verify", "-f"])
        .arg(&common.trust_policy)
        .arg("-r")
        .arg(&common.revocation_policy)
        .args([
            "-I",
            &common.sponsor_identity,
            "-n",
            SIGNATURE_NAMESPACE,
            "-s",
        ])
        .arg(signature)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|error| format!("start protected admission signature verifier: {error}"))?;
    child
        .stdin
        .take()
        .ok_or("admission signature verifier stdin unavailable")?
        .write_all(request)
        .map_err(|error| format!("write admission request to verifier: {error}"))?;
    let output = child
        .wait_with_output()
        .map_err(|error| format!("wait for admission signature verifier: {error}"))?;
    if !output.status.success() {
        return Err(format!(
            "sponsor signature is not admitted by the live trust and revocation policies: {}",
            String::from_utf8_lossy(&output.stderr).trim()
        ));
    }
    Ok(())
}

fn validate_identity(identity: &str) -> Result<(), String> {
    if identity.is_empty() || identity.contains(char::is_whitespace) {
        return Err("sponsor identity must be one nonempty token".into());
    }
    Ok(())
}

fn require_regular(path: &Path, label: &str) -> Result<(), String> {
    let metadata = fs::symlink_metadata(path)
        .map_err(|error| format!("inspect {label} {}: {error}", path.display()))?;
    if !metadata.file_type().is_file() {
        return Err(format!("{label} is not a regular non-symlink file"));
    }
    Ok(())
}

fn read_regular_bounded(path: &Path, maximum: u64, label: &str) -> Result<Vec<u8>, String> {
    require_regular(path, label)?;
    let metadata = fs::metadata(path)
        .map_err(|error| format!("inspect {label} {}: {error}", path.display()))?;
    if metadata.len() > maximum {
        return Err(format!("{label} exceeds its bounded size"));
    }
    fs::read(path).map_err(|error| format!("read {label} {}: {error}", path.display()))
}

fn sha256_file(path: &Path) -> Result<String, String> {
    fs::read(path)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| format!("read {}: {error}", path.display()))
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}

fn valid_commit(value: &str) -> bool {
    matches!(value.len(), 40 | 64)
        && value
            .as_bytes()
            .iter()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(byte))
}

fn valid_digest(value: &str) -> bool {
    value.len() == 71 && value.starts_with("sha256:") && valid_hex_digest(&value[7..])
}

fn valid_hex_digest(value: &str) -> bool {
    value.len() == 64
        && value
            .as_bytes()
            .iter()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(byte))
}

fn write_durable_new(path: &Path, value: &AdmissionRequest) -> Result<(), String> {
    if path.exists() {
        return Err(format!("output already exists: {}", path.display()));
    }
    let parent = path.parent().ok_or("output has no parent directory")?;
    let name = path
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or("output name is invalid")?;
    let temporary = parent.join(format!(".{name}.{}.tmp", std::process::id()));
    let result = (|| {
        let mut file = OpenOptions::new()
            .create_new(true)
            .write(true)
            .open(&temporary)
            .map_err(|error| format!("create temporary admission request: {error}"))?;
        let mut bytes = serde_json::to_vec_pretty(value).map_err(|error| error.to_string())?;
        bytes.push(b'\n');
        file.write_all(&bytes)
            .map_err(|error| format!("write temporary admission request: {error}"))?;
        file.sync_all()
            .map_err(|error| format!("sync temporary admission request: {error}"))?;
        fs::hard_link(&temporary, path)
            .map_err(|error| format!("publish admission request without overwrite: {error}"))?;
        fs::File::open(parent)
            .and_then(|directory| directory.sync_all())
            .map_err(|error| format!("sync admission request directory: {error}"))?;
        Ok(())
    })();
    let _ = fs::remove_file(&temporary);
    result
}
