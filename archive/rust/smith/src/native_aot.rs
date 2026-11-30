//! Experimental Rune -> closed execution IR -> arm64 Mach-O object path.
//!
//! This is deliberately a separate binary rather than an admitted Smith
//! target. See `req/native-aot-transition-kernel-spike.md`.

use clap::{Parser, Subcommand};
use serde::Serialize;
use serde_json::json;
use sha2::{Digest, Sha256};
use shared::ir::{Actor, Transition};
use std::{
    collections::{BTreeMap, BTreeSet},
    fs::{self, OpenOptions},
    io::Write,
    path::{Path, PathBuf},
    process::Command,
    time::Instant,
};

const FORMAT: &str = "rune.native-execution-ir.v1";
const TARGET: &str = "arm64-apple-macos-transition-kernel-spike-v1";
const REFUSAL_TAG: u64 = 1 << 63;
const INVALID_STATE: u64 = REFUSAL_TAG | 1;
const PRECONDITION_DENIED: u64 = REFUSAL_TAG | 2;
const NO_TRANSITION: u64 = REFUSAL_TAG | 3;
const POSTCONDITION_DENIED: u64 = REFUSAL_TAG | 4;
const MAX_INDEX: usize = 4_095;
const MAX_EVIDENCE: usize = 64;

#[derive(Parser)]
#[command(name = "smith-native-spike")]
struct Cli {
    #[command(subcommand)]
    command: SpikeCommand,
}

#[derive(Subcommand)]
enum SpikeCommand {
    /// Validate, lower, and emit one experimental arm64 Mach-O object.
    Compile {
        source: PathBuf,
        #[arg(long)]
        scry: PathBuf,
        #[arg(long)]
        object: PathBuf,
        #[arg(long)]
        manifest: PathBuf,
        #[arg(long)]
        source_output: Option<PathBuf>,
        #[arg(long)]
        typed_ir_output: Option<PathBuf>,
        #[arg(long)]
        execution_ir_output: Option<PathBuf>,
    },
    /// Evaluate the exact normalized IR through the reference evaluator.
    Evaluate {
        source: PathBuf,
        #[arg(long)]
        scry: PathBuf,
        #[arg(long)]
        state: u32,
        #[arg(long, value_parser = parse_u64)]
        evidence: u64,
    },
}

#[derive(Clone, Debug, Serialize)]
struct ExecutionIr {
    format: &'static str,
    machine: String,
    source_sha256: String,
    scry_sha256: String,
    typed_ir_sha256: String,
    emitter_sha256: String,
    initial_state: u16,
    states: Vec<String>,
    signals: Vec<String>,
    evidence: Vec<EvidenceBit>,
    state_steps: Vec<StateStep>,
}

#[derive(Clone, Debug, Serialize)]
struct EvidenceBit {
    bit: u8,
    kind: &'static str,
    digest: String,
    expression: String,
}

#[derive(Clone, Debug, Serialize)]
struct StateStep {
    state: u16,
    edge: Option<EdgeStep>,
}

#[derive(Clone, Debug, Serialize)]
struct EdgeStep {
    destination: u16,
    signal: u16,
    precondition_evidence: Option<u8>,
    postcondition_evidence: Vec<u8>,
}

struct Validated {
    actor: Actor,
    source: Vec<u8>,
    scry: Vec<u8>,
    typed_ir: Vec<u8>,
    emitter: Vec<u8>,
}

pub fn spike_main() {
    let command = Cli::parse().command;
    let is_compile = matches!(&command, SpikeCommand::Compile { .. });
    let started = Instant::now();
    let result = match command {
        SpikeCommand::Compile {
            source,
            scry,
            object,
            manifest,
            source_output,
            typed_ir_output,
            execution_ir_output,
        } => compile(
            &source,
            &scry,
            &object,
            &manifest,
            source_output.as_deref(),
            typed_ir_output.as_deref(),
            execution_ir_output.as_deref(),
        ),
        SpikeCommand::Evaluate {
            source,
            scry,
            state,
            evidence,
        } => evaluate_command(&source, &scry, state, evidence),
    };
    if is_compile {
        eprintln!(
            "{}",
            json!({
                "event": "rune.native.compile",
                "duration_nanos": u64::try_from(started.elapsed().as_nanos()).unwrap_or(u64::MAX),
                "error": result.is_err(),
                "resource_error": false,
                "saturation": false
            })
        );
    }
    if let Err(error) = result {
        eprintln!("smith-native-spike: refused: {error}");
        std::process::exit(2);
    }
}

