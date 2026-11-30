//! Independently derived verifier for the experimental native Rune object.

use clap::Parser;
use serde::Deserialize;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{fs, path::PathBuf};

const TEXT_FLAGS: u32 = 0x8000_0400;

#[derive(Parser)]
#[command(name = "smith-native-verify-spike")]
struct Cli {
    object: PathBuf,
    manifest: PathBuf,
}

#[derive(Deserialize)]
struct Manifest {
    version: u32,
    status: String,
    target: String,
    dispatch: String,
    fabric: String,
    fabric_section: String,
    fabric_section_offset: usize,
    machine: String,
    initial_state: u16,
    source_sha256: String,
    scry_sha256: String,
    typed_ir_sha256: String,
    emitter_sha256: String,
    execution_ir_sha256: String,
    object_sha256: String,
    object_bytes: usize,
    code_bytes: usize,
    fabric_bytes: usize,
    metadata_bytes: usize,
    state_count: usize,
    signal_count: usize,
    evidence_bits: usize,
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
    destination: u16,
    signal: u16,
    precondition_evidence: Option<u8>,
    postcondition_evidence: Vec<u8>,
}

#[derive(Clone)]
struct Section {
    name: String,
    segment: String,
    address: u64,
    size: usize,
    offset: usize,
    alignment: u32,
    relocation_offset: usize,
    relocation_count: usize,
    flags: u32,
}

struct Symtab {
    symbol_offset: usize,
    symbol_count: usize,
    string_offset: usize,
    string_size: usize,
}

fn main() {
    let cli = Cli::parse();
    match verify(&cli) {
        Ok(value) => println!("{}", serde_json::to_string_pretty(&value).unwrap()),
        Err(error) => {
            eprintln!("smith-native-verify-spike: refused: {error}");
            std::process::exit(2);
        }
    }
}

fn verify(cli: &Cli) -> Result<Value, String> {
    let object = fs::read(&cli.object)
        .map_err(|error| format!("read object {}: {error}", cli.object.display()))?;
    let manifest_bytes = fs::read(&cli.manifest)
        .map_err(|error| format!("read manifest {}: {error}", cli.manifest.display()))?;
    let manifest: Manifest = serde_json::from_slice(&manifest_bytes)
        .map_err(|error| format!("decode manifest: {error}"))?;
    verify_manifest(&manifest, &object)?;
    let (sections, symtab, platform) = parse_macho(&object)?;
    if platform != 1 {
        return Err(format!("object platform is {platform}, expected macOS"));
    }
    let text = exact_section(&sections, "__TEXT", "__text")?;
    let constant = exact_section(&sections, "__TEXT", "__const")?;
    verify_sections(text, constant, &manifest, object.len())?;
    verify_relocations(&object, text)?;
    verify_symbols(&object, &symtab, text, constant)?;
    let code = slice(&object, text.offset, text.size, "text section")?;
    verify_kernel(code, &manifest)?;
    let constants = slice(&object, constant.offset, constant.size, "const section")?;
    let fabric = slice(constants, 0, manifest.fabric_bytes, "descriptor fabric")?;
    verify_fabric(fabric, &manifest)?;
    let metadata = slice(
        constants,
        manifest.fabric_bytes,
        manifest.metadata_bytes,
        "embedded metadata",
    )?;
    verify_metadata(metadata, &manifest)?;
    Ok(json!({
        "version": 1,
        "status": "verified",
        "object_sha256": manifest.object_sha256,
        "execution_ir_sha256": manifest.execution_ir_sha256,
        "machine": manifest.machine,
        "state_count": manifest.state_count,
        "code_bytes": manifest.code_bytes,
        "fabric_bytes": manifest.fabric_bytes,
        "checks": ["mach-o-header", "non-executable-const-section", "relocations",
            "symbols", "kernel-template", "descriptor-bounds", "embedded-lineage",
            "object-digest"],
        "boundary": "independently derived structural verifier; no signature, owner authorization, effect settlement, rollout, or design-correctness claim"
    }))
}

