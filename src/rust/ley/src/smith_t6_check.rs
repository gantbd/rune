//! `bin/ley smith-t6-check` — substrate-tooling CLI verifier
//! that walks every lens-rune INSTANCE under `arch/spec/tensor/*.machine.rune`
//! and verifies each declares the three T6-required slots per the
//! ADR-0358 smith-functor T6 theorem at structural rune-shape layer.
//!
//! Phase 5 PT-6 parallelizable of build-tensordb v2v — sibling cycle to
//! PT-4 (ADR-0366 substrate-identity-chain-check) and PT-6
//! distinguishability (ADR-0370 distinguishability-check). Completes
//! the substrate-tooling sibling-CLI triad: preservation (ADR-0361)
//! + distinguishability (ADR-0360) + T6 (ADR-0358); each independent
//! invariant earns its own CLI surface admission per ADR-0362
//! Phase 4 architecture three-INDEPENDENT-invariants framing.
//!
//! ## V1 scope (STRUCTURAL — not semantic discharge)
//!
//! V1 verifies the rune-SHAPE of every lens-rune INSTANCE: each MUST
//! declare the three slots the T6 theorem quantifies over:
//!
//! - `lens-smith-functor-target` (T in `S(T) = η ∘ FN`)
//! - `lens-cofree-extract-fn`    (FN in `S(T) = η ∘ FN`)
//! - `lens-commutativity-witness` (η declaration site per ADR-0357)
//!
//! V1 does NOT verify Mac Lane CWM §III.4 universal property of
//! factorization at any actual smith-functor compilation; it does NOT
//! verify the named cofree-extract function resolves in the receiver's
//! Elixir codebase; it does NOT type-check the smith-functor-target
//! value against a substrate-internal target catalog. Those are
//! SEMANTIC discharges that defer per ADR-0264 earned-only (PT-2
//! `Pies.Tensordb.SmithT6Verifier` per ADR-0364 ships the BEAM-runtime
//! verifier rail at `:hold_quantum`).
//!
//! V1 verdicts are Belnap-shaped per
//! `[[project_pies_belnap_evaluator_mapping]]`:
//!
//! - `:grounded`     — all three T6 slots present with non-empty values
//!                     (Belnap T)
//! - `:refuted`      — at least one T6 slot missing (Belnap F) with
//!                     named refusal_reason atom
//!                     (`:smith_functor_target_missing` /
//!                      `:cofree_extract_fn_missing` /
//!                      `:commutativity_witness_missing`)
//! - `:hold_quantum` — admission tier per ADR-0264 (V1 carries this on
//!                     the aggregate verdict; per-instance verdicts are
//!                     bool-rail :grounded / :refuted)
//! - `:mu`           — no lens-rune instances detected at all (folklore
//!                     candidate — the substrate claims to carry T6
//!                     but has no instances to verify)
//!
//! Belnap Both is REFUSED at T6 per `[[feedback_bool_rail_no_skip]]`
//! at the V1 STRUCTURAL layer — present-and-absent for the same slot is
//! structurally impossible at substring presence. The V1 closed-world
//! refusal_reason set forward-declares additional atoms for future
//! SEMANTIC discharge (Mac Lane factorization violation; smith-functor
//! target unresolvable; commutativity witness violated) so the closed
//! world is forward-extended, never silently broadened.
//!
//! ## Theorem-vs-tool distinction (LOAD-BEARING)
//!
//! `arch/spec/tensor/smith-t6.machine.rune` (ADR-0358) declares the
//! THEOREM (the substrate-floor factorization statement);
//! `arch/spec/tensor/smith-t6-verifier.machine.rune` (ADR-0364 PT-2)
//! declares the BEAM-RUNTIME VERIFIER RAIL (Elixir module surface);
//! `arch/spec/tensor/smith-t6-check.machine.rune` (this cycle) declares
//! the CLI SUBSTRATE-TOOLING (Rust subcommand walking instance-bearer
//! runes + emitting structural T6-slot verdicts).
//!
//! The theorem is the WHAT (Mac Lane CWM §III.4 substrate-floor); the
//! verifier rail is the HOW-AT-BEAM-RUNTIME (per-invocation diagnostic);
//! the tool is the HOW-AT-CLI (per-walk structural). V1 tool does NOT
//! prove the theorem — V1 surfaces the rune-shape check so PT-5
//! composition + CI gates + pre-commit hooks can ride atop a stable
//! shape. Mirrors PT-4 invariant-vs-tool (ADR-0366) + PT-6
//! obligation-vs-tool (ADR-0370) precedents at the T6 axis.
//!
//! ## Instance-bearer discrimination (mirrors PT-4 + PT-6)
//!
//! V1 reuses the substrate-identity-chain-check + distinguishability-check
//! discrimination criterion verbatim — a `.machine.rune` file under
//! `arch/spec/tensor/` is a lens-rune INSTANCE bearer iff:
//!
//! 1. It contains a `(lens-id <name>-v<digit>)` token (the V1 instance
//!    disambiguator).
//! 2. Its `(machine <name> …)` head atom is NOT in the closed-world
//!    excluded set (grammar / catalog / theorem / verifier / rail /
//!    invariant / tool declarations).
//!
//! ## Cite
//!
//! ADR-0362 §"Phase 5 sequencing proposed" PT-6 parallelizable +
//! `[[project_pies_sketch_adr_ratify_cadence]]`;
//! ADR-0358 smith-functor T6 theorem (this verifies T6 slot SHAPE;
//! semantic discharge defers);
//! ADR-0366 PT-4 sibling precedent + ADR-0370 PT-6 sibling precedent
//! (mirror discipline at every load-bearing site);
//! ADR-0364 PT-2 SmithT6Verifier (BEAM-runtime sibling at distinct
//! surface; theorem-vs-verifier distinction precedent);
//! ADR-0357 lens-rune V1 grammar (instance discrimination);
//! ADR-0264 earned-only (V1 `:hold_quantum`);
//! ADR-0203 skip-not (closed-world atoms; refused-at-finding);
//! ADR-0269 single-thread (PT-6 within-precedent following PT-4 + PT-6
//! cadence);
//! ADR-0283 §1.b R2 tier-honesty;
//! ADR-0314 §A b1 (no `String.to_atom` on lens-id-extracted-from-rune);
//! ADR-0174 sexp parser substring honest path;
//! Mac Lane CWM §III.4 universal property of factorization :bool
//! LOAD-BEARING;
//! Belnap 1977 four-valued logic :bool;
//! `[[project_pies_belnap_evaluator_mapping]]`;
//! `[[feedback_bool_rail_no_skip]]` (T6 Both REFUSED);
//! Nygard 2011 ADR pattern.

