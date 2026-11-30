//! Append-only local transparency chain for native admission candidates.

use clap::{Parser, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::json;
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeSet,
    fs::{self, OpenOptions},
    io::Write,
    path::{Path, PathBuf},
    process::Command,
};

const FORMAT: &str = "rune.native-transparency-entry.v1";

#[derive(Parser)]
#[command(name = "smith-native-transparency-spike")]
struct Cli {
    #[command(subcommand)]
    command: TransparencyCommand,
}

#[derive(Subcommand)]
enum TransparencyCommand {
    Record {
        #[arg(long)]
        ledger: PathBuf,
        #[arg(long)]
        bundle: PathBuf,
        #[arg(long)]
        trusted_policy: PathBuf,
        #[arg(long)]
        revocation_policy: PathBuf,
        #[arg(long)]
        release_verifier: PathBuf,
        #[arg(long)]
        build_environment: PathBuf,
        #[arg(long)]
        candidate_commit: String,
    },
    Verify {
        #[arg(long)]
        ledger: PathBuf,
    },
}

#[derive(Clone, Deserialize, Serialize)]
struct EntryPayload {
    format: String,
    version: u32,
    sequence: u64,
    previous_entry_sha256: Option<String>,
    bundle_sha256: String,
    request_sha256: String,
    sponsor_identity: String,
    authorized_decision: String,
    candidate_commit: String,
    release_verifier_sha256: String,
    trust_policy_sha256: String,
    revocation_policy_sha256: String,
    build_environment_file_sha256: String,
    build_environment_evidence_sha256: String,
}

#[derive(Deserialize, Serialize)]
struct EntryEnvelope {
    payload: EntryPayload,
    entry_sha256: String,
}

#[derive(Deserialize)]
struct ReleaseResult {
    status: String,
    bundle_sha256: String,
    request_sha256: String,
    sponsor_identity: String,
    decision: String,
    revocation_checked: bool,
    revocation_policy_sha256: Option<String>,
}

fn main() {
    let result = match Cli::parse().command {
        TransparencyCommand::Record {
            ledger,
            bundle,
            trusted_policy,
            revocation_policy,
            release_verifier,
            build_environment,
            candidate_commit,
        } => record(
            &ledger,
            &bundle,
            &trusted_policy,
            &revocation_policy,
            &release_verifier,
            &build_environment,
            &candidate_commit,
        ),
        TransparencyCommand::Verify { ledger } => verify_command(&ledger),
    };
    if let Err(error) = result {
        eprintln!("smith-native-transparency-spike: refused: {error}");
        std::process::exit(2);
    }
}

fn record(
    ledger: &Path,
    bundle: &Path,
    trusted_policy: &Path,
    revocation_policy: &Path,
    release_verifier: &Path,
    build_environment: &Path,
    candidate_commit: &str,
) -> Result<(), String> {
    if !valid_commit(candidate_commit) {
        return Err("candidate commit must be 40 or 64 lowercase hexadecimal characters".into());
    }
    let existing = verify_ledger(ledger)?;
    let verified = verify_release(release_verifier, bundle, trusted_policy, revocation_policy)?;
    if existing
        .iter()
        .any(|entry| entry.payload.bundle_sha256 == verified.bundle_sha256)
    {
        return Err("bundle identity is already present in the transparency chain".into());
    }
    let revocation_digest = sha256_file(revocation_policy)?;
    if !verified.revocation_checked
        || verified.revocation_policy_sha256.as_deref() != Some(&revocation_digest)
    {
        return Err("release verification did not apply the exact revocation policy".into());
    }
    let build_environment_value: Value =
        serde_json::from_slice(&fs::read(build_environment).map_err(|error| {
            format!(
                "read build-environment evidence {}: {error}",
                build_environment.display()
            )
        })?)
        .map_err(|error| format!("decode build-environment evidence: {error}"))?;
    let environment_payload = build_environment_value
        .get("payload")
        .and_then(Value::as_object)
        .ok_or("build-environment evidence payload is absent")?;
    let environment_evidence_sha256 = build_environment_value
        .get("evidence_sha256")
        .and_then(Value::as_str)
        .filter(|digest| valid_digest(digest))
        .ok_or("build-environment evidence identity is invalid")?;
    if environment_payload
        .get("source_commit")
        .and_then(Value::as_str)
        != Some(candidate_commit)
        || environment_payload.get("hermetic").and_then(Value::as_bool) != Some(false)
        || environment_payload.get("locked").and_then(Value::as_bool) != Some(true)
        || environment_payload.get("offline").and_then(Value::as_bool) != Some(true)
    {
        return Err("build-environment evidence does not match the candidate profile".into());
    }
    let sequence = u64::try_from(existing.len()).map_err(|_| "ledger sequence overflow")?;
    let payload = EntryPayload {
        format: FORMAT.into(),
        version: 1,
        sequence,
        previous_entry_sha256: existing.last().map(|entry| entry.entry_sha256.clone()),
        bundle_sha256: verified.bundle_sha256,
        request_sha256: verified.request_sha256,
        sponsor_identity: verified.sponsor_identity,
        authorized_decision: verified.decision,
        candidate_commit: candidate_commit.into(),
        release_verifier_sha256: sha256_file(release_verifier)?,
        trust_policy_sha256: sha256_file(trusted_policy)?,
        revocation_policy_sha256: revocation_digest,
        build_environment_file_sha256: sha256_file(build_environment)?,
        build_environment_evidence_sha256: environment_evidence_sha256.into(),
    };
    let envelope = envelope(payload)?;
    let path = ledger.join(format!("{sequence:020}.json"));
    write_durable_new(&path, &envelope)?;
    print_result("recorded", &[envelope]);
    Ok(())
}