fn verify_manifest(manifest: &Manifest, object: &[u8]) -> Result<(), String> {
    if manifest.version != 1
        || manifest.status != "experimental"
        || manifest.target != "arm64-apple-macos-transition-kernel-spike-v1"
        || manifest.dispatch != "direct-immutable-descriptor"
        || manifest.fabric != "rune.native-state-descriptor.v1"
        || manifest.fabric_section != "__TEXT,__const"
        || manifest.fabric_section_offset != 0
    {
        return Err("manifest does not describe the admitted descriptor experiment".into());
    }
    if manifest.object_bytes != object.len() || manifest.object_sha256 != sha256(object) {
        return Err("object size or digest differs from the manifest".into());
    }
    if manifest.state_count == 0
        || manifest.state_count > 4_095
        || usize::from(manifest.initial_state) >= manifest.state_count
        || manifest.signal_count > 4_095
        || manifest.evidence_bits > 64
        || manifest.fabric_bytes != manifest.state_count * 16
        || manifest.code_bytes != 152
        || manifest.evidence.len() != manifest.evidence_bits
        || manifest.state_steps.len() != manifest.state_count
    {
        return Err("manifest count or size bound is invalid".into());
    }
    for (index, evidence) in manifest.evidence.iter().enumerate() {
        if usize::from(evidence.bit) != index
            || !matches!(evidence.kind.as_str(), "precondition" | "postcondition")
            || !is_digest(&evidence.digest)
        {
            return Err("manifest evidence identity is invalid or unordered".into());
        }
    }
    for (index, state) in manifest.state_steps.iter().enumerate() {
        if usize::from(state.state) != index
            || state.edge.as_ref().is_some_and(|edge| {
                usize::from(edge.destination) >= manifest.state_count
                    || usize::from(edge.signal) >= manifest.signal_count
                    || edge
                        .precondition_evidence
                        .is_some_and(|bit| usize::from(bit) >= manifest.evidence_bits)
                    || edge
                        .postcondition_evidence
                        .iter()
                        .any(|bit| usize::from(*bit) >= manifest.evidence_bits)
            })
        {
            return Err("manifest observation contract is out of bounds or unordered".into());
        }
    }
    for digest in [
        &manifest.source_sha256,
        &manifest.scry_sha256,
        &manifest.typed_ir_sha256,
        &manifest.emitter_sha256,
        &manifest.execution_ir_sha256,
        &manifest.object_sha256,
    ] {
        if !is_digest(digest) {
            return Err("manifest contains an invalid digest".into());
        }
    }
    Ok(())
}

fn parse_macho(bytes: &[u8]) -> Result<(Vec<Section>, Symtab, u32), String> {
    if u32_at(bytes, 0)? != 0xfeed_facf
        || u32_at(bytes, 4)? != 0x0100_000c
        || u32_at(bytes, 12)? != 1
    {
        return Err("not an arm64 Mach-O object".into());
    }
    let command_count = usize_at(bytes, 16)?;
    let command_bytes = usize_at(bytes, 20)?;
    let command_end = 32_usize
        .checked_add(command_bytes)
        .ok_or("load command size overflow")?;
    if command_end > bytes.len() {
        return Err("load commands exceed object bounds".into());
    }
    let mut sections = Vec::new();
    let mut symtab = None;
    let mut platform = None;
    let mut offset = 32;
    for _ in 0..command_count {
        let command = u32_at(bytes, offset)?;
        let size = usize_at(bytes, offset + 4)?;
        if size < 8 || offset.checked_add(size).is_none_or(|end| end > command_end) {
            return Err("invalid load command size".into());
        }
        match command {
            0x19 => {
                let count = usize_at(bytes, offset + 64)?;
                if size != 72 + count * 80 {
                    return Err("segment command has an invalid section count".into());
                }
                for index in 0..count {
                    sections.push(parse_section(bytes, offset + 72 + index * 80)?);
                }
            }
            0x2 => {
                symtab = Some(Symtab {
                    symbol_offset: usize_at(bytes, offset + 8)?,
                    symbol_count: usize_at(bytes, offset + 12)?,
                    string_offset: usize_at(bytes, offset + 16)?,
                    string_size: usize_at(bytes, offset + 20)?,
                });
            }
            0x32 => platform = Some(u32_at(bytes, offset + 8)?),
            _ => return Err(format!("unexpected Mach-O load command 0x{command:x}")),
        }
        offset += size;
    }
    if offset != command_end || sections.len() != 2 {
        return Err("load command or section topology is not exact".into());
    }
    Ok((
        sections,
        symtab.ok_or("missing symbol table")?,
        platform.ok_or("missing build-version platform")?,
    ))
}

