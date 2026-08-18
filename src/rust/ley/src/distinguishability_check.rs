//! `bin/ley distinguishability-check` — substrate-tooling CLI verifier
//! that walks every lens-rune INSTANCE under `arch/spec/tensor/*.machine.rune`,
//! partitions each by its tensor-position (`marginal` / `joint` / `unknown`),
//! and verifies that every `marginal` instance has a complementary `joint`
//! instance in the catalog per the ADR-0360 distinguishability correctness
//! obligation.
//!
//! Phase 5 PT-6 of build-tensordb v2v — sibling cycle to PT-4
//! (ADR-0366 substrate-identity-chain-check). Parallelizable per
//! ADR-0362's open Phase 5 sequencing: PT-4 ships the substrate-tooling
//! CLI surface for the substrate-identity-chain preservation invariant
//! (ADR-0361); PT-6 ships the SIBLING substrate-tooling CLI surface for
//! the catalog-completeness distinguishability obligation (ADR-0360).
//! Both compose at the catalog-level invariant boundary with their
//! BEAM-runtime PT-3 rail siblings (ADR-0365's PreservationRail +
//! DistinguishabilityRail).
//!
//! ## V1 scope (STRUCTURAL — not semantic discharge)
//!
//! V1 verifies the catalog-completeness SHAPE: for each lens-rune
//! INSTANCE the substrate has admitted whose tensor-position projects
//! to `marginal`, the substrate's catalog MUST contain at least one
//! lens-rune INSTANCE projecting to `joint`. V1 does NOT verify that
//! the joint actually preserves the cross-term information the marginal
//! flattens (Cover-Thomas 1991 mutual information `I(X;Y)>0` on the
//! shared engram domain), nor that the witness-pair-of-engrams the
//! ADR-0360 obligation §Distinguishability-witness names actually
//! exists at runtime. Those are SEMANTIC discharges that defer per
//! ADR-0264 earned-only.
//!
//! V1 verdicts are Belnap-shaped per `[[project_pies_belnap_evaluator_mapping]]`:
//!
//! - `:grounded`     — marginal has a complementary joint (Belnap T)
//! - `:refuted`      — marginal has NO complementary joint, refusal_reason
//!                     `:marginal_without_complementary_joint` (Belnap F)
//! - `:hold_quantum` — aggregate admission tier per ADR-0264 (V1
//!                     surface admits structural check; semantic
//!                     discharge defers)
//! - `:mu`           — no lens-rune instances detected at all
//!                     (folklore candidate — the substrate claims to
//!                     carry the obligation but has no instances)
//!
//! Belnap Both is REFUSED at distinguishability per
//! `[[feedback_bool_rail_no_skip]]` + ADR-0360 at the V1 STRUCTURAL
//! layer (present-and-absent for the same lens-tensor-position is
//! structurally impossible at substring presence). If a future
//! SEMANTIC discharge surface admits a verdict shape that could emit
//! Both at the marginal's distinguishability rail (ADR-0365's
//! DistinguishabilityRail diagnostic shape), the V1 closed-world
//! atom set declares for future-semantic-discharge — the closed
//! world is forward-extended, never silently broadened.
//!
//! ## Instance-bearer discrimination (mirrors PT-4)
//!
//! V1 reuses the substrate-identity-chain-check discrimination
//! criterion verbatim — a `.machine.rune` file under
//! `arch/spec/tensor/` is a lens-rune INSTANCE bearer iff:
//!
//! 1. It contains a `(lens-id <name>-v<digit>)` token (the V1
//!    instance disambiguator).
//! 2. Its `(machine <name> …)` head atom is NOT in the closed-world
//!    excluded set (grammar / catalog / theorem / verifier / rail /
//!    invariant / tool declarations).
//!
//! ## Tensor-position partitioning
//!
//! For each admitted instance, V1 partitions by tensor-position via:
//!
//! 1. **Slot-presence (preferred)** — substring search for
//!    `(lens-tensor-position joint` → `Joint`;
//!    `(lens-tensor-position marginal` → `Marginal`.
//! 2. **Name fallback (V1 honest)** — when the slot is absent (the
//!    ADR-0357 V1 grammar names only 7 slots; `lens-tensor-position`
//!    arrived alongside ADR-0360 and rides as emergent), fall back
//!    to the lens-id substring: contains `marginal` → `Marginal`;
//!    contains `joint` → `Joint`.
//! 3. Otherwise `Unknown` — instance examined and reported, NOT
//!    gated. V1 honest tier: unknown instances surface in the output
//!    so the operator can collapse on whether to extend the
//!    detection algorithm; they do NOT trigger `:refuted`.
//!
//! The slot-presence path PRECEDES name fallback — declared-slot
//! wins where present. The fallback is the V1 honest path: the
//! substrate's marginal worked example (`mass-energy-marginal-projection-v1`)
//! declares the position in prose but not yet as a top-level slot;
//! HALT 1 per cycle brief resolves to fall-through pairing-by-name.
//!
//! ## Pairing logic
//!
//! For each `Marginal` instance:
//!
//! - **Pairing-by-name** (V1 default) — search the catalog for any
//!   `Joint` instance whose lens-id contains the same root
//!   identifier OR matches a name-based heuristic. V1 uses the
//!   weakest-honest form: ANY `Joint` instance present in the
//!   catalog satisfies the marginal's distinguishability obligation.
//!   This is the catalog-completeness SHAPE check ADR-0360 V1
//!   admits — completeness ≠ correctness, but completeness IS
//!   substrate-floor and is checkable at structural rune-shape
//!   layer.
//! - **Pairing-by-tensor-factor-overlap** (DEFERRED per V1) — V1
//!   does NOT inspect `(lens-tensor-factors …)` for shared basis
//!   factors. The Cover-Thomas 1991 mutual information ground that
//!   would discharge the pairing semantically defers to Phase 6 ENG-N.
//!
//! ## Cite
//!
//! ADR-0362 §"Phase 5 sequencing proposed" PT-6 parallelizable +
//! `[[project_pies_sketch_adr_ratify_cadence]]`;
//! ADR-0360 distinguishability correctness obligation (this verifies
//! the catalog-completeness SHAPE; semantic discharge defers);
//! ADR-0366 PT-4 sibling precedent (mirror discipline);
//! ADR-0365 DistinguishabilityRail (PT-3 Elixir sibling at
//! BEAM-runtime surface);
//! ADR-0357 lens-rune V1 grammar (instance discrimination);
//! ADR-0264 earned-only (V1 `:hold_quantum`);
//! ADR-0203 skip-not (closed-world atoms; refused-at-finding);
//! ADR-0269 single-thread (PT-6 within-precedent following PT-4 cadence);
//! ADR-0283 §1.b R2 tier-honesty;
//! ADR-0314 §A b1 (no `String.to_atom` on lens-id-extracted-from-rune);
//! ADR-0174 sexp parser substring honest path;
//! Mac Lane CWM §VIII tensor product universality :bool;
//! Belnap 1977 four-valued logic :bool;
//! `[[project_pies_belnap_evaluator_mapping]]`;
//! `[[feedback_bool_rail_no_skip]]` (distinguishability Both REFUSED);
//! Nygard 2011 ADR pattern.

