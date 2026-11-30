//! Durable lineage-bound host continuation for the native Rune spike.

use clap::{Parser, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    fs::{self, File, OpenOptions},
    io::Write,
    path::{Path, PathBuf},
    process::Command,
    time::Instant,
};

const FORMAT: &str = "rune.native-continuation.v1";
const REFUSAL_TAG: u64 = 1 << 63;

#[derive(Parser)]
#[command(name = "smith-native-continuation-spike")]
struct Cli {
    #[command(subcommand)]
    command: ContinuationCommand,
}

#[derive(Subcommand)]
enum ContinuationCommand {
    Advance {
        #[arg(long)]
        object: PathBuf,
        #[arg(long)]
        manifest: PathBuf,
        #[arg(long)]
        verifier: PathBuf,
        #[arg(long)]
        runner: PathBuf,
        #[arg(long)]
        continuation: Option<PathBuf>,
        #[arg(long, value_parser = parse_u64)]
        evidence: u64,
        #[arg(long)]
        output: PathBuf,
    },
    Verify {
        #[arg(long)]
        object: PathBuf,
        #[arg(long)]
        manifest: PathBuf,
        #[arg(long)]
        verifier: PathBuf,
        #[arg(long)]
        runner: PathBuf,
        #[arg(long)]
        continuation: PathBuf,
    },
}

#[derive(Deserialize)]
struct Manifest {
    target: String,
    machine: String,
    initial_state: u16,
    source_sha256: String,
    execution_ir_sha256: String,
    object_sha256: String,
    object_bytes: usize,
    state_count: usize,
    signal_count: usize,
    evidence: Vec<EvidenceIdentity>,
    state_steps: Vec<StateObservation>,
}

#[derive(Deserialize)]
struct EvidenceIdentity {
    bit: u8,
    kind: String,
    digest: String,
}

#[derive(Deserialize)]
struct StateObservation {
    state: u16,
    edge: Option<EdgeObservation>,
}

#[derive(Deserialize)]
struct EdgeObservation {
    precondition_evidence: Option<u8>,
    postcondition_evidence: Vec<u8>,
}

#[derive(Clone, Deserialize, Serialize)]
struct ContinuationPayload {
    format: String,
    version: u32,
    target: String,
    machine: String,
    source_sha256: String,
    execution_ir_sha256: String,
    object_sha256: String,
    runner_sha256: String,
    verifier_sha256: String,
    state: u16,
    sequence: u64,
    last_signal: Option<u16>,
    previous_envelope_sha256: Option<String>,
}

#[derive(Deserialize, Serialize)]
struct ContinuationEnvelope {
    payload: ContinuationPayload,
    envelope_sha256: String,
}

struct Context {
    manifest: Manifest,
    object_sha256: String,
    runner_sha256: String,
    verifier_sha256: String,
}

fn main() {
    let result = match Cli::parse().command {
        ContinuationCommand::Advance {
            object,
            manifest,
            verifier,
            runner,
            continuation,
            evidence,
            output,
        } => advance(
            &object,
            &manifest,
            &verifier,
            &runner,
            continuation.as_deref(),
            evidence,
            &output,
        ),
        ContinuationCommand::Verify {
            object,
            manifest,
            verifier,
            runner,
            continuation,
        } => verify_command(&object, &manifest, &verifier, &runner, &continuation),
    };
    if let Err(error) = result {
        eprintln!("smith-native-continuation-spike: refused: {error}");
        std::process::exit(2);
    }
}

