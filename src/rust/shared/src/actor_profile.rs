//! Actor Execution Profile v1 shared classifier and wire primitives.
//!
//! This module is consumed by both Engrave compatibility admission and the
//! qualified Rust transcript runner.  The independent Invoke implementation
//! consumes the same classifier file, not a copied target-specific field list.

use crate::ir::Actor;
use crate::Value;
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, BTreeSet};

pub const PROFILE_VERSION: u8 = 1;
pub const MAX_PROFILE_BYTES: usize = 2 * 1024 * 1024;
pub const CLASSIFIER_PREIMAGE: &[u8] =
    include_bytes!("../../../../profile/actor-execution-profile-v1.classifier");
pub const CLASSIFIER_SHA256_HEX: &str =
    "593194dc804fb547718b90ff1910a75d651df17b282c1e764a42ac67a893798f";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ClassifierContract {
    pub semantic: Vec<String>,
    pub nonsemantic: Vec<String>,
    pub refused: Vec<String>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Classification {
    Complete { classifier_identity: [u8; 32] },
    Refused { unsupported: Vec<&'static str> },
}

pub fn sha256(bytes: &[u8]) -> [u8; 32] {
    Sha256::digest(bytes).into()
}

pub fn classifier_identity() -> [u8; 32] {
    let digest = sha256(CLASSIFIER_PREIMAGE);
    debug_assert_eq!(hex(&digest), CLASSIFIER_SHA256_HEX);
    digest
}

pub fn contract() -> Result<ClassifierContract, &'static str> {
    let text = std::str::from_utf8(CLASSIFIER_PREIMAGE).map_err(|_| "classifier-utf8")?;
    if !text.ends_with('\n') || text.contains('\r') {
        return Err("classifier-canonical-bytes");
    }
    let mut lines = text.lines();
    if lines.next() != Some("actor-execution-profile-classifier-v1") {
        return Err("classifier-version");
    }
    let parse = |line: Option<&str>, head: &str| -> Result<Vec<String>, &'static str> {
        let line = line.ok_or("classifier-missing-line")?;
        let body = line.strip_prefix(head).ok_or("classifier-line-head")?;
        if body.is_empty() {
            return Err("classifier-empty-list");
        }
        let fields: Vec<String> = body.split(',').map(str::to_owned).collect();
        if fields.iter().any(|field| field.is_empty()) {
            return Err("classifier-empty-field");
        }
        let unique: BTreeSet<&str> = fields.iter().map(String::as_str).collect();
        if unique.len() != fields.len() {
            return Err("classifier-duplicate-field");
        }
        Ok(fields)
    };
    let semantic = parse(lines.next(), "semantic=")?;
    let nonsemantic = parse(lines.next(), "nonsemantic=")?;
    let refused = parse(lines.next(), "refused=")?;
    if lines.next().is_some() {
        return Err("classifier-surplus-line");
    }
    let all: BTreeSet<&str> = semantic
        .iter()
        .chain(&nonsemantic)
        .chain(&refused)
        .map(String::as_str)
        .collect();
    if all.len() != semantic.len() + nonsemantic.len() + refused.len() {
        return Err("classifier-cross-list-duplicate");
    }
    if hex(&classifier_identity()) != CLASSIFIER_SHA256_HEX {
        return Err("classifier-identity");
    }
    Ok(ClassifierContract {
        semantic,
        nonsemantic,
        refused,
    })
}

/// Profile-only raw typed-IR field admission.
///
/// This runs before the standard closed Actor parser so a hostile or replaced
/// Scry cannot make diagnostics depend on the first unknown field it emits.
/// It does not make unknown fields part of `Actor`; non-profile consumers keep
/// the existing fail-fast parser unchanged.
pub fn classify_raw_fields(value: &Value) -> Result<Vec<String>, &'static str> {
    let contract = contract()?;
    let mut root = value.list_iter().ok_or("actor-profile-raw-not-list")?;
    if root
        .next()
        .and_then(|head| head.as_symbol().or_else(|| head.as_name()))
        != Some("actor")
    {
        return Err("actor-profile-raw-head");
    }
    root.next().ok_or("actor-profile-raw-name")?;

    let mut populated = BTreeSet::new();
    let mut unknown = BTreeSet::new();
    for section in root {
        let Some(mut items) = section.list_iter() else {
            continue;
        };
        let Some(head) = items
            .next()
            .and_then(|item| item.as_symbol().or_else(|| item.as_name()))
        else {
            continue;
        };
        let body: Vec<&Value> = items.collect();
        let has_body = !body.is_empty();
        match head {
            "states" | "initial" | "events" | "compass" | "narrative" | "rune-source" | "rungs"
            | "postconditions" => {}
            "guards" if has_body => {
                populated.insert("guards");
            }
            "gates" if has_body => {
                populated.insert("gates");
            }
            "effects" if has_body => {
                populated.insert("effect_decls");
            }
            "permits" if has_body => {
                populated.insert("permits");
            }
            "criteria" if has_body => {
                populated.insert("criteria");
            }
            "conditions" if has_body => {
                populated.insert("conditions");
            }
            "relations" if has_body => {
                populated.insert("relations");
            }
            "ambient" if has_body => {
                populated.insert("ambient");
            }
            "guards" | "gates" | "effects" | "permits" | "criteria" | "conditions"
            | "relations" | "ambient" => {}
            "transitions" => {
                for transition in body {
                    let Some(mut clauses) = transition.list_iter() else {
                        continue;
                    };
                    if clauses
                        .next()
                        .and_then(|item| item.as_symbol().or_else(|| item.as_name()))
                        != Some("transition")
                    {
                        continue;
                    }
                    for clause in clauses {
                        let Some(mut fields) = clause.list_iter() else {
                            continue;
                        };
                        let Some(field) = fields
                            .next()
                            .and_then(|item| item.as_symbol().or_else(|| item.as_name()))
                        else {
                            continue;
                        };
                        match field {
                            "from" | "to" | "on" | "precondition" | "invoke" => {}
                            "when" => {
                                populated.insert("transitions.guard");
                            }
                            "do" => {
                                populated.insert("transitions.effects");
                            }
                            other => {
                                unknown.insert(other.to_owned());
                            }
                        }
                    }
                }
            }
            other => {
                unknown.insert(other.to_owned());
            }
        }
    }

    let mut unsupported = Vec::new();
    for field in &contract.refused {
        if field == "unknown" {
            unsupported.extend(unknown.iter().map(|field| format!("unknown:{field}")));
        } else if populated.contains(field.as_str()) {
            unsupported.push(field.clone());
        }
    }
    Ok(unsupported)
}