fn parse_section(bytes: &[u8], offset: usize) -> Result<Section, String> {
    Ok(Section {
        name: name_at(bytes, offset)?,
        segment: name_at(bytes, offset + 16)?,
        address: u64_at(bytes, offset + 32)?,
        size: usize64_at(bytes, offset + 40)?,
        offset: usize_at(bytes, offset + 48)?,
        alignment: u32_at(bytes, offset + 52)?,
        relocation_offset: usize_at(bytes, offset + 56)?,
        relocation_count: usize_at(bytes, offset + 60)?,
        flags: u32_at(bytes, offset + 64)?,
    })
}

fn exact_section<'a>(
    sections: &'a [Section],
    segment: &str,
    name: &str,
) -> Result<&'a Section, String> {
    let matches = sections
        .iter()
        .filter(|section| section.segment == segment && section.name == name)
        .collect::<Vec<_>>();
    if matches.len() != 1 {
        return Err(format!("expected one {segment},{name} section"));
    }
    Ok(matches[0])
}

fn verify_sections(
    text: &Section,
    constant: &Section,
    manifest: &Manifest,
    object_size: usize,
) -> Result<(), String> {
    if text.address != 0
        || text.size != manifest.code_bytes
        || text.alignment != 2
        || text.flags != TEXT_FLAGS
        || text.relocation_count != 2
    {
        return Err("text section shape or executable flags are invalid".into());
    }
    if constant.address < text.size as u64
        || constant.size != manifest.fabric_bytes + manifest.metadata_bytes
        || constant.alignment != 4
        || constant.flags != 0
        || constant.relocation_count != 0
        || constant.relocation_offset != 0
    {
        return Err("const section is not exact non-executable read-only fabric".into());
    }
    for section in [text, constant] {
        section
            .offset
            .checked_add(section.size)
            .filter(|end| *end <= object_size)
            .ok_or("section exceeds object bounds")?;
    }
    Ok(())
}

fn verify_relocations(bytes: &[u8], text: &Section) -> Result<(), String> {
    let relocations = slice(
        bytes,
        text.relocation_offset,
        text.relocation_count * 8,
        "text relocations",
    )?;
    let expected = [16_u32, 0x4c00_0000, 12, 0x3d00_0000];
    for (index, value) in expected.iter().enumerate() {
        if u32_at(relocations, index * 4)? != *value {
            return Err("descriptor relocation pair is not exact".into());
        }
    }
    Ok(())
}

fn verify_symbols(
    bytes: &[u8],
    symtab: &Symtab,
    text: &Section,
    constant: &Section,
) -> Result<(), String> {
    if symtab.symbol_count != 2 {
        return Err("symbol table must contain exact fabric and entry symbols".into());
    }
    let symbols = slice(bytes, symtab.symbol_offset, 32, "symbols")?;
    let strings = slice(bytes, symtab.string_offset, symtab.string_size, "strings")?;
    let fabric_name = string_at(strings, usize_at(symbols, 0)?)?;
    let step_name = string_at(strings, usize_at(symbols, 16)?)?;
    if fabric_name != "_rune_fabric"
        || symbols[4] != 0x0e
        || symbols[5] != 2
        || u64_at(symbols, 8)? != constant.address
        || step_name != "_rune_step"
        || symbols[20] != 0x0f
        || symbols[21] != 1
        || u64_at(symbols, 24)? != text.address
    {
        return Err("fabric or entry symbol is invalid".into());
    }
    Ok(())
}