#[allow(clippy::too_many_arguments)]
fn advance(
    object: &Path,
    manifest_path: &Path,
    verifier: &Path,
    runner: &Path,
    continuation: Option<&Path>,
    evidence: u64,
    output: &Path,
) -> Result<(), String> {
    if output.exists() {
        return Err(format!(
            "continuation output already exists: {}",
            output.display()
        ));
    }
    verify_artifact(verifier, object, manifest_path)?;
    let context = context(object, manifest_path, verifier, runner)?;
    let (state, sequence, previous_digest) = if let Some(path) = continuation {
        let envelope = read_envelope(path)?;
        verify_envelope(&context, &envelope)?;
        (
            envelope.payload.state,
            envelope.payload.sequence,
            Some(envelope.envelope_sha256),
        )
    } else {
        (context.manifest.initial_state, 0, None)
    };
    let started = Instant::now();
    let output_value = Command::new(runner)
        .arg(state.to_string())
        .arg(evidence.to_string())
        .output()
        .map_err(|error| format!("run qualified host {}: {error}", runner.display()))?;
    if !output_value.status.success() {
        return Err(format!(
            "qualified host exited with {}",
            output_value.status
        ));
    }
    let outcome_text = std::str::from_utf8(&output_value.stdout)
        .map_err(|_| "qualified host outcome is not UTF-8")?
        .trim();
    let outcome = parse_u64(outcome_text)?;
    let duration_nanos = u64::try_from(started.elapsed().as_nanos()).unwrap_or(u64::MAX);
    if outcome & REFUSAL_TAG != 0 {
        emit_observation(&context, state, sequence, outcome, duration_nanos, false);
        return Ok(());
    }
    if outcome >> 32 != 0 {
        return Err("qualified host returned a noncanonical success outcome".into());
    }
    let next_state = (outcome & 0xffff) as u16;
    let signal = ((outcome >> 16) & 0xffff) as u16;
    if usize::from(next_state) >= context.manifest.state_count
        || usize::from(signal) >= context.manifest.signal_count
    {
        return Err("qualified host returned an out-of-bound state or signal".into());
    }
    let payload = ContinuationPayload {
        format: FORMAT.into(),
        version: 1,
        target: context.manifest.target.clone(),
        machine: context.manifest.machine.clone(),
        source_sha256: context.manifest.source_sha256.clone(),
        execution_ir_sha256: context.manifest.execution_ir_sha256.clone(),
        object_sha256: context.object_sha256.clone(),
        runner_sha256: context.runner_sha256.clone(),
        verifier_sha256: context.verifier_sha256.clone(),
        state: next_state,
        sequence: sequence
            .checked_add(1)
            .ok_or("continuation sequence overflow")?,
        last_signal: Some(signal),
        previous_envelope_sha256: previous_digest,
    };
    let envelope = envelope(payload)?;
    write_durable_new(output, &envelope)?;
    emit_observation(&context, state, sequence, outcome, duration_nanos, true);
    Ok(())
}

fn verify_command(
    object: &Path,
    manifest_path: &Path,
    verifier: &Path,
    runner: &Path,
    continuation: &Path,
) -> Result<(), String> {
    verify_artifact(verifier, object, manifest_path)?;
    let context = context(object, manifest_path, verifier, runner)?;
    let value = read_envelope(continuation)?;
    verify_envelope(&context, &value)?;
    println!(
        "{}",
        serde_json::to_string_pretty(&json!({
            "version": 1,
            "status": "verified",
            "format": FORMAT,
            "machine": context.manifest.machine,
            "state": value.payload.state,
            "sequence": value.payload.sequence,
            "envelope_sha256": value.envelope_sha256,
            "boundary": "lineage and corruption verification only; no signature, owner authorization, or effect-settlement claim"
        }))
        .unwrap()
    );
    Ok(())
}