/// Classify an Actor before transcript parsing or target rendering.
///
/// The checks intentionally follow the exact `refused=` order in the shared
/// contract.  The final rung check is structural totality for an admitted
/// semantic field, not a target-specific default.
pub fn classify(actor: &Actor) -> Classification {
    if contract().is_err() {
        return Classification::Refused {
            unsupported: vec!["profile-classifier"],
        };
    }
    let mut unsupported = Vec::new();
    if actor
        .transitions
        .iter()
        .any(|transition| transition.guard.is_some())
    {
        unsupported.push("transitions.guard");
    }
    if !actor.guards.is_empty() {
        unsupported.push("guards");
    }
    if actor
        .transitions
        .iter()
        .any(|transition| !transition.effects.is_empty())
    {
        unsupported.push("transitions.effects");
    }
    if !actor.effect_decls.is_empty() {
        unsupported.push("effect_decls");
    }
    if !actor.permits.is_empty() {
        unsupported.push("permits");
    }
    if !actor.gates.is_empty() {
        unsupported.push("gates");
    }
    if !actor.criteria.is_empty() {
        unsupported.push("criteria");
    }
    if !actor.conditions.is_empty() {
        unsupported.push("conditions");
    }
    if !actor.relations.is_empty() {
        unsupported.push("relations");
    }
    if actor.ambient.is_some() {
        unsupported.push("ambient");
    }

    let mut rung_counts: BTreeMap<&str, usize> = BTreeMap::new();
    let state_set: BTreeSet<&str> = actor.states.iter().map(String::as_str).collect();
    let mut rung_invalid = false;
    for (state, rung) in &actor.rungs {
        if !state_set.contains(state.as_str()) || !matches!(rung.as_str(), "compelled" | "choose") {
            rung_invalid = true;
        }
        let count = rung_counts.entry(state.as_str()).or_default();
        *count = count.saturating_add(1);
        if *count != 1 {
            rung_invalid = true;
        }
    }
    for state in &actor.states {
        let outgoing = actor
            .transitions
            .iter()
            .any(|transition| transition.from_state == *state);
        let count = rung_counts.get(state.as_str()).copied().unwrap_or(0);
        if (outgoing && count != 1) || (!outgoing && count != 0) {
            rung_invalid = true;
        }
    }
    if rung_invalid {
        unsupported.push("rung-totality");
    }

    if unsupported.is_empty() {
        Classification::Complete {
            classifier_identity: classifier_identity(),
        }
    } else {
        Classification::Refused { unsupported }
    }
}

pub fn hex(bytes: &[u8]) -> String {
    const DIGITS: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for byte in bytes {
        out.push(DIGITS[(byte >> 4) as usize] as char);
        out.push(DIGITS[(byte & 0x0f) as usize] as char);
    }
    out
}

pub fn parse_prefixed_digest(value: &str) -> Option<[u8; 32]> {
    let encoded = value.strip_prefix("sha256:")?;
    if encoded.len() != 64 {
        return None;
    }
    let mut digest = [0_u8; 32];
    for (index, pair) in encoded.as_bytes().chunks_exact(2).enumerate() {
        let nibble = |byte: u8| match byte {
            b'0'..=b'9' => Some(byte - b'0'),
            b'a'..=b'f' => Some(byte - b'a' + 10),
            _ => None,
        };
        digest[index] = (nibble(pair[0])? << 4) | nibble(pair[1])?;
    }
    Some(digest)
}