fn verify_kernel(code: &[u8], manifest: &Manifest) -> Result<(), String> {
    if code.len() != 152 {
        return Err("kernel is not the fixed descriptor template size".into());
    }
    let expected = [
        0x7100_001f | ((manifest.state_count as u32) << 10),
        0x1a9f_3002,
        0x5400_0422,
        0x9000_0003,
        0x9100_0063,
        0x8b02_1063,
        0x7940_0064,
        0x7940_0465,
        0x3940_1066,
        0x3940_1467,
        0x3600_02c7,
        0x7103_fcdf,
        0x5400_0060,
        0x9ac6_2428,
        0x3600_01a8,
        0xf940_0469,
        0x8a21_0129,
        0xb400_0109,
        0xdac0_0129,
        0xdac0_1129,
        0xd370_bd29,
        0xd280_0080,
        0xf2f0_0000,
        0xaa09_0000,
        0xd65f_03c0,
        0xaa05_4080,
        0xd65f_03c0,
        0xd370_bcc9,
        0xd280_0040,
        0xf2f0_0000,
        0xaa09_0000,
        0xd65f_03c0,
        0xd280_0060,
        0xf2f0_0000,
        0xd65f_03c0,
        0xd280_0020,
        0xf2f0_0000,
        0xd65f_03c0,
    ];
    for (index, instruction) in expected.iter().enumerate() {
        if u32_at(code, index * 4)? != *instruction {
            return Err(format!(
                "kernel instruction {index} differs from the verified template"
            ));
        }
    }
    Ok(())
}

fn verify_fabric(bytes: &[u8], manifest: &Manifest) -> Result<(), String> {
    if bytes.len() != manifest.fabric_bytes {
        return Err("fabric length differs from manifest".into());
    }
    for state in 0..manifest.state_count {
        let descriptor = slice(bytes, state * 16, 16, "state descriptor")?;
        let destination = usize::from(u16_at(descriptor, 0)?);
        let signal = usize::from(u16_at(descriptor, 2)?);
        let precondition = descriptor[4];
        let flags = descriptor[5];
        let postconditions = u64_at(descriptor, 8)?;
        let observed = &manifest.state_steps[state];
        if usize::from(observed.state) != state {
            return Err("manifest state observation order is invalid".into());
        }
        if descriptor[6] != 0 || descriptor[7] != 0 || flags > 1 {
            return Err("descriptor padding or flags are invalid".into());
        }
        if flags == 0 {
            if destination != 0 || signal != 0 || precondition != u8::MAX || postconditions != 0 {
                return Err("terminal descriptor carries executable data".into());
            }
            if observed.edge.is_some() {
                return Err("terminal descriptor disagrees with observation contract".into());
            }
            continue;
        }
        let observed_edge = observed
            .edge
            .as_ref()
            .ok_or("executable descriptor lacks an observation contract edge")?;
        if destination >= manifest.state_count
            || signal >= manifest.signal_count
            || (precondition != u8::MAX && usize::from(precondition) >= manifest.evidence_bits)
            || (manifest.evidence_bits < 64 && postconditions >> manifest.evidence_bits != 0)
        {
            return Err("descriptor references an out-of-bound identity".into());
        }
        let observed_postcondition_mask = observed_edge
            .postcondition_evidence
            .iter()
            .fold(0_u64, |mask, bit| mask | (1_u64 << bit));
        if usize::from(observed_edge.destination) != destination
            || usize::from(observed_edge.signal) != signal
            || observed_edge.precondition_evidence.unwrap_or(u8::MAX) != precondition
            || observed_postcondition_mask != postconditions
        {
            return Err("descriptor differs from the observation contract".into());
        }
        if precondition != u8::MAX
            && manifest.evidence[usize::from(precondition)].kind != "precondition"
        {
            return Err("descriptor precondition bit has the wrong obligation kind".into());
        }
        for bit in 0..manifest.evidence_bits {
            if postconditions & (1_u64 << bit) != 0
                && manifest.evidence[bit].kind != "postcondition"
            {
                return Err("descriptor postcondition bit has the wrong obligation kind".into());
            }
        }
    }
    Ok(())
}