#[allow(clippy::too_many_arguments)]
pub fn compile(
    source: &Path,
    scry: &Path,
    object: &Path,
    manifest: &Path,
    source_output: Option<&Path>,
    typed_ir_output: Option<&Path>,
    execution_ir_output: Option<&Path>,
) -> Result<(), String> {
    let validated = validate(source, scry)?;
    let ir = lower(&validated)?;
    let ir_bytes = serde_json::to_vec(&ir).map_err(|error| error.to_string())?;
    let emitted = emit_arm64(&ir)?;
    let metadata = json!({
        "format": FORMAT,
        "target": TARGET,
        "dispatch": "direct-immutable-descriptor",
        "fabric": "rune.native-state-descriptor.v1",
        "fabric_section": "__TEXT,__const",
        "fabric_section_offset": 0,
        "source_sha256": ir.source_sha256,
        "scry_sha256": ir.scry_sha256,
        "typed_ir_sha256": ir.typed_ir_sha256,
        "emitter_sha256": ir.emitter_sha256,
        "execution_ir_sha256": sha256(&ir_bytes),
        "evidence": ir.evidence,
    });
    let metadata_bytes = serde_json::to_vec(&metadata).map_err(|error| error.to_string())?;
    let object_bytes = macho_object(&emitted.code, &emitted.fabric, &metadata_bytes)?;
    let object_sha256 = sha256(&object_bytes);
    let evidence_identities = ir
        .evidence
        .iter()
        .map(|entry| json!({"bit": entry.bit, "kind": entry.kind, "digest": entry.digest}))
        .collect::<Vec<_>>();
    let manifest_value = json!({
        "version": 1,
        "status": "experimental",
        "target": TARGET,
        "dispatch": "direct-immutable-descriptor",
        "fabric": "rune.native-state-descriptor.v1",
        "machine": ir.machine,
        "initial_state": ir.initial_state,
        "source_sha256": ir.source_sha256,
        "scry_sha256": ir.scry_sha256,
        "typed_ir_sha256": ir.typed_ir_sha256,
        "emitter_sha256": ir.emitter_sha256,
        "execution_ir_sha256": sha256(&ir_bytes),
        "object_sha256": object_sha256,
        "object_bytes": object_bytes.len(),
        "code_bytes": emitted.code_bytes,
        "fabric_bytes": emitted.fabric_bytes,
        "fabric_section": "__TEXT,__const",
        "fabric_section_offset": 0,
        "metadata_bytes": metadata_bytes.len(),
        "state_count": ir.states.len(),
        "signal_count": ir.signals.len(),
        "evidence_bits": ir.evidence.len(),
        "evidence": evidence_identities,
        "state_steps": ir.state_steps,
        "external_dependencies": ["apple-arm64-abi", "mach-o-loader", "host-linker-for-qualification"],
        "nonclaims": [
            "not an admitted Smith target",
            "not a production runtime",
            "not a closed executable toolchain",
            "not effect, authority, child-invocation, rollout, or design-correctness proof"
        ]
    });
    let manifest_bytes =
        serde_json::to_vec_pretty(&manifest_value).map_err(|error| error.to_string())?;
    let mut outputs = vec![
        (object, object_bytes, "object"),
        (manifest, manifest_bytes, "manifest"),
    ];
    if let Some(path) = source_output {
        outputs.push((path, validated.source.clone(), "canonical source"));
    }
    if let Some(path) = typed_ir_output {
        outputs.push((path, validated.typed_ir.clone(), "typed IR"));
    }
    if let Some(path) = execution_ir_output {
        outputs.push((path, ir_bytes, "execution IR"));
    }
    publish_outputs(outputs)?;
    println!("{}", serde_json::to_string_pretty(&manifest_value).unwrap());
    Ok(())
}

fn evaluate_command(source: &Path, scry: &Path, state: u32, evidence: u64) -> Result<(), String> {
    let validated = validate(source, scry)?;
    let ir = lower(&validated)?;
    println!("0x{:016x}", evaluate(&ir, state, evidence));
    Ok(())
}

fn refuse_existing_output(path: &Path, label: &str) -> Result<(), String> {
    if path.exists() {
        return Err(format!("{label} output already exists: {}", path.display()));
    }
    if path.parent().is_none_or(|parent| !parent.is_dir()) {
        return Err(format!("{label} parent directory is unavailable"));
    }
    Ok(())
}