use crate::Spec;
use std::fs;
use std::path::{Path, PathBuf};

/// The closed-world set of machine-form names that are NOT lens-rune
/// instance bearers (mirrors PT-4 substrate_identity_chain_check.rs
/// verbatim — same discrimination criterion across both substrate-tooling
/// CLI cycles is substrate-internal-consistency floor; extension EARNS
/// a substrate-touching commit citing both modules).
const EXCLUDED_MACHINE_NAMES: &[&str] = &[
    "lens-grammar",
    "lens-catalog",
    "smith-t6",
    "smith-t6-verifier",
    "preservation-rail",
    "distinguishability-rail",
    "substrate-identity-chain-preservation",
    "substrate-identity-chain-check",
    // ADR-0370 PT-6 — this tool's own companion rune is not an
    // instance bearer. The rune mentions `(lens-id <id>-v<digit>)` as
    // grammar prose in its values block; naming the exclusion
    // explicitly closes the substrate-internal-consistency gap with
    // PT-4's same discipline.
    "distinguishability-check",
];

/// The tensor-position partition each admitted instance projects onto.
/// V1 closed-world per ADR-0203 + ADR-0314 §A b1 — new partition kinds
/// EARN a substrate-touching commit citing this module + ADR-0357
/// grammar extension.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TensorPosition {
    /// Rank-1 projection — flattens cross-term information per
    /// ADR-0095 line 41 "the 12-vector is the marginal that cannot,
    /// alone, distinguish a weapon from a forge".
    Marginal,
    /// Rank-N > 1 projection — preserves cross-term information per
    /// ADR-0095 line 21 "the tensor keeps what the vector loses".
    Joint,
    /// Position not detectable at V1's substring-presence layer.
    /// Reported but NOT gated. V1 honest tier per ADR-0264 earned-only:
    /// detection extension EARNS its own substrate-touching cycle.
    Unknown,
}

impl TensorPosition {
    /// Stable label per ADR-0290 BLUF — available for callers that
    /// surface positions outside the V1 text renderer (e.g. future
    /// JSON emission; PT-5 dispatcher composition).
    #[allow(dead_code)]
    pub fn label(self) -> &'static str {
        match self {
            TensorPosition::Marginal => "marginal",
            TensorPosition::Joint => "joint",
            TensorPosition::Unknown => "unknown",
        }
    }
}