fn verify_command(ledger: &Path) -> Result<(), String> {
    let entries = verify_ledger(ledger)?;
    print_result("verified", &entries);
    Ok(())
}

fn verify_ledger(ledger: &Path) -> Result<Vec<EntryEnvelope>, String> {
    if !ledger.is_dir() {
        return Err(format!(
            "ledger directory is unavailable: {}",
            ledger.display()
        ));
    }
    let mut paths = fs::read_dir(ledger)
        .map_err(|error| format!("read ledger {}: {error}", ledger.display()))?
        .map(|entry| {
            entry
                .map(|entry| entry.path())
                .map_err(|error| error.to_string())
        })
        .collect::<Result<Vec<_>, _>>()?;
    paths.sort();
    let mut entries = Vec::with_capacity(paths.len());
    let mut bundles = BTreeSet::new();
    for (index, path) in paths.iter().enumerate() {
        let expected_name = format!("{index:020}.json");
        if path.file_name().and_then(|name| name.to_str()) != Some(&expected_name) {
            return Err(format!(
                "ledger contains an unrecognized entry: {}",
                path.display()
            ));
        }
        let bytes = fs::read(path)
            .map_err(|error| format!("read ledger entry {}: {error}", path.display()))?;
        let entry: EntryEnvelope = serde_json::from_slice(&bytes)
            .map_err(|error| format!("decode ledger entry {}: {error}", path.display()))?;
        verify_envelope(&entry, index, entries.last())?;
        if !bundles.insert(entry.payload.bundle_sha256.clone()) {
            return Err("transparency chain contains a duplicate bundle identity".into());
        }
        entries.push(entry);
    }
    Ok(entries)
}

fn verify_envelope(
    entry: &EntryEnvelope,
    index: usize,
    previous: Option<&EntryEnvelope>,
) -> Result<(), String> {
    if entry.payload.format != FORMAT
        || entry.payload.version != 1
        || usize::try_from(entry.payload.sequence).ok() != Some(index)
        || entry.payload.previous_entry_sha256.as_deref()
            != previous.map(|value| value.entry_sha256.as_str())
        || entry.payload.authorized_decision != "continue-bounded-experiment"
        || entry.payload.sponsor_identity.trim().is_empty()
        || !valid_commit(&entry.payload.candidate_commit)
    {
        return Err(format!(
            "transparency entry {index} violates the closed schema"
        ));
    }
    for digest in [
        &entry.payload.bundle_sha256,
        &entry.payload.request_sha256,
        &entry.payload.release_verifier_sha256,
        &entry.payload.trust_policy_sha256,
        &entry.payload.revocation_policy_sha256,
        &entry.payload.build_environment_file_sha256,
        &entry.payload.build_environment_evidence_sha256,
        &entry.entry_sha256,
    ] {
        if !valid_digest(digest) {
            return Err(format!(
                "transparency entry {index} contains an invalid digest"
            ));
        }
    }
    let expected = envelope_digest(&entry.payload)?;
    if entry.entry_sha256 != expected {
        return Err(format!("transparency entry {index} self-digest is invalid"));
    }
    Ok(())
}