use crate::Spec;
use std::fs;
use std::path::{Path, PathBuf};

/// The three T6-required slots per ADR-0358 §"The T6 theorem (precise
/// statement)". The theorem reads:
///
/// > For any lens-rune L = (lens-id, lens-version, lens-tensor-factors,
/// > lens-cofree-extract-fn FN, lens-smith-functor-target T,
/// > lens-commutativity-witness, lens-rosetta-context), the smith-functor
/// > compilation S(T) MUST factor through FN — i.e., there exists a
/// > morphism η such that S(T) = η ∘ FN.
///
/// V1 enforces presence (with non-empty value) of T, FN, and the
/// commutativity-witness declaration site for η. Slot order matches
/// ADR-0358's slot enumeration so the closed world is auditable.
/// Closed-world per ADR-0203 skip-not + ADR-0314 §A b1 — new slots
/// EARN a substrate-floor extension cycle citing both ADR-0357 grammar
/// extension AND this module. The check function inlines slot probes
/// for legible per-slot refusal_reason attribution; this constant
/// names the audit-surface for substrate-internal-consistency review
/// and unit-test enumeration per PT-4 + PT-6 precedent shape.
#[allow(dead_code)]
pub const REQUIRED_T6_SLOTS: &[&str] = &[
    "lens-smith-functor-target",
    "lens-cofree-extract-fn",
    "lens-commutativity-witness",
];

/// The closed-world set of machine-form names that are NOT lens-rune
/// instance bearers. Mirrors PT-4 substrate_identity_chain_check.rs +
/// PT-6 distinguishability_check.rs verbatim; substrate-internal
/// consistency floor — all three substrate-tooling CLIs must share the
/// same exclusion criterion or one would silently audit another's
/// companion rune. Extension EARNS a substrate-touching commit citing
/// all three modules.
const EXCLUDED_MACHINE_NAMES: &[&str] = &[
    "lens-grammar",
    "lens-catalog",
    "smith-t6",
    "smith-t6-verifier",
    "preservation-rail",
    "distinguishability-rail",
    "substrate-identity-chain-preservation",
    "substrate-identity-chain-check",
    "distinguishability-check",
    // This cycle's own companion rune — substrate-internal-consistency
    // floor with PT-4 + PT-6 (both exclude their own + each other's
    // companions). The rune mentions `(lens-id <id>-v<digit>)` as
    // grammar prose in its values block; naming the exclusion
    // explicitly closes the substrate-internal-consistency gap.
    "smith-t6-check",
];