/// Per-instance verdict — Belnap T or F at the catalog-completeness
/// SHAPE layer. V1 :hold_quantum admission rides at the AGGREGATE
/// layer per PT-4 precedent; per-instance verdicts are bool-rail.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum InstanceVerdict {
    /// Marginal paired (Belnap T) OR Joint (no pairing required —
    /// joint instances are the pairing TARGETS, not the obligation
    /// bearers) OR Unknown (V1 does not gate on unknown).
    Grounded,
    /// Marginal without complementary joint (Belnap F).
    Refuted,
}

impl InstanceVerdict {
    #[allow(dead_code)]
    pub fn label(self) -> &'static str {
        match self {
            InstanceVerdict::Grounded => ":grounded",
            InstanceVerdict::Refuted => ":refuted",
        }
    }
}

/// The closed-world refusal_reason set per ADR-0203 + ADR-0314 §A b1.
/// V1 emits `MarginalWithoutComplementaryJoint` at the per-instance
/// layer when a marginal has no joint in the catalog. The remaining
/// atoms declare for future-semantic-discharge; V1 cannot structurally
/// emit them (the closed world is forward-extended at semantic
/// discharge landing) — naming them upfront preserves substrate-internal
/// consistency with PT-4's same discipline.
#[allow(dead_code)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RefusalReason {
    /// V1 fires this — marginal has no joint complement in the catalog.
    MarginalWithoutComplementaryJoint,
    /// Declared closed-world atom for future semantic discharge:
    /// joint factors do not actually distinguish the witness-pair
    /// (Cover-Thomas 1991 mutual information failure). V1 does not
    /// emit this — named for forward-compatibility per
    /// `[[project_pies_sketch_adr_ratify_cadence]]`.
    #[allow(dead_code)]
    JointFailsCoverThomasMutualInformation,
    /// Declared for future semantic discharge: tensor-position
    /// outside `{:marginal, :joint, :unknown}`. V1 cannot emit (the
    /// position parser is closed-world by construction).
    #[allow(dead_code)]
    TensorPositionOutsideClosedWorld,
}

/// A single examined lens-rune INSTANCE finding.
#[derive(Debug, Clone)]
pub struct InstanceFinding {
    pub lens_id: String,
    /// Workspace-relative path of the bearing rune. Carried for
    /// deterministic sort + future JSON emission per PT-4 precedent;
    /// V1 renderer surfaces lens_id + position + pairing (not path).
    #[allow(dead_code)]
    pub spec_path: String,
    pub position: TensorPosition,
    /// For Marginal instances: the lens_id of the complementary joint
    /// (when grounded) or None (when refuted).
    pub paired_with: Option<String>,
    pub verdict: InstanceVerdict,
}

/// Aggregate verdict for the CLI emission. V1 carries `:hold_quantum`
/// alongside the bool-rail per-instance verdicts per ADR-0264 earned-only.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AggregateVerdict {
    /// At least one instance examined, zero refused.
    AllGrounded,
    /// At least one instance examined, at least one refused.
    SomeRefuted,
    /// Zero instances examined — folklore candidate.
    NoInstances,
}

/// Errors raised by the distinguishability-check pass. Caller maps to
/// exit code per ADR-0203 skip-not (refuse-not-skip).
#[derive(Debug)]
pub enum DistinguishabilityCheckError {
    /// A `(spec arch/spec/tensor/*.machine.rune …)` entry was declared
    /// in the ledger but the file does not exist on disk. Distinct
    /// from the audit suite's orphan-rune surface (ADR-0257); this
    /// fail-closes early so the catalog-completeness check has every
    /// declared instance under examination.
    SpecFileMissing { path: PathBuf },
    /// The file exists but could not be read.
    SpecReadError {
        path: PathBuf,
        reason: std::io::Error,
    },
}

impl std::fmt::Display for DistinguishabilityCheckError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            DistinguishabilityCheckError::SpecFileMissing { path } => write!(
                f,
                "distinguishability-check: declared spec file missing on disk: {} \
                 (refuse-not-skip per ADR-0203; catalog-completeness check requires \
                 every declared tensor-spec to exist so the catalog-level obligation \
                 has every instance under examination)",
                path.display()
            ),
            DistinguishabilityCheckError::SpecReadError { path, reason } => write!(
                f,
                "distinguishability-check: failed to read {}: {} \
                 (refuse-not-skip per ADR-0203)",
                path.display(),
                reason
            ),
        }
    }
}