fn publish_outputs(outputs: Vec<(&Path, Vec<u8>, &'static str)>) -> Result<(), String> {
    let mut exact_paths = BTreeSet::new();
    for (path, _, label) in &outputs {
        if !exact_paths.insert((*path).to_path_buf()) {
            return Err(format!(
                "duplicate output path for {label}: {}",
                path.display()
            ));
        }
        refuse_existing_output(path, label)?;
    }

    let mut temporary = Vec::with_capacity(outputs.len());
    for (index, (path, bytes, label)) in outputs.iter().enumerate() {
        let parent = path
            .parent()
            .ok_or_else(|| format!("{label} output has no parent"))?;
        let name = path
            .file_name()
            .and_then(|name| name.to_str())
            .ok_or_else(|| format!("{label} output name is invalid"))?;
        let temp = parent.join(format!(".{name}.{}.{}.tmp", std::process::id(), index));
        let result = (|| {
            let mut file = OpenOptions::new()
                .create_new(true)
                .write(true)
                .open(&temp)
                .map_err(|error| format!("create temporary {label}: {error}"))?;
            file.write_all(bytes)
                .map_err(|error| format!("write temporary {label}: {error}"))?;
            file.sync_all()
                .map_err(|error| format!("sync temporary {label}: {error}"))
        })();
        if let Err(error) = result {
            for (created, _, _) in &temporary {
                let _ = fs::remove_file(created);
            }
            let _ = fs::remove_file(&temp);
            return Err(error);
        }
        temporary.push((temp, *path, *label));
    }

    let mut published = Vec::new();
    for (temp, path, label) in &temporary {
        if let Err(error) = fs::hard_link(temp, path) {
            for published_path in &published {
                let _ = fs::remove_file(published_path);
            }
            for (temporary_path, _, _) in &temporary {
                let _ = fs::remove_file(temporary_path);
            }
            return Err(format!("publish {label} without overwrite: {error}"));
        }
        published.push(*path);
    }
    for (temporary_path, _, _) in &temporary {
        let _ = fs::remove_file(temporary_path);
    }
    for parent in exact_paths
        .iter()
        .filter_map(|path| path.parent())
        .collect::<BTreeSet<_>>()
    {
        fs::File::open(parent)
            .and_then(|directory| directory.sync_all())
            .map_err(|error| format!("sync output directory {}: {error}", parent.display()))?;
    }
    Ok(())
}

fn validate(source_path: &Path, scry: &Path) -> Result<Validated, String> {
    let source_text = fs::read_to_string(source_path)
        .map_err(|error| format!("read source {}: {error}", source_path.display()))?;
    let canonical_source = crate::fmt::format_source(&source_text)
        .map_err(|error| format!("canonicalize source: {error}"))?;
    let scry_bytes = fs::read(scry)
        .map_err(|error| format!("read Scry executable {}: {error}", scry.display()))?;
    let output = Command::new(scry)
        .arg(source_path)
        .output()
        .map_err(|error| format!("run Scry {}: {error}", scry.display()))?;
    if !output.status.success() {
        return Err(format!(
            "Scry refused source with status {}: {}",
            output.status,
            String::from_utf8_lossy(&output.stderr)
        ));
    }
    if fs::read(scry)
        .map_err(|error| format!("reread Scry executable {}: {error}", scry.display()))?
        != scry_bytes
    {
        return Err("Scry executable changed while validation was running".into());
    }
    let typed_ir_text = decode_ocaml_byte_escapes(&String::from_utf8_lossy(&output.stdout));
    let value = shared::parse(&typed_ir_text).map_err(|error| format!("parse Scry IR: {error}"))?;
    let actor = shared::ir::parse_actor(&value)
        .map_err(|error| format!("consume closed Scry IR: {error}"))?;
    let echoed = actor
        .source_override
        .as_deref()
        .ok_or("Scry IR omitted authoritative rune-source")?;
    let canonical_echo = crate::fmt::format_source(echoed)
        .map_err(|error| format!("canonicalize Scry source echo: {error}"))?;
    if canonical_source != canonical_echo {
        return Err("canonical source differs from Scry rune-source echo".into());
    }
    let emitter_path =
        std::env::current_exe().map_err(|error| format!("resolve running emitter: {error}"))?;
    let emitter = fs::read(&emitter_path)
        .map_err(|error| format!("read running emitter {}: {error}", emitter_path.display()))?;
    Ok(Validated {
        actor,
        source: canonical_source.into_bytes(),
        scry: scry_bytes,
        typed_ir: typed_ir_text.into_bytes(),
        emitter,
    })
}

fn lower(validated: &Validated) -> Result<ExecutionIr, String> {
    let actor = &validated.actor;
    if actor.states.len() > MAX_INDEX || actor.events.len() > MAX_INDEX {
        return Err("state or signal count exceeds the spike bound".into());
    }
    if !actor.guards.is_empty()
        || !actor.gates.is_empty()
        || !actor.effect_decls.is_empty()
        || !actor.permits.is_empty()
        || !actor.criteria.is_empty()
        || !actor.conditions.is_empty()
        || !actor.relations.is_empty()
        || actor
            .transitions
            .iter()
            .any(|edge| edge.guard.is_some() || edge.invoke.is_some() || !edge.effects.is_empty())
    {
        return Err("unsupported guard, effect, authority, permit, condition, relation, or child-invocation semantics".into());
    }
    let state_ids = ids(&actor.states, "state")?;
    let signal_names = actor
        .events
        .iter()
        .map(|event| event.name.clone())
        .collect::<Vec<_>>();
    let signal_ids = ids(&signal_names, "signal")?;
    let initial_state = *state_ids
        .get(&actor.initial)
        .ok_or("initial state missing from state dictionary")?;
    let postconditions = actor
        .postconditions
        .iter()
        .map(|(state, values)| (state.as_str(), values.as_slice()))
        .collect::<BTreeMap<_, _>>();
    let rungs = actor
        .rungs
        .iter()
        .map(|(state, rung)| (state.as_str(), rung.as_str()))
        .collect::<BTreeMap<_, _>>();
    let mut evidence = Vec::new();
    let mut evidence_by_digest = BTreeMap::new();
    let mut state_steps = Vec::with_capacity(actor.states.len());
    for state in &actor.states {
        let outgoing = actor
            .transitions
            .iter()
            .filter(|edge| edge.from_state == *state)
            .collect::<Vec<_>>();
        if outgoing.len() > 1 {
            return Err(format!(
                "state {state} is not a zero-or-one-edge compelled state"
            ));
        }
        if outgoing.len() == 1 && rungs.get(state.as_str()).copied() != Some("compelled") {
            return Err(format!("state {state} does not carry the compelled rung"));
        }
        let edge = outgoing
            .first()
            .map(|edge| {
                lower_edge(
                    actor,
                    edge,
                    &state_ids,
                    &signal_ids,
                    &postconditions,
                    &mut evidence,
                    &mut evidence_by_digest,
                )
            })
            .transpose()?;
        state_steps.push(StateStep {
            state: state_ids[state],
            edge,
        });
    }
    Ok(ExecutionIr {
        format: FORMAT,
        machine: actor.name.clone(),
        source_sha256: sha256(&validated.source),
        scry_sha256: sha256(&validated.scry),
        typed_ir_sha256: sha256(&validated.typed_ir),
        emitter_sha256: sha256(&validated.emitter),
        initial_state,
        states: actor.states.clone(),
        signals: signal_names,
        evidence,
        state_steps,
    })
}

fn lower_edge(
    actor: &Actor,
    edge: &Transition,
    state_ids: &BTreeMap<String, u16>,
    signal_ids: &BTreeMap<String, u16>,
    postconditions: &BTreeMap<&str, &[String]>,
    evidence: &mut Vec<EvidenceBit>,
    evidence_by_digest: &mut BTreeMap<String, u8>,
) -> Result<EdgeStep, String> {
    let precondition_evidence = edge
        .precondition
        .as_deref()
        .map(|expression| {
            evidence_bit(
                actor,
                edge,
                "precondition",
                expression,
                evidence,
                evidence_by_digest,
            )
        })
        .transpose()?;
    let mut postcondition_evidence = Vec::new();
    for expression in postconditions
        .get(edge.to_state.as_str())
        .copied()
        .unwrap_or(&[])
    {
        postcondition_evidence.push(evidence_bit(
            actor,
            edge,
            "postcondition",
            expression,
            evidence,
            evidence_by_digest,
        )?);
    }
    Ok(EdgeStep {
        destination: *state_ids
            .get(&edge.to_state)
            .ok_or_else(|| format!("unknown destination state {}", edge.to_state))?,
        signal: *signal_ids
            .get(&edge.event)
            .ok_or_else(|| format!("unknown emitted signal {}", edge.event))?,
        precondition_evidence,
        postcondition_evidence,
    })
}

fn evidence_bit(
    actor: &Actor,
    edge: &Transition,
    kind: &'static str,
    expression: &str,
    evidence: &mut Vec<EvidenceBit>,
    evidence_by_digest: &mut BTreeMap<String, u8>,
) -> Result<u8, String> {
    let digest = obligation_digest(&[
        &actor.name,
        &edge.from_state,
        &edge.to_state,
        &edge.event,
        kind,
        expression,
    ]);
    let bit = if let Some(bit) = evidence_by_digest.get(&digest) {
        *bit
    } else {
        if evidence.len() >= MAX_EVIDENCE {
            return Err("obligation evidence exceeds the 64-bit spike bound".into());
        }
        let bit = evidence.len() as u8;
        evidence.push(EvidenceBit {
            bit,
            kind,
            digest: digest.clone(),
            expression: expression.to_owned(),
        });
        evidence_by_digest.insert(digest, bit);
        bit
    };
    Ok(bit)
}

fn ids(values: &[String], label: &str) -> Result<BTreeMap<String, u16>, String> {
    let mut ids = BTreeMap::new();
    for (index, value) in values.iter().enumerate() {
        if ids.insert(value.clone(), index as u16).is_some() {
            return Err(format!("duplicate {label} identifier {value}"));
        }
    }
    Ok(ids)
}

fn evaluate(ir: &ExecutionIr, state: u32, evidence: u64) -> u64 {
    let Some(step) = ir
        .state_steps
        .get(state as usize)
        .filter(|step| step.state as u32 == state)
    else {
        return INVALID_STATE;
    };
    let Some(edge) = &step.edge else {
        return NO_TRANSITION;
    };
    if let Some(bit) = edge.precondition_evidence {
        if evidence & (1_u64 << bit) == 0 {
            return refusal_for(PRECONDITION_DENIED, bit);
        }
    }
    for bit in &edge.postcondition_evidence {
        if evidence & (1_u64 << bit) == 0 {
            return refusal_for(POSTCONDITION_DENIED, *bit);
        }
    }
    u64::from(edge.destination) | (u64::from(edge.signal) << 16)
}

struct EmittedKernel {
    code: Vec<u8>,
    fabric: Vec<u8>,
    code_bytes: usize,
    fabric_bytes: usize,
}

fn emit_arm64(ir: &ExecutionIr) -> Result<EmittedKernel, String> {
    let state_count = u16::try_from(ir.state_steps.len())
        .map_err(|_| "state count exceeds the descriptor-kernel bound")?;
    if state_count == 0 {
        return Err("descriptor kernel requires at least one state".into());
    }
    let words = vec![
        cmp_w_imm(0, state_count)?,
        0x1a9f_3002,    // csel w2, w0, wzr, lo — clamp speculative table index.
        b_cond(33, 2)?, // b.hs invalid
        0x9000_0003,    // adrp x3, fabric@PAGE — relocated by the host linker.
        0x9100_0063,    // add x3, x3, fabric@PAGEOFF — relocated by the host linker.
        0x8b02_1063,    // add x3, x3, x2, lsl #4
        0x7940_0064,    // ldrh w4, [x3]
        0x7940_0465,    // ldrh w5, [x3, #2]
        0x3940_1066,    // ldrb w6, [x3, #4]
        0x3940_1467,    // ldrb w7, [x3, #5]
        tbz(22, 7, 0)?, // no transition
        cmp_w_imm(6, 255)?,
        b_cond(3, 0)?,  // no precondition
        0x9ac6_2428,    // lsr x8, x1, x6
        tbz(13, 8, 0)?, // precondition denied
        0xf940_0469,    // ldr x9, [x3, #8]
        0x8a21_0129,    // bic x9, x9, x1
        cbz(8, 9)?,     // success
        0xdac0_0129,    // rbit x9, x9
        0xdac0_1129,    // clz x9, x9
        0xd370_bd29,    // lsl x9, x9, #16
        0xd280_0080,    // mov x0, #4
        0xf2f0_0000,    // movk x0, #0x8000, lsl #48
        0xaa09_0000,    // orr x0, x0, x9
        0xd65f_03c0,    // ret
        0xaa05_4080,    // orr x0, x4, x5, lsl #16
        0xd65f_03c0,    // ret
        0xd370_bcc9,    // lsl x9, x6, #16
        0xd280_0040,    // mov x0, #2
        0xf2f0_0000,    // movk x0, #0x8000, lsl #48
        0xaa09_0000,    // orr x0, x0, x9
        0xd65f_03c0,    // ret
        0xd280_0060,    // mov x0, #3
        0xf2f0_0000,    // movk x0, #0x8000, lsl #48
        0xd65f_03c0,    // ret
        0xd280_0020,    // mov x0, #1
        0xf2f0_0000,    // movk x0, #0x8000, lsl #48
        0xd65f_03c0,    // ret
    ];
    let code = words
        .into_iter()
        .flat_map(u32::to_le_bytes)
        .collect::<Vec<_>>();
    let mut fabric = Vec::with_capacity(ir.state_steps.len() * 16);
    for step in &ir.state_steps {
        let mut descriptor = [0_u8; 16];
        if let Some(edge) = &step.edge {
            descriptor[0..2].copy_from_slice(&edge.destination.to_le_bytes());
            descriptor[2..4].copy_from_slice(&edge.signal.to_le_bytes());
            descriptor[4] = edge.precondition_evidence.unwrap_or(u8::MAX);
            descriptor[5] = 1;
            let postcondition_mask = edge
                .postcondition_evidence
                .iter()
                .fold(0_u64, |mask, bit| mask | (1_u64 << bit));
            descriptor[8..16].copy_from_slice(&postcondition_mask.to_le_bytes());
        } else {
            descriptor[4] = u8::MAX;
        }
        fabric.extend_from_slice(&descriptor);
    }
    Ok(EmittedKernel {
        code_bytes: code.len(),
        fabric_bytes: fabric.len(),
        code,
        fabric,
    })
}

fn refusal_for(kind: u64, evidence_bit: u8) -> u64 {
    kind | (u64::from(evidence_bit) << 16)
}

fn cmp_w_imm(register: u8, immediate: u16) -> Result<u32, String> {
    if register > 31 || immediate > 4_095 {
        return Err("arm64 compare immediate is outside the spike bound".into());
    }
    Ok(0x7100_001f | (u32::from(immediate) << 10) | (u32::from(register) << 5))
}

fn b_cond(delta_words: i64, condition: u8) -> Result<u32, String> {
    if !(-(1 << 18)..(1 << 18)).contains(&delta_words) || condition > 15 {
        return Err("arm64 conditional branch is outside the spike bound".into());
    }
    Ok(0x5400_0000 | (((delta_words as u32) & 0x7ffff) << 5) | u32::from(condition))
}

fn tbz(delta_words: i64, register: u8, bit: u8) -> Result<u32, String> {
    if !(-(1 << 13)..(1 << 13)).contains(&delta_words) || register > 31 || bit > 63 {
        return Err("arm64 test-bit branch is outside the spike bound".into());
    }
    Ok(0x3600_0000
        | (u32::from(bit >> 5) << 31)
        | (u32::from(bit & 31) << 19)
        | (((delta_words as u32) & 0x3fff) << 5)
        | u32::from(register))
}

fn cbz(delta_words: i64, register: u8) -> Result<u32, String> {
    if !(-(1 << 18)..(1 << 18)).contains(&delta_words) || register > 31 {
        return Err("arm64 compare-zero branch is outside the spike bound".into());
    }
    Ok(0xb400_0000 | (((delta_words as u32) & 0x7ffff) << 5) | u32::from(register))
}

fn macho_object(code: &[u8], fabric: &[u8], metadata: &[u8]) -> Result<Vec<u8>, String> {
    if code.is_empty() || !code.len().is_multiple_of(4) {
        return Err("arm64 code must be a nonempty instruction-aligned buffer".into());
    }
    let header_size = 32_usize;
    let segment_size = 72 + 2 * 80;
    let build_version_command_size = 24_usize;
    let symtab_command_size = 24_usize;
    let commands_size = segment_size + build_version_command_size + symtab_command_size;
    let text_offset = header_size + commands_size;
    let const_offset = align(text_offset + code.len(), 16);
    let const_bytes = fabric.len() + metadata.len();
    let relocation_offset = align(const_offset + const_bytes, 4);
    let relocation_bytes = 16_usize;
    let symoff = align(relocation_offset + relocation_bytes, 8);
    let symbol_count = 2_usize;
    let stroff = symoff + symbol_count * 16;
    let string_table = b"\0_rune_fabric\0_rune_step\0";
    let mut out = Vec::with_capacity(stroff + string_table.len());
    put_u32(&mut out, 0xfeed_facf);
    put_u32(&mut out, 0x0100_000c);
    put_u32(&mut out, 0);
    put_u32(&mut out, 1);
    put_u32(&mut out, 3);
    put_u32(&mut out, commands_size as u32);
    put_u32(&mut out, 0x2000);
    put_u32(&mut out, 0);

    put_u32(&mut out, 0x19);
    put_u32(&mut out, segment_size as u32);
    put_name(&mut out, "");
    put_u64(&mut out, 0);
    put_u64(&mut out, (const_offset + const_bytes - text_offset) as u64);
    put_u64(&mut out, text_offset as u64);
    put_u64(&mut out, (const_offset + const_bytes - text_offset) as u64);
    put_u32(&mut out, 7);
    put_u32(&mut out, 7);
    put_u32(&mut out, 2);
    put_u32(&mut out, 0);

    put_section(
        &mut out,
        "__text",
        "__TEXT",
        0,
        code.len() as u64,
        text_offset as u32,
        2,
        relocation_offset as u32,
        2,
        0x8000_0400,
    );
    put_section(
        &mut out,
        "__const",
        "__TEXT",
        (const_offset - text_offset) as u64,
        const_bytes as u64,
        const_offset as u32,
        4,
        0,
        0,
        0,
    );

    put_u32(&mut out, 0x32);
    put_u32(&mut out, build_version_command_size as u32);
    put_u32(&mut out, 1);
    put_u32(&mut out, 0x000b_0000);
    put_u32(&mut out, 0);
    put_u32(&mut out, 0);

    put_u32(&mut out, 0x2);
    put_u32(&mut out, symtab_command_size as u32);
    put_u32(&mut out, symoff as u32);
    put_u32(&mut out, symbol_count as u32);
    put_u32(&mut out, stroff as u32);
    put_u32(&mut out, string_table.len() as u32);

    out.resize(text_offset, 0);
    out.extend_from_slice(code);
    out.resize(const_offset, 0);
    out.extend_from_slice(fabric);
    out.extend_from_slice(metadata);
    out.resize(relocation_offset, 0);
    put_u32(&mut out, 16);
    put_u32(&mut out, 0x4c00_0000);
    put_u32(&mut out, 12);
    put_u32(&mut out, 0x3d00_0000);
    out.resize(symoff, 0);
    put_u32(&mut out, 1);
    out.push(0x0e);
    out.push(2);
    out.extend_from_slice(&0_u16.to_le_bytes());
    put_u64(&mut out, (const_offset - text_offset) as u64);
    put_u32(&mut out, 14);
    out.push(0x0f);
    out.push(1);
    out.extend_from_slice(&0_u16.to_le_bytes());
    put_u64(&mut out, 0);
    out.resize(stroff, 0);
    out.extend_from_slice(string_table);
    Ok(out)
}

#[allow(clippy::too_many_arguments)]
fn put_section(
    out: &mut Vec<u8>,
    section: &str,
    segment: &str,
    address: u64,
    size: u64,
    offset: u32,
    alignment: u32,
    relocation_offset: u32,
    relocation_count: u32,
    flags: u32,
) {
    put_name(out, section);
    put_name(out, segment);
    put_u64(out, address);
    put_u64(out, size);
    put_u32(out, offset);
    put_u32(out, alignment);
    put_u32(out, relocation_offset);
    put_u32(out, relocation_count);
    put_u32(out, flags);
    put_u32(out, 0);
    put_u32(out, 0);
    put_u32(out, 0);
}

fn put_name(out: &mut Vec<u8>, value: &str) {
    let mut bytes = [0_u8; 16];
    let value = value.as_bytes();
    bytes[..value.len()].copy_from_slice(value);
    out.extend_from_slice(&bytes);
}

fn put_u32(out: &mut Vec<u8>, value: u32) {
    out.extend_from_slice(&value.to_le_bytes());
}

fn put_u64(out: &mut Vec<u8>, value: u64) {
    out.extend_from_slice(&value.to_le_bytes());
}

fn align(value: usize, alignment: usize) -> usize {
    (value + alignment - 1) & !(alignment - 1)
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}

fn obligation_digest(parts: &[&str]) -> String {
    let mut hasher = Sha256::new();
    for part in parts {
        hasher.update((part.len() as u64).to_be_bytes());
        hasher.update(part.as_bytes());
    }
    format!("sha256:{:x}", hasher.finalize())
}

fn decode_ocaml_byte_escapes(value: &str) -> String {
    let bytes = value.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut index = 0;
    while index < bytes.len() {
        if bytes[index] == b'\\'
            && index + 3 < bytes.len()
            && bytes[index + 1].is_ascii_digit()
            && bytes[index + 2].is_ascii_digit()
            && bytes[index + 3].is_ascii_digit()
        {
            let decoded = (bytes[index + 1] - b'0') as u16 * 100
                + (bytes[index + 2] - b'0') as u16 * 10
                + (bytes[index + 3] - b'0') as u16;
            if decoded <= 255 {
                out.push(decoded as u8);
                index += 4;
                continue;
            }
        }
        out.push(bytes[index]);
        index += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn parse_u64(value: &str) -> Result<u64, String> {
    value
        .strip_prefix("0x")
        .map_or_else(|| value.parse(), |hex| u64::from_str_radix(hex, 16))
        .map_err(|error| format!("invalid evidence value: {error}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn execution_ir(edge: EdgeStep) -> ExecutionIr {
        ExecutionIr {
            format: FORMAT,
            machine: "fixture".into(),
            source_sha256: "source".into(),
            scry_sha256: "scry".into(),
            typed_ir_sha256: "ir".into(),
            emitter_sha256: "emitter".into(),
            initial_state: 0,
            states: vec!["ready".into()],
            signals: vec!["advanced".into()],
            evidence: Vec::new(),
            state_steps: vec![StateStep {
                state: 0,
                edge: Some(edge),
            }],
        }
    }

    #[test]
    fn arm64_encodings_are_stable() {
        assert_eq!(cmp_w_imm(0, 1).unwrap(), 0x7100_041f);
        assert_eq!(b_cond(2, 1).unwrap(), 0x5400_0041);
        assert_eq!(tbz(2, 1, 0).unwrap(), 0x3600_0041);
        assert_eq!(cbz(8, 9).unwrap(), 0xb400_0109);
    }

    #[test]
    fn reference_outcome_encoding_is_disjoint() {
        assert_eq!(INVALID_STATE, 0x8000_0000_0000_0001);
        assert_eq!(refusal_for(PRECONDITION_DENIED, 0), 0x8000_0000_0000_0002);
        assert_eq!(NO_TRANSITION, 0x8000_0000_0000_0003);
        assert_eq!(refusal_for(POSTCONDITION_DENIED, 1), 0x8000_0000_0001_0004);
    }

    #[test]
    fn mutations_change_packing_and_evidence_outcomes() {
        let baseline = execution_ir(EdgeStep {
            destination: 7,
            signal: 11,
            precondition_evidence: Some(0),
            postcondition_evidence: vec![1],
        });
        assert_eq!(
            evaluate(&baseline, 0, 0b00),
            refusal_for(PRECONDITION_DENIED, 0)
        );
        assert_eq!(
            evaluate(&baseline, 0, 0b01),
            refusal_for(POSTCONDITION_DENIED, 1)
        );
        assert_eq!(evaluate(&baseline, 0, 0b11), 7 | (11 << 16));

        let destination_mutant = execution_ir(EdgeStep {
            destination: 8,
            signal: 11,
            precondition_evidence: Some(0),
            postcondition_evidence: vec![1],
        });
        let signal_mutant = execution_ir(EdgeStep {
            destination: 7,
            signal: 12,
            precondition_evidence: Some(0),
            postcondition_evidence: vec![1],
        });
        let evidence_mutant = execution_ir(EdgeStep {
            destination: 7,
            signal: 11,
            precondition_evidence: Some(0),
            postcondition_evidence: Vec::new(),
        });
        assert_ne!(
            evaluate(&destination_mutant, 0, 0b11),
            evaluate(&baseline, 0, 0b11)
        );
        assert_ne!(
            evaluate(&signal_mutant, 0, 0b11),
            evaluate(&baseline, 0, 0b11)
        );
        assert_ne!(
            evaluate(&evidence_mutant, 0, 0b01),
            evaluate(&baseline, 0, 0b01)
        );
    }

    #[test]
    fn descriptor_fabric_is_fixed_code_with_exact_edge_data() {
        let ir = execution_ir(EdgeStep {
            destination: 7,
            signal: 11,
            precondition_evidence: Some(0),
            postcondition_evidence: vec![1],
        });
        let emitted = emit_arm64(&ir).unwrap();
        assert_eq!(emitted.code_bytes, 152);
        assert_eq!(emitted.fabric_bytes, 16);
        let descriptor = &emitted.fabric;
        assert_eq!(&descriptor[0..2], &7_u16.to_le_bytes());
        assert_eq!(&descriptor[2..4], &11_u16.to_le_bytes());
        assert_eq!(descriptor[4], 0);
        assert_eq!(descriptor[5], 1);
        assert_eq!(&descriptor[8..16], &2_u64.to_le_bytes());
    }
}