fn verify_metadata(bytes: &[u8], manifest: &Manifest) -> Result<(), String> {
    let value: Value = serde_json::from_slice(bytes)
        .map_err(|error| format!("decode embedded metadata: {error}"))?;
    for (key, expected) in [
        ("target", manifest.target.as_str()),
        ("dispatch", manifest.dispatch.as_str()),
        ("fabric", manifest.fabric.as_str()),
        ("source_sha256", manifest.source_sha256.as_str()),
        ("scry_sha256", manifest.scry_sha256.as_str()),
        ("typed_ir_sha256", manifest.typed_ir_sha256.as_str()),
        ("emitter_sha256", manifest.emitter_sha256.as_str()),
        ("execution_ir_sha256", manifest.execution_ir_sha256.as_str()),
    ] {
        if value.get(key).and_then(Value::as_str) != Some(expected) {
            return Err(format!("embedded metadata {key} differs from manifest"));
        }
    }
    if value.get("fabric_section").and_then(Value::as_str) != Some("__TEXT,__const")
        || value.get("fabric_section_offset").and_then(Value::as_u64) != Some(0)
    {
        return Err("embedded fabric location is invalid".into());
    }
    Ok(())
}

fn slice<'a>(bytes: &'a [u8], offset: usize, size: usize, label: &str) -> Result<&'a [u8], String> {
    let end = offset
        .checked_add(size)
        .ok_or_else(|| format!("{label} overflows"))?;
    bytes
        .get(offset..end)
        .ok_or_else(|| format!("{label} exceeds bounds"))
}

fn u16_at(bytes: &[u8], offset: usize) -> Result<u16, String> {
    Ok(u16::from_le_bytes(
        slice(bytes, offset, 2, "u16")?.try_into().unwrap(),
    ))
}

fn u32_at(bytes: &[u8], offset: usize) -> Result<u32, String> {
    Ok(u32::from_le_bytes(
        slice(bytes, offset, 4, "u32")?.try_into().unwrap(),
    ))
}

fn usize_at(bytes: &[u8], offset: usize) -> Result<usize, String> {
    usize::try_from(u32_at(bytes, offset)?).map_err(|_| "u32 does not fit usize".into())
}

fn u64_at(bytes: &[u8], offset: usize) -> Result<u64, String> {
    Ok(u64::from_le_bytes(
        slice(bytes, offset, 8, "u64")?.try_into().unwrap(),
    ))
}

fn usize64_at(bytes: &[u8], offset: usize) -> Result<usize, String> {
    usize::try_from(u64_at(bytes, offset)?).map_err(|_| "u64 does not fit usize".into())
}

fn name_at(bytes: &[u8], offset: usize) -> Result<String, String> {
    let name = slice(bytes, offset, 16, "Mach-O name")?;
    let end = name
        .iter()
        .position(|byte| *byte == 0)
        .unwrap_or(name.len());
    std::str::from_utf8(&name[..end])
        .map(str::to_owned)
        .map_err(|_| "Mach-O name is not UTF-8".into())
}

fn string_at(bytes: &[u8], offset: usize) -> Result<&str, String> {
    let tail = bytes.get(offset..).ok_or("string offset exceeds table")?;
    let end = tail
        .iter()
        .position(|byte| *byte == 0)
        .ok_or("unterminated string")?;
    std::str::from_utf8(&tail[..end]).map_err(|_| "symbol name is not UTF-8".into())
}

fn is_digest(value: &str) -> bool {
    value.len() == 71
        && value.starts_with("sha256:")
        && value[7..]
            .bytes()
            .all(|byte| byte.is_ascii_hexdigit() && !byte.is_ascii_uppercase())
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}