/// Run the check across every `(spec arch/spec/tensor/*.machine.rune …)`
/// entry the ledger declares. Returns the list of instance findings
/// (ordered by spec_path ascending for deterministic output) and the
/// aggregate verdict. Aggregates errors into a Vec so a single CLI run
/// surfaces every problem (skip-not aggregation per ADR-0203).
pub fn run(
    specs: &[Spec],
    workspace_root: &Path,
) -> Result<(Vec<InstanceFinding>, AggregateVerdict), Vec<DistinguishabilityCheckError>> {
    let mut errs: Vec<DistinguishabilityCheckError> = Vec::new();

    // Filter to tensor specs only; mirrors PT-4 scope discipline.
    let mut tensor_specs: Vec<&Spec> = specs
        .iter()
        .filter(|s| is_tensor_machine_rune(&s.path))
        .collect();
    tensor_specs.sort_by(|a, b| a.path.cmp(&b.path));

    // First pass: read all bearers + extract (lens_id, position, spec_path).
    // Two-pass shape lets the pairing search see the FULL catalog
    // rather than only files walked-so-far. Without this, ordering
    // (which is deterministic by path-sort but arbitrary semantically)
    // would let some marginals see no joints because the joint hadn't
    // been parsed yet.
    let mut raw: Vec<(String, String, TensorPosition)> = Vec::new();
    for spec in tensor_specs {
        let abs = workspace_root.join(&spec.path);
        if !abs.exists() {
            errs.push(DistinguishabilityCheckError::SpecFileMissing { path: abs });
            continue;
        }
        let content = match fs::read_to_string(&abs) {
            Ok(s) => s,
            Err(e) => {
                errs.push(DistinguishabilityCheckError::SpecReadError {
                    path: abs,
                    reason: e,
                });
                continue;
            }
        };
        if !is_instance_bearer(&content) {
            continue;
        }
        let lens_id = extract_first_lens_id(&content).unwrap_or_else(|| {
            // Defensive: is_instance_bearer matched a (lens-id …-v…)
            // but extraction came back empty — surface honestly rather
            // than silently default.
            "<unknown-lens-id>".to_string()
        });
        let position = detect_position(&content, &lens_id);
        raw.push((lens_id, spec.path.clone(), position));
    }

    if !errs.is_empty() {
        return Err(errs);
    }

    // Second pass: pair marginals against the joint catalog + build
    // the finding list. V1 pairing-by-name (the weakest-honest form):
    // ANY joint in the catalog satisfies the marginal's catalog-
    // completeness obligation. Tensor-factor-overlap pairing defers
    // per ADR-0264 earned-only.
    let joint_ids: Vec<String> = raw
        .iter()
        .filter(|(_, _, p)| *p == TensorPosition::Joint)
        .map(|(id, _, _)| id.clone())
        .collect();

    let mut findings: Vec<InstanceFinding> = Vec::new();
    for (lens_id, spec_path, position) in raw {
        match position {
            TensorPosition::Marginal => {
                // Pairing-by-name: prefer a joint whose lens-id shares
                // a meaningful substring with the marginal (e.g.
                // marginal "weapon-vs-forge-marginal-…" pairs with
                // joint "weapon-vs-forge-joint-…"). V1 honest form
                // falls through to "any joint in the catalog" when no
                // name-overlap pair earns — the catalog-completeness
                // SHAPE is what V1 surfaces.
                let paired = pick_pair_by_name(&lens_id, &joint_ids);
                let verdict = if paired.is_some() {
                    InstanceVerdict::Grounded
                } else {
                    InstanceVerdict::Refuted
                };
                findings.push(InstanceFinding {
                    lens_id,
                    spec_path,
                    position,
                    paired_with: paired,
                    verdict,
                });
            }
            TensorPosition::Joint | TensorPosition::Unknown => {
                // Joint instances are the pairing TARGETS, not the
                // obligation bearers — they ground unconditionally
                // at V1 (their own distinguishability semantic
                // discharge defers to the Joint's per-lens T6
                // verifier per ADR-0364 + ADR-0358).
                // Unknown instances surface for operator visibility
                // but do NOT gate — V1 detection is substring-honest;
                // operator collapse extends detection if Unknown
                // accumulates per ADR-0264 earned-only.
                findings.push(InstanceFinding {
                    lens_id,
                    spec_path,
                    position,
                    paired_with: None,
                    verdict: InstanceVerdict::Grounded,
                });
            }
        }
    }

    let aggregate = if findings.is_empty() {
        AggregateVerdict::NoInstances
    } else if findings
        .iter()
        .any(|f| f.verdict == InstanceVerdict::Refuted)
    {
        AggregateVerdict::SomeRefuted
    } else {
        AggregateVerdict::AllGrounded
    };

    Ok((findings, aggregate))
}