pub type Digest32 = [u8; 32];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ObligationKind {
    Precondition,
    Postcondition,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ObligationDescriptor {
    pub machine: String,
    pub from: String,
    pub to: String,
    pub signal: String,
    pub kind: ObligationKind,
    pub expression: String,
    pub digest: Digest32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InvocationDescriptor {
    pub machine: String,
    pub from: String,
    pub to: String,
    pub signal: String,
    pub child: String,
    pub digest: Digest32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Candidate {
    pub authored_edge_ordinal: u32,
    pub from_state: String,
    pub to_state: String,
    pub emitted_signal: String,
    pub digest: Digest32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InvocationVerdict {
    Succeeded,
    Refused,
    Unknown,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Choice {
    Declined,
    Selected(u32),
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Exchange {
    Evaluate {
        ordinal: u32,
        descriptor: ObligationDescriptor,
        answer: bool,
    },
    SettleInvocation {
        ordinal: u32,
        descriptor: InvocationDescriptor,
        verdict: InvocationVerdict,
    },
    Choose {
        ordinal: u32,
        current_state: String,
        candidates: Vec<Candidate>,
        candidate_set_digest: Digest32,
        choice: Choice,
    },
}

impl Exchange {
    pub fn ordinal(&self) -> u32 {
        match self {
            Exchange::Evaluate { ordinal, .. }
            | Exchange::SettleInvocation { ordinal, .. }
            | Exchange::Choose { ordinal, .. } => *ordinal,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Transcript {
    pub classifier_identity: Digest32,
    pub source_sha256: Digest32,
    pub typed_ir_sha256: Digest32,
    pub current_state: String,
    pub exchanges: Vec<Exchange>,
    pub exact_bytes: Vec<u8>,
    pub digest: Digest32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum TranscriptFaultTag {
    MissingExchange = 0,
    SurplusExchange = 1,
    DuplicateOrdinal = 2,
    ReorderedOrdinal = 3,
    StaleIdentity = 4,
    MalformedCodec = 5,
    TruncatedCodec = 6,
    TrailingBytes = 7,
    BoundExceeded = 8,
    LineageMismatch = 9,
    DescriptorMismatch = 10,
    CandidateSetMismatch = 11,
    ResponseKindMismatch = 12,
    CounterOverflow = 13,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TranscriptFault {
    pub tag: TranscriptFaultTag,
    pub exchange_ordinal: u32,
    pub expected: Option<Digest32>,
    pub actual: Option<Digest32>,
}

impl TranscriptFault {
    pub fn unavailable(tag: TranscriptFaultTag) -> Self {
        Self {
            tag,
            exchange_ordinal: u32::MAX,
            expected: None,
            actual: None,
        }
    }

    pub fn at(tag: TranscriptFaultTag, ordinal: u32) -> Self {
        Self {
            tag,
            exchange_ordinal: ordinal,
            expected: None,
            actual: None,
        }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Counters {
    pub inspected_edges: u64,
    pub evaluated_obligations: u64,
    pub child_lookups: u64,
    pub eligible_candidates: u64,
    pub chooser_calls: u64,
    pub consumed_exchanges: u64,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum MachineRefusal {
    NoEligibleTransition,
    PreconditionDenied(Digest32),
    InvokedMachineRefused(Digest32),
    InvokedMachineUnknown(Digest32),
    PostconditionDenied(Digest32),
    CompelledCardinality(u64),
    ChoiceDeclined,
    ChoiceOutOfRange { selected: u64, eligible: u64 },
    InvalidGeneratedEdge,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SemanticOutcome {
    Advanced {
        final_state: String,
        emitted_signal: String,
    },
    MachineRefused(MachineRefusal),
    TranscriptRefused(TranscriptFault),
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ResultRecord {
    pub classifier_identity: Digest32,
    pub source_sha256: Digest32,
    pub typed_ir_sha256: Digest32,
    pub transcript_digest: Digest32,
    pub initial_state: String,
    pub counters: Counters,
    pub outcome: SemanticOutcome,
}

fn framed_digest(label: &str, fields: &[&[u8]]) -> Digest32 {
    let mut hasher = Sha256::new();
    let mut frame = |bytes: &[u8]| {
        hasher.update((bytes.len() as u64).to_be_bytes());
        hasher.update(bytes);
    };
    frame(label.as_bytes());
    for field in fields {
        frame(field);
    }
    hasher.finalize().into()
}

pub fn obligation_digest(
    machine: &str,
    from: &str,
    to: &str,
    signal: &str,
    kind: ObligationKind,
    expression: &str,
) -> Digest32 {
    let kind = match kind {
        ObligationKind::Precondition => b"precondition".as_slice(),
        ObligationKind::Postcondition => b"postcondition".as_slice(),
    };
    let mut hasher = Sha256::new();
    for field in [
        machine.as_bytes(),
        from.as_bytes(),
        to.as_bytes(),
        signal.as_bytes(),
        kind,
        expression.as_bytes(),
    ] {
        hasher.update((field.len() as u64).to_be_bytes());
        hasher.update(field);
    }
    hasher.finalize().into()
}

pub fn invocation_digest(
    machine: &str,
    from: &str,
    to: &str,
    signal: &str,
    child: &str,
) -> Digest32 {
    let mut hasher = Sha256::new();
    for field in [
        machine.as_bytes(),
        from.as_bytes(),
        to.as_bytes(),
        signal.as_bytes(),
        b"invoke".as_slice(),
        child.as_bytes(),
    ] {
        hasher.update((field.len() as u64).to_be_bytes());
        hasher.update(field);
    }
    hasher.finalize().into()
}

pub fn candidate_digest(
    classifier: &Digest32,
    source: &Digest32,
    typed_ir: &Digest32,
    ordinal: u32,
    from: &str,
    to: &str,
    signal: &str,
) -> Digest32 {
    framed_digest(
        "actor-candidate-v1",
        &[
            classifier,
            source,
            typed_ir,
            &ordinal.to_be_bytes(),
            from.as_bytes(),
            to.as_bytes(),
            signal.as_bytes(),
        ],
    )
}

pub fn encode_candidate(candidate: &Candidate) -> Vec<u8> {
    let mut out = Vec::new();
    put_u32(&mut out, candidate.authored_edge_ordinal);
    put_text(&mut out, &candidate.from_state);
    put_text(&mut out, &candidate.to_state);
    put_text(&mut out, &candidate.emitted_signal);
    out.extend_from_slice(&candidate.digest);
    out
}

pub fn candidate_set_digest(
    classifier: &Digest32,
    source: &Digest32,
    typed_ir: &Digest32,
    current_state: &str,
    candidates: &[Candidate],
) -> Digest32 {
    let encoded: Vec<Vec<u8>> = candidates.iter().map(encode_candidate).collect();
    let mut fields: Vec<&[u8]> = vec![classifier, source, typed_ir, current_state.as_bytes()];
    fields.extend(encoded.iter().map(Vec::as_slice));
    framed_digest("actor-candidate-set-v1", &fields)
}

pub fn transcript_digest(bytes: &[u8]) -> Digest32 {
    framed_digest("actor-transcript-v1", &[bytes])
}

pub fn result_digest(bytes: &[u8]) -> Digest32 {
    framed_digest("actor-result-v1", &[bytes])
}

fn put_u32(out: &mut Vec<u8>, value: u32) {
    out.extend_from_slice(&value.to_be_bytes());
}
fn put_u64(out: &mut Vec<u8>, value: u64) {
    out.extend_from_slice(&value.to_be_bytes());
}
fn put_text(out: &mut Vec<u8>, value: &str) {
    put_u32(
        out,
        u32::try_from(value.len()).expect("profile text length admitted before encode"),
    );
    out.extend_from_slice(value.as_bytes());
}

fn put_obligation(out: &mut Vec<u8>, descriptor: &ObligationDescriptor) {
    put_text(out, &descriptor.machine);
    put_text(out, &descriptor.from);
    put_text(out, &descriptor.to);
    put_text(out, &descriptor.signal);
    put_text(
        out,
        match descriptor.kind {
            ObligationKind::Precondition => "precondition",
            ObligationKind::Postcondition => "postcondition",
        },
    );
    put_text(out, &descriptor.expression);
    out.extend_from_slice(&descriptor.digest);
}

fn put_invocation(out: &mut Vec<u8>, descriptor: &InvocationDescriptor) {
    put_text(out, &descriptor.machine);
    put_text(out, &descriptor.from);
    put_text(out, &descriptor.to);
    put_text(out, &descriptor.signal);
    put_text(out, &descriptor.child);
    out.extend_from_slice(&descriptor.digest);
}

pub fn encode_transcript(transcript: &Transcript) -> Result<Vec<u8>, TranscriptFault> {
    let mut out = Vec::new();
    out.extend_from_slice(b"RAET");
    out.push(PROFILE_VERSION);
    out.extend_from_slice(&transcript.classifier_identity);
    out.extend_from_slice(&transcript.source_sha256);
    out.extend_from_slice(&transcript.typed_ir_sha256);
    put_text(&mut out, &transcript.current_state);
    put_u32(
        &mut out,
        u32::try_from(transcript.exchanges.len())
            .map_err(|_| TranscriptFault::unavailable(TranscriptFaultTag::BoundExceeded))?,
    );
    for exchange in &transcript.exchanges {
        put_u32(&mut out, exchange.ordinal());
        match exchange {
            Exchange::Evaluate {
                descriptor, answer, ..
            } => {
                out.push(0);
                put_obligation(&mut out, descriptor);
                out.push(u8::from(*answer));
            }
            Exchange::SettleInvocation {
                descriptor,
                verdict,
                ..
            } => {
                out.push(1);
                put_invocation(&mut out, descriptor);
                out.push(match verdict {
                    InvocationVerdict::Succeeded => 0,
                    InvocationVerdict::Refused => 1,
                    InvocationVerdict::Unknown => 2,
                });
            }
            Exchange::Choose {
                current_state,
                candidates,
                candidate_set_digest,
                choice,
                ..
            } => {
                out.push(2);
                put_text(&mut out, current_state);
                put_u32(
                    &mut out,
                    u32::try_from(candidates.len()).map_err(|_| {
                        TranscriptFault::unavailable(TranscriptFaultTag::BoundExceeded)
                    })?,
                );
                for candidate in candidates {
                    out.extend_from_slice(&encode_candidate(candidate));
                }
                out.extend_from_slice(candidate_set_digest);
                match choice {
                    Choice::Declined => out.push(0),
                    Choice::Selected(index) => {
                        out.push(1);
                        put_u32(&mut out, *index);
                    }
                }
            }
        }
    }
    if out.len() > MAX_PROFILE_BYTES {
        return Err(TranscriptFault::unavailable(
            TranscriptFaultTag::BoundExceeded,
        ));
    }
    Ok(out)
}

struct Decoder<'a> {
    bytes: &'a [u8],
    pos: usize,
    exchange_ordinal: Option<u32>,
}

impl<'a> Decoder<'a> {
    fn new(bytes: &'a [u8]) -> Self {
        Self {
            bytes,
            pos: 0,
            exchange_ordinal: None,
        }
    }
    fn fault(&self, tag: TranscriptFaultTag) -> TranscriptFault {
        self.exchange_ordinal.map_or_else(
            || TranscriptFault::unavailable(tag),
            |ordinal| TranscriptFault::at(tag, ordinal),
        )
    }
    fn remaining(&self) -> usize {
        self.bytes.len().saturating_sub(self.pos)
    }
    fn take(&mut self, count: usize) -> Result<&'a [u8], TranscriptFault> {
        let end = self
            .pos
            .checked_add(count)
            .ok_or_else(|| self.fault(TranscriptFaultTag::CounterOverflow))?;
        if end > self.bytes.len() {
            return Err(self.fault(TranscriptFaultTag::TruncatedCodec));
        }
        let out = &self.bytes[self.pos..end];
        self.pos = end;
        Ok(out)
    }
    fn u8(&mut self) -> Result<u8, TranscriptFault> {
        Ok(self.take(1)?[0])
    }
    fn u32(&mut self) -> Result<u32, TranscriptFault> {
        Ok(u32::from_be_bytes(
            self.take(4)?.try_into().expect("exact four-byte slice"),
        ))
    }
    fn digest(&mut self) -> Result<Digest32, TranscriptFault> {
        Ok(self.take(32)?.try_into().expect("exact digest slice"))
    }
    fn text(&mut self) -> Result<String, TranscriptFault> {
        let len = usize::try_from(self.u32()?)
            .map_err(|_| TranscriptFault::unavailable(TranscriptFaultTag::BoundExceeded))?;
        if len > MAX_PROFILE_BYTES || len > self.remaining() {
            return Err(self.fault(if len > MAX_PROFILE_BYTES {
                TranscriptFaultTag::BoundExceeded
            } else {
                TranscriptFaultTag::TruncatedCodec
            }));
        }
        let bytes = self.take(len)?;
        let text = std::str::from_utf8(bytes)
            .map_err(|_| self.fault(TranscriptFaultTag::MalformedCodec))?;
        Ok(text.to_owned())
    }
}

fn decode_obligation(
    decoder: &mut Decoder<'_>,
    exchange_ordinal: u32,
) -> Result<ObligationDescriptor, TranscriptFault> {
    let machine = decoder.text()?;
    let from = decoder.text()?;
    let to = decoder.text()?;
    let signal = decoder.text()?;
    let kind = match decoder.text()?.as_str() {
        "precondition" => ObligationKind::Precondition,
        "postcondition" => ObligationKind::Postcondition,
        _ => {
            return Err(TranscriptFault::at(
                TranscriptFaultTag::MalformedCodec,
                exchange_ordinal,
            ))
        }
    };
    let expression = decoder.text()?;
    let digest = decoder.digest()?;
    let actual = obligation_digest(&machine, &from, &to, &signal, kind, &expression);
    if actual != digest {
        return Err(TranscriptFault {
            tag: TranscriptFaultTag::DescriptorMismatch,
            exchange_ordinal,
            expected: Some(actual),
            actual: Some(digest),
        });
    }
    Ok(ObligationDescriptor {
        machine,
        from,
        to,
        signal,
        kind,
        expression,
        digest,
    })
}

fn decode_invocation(
    decoder: &mut Decoder<'_>,
    exchange_ordinal: u32,
) -> Result<InvocationDescriptor, TranscriptFault> {
    let machine = decoder.text()?;
    let from = decoder.text()?;
    let to = decoder.text()?;
    let signal = decoder.text()?;
    let child = decoder.text()?;
    let digest = decoder.digest()?;
    let actual = invocation_digest(&machine, &from, &to, &signal, &child);
    if actual != digest {
        return Err(TranscriptFault {
            tag: TranscriptFaultTag::DescriptorMismatch,
            exchange_ordinal,
            expected: Some(actual),
            actual: Some(digest),
        });
    }
    Ok(InvocationDescriptor {
        machine,
        from,
        to,
        signal,
        child,
        digest,
    })
}

fn decode_candidate(
    decoder: &mut Decoder<'_>,
    classifier: &Digest32,
    source: &Digest32,
    typed_ir: &Digest32,
    exchange_ordinal: u32,
) -> Result<Candidate, TranscriptFault> {
    let authored_edge_ordinal = decoder.u32()?;
    let from_state = decoder.text()?;
    let to_state = decoder.text()?;
    let emitted_signal = decoder.text()?;
    let digest = decoder.digest()?;
    let actual = candidate_digest(
        classifier,
        source,
        typed_ir,
        authored_edge_ordinal,
        &from_state,
        &to_state,
        &emitted_signal,
    );
    if actual != digest {
        return Err(TranscriptFault {
            tag: TranscriptFaultTag::CandidateSetMismatch,
            exchange_ordinal,
            expected: Some(actual),
            actual: Some(digest),
        });
    }
    Ok(Candidate {
        authored_edge_ordinal,
        from_state,
        to_state,
        emitted_signal,
        digest,
    })
}

pub fn decode_transcript(bytes: &[u8]) -> Result<Transcript, TranscriptFault> {
    if bytes.len() > MAX_PROFILE_BYTES {
        return Err(TranscriptFault::unavailable(
            TranscriptFaultTag::BoundExceeded,
        ));
    }
    let mut decoder = Decoder::new(bytes);
    if decoder.take(4)? != b"RAET" || decoder.u8()? != PROFILE_VERSION {
        return Err(TranscriptFault::unavailable(
            TranscriptFaultTag::MalformedCodec,
        ));
    }
    let classifier_identity = decoder.digest()?;
    let source_sha256 = decoder.digest()?;
    let typed_ir_sha256 = decoder.digest()?;
    let current_state = decoder.text()?;
    let count = usize::try_from(decoder.u32()?)
        .map_err(|_| TranscriptFault::unavailable(TranscriptFaultTag::BoundExceeded))?;
    if count > decoder.remaining() / 5 {
        return Err(TranscriptFault::unavailable(
            TranscriptFaultTag::BoundExceeded,
        ));
    }
    let mut exchanges = Vec::new();
    exchanges
        .try_reserve(count)
        .map_err(|_| TranscriptFault::unavailable(TranscriptFaultTag::BoundExceeded))?;
    for expected_ordinal in 0..count {
        decoder.exchange_ordinal = None;
        let ordinal = decoder.u32()?;
        decoder.exchange_ordinal = Some(ordinal);
        if ordinal != expected_ordinal as u32 {
            let tag = if ordinal < expected_ordinal as u32 {
                TranscriptFaultTag::DuplicateOrdinal
            } else {
                TranscriptFaultTag::ReorderedOrdinal
            };
            return Err(TranscriptFault::at(tag, ordinal));
        }
        let kind = decoder.u8()?;
        let exchange = match kind {
            0 => {
                let descriptor = decode_obligation(&mut decoder, ordinal)?;
                let answer = match decoder.u8()? {
                    0 => false,
                    1 => true,
                    _ => {
                        return Err(TranscriptFault::at(
                            TranscriptFaultTag::MalformedCodec,
                            ordinal,
                        ))
                    }
                };
                Exchange::Evaluate {
                    ordinal,
                    descriptor,
                    answer,
                }
            }
            1 => {
                let descriptor = decode_invocation(&mut decoder, ordinal)?;
                let verdict = match decoder.u8()? {
                    0 => InvocationVerdict::Succeeded,
                    1 => InvocationVerdict::Refused,
                    2 => InvocationVerdict::Unknown,
                    _ => {
                        return Err(TranscriptFault::at(
                            TranscriptFaultTag::MalformedCodec,
                            ordinal,
                        ))
                    }
                };
                Exchange::SettleInvocation {
                    ordinal,
                    descriptor,
                    verdict,
                }
            }
            2 => {
                let state = decoder.text()?;
                let candidate_count = usize::try_from(decoder.u32()?)
                    .map_err(|_| TranscriptFault::at(TranscriptFaultTag::BoundExceeded, ordinal))?;
                if candidate_count > decoder.remaining() / 48 {
                    return Err(TranscriptFault::at(
                        TranscriptFaultTag::BoundExceeded,
                        ordinal,
                    ));
                }
                let mut candidates = Vec::new();
                candidates
                    .try_reserve(candidate_count)
                    .map_err(|_| TranscriptFault::at(TranscriptFaultTag::BoundExceeded, ordinal))?;
                for _ in 0..candidate_count {
                    candidates.push(decode_candidate(
                        &mut decoder,
                        &classifier_identity,
                        &source_sha256,
                        &typed_ir_sha256,
                        ordinal,
                    )?);
                }
                let candidate_set = decoder.digest()?;
                let actual = candidate_set_digest(
                    &classifier_identity,
                    &source_sha256,
                    &typed_ir_sha256,
                    &state,
                    &candidates,
                );
                if actual != candidate_set {
                    return Err(TranscriptFault {
                        tag: TranscriptFaultTag::CandidateSetMismatch,
                        exchange_ordinal: ordinal,
                        expected: Some(actual),
                        actual: Some(candidate_set),
                    });
                }
                let choice = match decoder.u8()? {
                    0 => Choice::Declined,
                    1 => Choice::Selected(decoder.u32()?),
                    _ => {
                        return Err(TranscriptFault::at(
                            TranscriptFaultTag::MalformedCodec,
                            ordinal,
                        ))
                    }
                };
                Exchange::Choose {
                    ordinal,
                    current_state: state,
                    candidates,
                    candidate_set_digest: candidate_set,
                    choice,
                }
            }
            _ => {
                return Err(TranscriptFault::at(
                    TranscriptFaultTag::ResponseKindMismatch,
                    ordinal,
                ))
            }
        };
        exchanges.push(exchange);
    }
    decoder.exchange_ordinal = None;
    if decoder.remaining() != 0 {
        return Err(TranscriptFault::unavailable(
            TranscriptFaultTag::TrailingBytes,
        ));
    }
    Ok(Transcript {
        classifier_identity,
        source_sha256,
        typed_ir_sha256,
        current_state,
        exchanges,
        exact_bytes: bytes.to_vec(),
        digest: transcript_digest(bytes),
    })
}

pub fn encode_result(result: &ResultRecord) -> Result<Vec<u8>, TranscriptFault> {
    let mut out = Vec::new();
    out.extend_from_slice(b"RAER");
    out.push(PROFILE_VERSION);
    out.extend_from_slice(&result.classifier_identity);
    out.extend_from_slice(&result.source_sha256);
    out.extend_from_slice(&result.typed_ir_sha256);
    out.extend_from_slice(&result.transcript_digest);
    put_text(&mut out, &result.initial_state);
    for value in [
        result.counters.inspected_edges,
        result.counters.evaluated_obligations,
        result.counters.child_lookups,
        result.counters.eligible_candidates,
        result.counters.chooser_calls,
        result.counters.consumed_exchanges,
    ] {
        put_u64(&mut out, value);
    }
    match &result.outcome {
        SemanticOutcome::Advanced {
            final_state,
            emitted_signal,
        } => {
            out.push(0);
            put_text(&mut out, final_state);
            put_text(&mut out, emitted_signal);
        }
        SemanticOutcome::MachineRefused(refusal) => {
            out.push(1);
            match refusal {
                MachineRefusal::NoEligibleTransition => out.push(0),
                MachineRefusal::PreconditionDenied(digest) => {
                    out.push(1);
                    out.extend_from_slice(digest);
                }
                MachineRefusal::InvokedMachineRefused(digest) => {
                    out.push(2);
                    out.extend_from_slice(digest);
                }
                MachineRefusal::InvokedMachineUnknown(digest) => {
                    out.push(3);
                    out.extend_from_slice(digest);
                }
                MachineRefusal::PostconditionDenied(digest) => {
                    out.push(4);
                    out.extend_from_slice(digest);
                }
                MachineRefusal::CompelledCardinality(eligible) => {
                    out.push(5);
                    put_u64(&mut out, *eligible);
                }
                MachineRefusal::ChoiceDeclined => out.push(6),
                MachineRefusal::ChoiceOutOfRange { selected, eligible } => {
                    out.push(7);
                    put_u64(&mut out, *selected);
                    put_u64(&mut out, *eligible);
                }
                MachineRefusal::InvalidGeneratedEdge => out.push(8),
            }
        }
        SemanticOutcome::TranscriptRefused(fault) => {
            out.push(2);
            out.push(fault.tag as u8);
            put_u32(&mut out, fault.exchange_ordinal);
            match fault.expected {
                None => out.push(0),
                Some(digest) => {
                    out.push(1);
                    out.extend_from_slice(&digest);
                }
            }
            match fault.actual {
                None => out.push(0),
                Some(digest) => {
                    out.push(1);
                    out.extend_from_slice(&digest);
                }
            }
        }
    }
    if out.len() > MAX_PROFILE_BYTES {
        return Err(TranscriptFault::unavailable(
            TranscriptFaultTag::BoundExceeded,
        ));
    }
    Ok(out)
}

/// Sticky, effect-free adapter from an exact RAET transcript to the raw
/// evaluator and chooser ports used by an Engraved controller.
#[derive(Clone, Debug)]
pub struct TranscriptReplay {
    transcript: Transcript,
    cursor: usize,
    fault: Option<TranscriptFault>,
    consumed_exchanges: u64,
    evaluated_obligations: u64,
    child_lookups: u64,
    chooser_calls: u64,
}

impl TranscriptReplay {
    pub fn bind(
        transcript: Transcript,
        classifier: Digest32,
        source: Digest32,
        typed_ir: Digest32,
        current_state: &str,
    ) -> Self {
        let mut replay = Self {
            transcript,
            cursor: 0,
            fault: None,
            consumed_exchanges: 0,
            evaluated_obligations: 0,
            child_lookups: 0,
            chooser_calls: 0,
        };
        if replay.transcript.classifier_identity != classifier {
            replay.set_fault(TranscriptFault {
                tag: TranscriptFaultTag::StaleIdentity,
                exchange_ordinal: u32::MAX,
                expected: Some(classifier),
                actual: Some(replay.transcript.classifier_identity),
            });
        } else if replay.transcript.source_sha256 != source {
            replay.set_fault(TranscriptFault {
                tag: TranscriptFaultTag::LineageMismatch,
                exchange_ordinal: u32::MAX,
                expected: Some(source),
                actual: Some(replay.transcript.source_sha256),
            });
        } else if replay.transcript.typed_ir_sha256 != typed_ir {
            replay.set_fault(TranscriptFault {
                tag: TranscriptFaultTag::LineageMismatch,
                exchange_ordinal: u32::MAX,
                expected: Some(typed_ir),
                actual: Some(replay.transcript.typed_ir_sha256),
            });
        } else if replay.transcript.current_state != current_state {
            replay.set_fault(TranscriptFault::unavailable(
                TranscriptFaultTag::LineageMismatch,
            ));
        }
        replay
    }

    fn set_fault(&mut self, fault: TranscriptFault) {
        if self.fault.is_none() {
            self.fault = Some(fault);
        }
    }

    fn ordinal(&self) -> u32 {
        u32::try_from(self.cursor).unwrap_or(u32::MAX)
    }

    fn consume(&mut self) {
        let next_cursor = self.cursor.checked_add(1);
        let next_count = self.consumed_exchanges.checked_add(1);
        match (next_cursor, next_count) {
            (Some(cursor), Some(count)) => {
                self.cursor = cursor;
                self.consumed_exchanges = count;
            }
            _ => self.set_fault(TranscriptFault::at(
                TranscriptFaultTag::CounterOverflow,
                self.ordinal(),
            )),
        }
    }

    fn increment(counter: &mut u64) -> bool {
        if let Some(next) = counter.checked_add(1) {
            *counter = next;
            true
        } else {
            false
        }
    }

    pub fn evaluate(&mut self, expected: &ObligationDescriptor) -> bool {
        if !Self::increment(&mut self.evaluated_obligations) {
            self.set_fault(TranscriptFault::at(
                TranscriptFaultTag::CounterOverflow,
                self.ordinal(),
            ));
        }
        if self.fault.is_some() {
            return false;
        }
        let ordinal = self.ordinal();
        let Some(exchange) = self.transcript.exchanges.get(self.cursor).cloned() else {
            self.set_fault(TranscriptFault::at(
                TranscriptFaultTag::MissingExchange,
                ordinal,
            ));
            return false;
        };
        match exchange {
            Exchange::Evaluate {
                ordinal: actual,
                descriptor,
                answer,
            } if actual == ordinal && descriptor == *expected => {
                self.consume();
                answer
            }
            Exchange::Evaluate {
                ordinal: actual,
                descriptor,
                ..
            } if actual == ordinal => {
                self.set_fault(TranscriptFault {
                    tag: TranscriptFaultTag::DescriptorMismatch,
                    exchange_ordinal: ordinal,
                    expected: Some(expected.digest),
                    actual: Some(descriptor.digest),
                });
                false
            }
            Exchange::Evaluate {
                ordinal: actual, ..
            } => {
                self.set_fault(TranscriptFault::at(
                    if actual < ordinal {
                        TranscriptFaultTag::DuplicateOrdinal
                    } else {
                        TranscriptFaultTag::ReorderedOrdinal
                    },
                    actual,
                ));
                false
            }
            _ => {
                self.set_fault(TranscriptFault::at(
                    TranscriptFaultTag::ResponseKindMismatch,
                    ordinal,
                ));
                false
            }
        }
    }

    pub fn settle_invocation(&mut self, expected: &InvocationDescriptor) -> InvocationVerdict {
        if !Self::increment(&mut self.child_lookups) {
            self.set_fault(TranscriptFault::at(
                TranscriptFaultTag::CounterOverflow,
                self.ordinal(),
            ));
        }
        if self.fault.is_some() {
            return InvocationVerdict::Unknown;
        }
        let ordinal = self.ordinal();
        let Some(exchange) = self.transcript.exchanges.get(self.cursor).cloned() else {
            self.set_fault(TranscriptFault::at(
                TranscriptFaultTag::MissingExchange,
                ordinal,
            ));
            return InvocationVerdict::Unknown;
        };
        match exchange {
            Exchange::SettleInvocation {
                ordinal: actual,
                descriptor,
                verdict,
            } if actual == ordinal && descriptor == *expected => {
                self.consume();
                verdict
            }
            Exchange::SettleInvocation {
                ordinal: actual,
                descriptor,
                ..
            } if actual == ordinal => {
                self.set_fault(TranscriptFault {
                    tag: TranscriptFaultTag::DescriptorMismatch,
                    exchange_ordinal: ordinal,
                    expected: Some(expected.digest),
                    actual: Some(descriptor.digest),
                });
                InvocationVerdict::Unknown
            }
            Exchange::SettleInvocation {
                ordinal: actual, ..
            } => {
                self.set_fault(TranscriptFault::at(
                    if actual < ordinal {
                        TranscriptFaultTag::DuplicateOrdinal
                    } else {
                        TranscriptFaultTag::ReorderedOrdinal
                    },
                    actual,
                ));
                InvocationVerdict::Unknown
            }
            _ => {
                self.set_fault(TranscriptFault::at(
                    TranscriptFaultTag::ResponseKindMismatch,
                    ordinal,
                ));
                InvocationVerdict::Unknown
            }
        }
    }

    pub fn choose(&mut self, current_state: &str, candidates: &[Candidate]) -> Option<usize> {
        if !Self::increment(&mut self.chooser_calls) {
            self.set_fault(TranscriptFault::at(
                TranscriptFaultTag::CounterOverflow,
                self.ordinal(),
            ));
        }
        if self.fault.is_some() {
            return None;
        }
        let ordinal = self.ordinal();
        let expected_set = candidate_set_digest(
            &self.transcript.classifier_identity,
            &self.transcript.source_sha256,
            &self.transcript.typed_ir_sha256,
            current_state,
            candidates,
        );
        let Some(exchange) = self.transcript.exchanges.get(self.cursor).cloned() else {
            self.set_fault(TranscriptFault::at(
                TranscriptFaultTag::MissingExchange,
                ordinal,
            ));
            return None;
        };
        match exchange {
            Exchange::Choose {
                ordinal: actual,
                current_state: actual_state,
                candidates: actual_candidates,
                candidate_set_digest: actual_set,
                choice,
            } if actual == ordinal
                && actual_state == current_state
                && actual_candidates == candidates
                && actual_set == expected_set =>
            {
                self.consume();
                match choice {
                    Choice::Declined => None,
                    Choice::Selected(index) => usize::try_from(index).ok(),
                }
            }
            Exchange::Choose {
                ordinal: actual,
                candidate_set_digest: actual_set,
                ..
            } if actual == ordinal => {
                self.set_fault(TranscriptFault {
                    tag: TranscriptFaultTag::CandidateSetMismatch,
                    exchange_ordinal: ordinal,
                    expected: Some(expected_set),
                    actual: Some(actual_set),
                });
                None
            }
            Exchange::Choose {
                ordinal: actual, ..
            } => {
                self.set_fault(TranscriptFault::at(
                    if actual < ordinal {
                        TranscriptFaultTag::DuplicateOrdinal
                    } else {
                        TranscriptFaultTag::ReorderedOrdinal
                    },
                    actual,
                ));
                None
            }
            _ => {
                self.set_fault(TranscriptFault::at(
                    TranscriptFaultTag::ResponseKindMismatch,
                    ordinal,
                ));
                None
            }
        }
    }

    pub fn finish(mut self) -> Result<u64, TranscriptFault> {
        if let Some(fault) = self.fault {
            return Err(fault);
        }
        if self.cursor != self.transcript.exchanges.len() {
            self.set_fault(TranscriptFault::at(
                TranscriptFaultTag::SurplusExchange,
                self.ordinal(),
            ));
            return Err(self.fault.expect("surplus exchange sets sticky fault"));
        }
        Ok(self.consumed_exchanges)
    }

    pub fn first_fault(&self) -> Option<&TranscriptFault> {
        self.fault.as_ref()
    }
    pub fn consumed_exchanges(&self) -> u64 {
        self.consumed_exchanges
    }

    pub fn callback_counters(&self) -> (u64, u64, u64) {
        (
            self.evaluated_obligations,
            self.child_lookups,
            self.chooser_calls,
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ir::{Event, Transition};

    fn actor() -> Actor {
        Actor {
            name: "profile".into(),
            states: vec!["ready".into(), "done".into()],
            initial: "ready".into(),
            events: vec![Event {
                name: "advance".into(),
            }],
            transitions: vec![Transition {
                from_state: "ready".into(),
                to_state: "done".into(),
                event: "advance".into(),
                guard: None,
                invoke: None,
                effects: Vec::new(),
                precondition: None,
            }],
            rungs: vec![("ready".into(), "compelled".into())],
            ..Actor::default()
        }
    }

    #[test]
    fn shared_classifier_identity_is_exact() {
        assert_eq!(hex(&classifier_identity()), CLASSIFIER_SHA256_HEX);
        assert_eq!(
            contract().unwrap().refused.last().map(String::as_str),
            Some("unknown")
        );
    }

    #[test]
    fn generated_digest_parser_is_strict_and_canonical() {
        let digest = sha256(b"descriptor");
        let canonical = format!("sha256:{}", hex(&digest));
        assert_eq!(parse_prefixed_digest(&canonical), Some(digest));
        assert_eq!(parse_prefixed_digest(&canonical.to_uppercase()), None);
        assert_eq!(
            parse_prefixed_digest(&canonical[..canonical.len() - 1]),
            None
        );
        assert_eq!(parse_prefixed_digest(&hex(&digest)), None);
    }

    #[test]
    fn result_digest_matches_independent_ruby_vector() {
        // Independently derived with Ruby Digest::SHA256 over
        // Frame("actor-result-v1") || Frame(exact bytes).
        let bytes = b"RAER\x01independent-result-vector";
        assert_eq!(
            hex(&result_digest(bytes)),
            "95beeb40fb83b75439f24f5146897363a57ed1c1ab86dd6cbe36fbf0ce01e568"
        );
    }

    #[test]
    fn result_codec_enforces_exact_byte_boundary() {
        let fixed_bytes = 194;
        let record = |final_state: String| ResultRecord {
            classifier_identity: classifier_identity(),
            source_sha256: sha256(b"source"),
            typed_ir_sha256: sha256(b"typed-ir"),
            transcript_digest: transcript_digest(b"transcript"),
            initial_state: String::new(),
            counters: Counters::default(),
            outcome: SemanticOutcome::Advanced {
                final_state,
                emitted_signal: String::new(),
            },
        };
        let exact = encode_result(&record("x".repeat(MAX_PROFILE_BYTES - fixed_bytes))).unwrap();
        assert_eq!(exact.len(), MAX_PROFILE_BYTES);
        assert_eq!(
            encode_result(&record("x".repeat(MAX_PROFILE_BYTES - fixed_bytes + 1)))
                .unwrap_err()
                .tag,
            TranscriptFaultTag::BoundExceeded
        );
    }

    #[test]
    fn complete_actor_requires_explicit_total_rungs() {
        assert!(matches!(
            classify(&actor()),
            Classification::Complete { .. }
        ));
        let mut missing = actor();
        missing.rungs.clear();
        assert_eq!(
            classify(&missing),
            Classification::Refused {
                unsupported: vec!["rung-totality"]
            }
        );
    }

    #[test]
    fn unsupported_fields_follow_classifier_order() {
        let mut unsupported = actor();
        unsupported.transitions[0].guard = Some("g".into());
        unsupported.guards.push("g".into());
        unsupported.relations.push(crate::ir::RelationDecl {
            name: "r".into(),
            walks: vec!["ref".into()],
            bound: "finite".into(),
        });
        unsupported.ambient = Some("world".into());
        assert_eq!(
            classify(&unsupported),
            Classification::Refused {
                unsupported: vec!["transitions.guard", "guards", "relations", "ambient"]
            }
        );
    }

    #[test]
    fn raw_profile_fields_match_invoke_order_before_closed_actor_parsing() {
        let value = crate::parse(
            "(actor hostile
              (states ready done)
              (initial ready)
              (events (event advance))
              (ambient world)
              (guards (guard guarded))
              (zeta x)
              (alpha x)
              (transitions
                (transition (from ready) (to done) (on advance)
                  (do mutate) (when guarded) (omega x) (beta x)))
              (rungs (rung ready compelled))
              (postconditions))",
        )
        .expect("well-formed hostile typed IR");

        assert_eq!(
            classify_raw_fields(&value).expect("shared profile classifier"),
            [
                "transitions.guard",
                "guards",
                "transitions.effects",
                "ambient",
                "unknown:alpha",
                "unknown:beta",
                "unknown:omega",
                "unknown:zeta",
            ]
        );
        assert!(matches!(
            crate::ir::parse_actor(&value),
            Err(crate::ir::IrError::UnknownSection(field)) if field == "zeta"
        ));
    }

    fn obligation() -> ObligationDescriptor {
        let mut descriptor = ObligationDescriptor {
            machine: "door".into(),
            from: "closed".into(),
            to: "open".into(),
            signal: "open".into(),
            kind: ObligationKind::Precondition,
            expression: "authorized".into(),
            digest: [0; 32],
        };
        descriptor.digest = obligation_digest(
            &descriptor.machine,
            &descriptor.from,
            &descriptor.to,
            &descriptor.signal,
            descriptor.kind,
            &descriptor.expression,
        );
        descriptor
    }

    fn transcript(exchanges: Vec<Exchange>) -> Transcript {
        let classifier_identity = classifier_identity();
        let source_sha256 = sha256(b"source");
        let typed_ir_sha256 = sha256(b"typed-ir");
        let mut transcript = Transcript {
            classifier_identity,
            source_sha256,
            typed_ir_sha256,
            current_state: "closed".into(),
            exchanges,
            exact_bytes: Vec::new(),
            digest: [0; 32],
        };
        transcript.exact_bytes = encode_transcript(&transcript).unwrap();
        transcript.digest = transcript_digest(&transcript.exact_bytes);
        transcript
    }

    #[test]
    fn transcript_codec_is_exact_and_consumes_complete_input() {
        assert_eq!(
            decode_transcript(&[]).unwrap_err().tag,
            TranscriptFaultTag::TruncatedCodec
        );
        let encoded_source = transcript(vec![Exchange::Evaluate {
            ordinal: 0,
            descriptor: obligation(),
            answer: true,
        }]);
        let decoded = decode_transcript(&encoded_source.exact_bytes).unwrap();
        assert_eq!(decoded, encoded_source);
        assert!(encoded_source
            .exact_bytes
            .windows(16)
            .any(|window| window == b"\0\0\0\x0cprecondition"));

        let mut trailing = encoded_source.exact_bytes.clone();
        trailing.push(0);
        assert_eq!(
            decode_transcript(&trailing).unwrap_err().tag,
            TranscriptFaultTag::TrailingBytes
        );

        let mut inside_exchange = encoded_source.exact_bytes.clone();
        inside_exchange.pop();
        let fault = decode_transcript(&inside_exchange).unwrap_err();
        assert_eq!(fault.tag, TranscriptFaultTag::TruncatedCodec);
        assert_eq!(fault.exchange_ordinal, 0);

        let count_offset = 4 + 1 + (32 * 3) + 4 + "closed".len();
        let mut before_ordinal = encoded_source.exact_bytes.clone();
        before_ordinal[count_offset..count_offset + 4].copy_from_slice(&2_u32.to_be_bytes());
        before_ordinal.extend_from_slice(&[0, 0]);
        let fault = decode_transcript(&before_ordinal).unwrap_err();
        assert_eq!(fault.tag, TranscriptFaultTag::TruncatedCodec);
        assert_eq!(fault.exchange_ordinal, u32::MAX);

        let exact_bound = vec![0_u8; MAX_PROFILE_BYTES];
        assert_ne!(
            decode_transcript(&exact_bound).unwrap_err().tag,
            TranscriptFaultTag::BoundExceeded,
            "the exact byte ceiling must enter codec classification"
        );
        let over_bound = vec![0_u8; MAX_PROFILE_BYTES + 1];
        assert_eq!(
            decode_transcript(&over_bound).unwrap_err().tag,
            TranscriptFaultTag::BoundExceeded
        );

        let mut wrong_endian_count = encoded_source.exact_bytes.clone();
        wrong_endian_count[count_offset..count_offset + 4].copy_from_slice(&1_u32.to_le_bytes());
        assert_eq!(
            decode_transcript(&wrong_endian_count).unwrap_err().tag,
            TranscriptFaultTag::BoundExceeded,
            "little-endian exchange count must not be accepted as canonical"
        );
    }

    #[test]
    fn result_codec_covers_every_closed_refusal_and_fault_tag() {
        let digest = sha256(b"closed-codec-row");
        let record = |outcome| ResultRecord {
            classifier_identity: classifier_identity(),
            source_sha256: sha256(b"source"),
            typed_ir_sha256: sha256(b"typed-ir"),
            transcript_digest: transcript_digest(b"transcript"),
            initial_state: String::new(),
            counters: Counters::default(),
            outcome,
        };
        let outcome_offset = 5 + (32 * 4) + 4 + (6 * 8);
        let refusals = [
            (MachineRefusal::NoEligibleTransition, 0_u8, Vec::new()),
            (
                MachineRefusal::PreconditionDenied(digest),
                1,
                digest.to_vec(),
            ),
            (
                MachineRefusal::InvokedMachineRefused(digest),
                2,
                digest.to_vec(),
            ),
            (
                MachineRefusal::InvokedMachineUnknown(digest),
                3,
                digest.to_vec(),
            ),
            (
                MachineRefusal::PostconditionDenied(digest),
                4,
                digest.to_vec(),
            ),
            (
                MachineRefusal::CompelledCardinality(7),
                5,
                7_u64.to_be_bytes().to_vec(),
            ),
            (MachineRefusal::ChoiceDeclined, 6, Vec::new()),
            (
                MachineRefusal::ChoiceOutOfRange {
                    selected: 9,
                    eligible: 2,
                },
                7,
                [9_u64.to_be_bytes(), 2_u64.to_be_bytes()].concat(),
            ),
            (MachineRefusal::InvalidGeneratedEdge, 8, Vec::new()),
        ];
        for (refusal, tag, payload) in refusals {
            let bytes = encode_result(&record(SemanticOutcome::MachineRefused(refusal))).unwrap();
            let mut expected = vec![1, tag];
            expected.extend_from_slice(&payload);
            assert_eq!(&bytes[outcome_offset..], expected.as_slice());
        }

        let faults = [
            TranscriptFaultTag::MissingExchange,
            TranscriptFaultTag::SurplusExchange,
            TranscriptFaultTag::DuplicateOrdinal,
            TranscriptFaultTag::ReorderedOrdinal,
            TranscriptFaultTag::StaleIdentity,
            TranscriptFaultTag::MalformedCodec,
            TranscriptFaultTag::TruncatedCodec,
            TranscriptFaultTag::TrailingBytes,
            TranscriptFaultTag::BoundExceeded,
            TranscriptFaultTag::LineageMismatch,
            TranscriptFaultTag::DescriptorMismatch,
            TranscriptFaultTag::CandidateSetMismatch,
            TranscriptFaultTag::ResponseKindMismatch,
            TranscriptFaultTag::CounterOverflow,
        ];
        for tag in faults {
            let fault = TranscriptFault {
                tag,
                exchange_ordinal: 7,
                expected: Some(digest),
                actual: Some(digest),
            };
            let bytes = encode_result(&record(SemanticOutcome::TranscriptRefused(fault))).unwrap();
            assert_eq!(bytes[outcome_offset], 2);
            assert_eq!(bytes[outcome_offset + 1], tag as u8);
            assert_eq!(
                &bytes[outcome_offset + 2..outcome_offset + 6],
                &7_u32.to_be_bytes()
            );
            assert_eq!(bytes[outcome_offset + 6], 1);
            assert_eq!(&bytes[outcome_offset + 7..outcome_offset + 39], &digest);
            assert_eq!(bytes[outcome_offset + 39], 1);
            assert_eq!(&bytes[outcome_offset + 40..outcome_offset + 72], &digest);
        }
    }

    #[test]
    fn replay_fault_is_sticky_and_never_advances_after_mismatch() {
        let expected = obligation();
        let mut different = expected.clone();
        different.expression = "different".into();
        different.digest = obligation_digest(
            &different.machine,
            &different.from,
            &different.to,
            &different.signal,
            different.kind,
            &different.expression,
        );
        let input = transcript(vec![Exchange::Evaluate {
            ordinal: 0,
            descriptor: different,
            answer: true,
        }]);
        let mut replay = TranscriptReplay::bind(
            input.clone(),
            input.classifier_identity,
            input.source_sha256,
            input.typed_ir_sha256,
            "closed",
        );
        assert!(!replay.evaluate(&expected));
        assert_eq!(replay.consumed_exchanges(), 0);
        assert!(!replay.evaluate(&expected));
        assert_eq!(replay.consumed_exchanges(), 0);
        assert_eq!(replay.callback_counters(), (2, 0, 0));
        let fault = replay.finish().unwrap_err();
        assert_eq!(fault.tag, TranscriptFaultTag::DescriptorMismatch);
        assert_eq!(fault.exchange_ordinal, 0);
    }

    #[test]
    fn replay_releases_only_a_complete_exact_transcript() {
        let expected = obligation();
        let input = transcript(vec![Exchange::Evaluate {
            ordinal: 0,
            descriptor: expected.clone(),
            answer: true,
        }]);
        let mut replay = TranscriptReplay::bind(
            input.clone(),
            input.classifier_identity,
            input.source_sha256,
            input.typed_ir_sha256,
            "closed",
        );
        assert!(replay.evaluate(&expected));
        assert_eq!(replay.finish(), Ok(1));

        let surplus = transcript(vec![Exchange::Evaluate {
            ordinal: 0,
            descriptor: expected,
            answer: true,
        }]);
        let replay = TranscriptReplay::bind(
            surplus.clone(),
            surplus.classifier_identity,
            surplus.source_sha256,
            surplus.typed_ir_sha256,
            "closed",
        );
        assert_eq!(
            replay.finish().unwrap_err().tag,
            TranscriptFaultTag::SurplusExchange
        );
    }
}
