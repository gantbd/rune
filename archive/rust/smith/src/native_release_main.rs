//! Deterministic self-contained release bundle for the bounded native experiment.

use clap::{Args, Parser, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::json;
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeMap,
    fs::{self, OpenOptions},
    io::Write,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

const MAGIC: &[u8; 16] = b"RUNE-NATIVE-BND1";
const SIGNATURE_NAMESPACE: &str = "rune.native.authorization.v1";
const SIGNATURE_VERIFIER: &str = "/usr/bin/ssh-keygen";
const MAX_BUNDLE_BYTES: usize = 64 * 1024 * 1024;
const MAX_ENTRY_BYTES: usize = 16 * 1024 * 1024;
const ENTRY_NAMES: [&str; 16] = [
    "artifact-verifier",
    "authorization-request.json",
    "authorization-signature",
    "authorization-tool",
    "continuation-verifier",
    "continuation.json",
    "emitter",
    "execution-ir.json",
    "manifest.json",
    "object.o",
    "qualification.json",
    "runner",
    "scry",
    "source.rune",
    "trust-policy",
    "typed-ir.sexp",
];

#[derive(Parser)]
#[command(name = "smith-native-release-spike")]
struct Cli {
    #[command(subcommand)]
    command: ReleaseCommand,
}

#[derive(Subcommand)]
enum ReleaseCommand {
    Assemble {
        #[command(flatten)]
        inputs: Box<Inputs>,
        #[arg(long)]
        output: PathBuf,
    },
    Verify {
        #[arg(long)]
        bundle: PathBuf,
        #[arg(long)]
        trusted_policy: PathBuf,
        /// External OpenSSH KRL or revoked-keys file. This is a monotonic
        /// operational control and is intentionally not supplied by the bundle.
        #[arg(long)]
        revocation_policy: Option<PathBuf>,
    },
}

#[derive(Args)]
struct Inputs {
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
    artifact_verifier: PathBuf,
    #[arg(long)]
    runner: PathBuf,
    #[arg(long)]
    continuation_verifier: PathBuf,
    #[arg(long)]
    continuation: PathBuf,
    #[arg(long)]
    qualification: PathBuf,
    #[arg(long)]
    authorization_tool: PathBuf,
    #[arg(long)]
    trust_policy: PathBuf,
    #[arg(long)]
    authorization_request: PathBuf,
    #[arg(long)]
    authorization_signature: PathBuf,
}

#[derive(Deserialize)]
struct AuthorizationRequest {
    payload: AuthorizationPayload,
    request_sha256: String,
}

#[derive(Deserialize, Serialize)]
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

#[derive(Deserialize)]
struct ContinuationEnvelope {
    envelope_sha256: String,
}

fn main() {
    let result = match Cli::parse().command {
        ReleaseCommand::Assemble { inputs, output } => assemble(&inputs, &output),
        ReleaseCommand::Verify {
            bundle,
            trusted_policy,
            revocation_policy,
        } => verify_file(&bundle, &trusted_policy, revocation_policy.as_deref()),
    };
    if let Err(error) = result {
        eprintln!("smith-native-release-spike: refused: {error}");
        std::process::exit(2);
    }
}

fn assemble(inputs: &Inputs, output: &Path) -> Result<(), String> {
    if output.exists() {
        return Err(format!(
            "bundle output already exists: {}",
            output.display()
        ));
    }
    let entries = input_entries(inputs)?;
    let result = verify_entries(&entries, &inputs.trust_policy, None)?;
    let bytes = encode_bundle(&entries)?;
    write_durable_new(output, &bytes)?;
    print_result("assembled", &bytes, &entries, &result);
    Ok(())
}

fn verify_file(
    bundle: &Path,
    trusted_policy: &Path,
    revocation_policy: Option<&Path>,
) -> Result<(), String> {
    let bytes =
        fs::read(bundle).map_err(|error| format!("read bundle {}: {error}", bundle.display()))?;
    if bytes.len() > MAX_BUNDLE_BYTES {
        return Err("bundle exceeds the bounded size".into());
    }
    let entries = decode_bundle(&bytes)?;
    let result = verify_entries(&entries, trusted_policy, revocation_policy)?;
    print_result("verified", &bytes, &entries, &result);
    Ok(())
}

struct VerifiedAuthorization {
    sponsor_identity: String,
    decision: String,
    request_sha256: String,
    revocation_policy_sha256: Option<String>,
}

fn verify_entries(
    entries: &BTreeMap<String, Vec<u8>>,
    trusted_policy: &Path,
    revocation_policy: Option<&Path>,
) -> Result<VerifiedAuthorization, String> {
    require_exact_names(entries)?;
    let external_policy = fs::read(trusted_policy).map_err(|error| {
        format!(
            "read external trust policy {}: {error}",
            trusted_policy.display()
        )
    })?;
    if entry(entries, "trust-policy")? != external_policy {
        return Err("bundled trust policy differs from the external trust anchor".into());
    }
    let request_bytes = entry(entries, "authorization-request.json")?;
    let request: AuthorizationRequest = serde_json::from_slice(request_bytes)
        .map_err(|error| format!("decode authorization request: {error}"))?;
    if request.payload.format != "rune.native-authorization-request.v1"
        || request.payload.version != 1
        || request.payload.decision != "continue-bounded-experiment"
        || request.payload.sponsor_identity.trim().is_empty()
    {
        return Err("authorization request has an unsupported scope or identity".into());
    }
    verify_signature(
        trusted_policy,
        &request.payload.sponsor_identity,
        entry(entries, "authorization-signature")?,
        request_bytes,
        revocation_policy,
    )?;
    let payload_bytes = serde_json::to_vec(&request.payload)
        .map_err(|error| format!("canonicalize authorization payload: {error}"))?;
    if request.request_sha256 != sha256(&payload_bytes) {
        return Err("authorization request self-digest is invalid".into());
    }
    for (name, expected) in [
        ("source.rune", &request.payload.source_sha256),
        ("scry", &request.payload.scry_sha256),
        ("typed-ir.sexp", &request.payload.typed_ir_sha256),
        ("emitter", &request.payload.emitter_sha256),
        ("execution-ir.json", &request.payload.execution_ir_sha256),
        ("object.o", &request.payload.object_sha256),
        ("manifest.json", &request.payload.manifest_sha256),
        (
            "artifact-verifier",
            &request.payload.artifact_verifier_sha256,
        ),
        ("runner", &request.payload.runner_sha256),
        (
            "continuation-verifier",
            &request.payload.continuation_verifier_sha256,
        ),
        (
            "authorization-tool",
            &request.payload.authorization_tool_sha256,
        ),
        (
            "continuation.json",
            &request.payload.continuation_file_sha256,
        ),
        ("qualification.json", &request.payload.qualification_sha256),
        ("trust-policy", &request.payload.trust_policy_sha256),
    ] {
        if sha256(entry(entries, name)?) != *expected {
            return Err(format!("bundled {name} differs from signed lineage"));
        }
    }
    if sha256_file(Path::new(SIGNATURE_VERIFIER))? != request.payload.signature_verifier_sha256 {
        return Err("protected signature verifier differs from signed lineage".into());
    }
    let continuation: ContinuationEnvelope =
        serde_json::from_slice(entry(entries, "continuation.json")?)
            .map_err(|error| format!("decode continuation envelope: {error}"))?;
    if continuation.envelope_sha256 != request.payload.continuation_envelope_sha256 {
        return Err("continuation envelope identity differs from signed lineage".into());
    }
    Ok(VerifiedAuthorization {
        sponsor_identity: request.payload.sponsor_identity,
        decision: request.payload.decision,
        request_sha256: request.request_sha256,
        revocation_policy_sha256: revocation_policy.map(sha256_file).transpose()?,
    })
}

fn input_entries(inputs: &Inputs) -> Result<BTreeMap<String, Vec<u8>>, String> {
    let paths = [
        ("artifact-verifier", &inputs.artifact_verifier),
        ("authorization-request.json", &inputs.authorization_request),
        ("authorization-signature", &inputs.authorization_signature),
        ("authorization-tool", &inputs.authorization_tool),
        ("continuation-verifier", &inputs.continuation_verifier),
        ("continuation.json", &inputs.continuation),
        ("emitter", &inputs.emitter),
        ("execution-ir.json", &inputs.execution_ir),
        ("manifest.json", &inputs.manifest),
        ("object.o", &inputs.object),
        ("qualification.json", &inputs.qualification),
        ("runner", &inputs.runner),
        ("scry", &inputs.scry),
        ("source.rune", &inputs.source),
        ("trust-policy", &inputs.trust_policy),
        ("typed-ir.sexp", &inputs.typed_ir),
    ];
    let mut entries = BTreeMap::new();
    for (name, path) in paths {
        let bytes = fs::read(path)
            .map_err(|error| format!("read bundle entry {name} {}: {error}", path.display()))?;
        if bytes.len() > MAX_ENTRY_BYTES {
            return Err(format!("bundle entry {name} exceeds the bounded size"));
        }
        entries.insert(name.to_owned(), bytes);
    }
    Ok(entries)
}

fn encode_bundle(entries: &BTreeMap<String, Vec<u8>>) -> Result<Vec<u8>, String> {
    require_exact_names(entries)?;
    let mut output = Vec::new();
    output.extend_from_slice(MAGIC);
    output.extend_from_slice(&(entries.len() as u16).to_le_bytes());
    for (name, content) in entries {
        let name_len = u16::try_from(name.len()).map_err(|_| "bundle entry name is too long")?;
        let content_len = u64::try_from(content.len()).map_err(|_| "bundle entry is too large")?;
        output.extend_from_slice(&name_len.to_le_bytes());
        output.extend_from_slice(&content_len.to_le_bytes());
        output.extend_from_slice(&Sha256::digest(content));
        output.extend_from_slice(name.as_bytes());
        output.extend_from_slice(content);
        if output.len() > MAX_BUNDLE_BYTES - 32 {
            return Err("bundle exceeds the bounded size".into());
        }
    }
    let digest = Sha256::digest(&output);
    output.extend_from_slice(&digest);
    Ok(output)
}

fn decode_bundle(bytes: &[u8]) -> Result<BTreeMap<String, Vec<u8>>, String> {
    if bytes.len() < MAGIC.len() + 2 + 32 || &bytes[..MAGIC.len()] != MAGIC {
        return Err("bundle header is invalid".into());
    }
    let payload_end = bytes.len() - 32;
    if Sha256::digest(&bytes[..payload_end]).as_slice() != &bytes[payload_end..] {
        return Err("bundle digest is invalid".into());
    }
    let mut offset = MAGIC.len();
    let count = usize::from(read_u16(bytes, &mut offset, payload_end)?);
    if count != ENTRY_NAMES.len() {
        return Err("bundle entry count is not admitted".into());
    }
    let mut entries = BTreeMap::new();
    let mut previous: Option<String> = None;
    for _ in 0..count {
        let name_len = usize::from(read_u16(bytes, &mut offset, payload_end)?);
        let content_len = usize::try_from(read_u64(bytes, &mut offset, payload_end)?)
            .map_err(|_| "bundle entry length does not fit this host")?;
        if content_len > MAX_ENTRY_BYTES {
            return Err("bundle entry exceeds the bounded size".into());
        }
        let stored_digest = take(bytes, &mut offset, 32, payload_end)?;
        let name_bytes = take(bytes, &mut offset, name_len, payload_end)?;
        let name = std::str::from_utf8(name_bytes)
            .map_err(|_| "bundle entry name is not UTF-8")?
            .to_owned();
        if previous.as_ref().is_some_and(|prior| prior >= &name) {
            return Err("bundle entries are duplicated or not canonically ordered".into());
        }
        let content = take(bytes, &mut offset, content_len, payload_end)?.to_vec();
        if Sha256::digest(&content).as_slice() != stored_digest {
            return Err(format!("bundle entry {name} digest is invalid"));
        }
        previous = Some(name.clone());
        entries.insert(name, content);
    }
    if offset != payload_end {
        return Err("bundle has trailing or unparsed payload bytes".into());
    }
    require_exact_names(&entries)?;
    Ok(entries)
}

fn require_exact_names(entries: &BTreeMap<String, Vec<u8>>) -> Result<(), String> {
    if entries.len() != ENTRY_NAMES.len() || entries.keys().map(String::as_str).ne(ENTRY_NAMES) {
        return Err("bundle entries do not match the closed release schema".into());
    }
    Ok(())
}

fn entry<'a>(entries: &'a BTreeMap<String, Vec<u8>>, name: &str) -> Result<&'a [u8], String> {
    entries
        .get(name)
        .map(Vec::as_slice)
        .ok_or_else(|| format!("bundle entry {name} is absent"))
}