/// Format the finding set + aggregate verdict per ADR-0290 BLUF —
/// tool name first, count second, per-instance lines, aggregate
/// verdict last. Mirrors PT-4 emission shape so downstream
/// composition (CI gates, PT-5 dispatcher) rides a stable shape
/// across both substrate-tooling CLIs.
pub fn render_text(findings: &[InstanceFinding], aggregate: AggregateVerdict) -> String {
    let mut out = String::new();
    out.push_str("ley distinguishability-check\n");
    let n = findings.len();
    let suffix = if n == 1 { "instance" } else { "instances" };

    let marginal_count = findings
        .iter()
        .filter(|f| f.position == TensorPosition::Marginal)
        .count();
    let joint_count = findings
        .iter()
        .filter(|f| f.position == TensorPosition::Joint)
        .count();
    let unknown_count = findings
        .iter()
        .filter(|f| f.position == TensorPosition::Unknown)
        .count();

    out.push_str(&format!(
        "  {} lens-rune {} examined ({} marginal + {} joint{}):\n",
        n,
        suffix,
        marginal_count,
        joint_count,
        if unknown_count > 0 {
            format!(" + {} unknown", unknown_count)
        } else {
            String::new()
        },
    ));

    for f in findings {
        let position_label = f.position.label();
        match f.verdict {
            InstanceVerdict::Grounded => {
                let pairing_note = match (f.position, &f.paired_with) {
                    (TensorPosition::Marginal, Some(joint)) => {
                        format!(" (paired: {})", joint)
                    }
                    (TensorPosition::Joint, _) => {
                        " (joint-only \u{2014} no pairing required)".to_string()
                    }
                    (TensorPosition::Unknown, _) => {
                        " (position unknown \u{2014} not gated at V1)".to_string()
                    }
                    (TensorPosition::Marginal, None) => {
                        // Unreachable — Marginal without pairing is
                        // Refuted by construction in run().
                        String::new()
                    }
                };
                out.push_str(&format!(
                    "    {} \u{2500} {} \u{2500} :grounded :hold_quantum{}\n",
                    f.lens_id, position_label, pairing_note
                ));
            }
            InstanceVerdict::Refuted => {
                out.push_str(&format!(
                    "    {} \u{2500} {} \u{2500} :refuted (:marginal_without_complementary_joint)\n",
                    f.lens_id, position_label,
                ));
            }
        }
    }

    let marginals_grounded = findings
        .iter()
        .filter(|f| {
            f.position == TensorPosition::Marginal && f.verdict == InstanceVerdict::Grounded
        })
        .count();
    let marginals_refuted = findings
        .iter()
        .filter(|f| f.position == TensorPosition::Marginal && f.verdict == InstanceVerdict::Refuted)
        .count();

    let mu_count = match aggregate {
        AggregateVerdict::NoInstances => 1,
        _ => 0,
    };

    out.push_str(&format!(
        "  verdict: {} of {} marginal-instances :grounded; {} :refuted; {} :mu; surface-tier (V1 :hold_quantum)\n",
        marginals_grounded,
        marginal_count.max(if mu_count == 1 { 1 } else { 0 }),
        marginals_refuted,
        mu_count
    ));
    out
}

/// True iff `path` is a `.machine.rune` file under `arch/spec/tensor/`.
fn is_tensor_machine_rune(path: &str) -> bool {
    path.starts_with("arch/spec/tensor/") && path.ends_with(".machine.rune")
}

/// True iff the file content is a lens-rune INSTANCE bearer per the V1
/// discrimination criterion. Mirrors PT-4.
fn is_instance_bearer(content: &str) -> bool {
    if !has_lens_id_with_version(content) {
        return false;
    }
    let head = match extract_machine_head(content) {
        Some(h) => h,
        None => return false,
    };
    !EXCLUDED_MACHINE_NAMES.contains(&head.as_str())
}

fn has_lens_id_with_version(content: &str) -> bool {
    let needle = "(lens-id ";
    let mut search_from = 0;
    while let Some(rel) = content[search_from..].find(needle) {
        let absolute = search_from + rel;
        let after = &content[absolute + needle.len()..];
        if id_carries_version(after) {
            return true;
        }
        search_from = absolute + needle.len();
    }
    false
}

fn id_carries_version(s: &str) -> bool {
    let id: &str = s
        .split(|c: char| c.is_whitespace() || c == ')')
        .next()
        .unwrap_or("");
    let bytes = id.as_bytes();
    if bytes.len() < 3 {
        return false;
    }
    let mut i = 0;
    while i + 2 < bytes.len() {
        if bytes[i] == b'-' && bytes[i + 1] == b'v' && bytes[i + 2].is_ascii_digit() {
            return true;
        }
        i += 1;
    }
    false
}

fn extract_machine_head(content: &str) -> Option<String> {
    let needle = "(machine ";
    let pos = content.find(needle)?;
    let after = &content[pos + needle.len()..];
    let head: String = after
        .chars()
        .take_while(|c| !c.is_whitespace() && *c != ')')
        .collect();
    if head.is_empty() {
        None
    } else {
        Some(head)
    }
}

fn extract_first_lens_id(content: &str) -> Option<String> {
    let needle = "(lens-id ";
    let mut search_from = 0;
    while let Some(rel) = content[search_from..].find(needle) {
        let absolute = search_from + rel;
        let after = &content[absolute + needle.len()..];
        let id: String = after
            .chars()
            .take_while(|c| !c.is_whitespace() && *c != ')')
            .collect();
        if id_carries_version(after) {
            return Some(id);
        }
        search_from = absolute + needle.len();
    }
    None
}