/// Per-instance verdict — Belnap T or F at the T6-slot SHAPE layer.
/// V1 :hold_quantum admission rides at the AGGREGATE layer per PT-4 +
/// PT-6 precedent; per-instance verdicts are bool-rail.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum InstanceVerdict {
    /// All three T6 slots present with non-empty values (Belnap T).
    Grounded,
    /// At least one T6 slot missing or empty (Belnap F).
    Refuted,
}

impl InstanceVerdict {
    /// Stable atom-form label per ADR-0290 BLUF + substrate's closed-world
    /// verdict-atom convention.
    #[allow(dead_code)]
    pub fn label(self) -> &'static str {
        match self {
            InstanceVerdict::Grounded => ":grounded",
            InstanceVerdict::Refuted => ":refuted",
        }
    }
}

/// The closed-world refusal_reason set per ADR-0203 + ADR-0314 §A b1.
/// V1 emits the first three atoms at the per-instance layer when a T6
/// slot is missing. The remaining atoms declare for future-semantic-
/// discharge; V1 cannot structurally emit them (the closed world is
/// forward-extended at semantic discharge landing) — naming them
/// upfront preserves substrate-internal consistency with PT-4 + PT-6
/// same discipline.
#[allow(dead_code)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RefusalReason {
    /// V1 fires this — `(lens-smith-functor-target …)` slot absent
    /// or empty value.
    SmithFunctorTargetMissing,
    /// V1 fires this — `(lens-cofree-extract-fn …)` slot absent or
    /// empty value.
    CofreeExtractFnMissing,
    /// V1 fires this — `(lens-commutativity-witness …)` slot absent
    /// or empty value.
    CommutativityWitnessMissing,
    /// Declared closed-world atom for future semantic discharge:
    /// the smith-functor compilation S(T) does NOT factor through
    /// the named FN per ADR-0358 §"Failure modes T6 catches"
    /// `:projection_morphism_does_not_factor`. V1 does not emit;
    /// declared for forward compatibility per ADR-0358 + the
    /// `[[project_pies_sketch_adr_ratify_cadence]]` discipline.
    #[allow(dead_code)]
    ProjectionMorphismDoesNotFactor,
    /// Declared for future semantic discharge:
    /// `:smith_functor_target_unresolvable` per ADR-0358 — T does
    /// not resolve to a smith-functor target in receiver toolchain.
    #[allow(dead_code)]
    SmithFunctorTargetUnresolvable,
    /// Declared for future semantic discharge:
    /// `:commutativity_witness_violated` per ADR-0358 — multiple
    /// lens-runes citing the same engram fail to commute under
    /// ADR-0186 §7 IVO-injection.
    #[allow(dead_code)]
    CommutativityWitnessViolated,
}

impl RefusalReason {
    /// The atom-form label per ADR-0203 + ADR-0290 BLUF — exposed for
    /// CLI emission. Only the three V1-emittable variants are reachable
    /// in normal operation; forward-declared variants are honest
    /// substrate-floor declarations per ADR-0314 §A b1 closed-world.
    pub fn atom(self) -> &'static str {
        match self {
            RefusalReason::SmithFunctorTargetMissing => ":smith_functor_target_missing",
            RefusalReason::CofreeExtractFnMissing => ":cofree_extract_fn_missing",
            RefusalReason::CommutativityWitnessMissing => ":commutativity_witness_missing",
            RefusalReason::ProjectionMorphismDoesNotFactor => {
                ":projection_morphism_does_not_factor"
            }
            RefusalReason::SmithFunctorTargetUnresolvable => ":smith_functor_target_unresolvable",
            RefusalReason::CommutativityWitnessViolated => ":commutativity_witness_violated",
        }
    }
}