fn verify_signature(
    policy: &Path,
    identity: &str,
    signature: &[u8],
    request: &[u8],
    revocation_policy: Option<&Path>,
) -> Result<(), String> {
    let temporary = std::env::temp_dir().join(format!(
        "rune-native-signature.{}.{}",
        std::process::id(),
        sha256(signature).trim_start_matches("sha256:")
    ));
    write_durable_new(&temporary, signature)?;
    let result = (|| {
        let mut command = Command::new(SIGNATURE_VERIFIER);
        command.args(["-Y", "verify", "-f"]).arg(policy);
        if let Some(revocation_policy) = revocation_policy {
            command.arg("-r").arg(revocation_policy);
        }
        let mut child = command
            .args(["-I", identity, "-n", SIGNATURE_NAMESPACE, "-s"])
            .arg(&temporary)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .map_err(|error| format!("start protected signature verifier: {error}"))?;
        child
            .stdin
            .take()
            .ok_or("signature verifier stdin unavailable")?
            .write_all(request)
            .map_err(|error| format!("write request to signature verifier: {error}"))?;
        let output = child
            .wait_with_output()
            .map_err(|error| format!("wait for signature verifier: {error}"))?;
        if !output.status.success() {
            return Err(format!(
                "bundle authorization signature is invalid: {}",
                String::from_utf8_lossy(&output.stderr).trim()
            ));
        }
        Ok(())
    })();
    let _ = fs::remove_file(&temporary);
    result
}