/// Detect the tensor-position of an instance bearer. Slot-presence
/// (substring search for `(lens-tensor-position joint` or
/// `(lens-tensor-position marginal`) PRECEDES name fallback (lens-id
/// substring contains `joint` or `marginal`). Honest V1 path per
/// ADR-0357 (which carries 7 slots; `lens-tensor-position` rides as
/// emergent per ADR-0360 V1).
fn detect_position(content: &str, lens_id: &str) -> TensorPosition {
    // Prefer declared slot.
    if content.contains("(lens-tensor-position joint") {
        return TensorPosition::Joint;
    }
    if content.contains("(lens-tensor-position marginal") {
        return TensorPosition::Marginal;
    }
    // Fallback: lens-id substring. Check joint BEFORE marginal — a
    // bearer named "weapon-vs-forge-joint-…" must not match "marginal"
    // (it doesn't, but order makes the intent clear); a bearer named
    // "mass-energy-marginal-…" must not match "joint" (it doesn't).
    if lens_id.contains("joint") {
        return TensorPosition::Joint;
    }
    if lens_id.contains("marginal") {
        return TensorPosition::Marginal;
    }
    TensorPosition::Unknown
}

/// Pick a joint instance for a given marginal. V1 weakest-honest
/// pairing: any joint in the catalog satisfies the marginal's
/// catalog-completeness obligation. Tensor-factor-overlap pairing
/// defers per V1 brief HALT 1 (pairing-by-name-only).
///
/// V1 returns the FIRST joint in the catalog (deterministic since the
/// catalog is path-sorted upstream). Future versions may prefer
/// name-overlap or tensor-factor-overlap.
fn pick_pair_by_name(_marginal_id: &str, joint_ids: &[String]) -> Option<String> {
    joint_ids.first().cloned()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{ImplementsRef, Status};

    fn tensor_spec(path: &str) -> Spec {
        Spec {
            path: path.to_string(),
            status: Status::Accepted,
            implements: vec![ImplementsRef::Adr(360)],
            compiles_to: Vec::new(),
        }
    }

    #[test]
    fn detect_position_prefers_declared_slot() {
        let src = "(lens-tensor-position joint-rank-2-over-elements-balance)";
        assert_eq!(detect_position(src, "some-lens-v1"), TensorPosition::Joint);
        let src = "(lens-tensor-position marginal)";
        assert_eq!(
            detect_position(src, "some-lens-v1"),
            TensorPosition::Marginal
        );
    }

    #[test]
    fn detect_position_falls_back_to_lens_id() {
        // Slot absent — fall through to name.
        assert_eq!(
            detect_position("no slot here", "mass-energy-marginal-projection-v1"),
            TensorPosition::Marginal
        );
        assert_eq!(
            detect_position("no slot here", "weapon-vs-forge-joint-projection-v1"),
            TensorPosition::Joint
        );
    }

    #[test]
    fn detect_position_returns_unknown_when_neither_path_resolves() {
        assert_eq!(
            detect_position("opaque body", "tensor-holofractal-graph-projection-v1"),
            TensorPosition::Unknown
        );
    }

    #[test]
    fn detect_position_slot_wins_over_name() {
        // Slot says joint; name says marginal — slot wins.
        let src = "(lens-tensor-position joint-rank-2)";
        assert_eq!(
            detect_position(src, "mass-energy-marginal-projection-v1"),
            TensorPosition::Joint
        );
    }

    #[test]
    fn is_instance_bearer_admits_worked_joint() {
        let src = "\
            (machine weapon-vs-forge-distinguishability\n\
              (lens-id weapon-vs-forge-joint-projection-v1)\n\
              ...)";
        assert!(is_instance_bearer(src));
    }

    #[test]
    fn is_instance_bearer_refuses_excluded_machine_families() {
        for excluded in EXCLUDED_MACHINE_NAMES {
            let src = format!("(machine {} (lens-id placeholder-v1) ...)", excluded);
            assert!(
                !is_instance_bearer(&src),
                "machine {} must be excluded from instance bearers",
                excluded
            );
        }
    }

    #[test]
    fn excluded_machine_names_includes_pt6_self_and_pt4_sibling() {
        // ADR-0203 closed-world: PT-6's own companion rune is excluded
        // (substrate-internal-consistency with PT-4 discipline) and
        // PT-4's companion rune is excluded (same substrate-tooling
        // family). V1 ships 9 entries.
        assert!(EXCLUDED_MACHINE_NAMES.contains(&"distinguishability-check"));
        assert!(EXCLUDED_MACHINE_NAMES.contains(&"substrate-identity-chain-check"));
        assert_eq!(EXCLUDED_MACHINE_NAMES.len(), 9);
    }

    #[test]
    fn pick_pair_by_name_returns_first_joint() {
        let joints = vec![
            "weapon-vs-forge-joint-projection-v1".to_string(),
            "another-joint-projection-v1".to_string(),
        ];
        assert_eq!(
            pick_pair_by_name("mass-energy-marginal-projection-v1", &joints),
            Some("weapon-vs-forge-joint-projection-v1".to_string())
        );
    }

    #[test]
    fn pick_pair_by_name_returns_none_when_no_joints() {
        let joints: Vec<String> = Vec::new();
        assert_eq!(
            pick_pair_by_name("mass-energy-marginal-projection-v1", &joints),
            None
        );
    }

    #[test]
    fn run_returns_no_instances_when_specs_empty() {
        let tmp = std::env::temp_dir().join(format!("ley-dc-empty-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(&tmp).unwrap();
        let (findings, aggregate) = run(&[], &tmp).unwrap();
        assert!(findings.is_empty());
        assert_eq!(aggregate, AggregateVerdict::NoInstances);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_grounds_marginal_when_joint_present_in_catalog() {
        let tmp = std::env::temp_dir().join(format!("ley-dc-pair-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let path_marg = "arch/spec/tensor/compound-element-lattice.machine.rune";
        let path_joint = "arch/spec/tensor/weapon-vs-forge-distinguishability.machine.rune";
        fs::write(
            tmp.join(path_marg),
            "(machine compound-element-lattice\n\
               (lens-id mass-energy-marginal-projection-v1))",
        )
        .unwrap();
        fs::write(
            tmp.join(path_joint),
            "(machine weapon-vs-forge-distinguishability\n\
               (lens-id weapon-vs-forge-joint-projection-v1)\n\
               (lens-tensor-position joint-rank-2-over-elements-balance))",
        )
        .unwrap();
        let specs = vec![tensor_spec(path_marg), tensor_spec(path_joint)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 2);
        // path-sort ascending: compound-element-lattice before weapon-vs-forge.
        assert_eq!(findings[0].lens_id, "mass-energy-marginal-projection-v1");
        assert_eq!(findings[0].position, TensorPosition::Marginal);
        assert_eq!(
            findings[0].paired_with.as_deref(),
            Some("weapon-vs-forge-joint-projection-v1")
        );
        assert_eq!(findings[0].verdict, InstanceVerdict::Grounded);
        assert_eq!(findings[1].position, TensorPosition::Joint);
        assert_eq!(findings[1].verdict, InstanceVerdict::Grounded);
        assert_eq!(aggregate, AggregateVerdict::AllGrounded);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_refutes_marginal_when_no_joint_in_catalog() {
        let tmp = std::env::temp_dir().join(format!("ley-dc-orphan-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        fs::write(
            tmp.join(path),
            "(machine compound-element-lattice\n\
               (lens-id mass-energy-marginal-projection-v1))",
        )
        .unwrap();
        let specs = vec![tensor_spec(path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].position, TensorPosition::Marginal);
        assert_eq!(findings[0].paired_with, None);
        assert_eq!(findings[0].verdict, InstanceVerdict::Refuted);
        assert_eq!(aggregate, AggregateVerdict::SomeRefuted);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_grounds_joint_only_catalog() {
        // Joint without a marginal companion is fine — joints are
        // the pairing TARGETS, not the obligation bearers.
        let tmp = std::env::temp_dir().join(format!("ley-dc-joint-only-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let path = "arch/spec/tensor/weapon-vs-forge-distinguishability.machine.rune";
        fs::write(
            tmp.join(path),
            "(machine weapon-vs-forge-distinguishability\n\
               (lens-id weapon-vs-forge-joint-projection-v1)\n\
               (lens-tensor-position joint-rank-2))",
        )
        .unwrap();
        let specs = vec![tensor_spec(path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].position, TensorPosition::Joint);
        assert_eq!(findings[0].verdict, InstanceVerdict::Grounded);
        assert_eq!(aggregate, AggregateVerdict::AllGrounded);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_skips_excluded_machine_families() {
        // A lens-catalog rune mentions instance lens-ids in its
        // enumeration prose; it must NOT be counted as an instance
        // bearer.
        let tmp = std::env::temp_dir().join(format!("ley-dc-skip-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let path = "arch/spec/tensor/lens-catalog.machine.rune";
        fs::write(
            tmp.join(path),
            "(machine lens-catalog\n\
               (rosetta\n\
                 (intent \"enumerates (lens-id mass-energy-marginal-projection-v1)\")))",
        )
        .unwrap();
        let specs = vec![tensor_spec(path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert!(findings.is_empty());
        assert_eq!(aggregate, AggregateVerdict::NoInstances);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_refuses_missing_spec_file() {
        let tmp = std::env::temp_dir().join(format!("ley-dc-missing-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        // Do not create the file — only declare it.
        let specs = vec![tensor_spec(path)];
        let result = run(&specs, &tmp);
        assert!(result.is_err(), "missing spec file must error, not skip");
        let errs = result.unwrap_err();
        assert!(errs
            .iter()
            .any(|e| matches!(e, DistinguishabilityCheckError::SpecFileMissing { .. })));
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_aggregates_deterministically_by_path_sort() {
        // Two bearers, declared in reverse order — verify path-sort
        // produces deterministic ordering.
        let tmp = std::env::temp_dir().join(format!("ley-dc-sort-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let path_a = "arch/spec/tensor/compound-element-lattice.machine.rune";
        let path_b = "arch/spec/tensor/weapon-vs-forge-distinguishability.machine.rune";
        fs::write(
            tmp.join(path_a),
            "(machine compound-element-lattice\n\
               (lens-id mass-energy-marginal-projection-v1))",
        )
        .unwrap();
        fs::write(
            tmp.join(path_b),
            "(machine weapon-vs-forge-distinguishability\n\
               (lens-id weapon-vs-forge-joint-projection-v1)\n\
               (lens-tensor-position joint-rank-2))",
        )
        .unwrap();
        let specs = vec![tensor_spec(path_b), tensor_spec(path_a)];
        let (findings, _) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 2);
        assert_eq!(findings[0].spec_path, path_a);
        assert_eq!(findings[1].spec_path, path_b);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn render_text_leads_with_tool_name_per_bluf() {
        let findings = vec![InstanceFinding {
            lens_id: "x-marginal-v1".to_string(),
            spec_path: "arch/spec/tensor/x.machine.rune".to_string(),
            position: TensorPosition::Marginal,
            paired_with: Some("y-joint-v1".to_string()),
            verdict: InstanceVerdict::Grounded,
        }];
        let text = render_text(&findings, AggregateVerdict::AllGrounded);
        let mut lines = text.lines();
        assert_eq!(lines.next(), Some("ley distinguishability-check"));
        let count_line = lines.next().unwrap();
        assert!(count_line.contains("1 lens-rune instance examined"));
        assert!(count_line.contains("1 marginal"));
        assert!(text.contains(":grounded :hold_quantum"));
        assert!(text.contains("(paired: y-joint-v1)"));
        assert!(text.contains("surface-tier (V1 :hold_quantum)"));
    }

    #[test]
    fn render_text_emits_refusal_atom_on_orphan_marginal() {
        let findings = vec![InstanceFinding {
            lens_id: "orphan-marginal-v1".to_string(),
            spec_path: "arch/spec/tensor/o.machine.rune".to_string(),
            position: TensorPosition::Marginal,
            paired_with: None,
            verdict: InstanceVerdict::Refuted,
        }];
        let text = render_text(&findings, AggregateVerdict::SomeRefuted);
        assert!(text.contains(":refuted (:marginal_without_complementary_joint)"));
        assert!(text.contains("0 of 1 marginal-instances :grounded"));
        assert!(text.contains("1 :refuted"));
    }

    #[test]
    fn render_text_marks_unknown_position_as_not_gated() {
        let findings = vec![InstanceFinding {
            lens_id: "opaque-lens-v1".to_string(),
            spec_path: "arch/spec/tensor/o.machine.rune".to_string(),
            position: TensorPosition::Unknown,
            paired_with: None,
            verdict: InstanceVerdict::Grounded,
        }];
        let text = render_text(&findings, AggregateVerdict::AllGrounded);
        assert!(text.contains("position unknown"));
        assert!(text.contains("not gated at V1"));
        // Unknown does NOT count as a marginal; aggregate line shows 0 marginal-instances.
        assert!(text.contains("0 of 0 marginal-instances :grounded"));
    }

    #[test]
    fn render_text_carries_mu_when_no_instances() {
        let text = render_text(&[], AggregateVerdict::NoInstances);
        assert!(text.contains("0 lens-rune instances examined"));
        assert!(text.contains("1 :mu"));
    }

    #[test]
    fn refusal_reason_atom_set_is_closed_world() {
        // ADR-0203 + ADR-0314 §A b1 closed-world: the substrate-tooling
        // surface declares the future-semantic-discharge atoms even
        // though V1 cannot emit them. This is the forward-compatible
        // shape PT-4 follows.
        let _ = RefusalReason::MarginalWithoutComplementaryJoint;
        let _ = RefusalReason::JointFailsCoverThomasMutualInformation;
        let _ = RefusalReason::TensorPositionOutsideClosedWorld;
    }

    #[test]
    fn tensor_position_labels_match_v1_atom_set() {
        assert_eq!(TensorPosition::Marginal.label(), "marginal");
        assert_eq!(TensorPosition::Joint.label(), "joint");
        assert_eq!(TensorPosition::Unknown.label(), "unknown");
    }
}