/// A single examined lens-rune INSTANCE finding.
#[derive(Debug, Clone)]
pub struct InstanceFinding {
    pub lens_id: String,
    /// Workspace-relative path of the bearing rune. Carried for
    /// deterministic sort + future JSON emission per PT-4 precedent;
    /// V1 renderer surfaces lens_id + bearer-basename + slot values
    /// (target + extract).
    pub spec_path: String,
    /// The extracted `lens-smith-functor-target` value (None when
    /// slot absent → contributes to :refuted).
    pub smith_functor_target: Option<String>,
    /// The extracted `lens-cofree-extract-fn` value (None when slot
    /// absent → contributes to :refuted).
    pub cofree_extract_fn: Option<String>,
    /// True iff a `(lens-commutativity-witness <value>)` form is
    /// present with non-empty value. The witness names tend to be
    /// long sentence-shaped strings (ADR-0357 §Examples shows e.g.
    /// `weapon-vs-forge-joint-projection-v1-DOES-NOT-commute-with-...`),
    /// so V1 stores only presence/absence rather than the value
    /// itself — the renderer never surfaces the witness verbatim.
    /// Carried for future JSON emission + PT-5 dispatcher composition
    /// per PT-4 + PT-6 precedent; V1 renderer does not surface it.
    #[allow(dead_code)]
    pub commutativity_witness_present: bool,
    pub verdict: InstanceVerdict,
    /// Named refusal atoms accumulated when slots are missing.
    /// Empty on :grounded findings. Aggregated to support BLUF
    /// emission and downstream auditability.
    pub refusal_reasons: Vec<RefusalReason>,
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

/// Errors raised by the smith-t6-check pass. Caller maps to exit code
/// per ADR-0203 skip-not (refuse-not-skip).
#[derive(Debug)]
pub enum SmithT6CheckError {
    /// A `(spec arch/spec/tensor/*.machine.rune …)` entry was declared
    /// in the ledger but the file does not exist on disk. Distinct
    /// from the audit suite's orphan-rune surface (ADR-0257); this
    /// fail-closes early so the T6-slot check has every declared
    /// instance under examination.
    SpecFileMissing { path: PathBuf },
    /// The file exists but could not be read.
    SpecReadError {
        path: PathBuf,
        reason: std::io::Error,
    },
}

impl std::fmt::Display for SmithT6CheckError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            SmithT6CheckError::SpecFileMissing { path } => write!(
                f,
                "smith-t6-check: declared spec file missing on disk: {} \
                 (refuse-not-skip per ADR-0203; T6-slot check requires every \
                 declared tensor-spec to exist so the substrate-floor T6 \
                 theorem (ADR-0358) has every instance under examination)",
                path.display()
            ),
            SmithT6CheckError::SpecReadError { path, reason } => write!(
                f,
                "smith-t6-check: failed to read {}: {} \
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
) -> Result<(Vec<InstanceFinding>, AggregateVerdict), Vec<SmithT6CheckError>> {
    let mut findings: Vec<InstanceFinding> = Vec::new();
    let mut errs: Vec<SmithT6CheckError> = Vec::new();

    // Filter to tensor specs only; mirrors PT-4 + PT-6 scope discipline.
    let mut tensor_specs: Vec<&Spec> = specs
        .iter()
        .filter(|s| is_tensor_machine_rune(&s.path))
        .collect();
    tensor_specs.sort_by(|a, b| a.path.cmp(&b.path));

    for spec in tensor_specs {
        let abs = workspace_root.join(&spec.path);
        if !abs.exists() {
            errs.push(SmithT6CheckError::SpecFileMissing { path: abs });
            continue;
        }
        let content = match fs::read_to_string(&abs) {
            Ok(s) => s,
            Err(e) => {
                errs.push(SmithT6CheckError::SpecReadError {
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

        let smith_functor_target = extract_slot_value(&content, "lens-smith-functor-target");
        let cofree_extract_fn = extract_slot_value(&content, "lens-cofree-extract-fn");
        let commutativity_witness_present =
            extract_slot_value(&content, "lens-commutativity-witness").is_some();

        let mut refusal_reasons: Vec<RefusalReason> = Vec::new();
        if smith_functor_target.is_none() {
            refusal_reasons.push(RefusalReason::SmithFunctorTargetMissing);
        }
        if cofree_extract_fn.is_none() {
            refusal_reasons.push(RefusalReason::CofreeExtractFnMissing);
        }
        if !commutativity_witness_present {
            refusal_reasons.push(RefusalReason::CommutativityWitnessMissing);
        }
        let verdict = if refusal_reasons.is_empty() {
            InstanceVerdict::Grounded
        } else {
            InstanceVerdict::Refuted
        };

        findings.push(InstanceFinding {
            lens_id,
            spec_path: spec.path.clone(),
            smith_functor_target,
            cofree_extract_fn,
            commutativity_witness_present,
            verdict,
            refusal_reasons,
        });
    }

    if !errs.is_empty() {
        return Err(errs);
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
/// tool name first, count second, per-instance lines with extracted
/// (target, extract) values for grounded findings or missing-slot
/// refusal_reason atoms for refused findings, aggregate verdict last.
/// Mirrors PT-4 + PT-6 emission shape so downstream composition (CI
/// gates, PT-5 dispatcher) rides a stable shape across all three
/// substrate-tooling CLIs.
pub fn render_text(findings: &[InstanceFinding], aggregate: AggregateVerdict) -> String {
    let mut out = String::new();
    out.push_str("ley smith-t6-check\n");
    let n = findings.len();
    let suffix = if n == 1 { "instance" } else { "instances" };
    out.push_str(&format!("  {} lens-rune {} examined:\n", n, suffix));

    let grounded = findings
        .iter()
        .filter(|f| f.verdict == InstanceVerdict::Grounded)
        .count();
    let refuted = findings
        .iter()
        .filter(|f| f.verdict == InstanceVerdict::Refuted)
        .count();

    for f in findings {
        let bearer = Path::new(&f.spec_path)
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or(&f.spec_path);
        match f.verdict {
            InstanceVerdict::Grounded => {
                let target = f.smith_functor_target.as_deref().unwrap_or("<missing>");
                let extract = f.cofree_extract_fn.as_deref().unwrap_or("<missing>");
                out.push_str(&format!(
                    "    {} ({}) \u{2500} :grounded :hold_quantum\n",
                    f.lens_id, bearer
                ));
                out.push_str(&format!(
                    "      (target: {}; extract: {})\n",
                    target, extract
                ));
            }
            InstanceVerdict::Refuted => {
                let atoms: Vec<&str> = f.refusal_reasons.iter().map(|r| r.atom()).collect();
                out.push_str(&format!(
                    "    {} ({}) \u{2500} :refuted ({})\n",
                    f.lens_id,
                    bearer,
                    atoms.join(", ")
                ));
            }
        }
    }

    let mu_count = match aggregate {
        AggregateVerdict::NoInstances => 1,
        _ => 0,
    };
    let total_for_summary = if mu_count == 1 { 1 } else { n };
    out.push_str(&format!(
        "  verdict: {} of {} :grounded; {} :refuted; {} :mu; surface-tier (V1 :hold_quantum)\n",
        grounded, total_for_summary, refuted, mu_count
    ));
    out
}

/// True iff `path` is a `.machine.rune` file under `arch/spec/tensor/`.
fn is_tensor_machine_rune(path: &str) -> bool {
    path.starts_with("arch/spec/tensor/") && path.ends_with(".machine.rune")
}

/// True iff the file content is a lens-rune INSTANCE bearer per the V1
/// discrimination criterion. Mirrors PT-4 + PT-6.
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

/// Extract the value following `(<slot> ` up to the next whitespace
/// or close-paren. Returns None when the slot is absent OR when its
/// value is empty. V1 honest path per ADR-0174 (substring not
/// full-sexp parse).
///
/// The slot values for T6 ride in prose inside the rosetta examples
/// block (e.g. `+ (lens-cofree-extract-fn Pies.Tensordb.Lens.…) +`);
/// V1 picks up the FIRST occurrence with a non-empty value. ADR-0357
/// names the slots as future top-level forms (not yet realized at V1
/// grammar — the worked examples carry them in prose); the substring
/// discriminator handles both the prose-carrying-in-examples and
/// future-top-level shapes uniformly.
fn extract_slot_value(content: &str, slot: &str) -> Option<String> {
    let needle = format!("({} ", slot);
    let mut search_from = 0;
    while let Some(rel) = content[search_from..].find(&needle) {
        let absolute = search_from + rel;
        let after = &content[absolute + needle.len()..];
        let value: String = after
            .chars()
            .take_while(|c| !c.is_whitespace() && *c != ')')
            .collect();
        if !value.is_empty() {
            return Some(value);
        }
        search_from = absolute + needle.len();
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{ImplementsRef, Status};

    fn tensor_spec(path: &str) -> Spec {
        Spec {
            path: path.to_string(),
            status: Status::Accepted,
            implements: vec![ImplementsRef::Adr(358)],
            compiles_to: Vec::new(),
        }
    }

    #[test]
    fn required_t6_slots_remain_closed_world_three_per_adr_0358() {
        // ADR-0203 closed-world: REQUIRED_T6_SLOTS is the three named
        // slots T6 quantifies over (T + FN + commutativity-witness η
        // declaration site). Adding a new substrate-floor T6 slot
        // earns a substrate-touching ADR cycle extending both
        // ADR-0357 grammar AND this check.
        assert_eq!(REQUIRED_T6_SLOTS.len(), 3);
        for slot in &[
            "lens-smith-functor-target",
            "lens-cofree-extract-fn",
            "lens-commutativity-witness",
        ] {
            assert!(
                REQUIRED_T6_SLOTS.contains(slot),
                "{} must be in REQUIRED_T6_SLOTS",
                slot
            );
        }
    }

    #[test]
    fn excluded_machine_names_includes_pt4_pt6_and_self() {
        // ADR-0203 closed-world: PT-4 + PT-6 + PT-6-T6 companions all
        // excluded so no substrate-tooling CLI audits another's
        // companion rune. V1 ships 10 entries.
        assert!(EXCLUDED_MACHINE_NAMES.contains(&"substrate-identity-chain-check"));
        assert!(EXCLUDED_MACHINE_NAMES.contains(&"distinguishability-check"));
        assert!(EXCLUDED_MACHINE_NAMES.contains(&"smith-t6-check"));
        assert_eq!(EXCLUDED_MACHINE_NAMES.len(), 10);
    }

    #[test]
    fn extract_slot_value_finds_first_non_empty_value() {
        let src = "(lens-smith-functor-target elixir-genserver-state-projection)";
        assert_eq!(
            extract_slot_value(src, "lens-smith-functor-target"),
            Some("elixir-genserver-state-projection".to_string())
        );
    }

    #[test]
    fn extract_slot_value_handles_cofree_extract_fn_dotted_value() {
        let src = "+ (lens-cofree-extract-fn Pies.Tensordb.Lens.MassEnergyMarginal.extract) +";
        assert_eq!(
            extract_slot_value(src, "lens-cofree-extract-fn"),
            Some("Pies.Tensordb.Lens.MassEnergyMarginal.extract".to_string())
        );
    }

    #[test]
    fn extract_slot_value_returns_none_on_absent_slot() {
        let src = "(some-other-slot value)";
        assert_eq!(extract_slot_value(src, "lens-smith-functor-target"), None);
    }

    #[test]
    fn extract_slot_value_skips_empty_value_continues_to_next() {
        // `(lens-cofree-extract-fn )` with empty value at offset 0
        // followed by `(lens-cofree-extract-fn Real.fn)` later — V1
        // returns the real one. Honest path per ADR-0203 skip-not at
        // the empty-value boundary (empty isn't a value, walk on).
        let src = "(lens-cofree-extract-fn ) (lens-cofree-extract-fn Real.fn)";
        assert_eq!(
            extract_slot_value(src, "lens-cofree-extract-fn"),
            Some("Real.fn".to_string())
        );
    }

    #[test]
    fn refusal_reason_atoms_are_closed_world() {
        // ADR-0203 + ADR-0314 §A b1 closed-world: V1 emittable atoms
        // are bool-prefixed; forward-declared atoms ride the same
        // typed set so the closed world is forward-extended.
        assert_eq!(
            RefusalReason::SmithFunctorTargetMissing.atom(),
            ":smith_functor_target_missing"
        );
        assert_eq!(
            RefusalReason::CofreeExtractFnMissing.atom(),
            ":cofree_extract_fn_missing"
        );
        assert_eq!(
            RefusalReason::CommutativityWitnessMissing.atom(),
            ":commutativity_witness_missing"
        );
        // Forward-declared for future semantic discharge.
        assert_eq!(
            RefusalReason::ProjectionMorphismDoesNotFactor.atom(),
            ":projection_morphism_does_not_factor"
        );
        assert_eq!(
            RefusalReason::SmithFunctorTargetUnresolvable.atom(),
            ":smith_functor_target_unresolvable"
        );
        assert_eq!(
            RefusalReason::CommutativityWitnessViolated.atom(),
            ":commutativity_witness_violated"
        );
    }

    #[test]
    fn is_instance_bearer_admits_worked_lens_instance() {
        let src = "\
            (machine compound-element-lattice\n\
              (lens-id mass-energy-marginal-projection-v1)\n\
              ...)";
        assert!(is_instance_bearer(src));
    }

    #[test]
    fn is_instance_bearer_refuses_each_excluded_machine_family() {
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
    fn run_returns_no_instances_when_specs_empty() {
        let tmp = std::env::temp_dir().join(format!("ley-t6-empty-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(&tmp).unwrap();
        let (findings, aggregate) = run(&[], &tmp).unwrap();
        assert!(findings.is_empty());
        assert_eq!(aggregate, AggregateVerdict::NoInstances);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_grounds_instance_with_all_three_t6_slots() {
        let tmp = std::env::temp_dir().join(format!("ley-t6-grounded-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        fs::write(
            tmp.join(spec_path),
            "(machine compound-element-lattice\n\
              (rosetta\n\
                (examples\n\
                  \"the worked instance — (lens-id mass-energy-marginal-projection-v1) \
                  + (lens-smith-functor-target elixir-genserver-state-projection) \
                  + (lens-cofree-extract-fn Pies.Tensordb.Lens.MassEnergyMarginal.extract) \
                  + (lens-commutativity-witness named-witness-here) — tail\")))",
        )
        .unwrap();
        let specs = vec![tensor_spec(spec_path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].lens_id, "mass-energy-marginal-projection-v1");
        assert_eq!(
            findings[0].smith_functor_target.as_deref(),
            Some("elixir-genserver-state-projection")
        );
        assert_eq!(
            findings[0].cofree_extract_fn.as_deref(),
            Some("Pies.Tensordb.Lens.MassEnergyMarginal.extract")
        );
        assert!(findings[0].commutativity_witness_present);
        assert_eq!(findings[0].verdict, InstanceVerdict::Grounded);
        assert!(findings[0].refusal_reasons.is_empty());
        assert_eq!(aggregate, AggregateVerdict::AllGrounded);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_refutes_instance_missing_smith_functor_target() {
        let tmp = std::env::temp_dir().join(format!("ley-t6-no-target-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        // Missing lens-smith-functor-target.
        fs::write(
            tmp.join(spec_path),
            "(machine compound-element-lattice\n\
              (rosetta\n\
                (examples\n\
                  \"(lens-id mass-energy-marginal-projection-v1) \
                  + (lens-cofree-extract-fn Pies.Tensordb.Lens.MassEnergyMarginal.extract) \
                  + (lens-commutativity-witness witness)\")))",
        )
        .unwrap();
        let specs = vec![tensor_spec(spec_path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].verdict, InstanceVerdict::Refuted);
        assert!(findings[0]
            .refusal_reasons
            .contains(&RefusalReason::SmithFunctorTargetMissing));
        assert_eq!(findings[0].refusal_reasons.len(), 1);
        assert_eq!(aggregate, AggregateVerdict::SomeRefuted);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_refutes_instance_missing_cofree_extract_fn() {
        let tmp = std::env::temp_dir().join(format!("ley-t6-no-extract-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        // Missing lens-cofree-extract-fn.
        fs::write(
            tmp.join(spec_path),
            "(machine compound-element-lattice\n\
              (rosetta\n\
                (examples\n\
                  \"(lens-id mass-energy-marginal-projection-v1) \
                  + (lens-smith-functor-target elixir-genserver-state-projection) \
                  + (lens-commutativity-witness witness)\")))",
        )
        .unwrap();
        let specs = vec![tensor_spec(spec_path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].verdict, InstanceVerdict::Refuted);
        assert!(findings[0]
            .refusal_reasons
            .contains(&RefusalReason::CofreeExtractFnMissing));
        assert_eq!(aggregate, AggregateVerdict::SomeRefuted);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_refutes_instance_missing_commutativity_witness() {
        let tmp = std::env::temp_dir().join(format!("ley-t6-no-witness-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        // Missing lens-commutativity-witness.
        fs::write(
            tmp.join(spec_path),
            "(machine compound-element-lattice\n\
              (rosetta\n\
                (examples\n\
                  \"(lens-id mass-energy-marginal-projection-v1) \
                  + (lens-smith-functor-target elixir-genserver-state-projection) \
                  + (lens-cofree-extract-fn Pies.Tensordb.Lens.MassEnergyMarginal.extract)\")))",
        )
        .unwrap();
        let specs = vec![tensor_spec(spec_path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].verdict, InstanceVerdict::Refuted);
        assert!(findings[0]
            .refusal_reasons
            .contains(&RefusalReason::CommutativityWitnessMissing));
        assert_eq!(aggregate, AggregateVerdict::SomeRefuted);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_refutes_instance_missing_all_three_t6_slots() {
        let tmp = std::env::temp_dir().join(format!("ley-t6-no-slots-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        // Bare instance — no T6 slots.
        fs::write(
            tmp.join(spec_path),
            "(machine compound-element-lattice\n\
              (lens-id mass-energy-marginal-projection-v1))",
        )
        .unwrap();
        let specs = vec![tensor_spec(spec_path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].verdict, InstanceVerdict::Refuted);
        assert_eq!(findings[0].refusal_reasons.len(), 3);
        assert!(findings[0]
            .refusal_reasons
            .contains(&RefusalReason::SmithFunctorTargetMissing));
        assert!(findings[0]
            .refusal_reasons
            .contains(&RefusalReason::CofreeExtractFnMissing));
        assert!(findings[0]
            .refusal_reasons
            .contains(&RefusalReason::CommutativityWitnessMissing));
        assert_eq!(aggregate, AggregateVerdict::SomeRefuted);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_skips_excluded_machine_families() {
        // A smith-t6-verifier rune mentions slot names in prose
        // describing what it verifies; it must NOT be counted as an
        // instance bearer.
        let tmp = std::env::temp_dir().join(format!("ley-t6-skip-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/smith-t6-verifier.machine.rune";
        fs::write(
            tmp.join(spec_path),
            "(machine smith-t6-verifier\n\
              (rosetta\n\
                (intent \"verifies (lens-smith-functor-target T) factorization for (lens-id sample-v1)\")))",
        )
        .unwrap();
        let specs = vec![tensor_spec(spec_path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert!(findings.is_empty());
        assert_eq!(aggregate, AggregateVerdict::NoInstances);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_refuses_missing_spec_file() {
        let tmp = std::env::temp_dir().join(format!("ley-t6-missing-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        // Do not create the file — only declare it.
        let specs = vec![tensor_spec(spec_path)];
        let result = run(&specs, &tmp);
        assert!(result.is_err(), "missing spec file must error, not skip");
        let errs = result.unwrap_err();
        assert!(errs
            .iter()
            .any(|e| matches!(e, SmithT6CheckError::SpecFileMissing { .. })));
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_aggregates_two_instances_deterministically() {
        let tmp = std::env::temp_dir().join(format!("ley-t6-sort-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let path_a = "arch/spec/tensor/compound-element-lattice.machine.rune";
        let path_b = "arch/spec/tensor/weapon-vs-forge-distinguishability.machine.rune";
        let t6_block = "(lens-smith-functor-target T) \
                        (lens-cofree-extract-fn M.f) \
                        (lens-commutativity-witness w)";
        fs::write(
            tmp.join(path_a),
            format!(
                "(machine compound-element-lattice\n  (lens-id a-marginal-v1) {})",
                t6_block
            ),
        )
        .unwrap();
        fs::write(
            tmp.join(path_b),
            format!(
                "(machine weapon-vs-forge-distinguishability\n  (lens-id b-joint-v1) {})",
                t6_block
            ),
        )
        .unwrap();
        // Declare in reverse to verify path-sort.
        let specs = vec![tensor_spec(path_b), tensor_spec(path_a)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 2);
        assert_eq!(findings[0].spec_path, path_a);
        assert_eq!(findings[1].spec_path, path_b);
        assert_eq!(aggregate, AggregateVerdict::AllGrounded);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn render_text_leads_with_tool_name_per_bluf() {
        let findings = vec![InstanceFinding {
            lens_id: "x-v1".to_string(),
            spec_path: "arch/spec/tensor/x.machine.rune".to_string(),
            smith_functor_target: Some("target-x".to_string()),
            cofree_extract_fn: Some("Mod.fn".to_string()),
            commutativity_witness_present: true,
            verdict: InstanceVerdict::Grounded,
            refusal_reasons: Vec::new(),
        }];
        let text = render_text(&findings, AggregateVerdict::AllGrounded);
        let mut lines = text.lines();
        assert_eq!(lines.next(), Some("ley smith-t6-check"));
        let count_line = lines.next().unwrap();
        assert!(count_line.contains("1 lens-rune instance examined"));
        assert!(text.contains(":grounded :hold_quantum"));
        assert!(text.contains("(target: target-x; extract: Mod.fn)"));
        assert!(text.contains("surface-tier (V1 :hold_quantum)"));
    }

    #[test]
    fn render_text_carries_refusal_atoms_on_refuted() {
        let findings = vec![InstanceFinding {
            lens_id: "y-v1".to_string(),
            spec_path: "arch/spec/tensor/y.machine.rune".to_string(),
            smith_functor_target: None,
            cofree_extract_fn: None,
            commutativity_witness_present: false,
            verdict: InstanceVerdict::Refuted,
            refusal_reasons: vec![
                RefusalReason::SmithFunctorTargetMissing,
                RefusalReason::CofreeExtractFnMissing,
                RefusalReason::CommutativityWitnessMissing,
            ],
        }];
        let text = render_text(&findings, AggregateVerdict::SomeRefuted);
        assert!(text.contains(":smith_functor_target_missing"));
        assert!(text.contains(":cofree_extract_fn_missing"));
        assert!(text.contains(":commutativity_witness_missing"));
        assert!(text.contains("0 of 1 :grounded"));
        assert!(text.contains("1 :refuted"));
    }

    #[test]
    fn render_text_carries_mu_when_no_instances() {
        let text = render_text(&[], AggregateVerdict::NoInstances);
        assert!(text.contains("0 lens-rune instances examined"));
        assert!(text.contains("1 :mu"));
    }

    #[test]
    fn instance_verdict_labels_match_atom_convention() {
        assert_eq!(InstanceVerdict::Grounded.label(), ":grounded");
        assert_eq!(InstanceVerdict::Refuted.label(), ":refuted");
    }
}