fn verify_release(
    release_verifier: &Path,
    bundle: &Path,
    trusted_policy: &Path,
    revocation_policy: &Path,
) -> Result<ReleaseResult, String> {
    let output = Command::new(release_verifier)
        .args(["verify", "--bundle"])
        .arg(bundle)
        .arg("--trusted-policy")
        .arg(trusted_policy)
        .arg("--revocation-policy")
        .arg(revocation_policy)
        .output()
        .map_err(|error| {
            format!(
                "start release verifier {}: {error}",
                release_verifier.display()
            )
        })?;
    if !output.status.success() {
        return Err(format!(
            "release verifier refused candidate: {}",
            String::from_utf8_lossy(&output.stderr).trim()
        ));
    }
    let result: ReleaseResult = serde_json::from_slice(&output.stdout)
        .map_err(|error| format!("decode release verification result: {error}"))?;
    if result.status != "verified" || result.decision != "continue-bounded-experiment" {
        return Err("release verifier did not return the admitted bounded decision".into());
    }
    Ok(result)
}

fn envelope(payload: EntryPayload) -> Result<EntryEnvelope, String> {
    let entry_sha256 = envelope_digest(&payload)?;
    Ok(EntryEnvelope {
        payload,
        entry_sha256,
    })
}

fn envelope_digest(payload: &EntryPayload) -> Result<String, String> {
    serde_json::to_vec(payload)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| format!("encode transparency payload: {error}"))
}

fn print_result(status: &str, entries: &[EntryEnvelope]) {
    println!(
        "{}",
        serde_json::to_string_pretty(&json!({
            "status": status,
            "format": FORMAT,
            "entries": entries.len(),
            "head_sha256": entries.last().map(|entry| entry.entry_sha256.as_str()),
            "latest_bundle_sha256": entries.last().map(|entry| entry.payload.bundle_sha256.as_str()),
            "boundary": "local append-only hash chain; publish the head externally to detect deletion or rollback"
        }))
        .unwrap()
    );
}

fn valid_commit(value: &str) -> bool {
    matches!(value.len(), 40 | 64)
        && value
            .as_bytes()
            .iter()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(byte))
}

fn valid_digest(value: &str) -> bool {
    value.len() == 71
        && value.starts_with("sha256:")
        && value.as_bytes()[7..]
            .iter()
            .all(|byte| byte.is_ascii_hexdigit() && !byte.is_ascii_uppercase())
}

fn sha256_file(path: &Path) -> Result<String, String> {
    fs::read(path)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| format!("read {}: {error}", path.display()))
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}

fn write_durable_new(path: &Path, value: &EntryEnvelope) -> Result<(), String> {
    if path.exists() {
        return Err(format!("ledger entry already exists: {}", path.display()));
    }
    let parent = path
        .parent()
        .ok_or("ledger entry has no parent directory")?;
    let name = path
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or("ledger entry name is invalid")?;
    let temporary = parent.join(format!(".{name}.{}.tmp", std::process::id()));
    let result = (|| {
        let mut file = OpenOptions::new()
            .create_new(true)
            .write(true)
            .open(&temporary)
            .map_err(|error| format!("create temporary ledger entry: {error}"))?;
        let mut bytes = serde_json::to_vec_pretty(value).map_err(|error| error.to_string())?;
        bytes.push(b'\n');
        file.write_all(&bytes)
            .map_err(|error| format!("write temporary ledger entry: {error}"))?;
        file.sync_all()
            .map_err(|error| format!("sync temporary ledger entry: {error}"))?;
        fs::hard_link(&temporary, path)
            .map_err(|error| format!("publish ledger entry without overwrite: {error}"))?;
        fs::File::open(parent)
            .and_then(|directory| directory.sync_all())
            .map_err(|error| format!("sync ledger directory: {error}"))?;
        Ok(())
    })();
    let _ = fs::remove_file(&temporary);
    result
}