fn print_result(
    status: &str,
    bundle: &[u8],
    entries: &BTreeMap<String, Vec<u8>>,
    authorization: &VerifiedAuthorization,
) {
    let payload_bytes: usize = entries.values().map(Vec::len).sum();
    println!(
        "{}",
        serde_json::to_string_pretty(&json!({
            "status": status,
            "format": "rune.native-release-bundle.v1",
            "bundle_sha256": sha256(bundle),
            "bundle_bytes": bundle.len(),
            "payload_bytes": payload_bytes,
            "format_overhead_bytes": bundle.len() - payload_bytes,
            "entries": entries.len(),
            "decision": authorization.decision,
            "sponsor_identity": authorization.sponsor_identity,
            "request_sha256": authorization.request_sha256,
            "revocation_checked": authorization.revocation_policy_sha256.is_some(),
            "revocation_policy_sha256": authorization.revocation_policy_sha256,
            "boundary": "self-contained integrity and sponsor authorization for continued bounded experimentation on the qualified platform only; no Smith admission, effect settlement, production rollout, or correctness proof"
        }))
        .unwrap()
    );
}

fn read_u16(bytes: &[u8], offset: &mut usize, end: usize) -> Result<u16, String> {
    let raw = take(bytes, offset, 2, end)?;
    Ok(u16::from_le_bytes([raw[0], raw[1]]))
}