fn context(
    object: &Path,
    manifest_path: &Path,
    verifier: &Path,
    runner: &Path,
) -> Result<Context, String> {
    let object_bytes =
        fs::read(object).map_err(|error| format!("read object {}: {error}", object.display()))?;
    let manifest_bytes = fs::read(manifest_path)
        .map_err(|error| format!("read manifest {}: {error}", manifest_path.display()))?;
    let manifest: Manifest = serde_json::from_slice(&manifest_bytes)
        .map_err(|error| format!("decode manifest: {error}"))?;
    let object_sha256 = sha256(&object_bytes);
    if object_bytes.len() != manifest.object_bytes || object_sha256 != manifest.object_sha256 {
        return Err("object differs from continuation manifest".into());
    }
    if manifest.state_count == 0
        || usize::from(manifest.initial_state) >= manifest.state_count
        || manifest.evidence.iter().enumerate().any(|(index, item)| {
            usize::from(item.bit) != index
                || !matches!(item.kind.as_str(), "precondition" | "postcondition")
        })
        || manifest.state_steps.len() != manifest.state_count
        || manifest
            .state_steps
            .iter()
            .enumerate()
            .any(|(index, item)| {
                usize::from(item.state) != index
                    || item.edge.as_ref().is_some_and(|edge| {
                        edge.precondition_evidence
                            .is_some_and(|bit| usize::from(bit) >= manifest.evidence.len())
                            || edge
                                .postcondition_evidence
                                .iter()
                                .any(|bit| usize::from(*bit) >= manifest.evidence.len())
                    })
            })
    {
        return Err("manifest continuation identities are invalid".into());
    }
    Ok(Context {
        manifest,
        object_sha256,
        runner_sha256: sha256_file(runner)?,
        verifier_sha256: sha256_file(verifier)?,
    })
}

fn verify_artifact(verifier: &Path, object: &Path, manifest: &Path) -> Result<(), String> {
    let result = Command::new(verifier)
        .arg(object)
        .arg(manifest)
        .output()
        .map_err(|error| format!("run verifier {}: {error}", verifier.display()))?;
    if !result.status.success() {
        return Err(format!(
            "independent verifier refused artifact: {}",
            String::from_utf8_lossy(&result.stderr).trim()
        ));
    }
    let value: Value = serde_json::from_slice(&result.stdout)
        .map_err(|error| format!("decode verifier result: {error}"))?;
    if value.get("status").and_then(Value::as_str) != Some("verified") {
        return Err("independent verifier did not return verified status".into());
    }
    Ok(())
}

fn envelope(payload: ContinuationPayload) -> Result<ContinuationEnvelope, String> {
    let bytes = serde_json::to_vec(&payload).map_err(|error| error.to_string())?;
    Ok(ContinuationEnvelope {
        payload,
        envelope_sha256: sha256(&bytes),
    })
}

fn read_envelope(path: &Path) -> Result<ContinuationEnvelope, String> {
    let bytes =
        fs::read(path).map_err(|error| format!("read continuation {}: {error}", path.display()))?;
    serde_json::from_slice(&bytes).map_err(|error| format!("decode continuation: {error}"))
}

fn verify_envelope(context: &Context, envelope: &ContinuationEnvelope) -> Result<(), String> {
    let expected = self_digest(&envelope.payload)?;
    let payload = &envelope.payload;
    if envelope.envelope_sha256 != expected
        || payload.format != FORMAT
        || payload.version != 1
        || payload.target != context.manifest.target
        || payload.machine != context.manifest.machine
        || payload.source_sha256 != context.manifest.source_sha256
        || payload.execution_ir_sha256 != context.manifest.execution_ir_sha256
        || payload.object_sha256 != context.object_sha256
        || payload.runner_sha256 != context.runner_sha256
        || payload.verifier_sha256 != context.verifier_sha256
        || usize::from(payload.state) >= context.manifest.state_count
        || payload.sequence == 0
        || payload
            .last_signal
            .is_none_or(|signal| usize::from(signal) >= context.manifest.signal_count)
    {
        return Err("continuation envelope is corrupt, stale, foreign, or out of bounds".into());
    }
    Ok(())
}

fn self_digest(payload: &ContinuationPayload) -> Result<String, String> {
    serde_json::to_vec(payload)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| error.to_string())
}

fn write_durable_new(path: &Path, envelope: &ContinuationEnvelope) -> Result<(), String> {
    let parent = path
        .parent()
        .filter(|parent| parent.is_dir())
        .ok_or("continuation parent is unavailable")?;
    let name = path
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or("invalid continuation filename")?;
    let temporary = parent.join(format!(".{name}.tmp-{}", std::process::id()));
    let result = (|| {
        let mut file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&temporary)
            .map_err(|error| format!("create temporary continuation: {error}"))?;
        let mut bytes = serde_json::to_vec_pretty(envelope).map_err(|error| error.to_string())?;
        bytes.push(b'\n');
        file.write_all(&bytes)
            .map_err(|error| format!("write continuation: {error}"))?;
        file.sync_all()
            .map_err(|error| format!("sync continuation: {error}"))?;
        fs::hard_link(&temporary, path)
            .map_err(|error| format!("publish continuation without overwrite: {error}"))?;
        fs::remove_file(&temporary)
            .map_err(|error| format!("remove temporary continuation: {error}"))?;
        File::open(parent)
            .and_then(|directory| directory.sync_all())
            .map_err(|error| format!("sync continuation directory: {error}"))?;
        Ok(())
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temporary);
    }
    result
}

fn emit_observation(
    context: &Context,
    state: u16,
    sequence: u64,
    outcome: u64,
    duration_nanos: u64,
    checkpoint_written: bool,
) {
    let refusal_code = (outcome & 0xffff) as u16;
    let evidence_bit = ((outcome >> 16) & 0xff) as u8;
    let (kind, obligation_digest) = if outcome & REFUSAL_TAG == 0 {
        ("advanced", None)
    } else {
        let kind = match refusal_code {
            1 => "invalid_state",
            2 => "precondition_denied",
            3 => "no_transition",
            4 => "postcondition_denied",
            _ => "unknown_refusal",
        };
        let digest = matches!(refusal_code, 2 | 4)
            .then(|| context.manifest.evidence.get(usize::from(evidence_bit)))
            .flatten()
            .map(|identity| identity.digest.as_str());
        (kind, digest)
    };
    let contract = context
        .manifest
        .state_steps
        .get(usize::from(state))
        .and_then(|entry| entry.edge.as_ref());
    let precondition_count = contract
        .and_then(|edge| edge.precondition_evidence)
        .map_or(0, |_| 1);
    let (evaluated_obligations, eligible_transitions) = if outcome & REFUSAL_TAG == 0 {
        (
            precondition_count + contract.map_or(0, |edge| edge.postcondition_evidence.len()),
            1,
        )
    } else {
        match refusal_code {
            2 => (1, 0),
            3 | 1 => (0, 0),
            4 => {
                let postconditions_before_denial = contract
                    .and_then(|edge| {
                        edge.postcondition_evidence
                            .iter()
                            .position(|bit| *bit == evidence_bit)
                    })
                    .unwrap_or(0);
                (precondition_count + postconditions_before_denial + 1, 1)
            }
            _ => (0, 0),
        }
    };
    let value = json!({
        "event": "rune.native.step",
        "execution_ir_sha256": context.manifest.execution_ir_sha256,
        "object_sha256": context.object_sha256,
        "state": state,
        "sequence": sequence,
        "outcome": kind,
        "obligation_digest": obligation_digest,
        "duration_nanos": duration_nanos,
        "duration_boundary": "qualified-host-process",
        "evaluated_obligations": evaluated_obligations,
        "eligible_transitions": eligible_transitions,
        "candidate_capacity": eligible_transitions,
        "checkpoint_written": checkpoint_written,
        "error": false,
        "resource_error": false,
        "saturation": false
    });
    let _ = writeln!(std::io::stderr().lock(), "{value}");
}

fn sha256_file(path: &Path) -> Result<String, String> {
    fs::read(path)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| format!("read {}: {error}", path.display()))
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}

fn parse_u64(value: &str) -> Result<u64, String> {
    value
        .strip_prefix("0x")
        .map_or_else(|| value.parse(), |hex| u64::from_str_radix(hex, 16))
        .map_err(|error| format!("invalid u64 value: {error}"))
}