fn read_u64(bytes: &[u8], offset: &mut usize, end: usize) -> Result<u64, String> {
    let raw = take(bytes, offset, 8, end)?;
    Ok(u64::from_le_bytes(raw.try_into().unwrap()))
}

fn take<'a>(
    bytes: &'a [u8],
    offset: &mut usize,
    len: usize,
    end: usize,
) -> Result<&'a [u8], String> {
    let next = offset.checked_add(len).ok_or("bundle offset overflow")?;
    if next > end {
        return Err("bundle entry exceeds its payload boundary".into());
    }
    let value = &bytes[*offset..next];
    *offset = next;
    Ok(value)
}

fn sha256_file(path: &Path) -> Result<String, String> {
    fs::read(path)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| format!("read {}: {error}", path.display()))
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}

fn write_durable_new(path: &Path, bytes: &[u8]) -> Result<(), String> {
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
            .map_err(|error| format!("create temporary output: {error}"))?;
        file.write_all(bytes)
            .map_err(|error| format!("write temporary output: {error}"))?;
        file.sync_all()
            .map_err(|error| format!("sync temporary output: {error}"))?;
        fs::hard_link(&temporary, path)
            .map_err(|error| format!("publish output without overwrite: {error}"))?;
        fs::File::open(parent)
            .and_then(|directory| directory.sync_all())
            .map_err(|error| format!("sync output directory: {error}"))?;
        Ok(())
    })();
    let _ = fs::remove_file(&temporary);
    result
}
