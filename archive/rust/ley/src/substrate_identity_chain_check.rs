//! `bin/ley substrate-identity-chain-check` — substrate-tooling CLI verifier
//! that walks every lens-rune INSTANCE under `arch/spec/tensor/*.machine.rune`
//! and verifies each declares the four ADR-0357 lens-rune V1 grammar slots
//! the ADR-0361 substrate-identity-chain preservation invariant rides on.
//!
//! Phase 5 PT-4 of build-tensordb v2v per ADR-0362 §"Phase 5 sequencing
//! proposed" PT-4 verbatim. PT-1 (LensCatalog) + PT-2 (SmithT6Verifier) +
//! PT-3 (PreservationRail + DistinguishabilityRail) ratified upstream;
//! PT-4 ships the substrate-tooling CLI verifier that exercises
//! catalog-level invariants from CLI (substrate-side verification —
//! bool-rail tooling).
//!
//! ## V1 scope (STRUCTURAL — not semantic discharge)
//!
//! V1 verifies the rune-SHAPE of every lens-rune INSTANCE the substrate
//! has admitted at `arch/spec/tensor/*.machine.rune`. It does NOT verify
//! that the named cofree-extract function actually preserves identity,
//! that the tensor factors are mutually independent, that the commutativity
//! witness holds at the smith-functor compilation target, or that the
//! rosetta context is well-formed. Those are SEMANTIC discharges that
//! defer per ADR-0264 earned-only (PT-3 PreservationRail ships an
//! Elixir runtime surface for the same invariant at `:hold_quantum`).
//!
//! V1 verdicts are Belnap-shaped per ADR-0361 + ADR-0287 +
//! `[[project_pies_belnap_evaluator_mapping]]`:
//!
//! - `:grounded`     — all four slots present (Belnap T)
//! - `:refuted`      — at least one slot missing (Belnap F)
//! - `:hold_quantum` — admission tier per ADR-0264 (V1 carries this on the
//!                     overall verdict; per-instance verdicts are
//!                     :grounded / :refuted)
//! - `:mu`           — no lens-rune instances detected at all (folklore
//!                     candidate — the substrate claims to carry the
//!                     invariant but has no instances to verify)
//!
//! Belnap Both is REFUSED at preservation per
//! `[[feedback_bool_rail_no_skip]]` + ADR-0361 (preservation Both is
//! bool-rail-broken kill-on-sight). The V1 check has no path to emit
//! Both — present-and-absent for the same slot is structurally
//! impossible at substring layer.
//!
//! ## Instance-bearer discrimination
//!
//! `arch/spec/tensor/` carries nine `.machine.rune` files (as of V1):
//! grammar declarations (`lens-grammar`), runtime catalog
//! (`lens-catalog`), theorem declarations (`smith-t6`), verifier rail
//! surfaces (`smith-t6-verifier`), preservation + distinguishability
//! rail surfaces (`preservation-rail`, `distinguishability-rail`), the
//! preservation invariant declaration (`substrate-identity-chain-preservation`),
//! and the two worked examples that carry the actual lens-rune
//! INSTANCES (`compound-element-lattice` bears
//! `mass-energy-marginal-projection-v1`; `weapon-vs-forge-distinguishability`
//! bears `weapon-vs-forge-joint-projection-v1`).
//!
//! The structural discriminator at V1:
//!
//! 1. The file contains a `(lens-id <name>-v<N>)` token (substring-grep
//!    for `(lens-id ` followed by an id with a `-v<digit>` suffix).
//! 2. The machine-form name (the head atom after `(machine `) is NOT in
//!    the closed-world excluded set
//!    (`lens-grammar`, `lens-catalog`, `smith-t6`, `smith-t6-verifier`,
//!    `preservation-rail`, `distinguishability-rail`,
//!    `substrate-identity-chain-preservation`).
//!
//! Both conditions must hold (V1 conjunction). The excluded set is
//! closed-world per ADR-0203 skip-not — adding a new substrate-floor
//! grammar / theorem / rail / verifier rune EARNS extending this set
//! (substrate-touching commit cites ADR-0362 + this module).
//!
//! ## Cite
//!
//! ADR-0362 §"Phase 5 sequencing proposed" PT-4 verbatim;
//! ADR-0361 substrate-identity-chain preservation invariant
//! (this verifies);
//! ADR-0365 PreservationRail (PT-3 Elixir sibling surface;
//! catalog-level identity-axis invariant);
//! ADR-0363 + ADR-0364 + ADR-0357 + ADR-0186 §6/§7 LOAD-BEARING;
//! ADR-0344 v2v Phase 5 prototyping;
//! ADR-0264 earned-only (V1 :hold_quantum);
//! ADR-0203 skip-not (closed-world atoms; refused-at-finding);
//! ADR-0269 single-thread (PT-4 within-precedent following PT-3 cadence);
//! ADR-0283 §1.b R2 tier-honesty;
//! Mac Lane CWM §III.4 universal property of factorization :bool;
//! Belnap 1977 four-valued logic :bool;
//! `[[project_pies_belnap_evaluator_mapping]]`;
//! `[[feedback_bool_rail_no_skip]]` (preservation Both REFUSED);
//! `[[project_pies_sketch_adr_ratify_cadence]]`;
//! Nygard 2011 ADR pattern.

use crate::Spec;
use std::fs;
use std::path::{Path, PathBuf};

/// The four ADR-0357 lens-rune V1 grammar slots the substrate-identity-chain
/// preservation invariant rides on. Closed-world per ADR-0203 skip-not;
/// new slots EARN a substrate-floor extension cycle.
pub const REQUIRED_SLOTS: &[&str] = &[
    "lens-cofree-extract-fn",
    "lens-tensor-factors",
    "lens-commutativity-witness",
    "lens-rosetta-context",
];

/// The closed-world set of machine-form names that are NOT lens-rune
/// instance bearers (they're grammar / catalog / theorem / verifier /
/// rail / invariant declarations). Adding a new substrate-floor rune
/// here is a substrate-touching commit — refuse silent extension.
const EXCLUDED_MACHINE_NAMES: &[&str] = &[
    "lens-grammar",
    "lens-catalog",
    "smith-t6",
    "smith-t6-verifier",
    "preservation-rail",
    "distinguishability-rail",
    "substrate-identity-chain-preservation",
    // ADR-0366 PT-4 itself — the tool's own companion rune is NOT an
    // instance bearer (tool-vs-invariant distinction LOAD-BEARING per
    // the rune itself). The rune mentions `(lens-id <id>-v<digit>)` as
    // grammar prose in its values block describing the V1 discrimination
    // criterion; the substring `<` after `-v` is not a digit so the V1
    // discrimination naturally skips it, but naming the exclusion
    // explicitly closes the substrate-internal-consistency gap.
    "substrate-identity-chain-check",
];

/// Per-instance verdict — Belnap T or F at the rune-shape layer.
/// V1 :hold_quantum admission rides at the AGGREGATE-VERDICT layer
/// (the overall tool emits `:hold_quantum` to signal "rune-shape check
/// only — not semantic discharge"); per-instance verdicts are bool-rail
/// (all four slots present, or at least one missing).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum InstanceVerdict {
    /// All four required slots present (Belnap T).
    Grounded,
    /// At least one required slot missing (Belnap F).
    Refuted,
}

impl InstanceVerdict {
    /// Stable atom-form label per ADR-0290 BLUF + the substrate's
    /// closed-world verdict-atom convention. Available for callers that
    /// surface verdicts outside the V1 text renderer (e.g. future JSON
    /// emission; PT-5 dispatcher composition).
    #[allow(dead_code)]
    pub fn label(self) -> &'static str {
        match self {
            InstanceVerdict::Grounded => ":grounded",
            InstanceVerdict::Refuted => ":refuted",
        }
    }
}

/// A single examined lens-rune INSTANCE. `lens_id` is the addressable
/// identifier the rune declared (e.g. `mass-energy-marginal-projection-v1`);
/// `spec_path` is the workspace-relative path to the bearing
/// `.machine.rune` file; `missing_slots` enumerates which of
/// `REQUIRED_SLOTS` were absent.
#[derive(Debug, Clone)]
pub struct InstanceFinding {
    pub lens_id: String,
    pub spec_path: String,
    pub missing_slots: Vec<String>,
    pub verdict: InstanceVerdict,
}

/// Aggregate verdict for the CLI emission. V1 carries `:hold_quantum`
/// alongside the bool-rail per-instance verdicts per ADR-0264 earned-only:
/// the tool surfaces the rune-SHAPE check; SEMANTIC discharge defers.
/// `:mu` fires when the substrate has NO instance-bearer runes — that
/// is a folklore candidate (the invariant has nothing to verify against).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AggregateVerdict {
    /// At least one instance examined, zero refused.
    AllGrounded,
    /// At least one instance examined, at least one refused.
    SomeRefuted,
    /// Zero instances examined — folklore candidate.
    NoInstances,
}

/// Errors raised by the substrate-identity-chain-check pass.
/// Caller maps to exit code per ADR-0203 skip-not (refuse-not-skip).
#[derive(Debug)]
pub enum SubstrateIdentityChainCheckError {
    /// A `(spec arch/spec/tensor/*.machine.rune …)` entry was declared in
    /// the ledger but the file does not exist on disk. The audit suite
    /// (ADR-0257) owns generic orphan-rune detection; this surface
    /// fails-closed for the tensor-spec subset to avoid silently
    /// excluding declared instances from verification.
    SpecFileMissing { path: PathBuf },
    /// The file exists but could not be read.
    SpecReadError {
        path: PathBuf,
        reason: std::io::Error,
    },
}

impl std::fmt::Display for SubstrateIdentityChainCheckError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            SubstrateIdentityChainCheckError::SpecFileMissing { path } => write!(
                f,
                "substrate-identity-chain-check: declared spec file missing on disk: {} \
                 (refuse-not-skip per ADR-0203; substrate-identity-chain check requires \
                 every declared tensor-spec to exist so the catalog-level invariant \
                 has every instance under examination)",
                path.display()
            ),
            SubstrateIdentityChainCheckError::SpecReadError { path, reason } => write!(
                f,
                "substrate-identity-chain-check: failed to read {}: {} \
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
/// surfaces every problem (skip-not aggregation).
pub fn run(
    specs: &[Spec],
    workspace_root: &Path,
) -> Result<(Vec<InstanceFinding>, AggregateVerdict), Vec<SubstrateIdentityChainCheckError>> {
    let mut findings: Vec<InstanceFinding> = Vec::new();
    let mut errs: Vec<SubstrateIdentityChainCheckError> = Vec::new();

    // Filter to tensor specs only; the check is scoped to
    // `arch/spec/tensor/*.machine.rune` per ADR-0357 lens-rune V1 home
    // convention. Other substrate runes (`arch/spec/ade/*`, etc.) earn
    // their own invariant checks per their own ADRs.
    let mut tensor_specs: Vec<&Spec> = specs
        .iter()
        .filter(|s| is_tensor_machine_rune(&s.path))
        .collect();
    // Sort by path ascending for deterministic CLI output (skip-not on
    // ordering — never let HashMap iteration order leak into a CLI).
    tensor_specs.sort_by(|a, b| a.path.cmp(&b.path));

    for spec in tensor_specs {
        let abs = workspace_root.join(&spec.path);
        if !abs.exists() {
            errs.push(SubstrateIdentityChainCheckError::SpecFileMissing { path: abs });
            continue;
        }
        let content = match fs::read_to_string(&abs) {
            Ok(s) => s,
            Err(e) => {
                errs.push(SubstrateIdentityChainCheckError::SpecReadError {
                    path: abs,
                    reason: e,
                });
                continue;
            }
        };
        // Discrimination: is this a lens-rune instance bearer?
        if !is_instance_bearer(&content) {
            continue;
        }
        // Extract the lens-id (the addressable identifier). One bearer
        // file declares one V1 instance per substrate convention; if a
        // future bearer carries multiple, ADR-0357 grammar extension
        // earns. V1 finds the FIRST `(lens-id …-v…)` token to keep the
        // shape stable.
        let lens_id = extract_first_lens_id(&content).unwrap_or_else(|| {
            // Defensive: is_instance_bearer matched a (lens-id…-v…) but
            // extraction came back empty — surface honestly rather than
            // silently default.
            "<unknown-lens-id>".to_string()
        });

        let mut missing_slots: Vec<String> = Vec::new();
        for slot in REQUIRED_SLOTS {
            if !content.contains(slot) {
                missing_slots.push((*slot).to_string());
            }
        }
        let verdict = if missing_slots.is_empty() {
            InstanceVerdict::Grounded
        } else {
            InstanceVerdict::Refuted
        };
        findings.push(InstanceFinding {
            lens_id,
            spec_path: spec.path.clone(),
            missing_slots,
            verdict,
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

/// Format the finding set + aggregate verdict for human consumption per
/// ADR-0290 BLUF discipline — leads with the count + per-instance lines,
/// closes with the aggregate verdict so the reader can stop at any point
/// and still have actionable context.
pub fn render_text(findings: &[InstanceFinding], aggregate: AggregateVerdict) -> String {
    let mut out = String::new();
    out.push_str("ley substrate-identity-chain-check\n");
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
        // Display the bearing rune filename (basename of spec_path) so
        // the operator sees both the instance id and its home rune.
        let bearer = Path::new(&f.spec_path)
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or(&f.spec_path);
        match f.verdict {
            InstanceVerdict::Grounded => {
                out.push_str(&format!(
                    "    {} ({}) \u{2500} :grounded :hold_quantum\n",
                    f.lens_id, bearer
                ));
            }
            InstanceVerdict::Refuted => {
                out.push_str(&format!(
                    "    {} ({}) \u{2500} :refuted (missing: {})\n",
                    f.lens_id,
                    bearer,
                    f.missing_slots.join(", ")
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

/// True iff `path` points at a `.machine.rune` file under
/// `arch/spec/tensor/`. V1 scope is the tensor-spec subset; future
/// extensions (other invariants over other spec subtrees) earn their
/// own CLI subcommands per ADR-0264 earned-only.
fn is_tensor_machine_rune(path: &str) -> bool {
    path.starts_with("arch/spec/tensor/") && path.ends_with(".machine.rune")
}

/// True iff the file content is a lens-rune INSTANCE bearer per the V1
/// discrimination criterion (both conditions must hold):
///
/// 1. `(lens-id <name>-v<digit>...)` token present.
/// 2. `(machine <name> …)` head atom is NOT in the excluded set.
fn is_instance_bearer(content: &str) -> bool {
    if !has_lens_id_with_version(content) {
        return false;
    }
    let head = match extract_machine_head(content) {
        Some(h) => h,
        // No (machine …) form at all → not a substrate-rune; skip.
        None => return false,
    };
    !EXCLUDED_MACHINE_NAMES.contains(&head.as_str())
}

/// Look for the first `(lens-id <id>-v<digit>` substring — that is the
/// V1 instance-token shape per ADR-0357 examples
/// (`mass-energy-marginal-projection-v1`,
///  `weapon-vs-forge-joint-projection-v1`, etc.). The version suffix is
/// the disambiguator that separates an actual instance declaration from
/// a passing prose mention.
fn has_lens_id_with_version(content: &str) -> bool {
    let needle = "(lens-id ";
    let mut search_from = 0;
    while let Some(rel) = content[search_from..].find(needle) {
        let absolute = search_from + rel;
        let after = &content[absolute + needle.len()..];
        // Walk forward: the id is admitted iff we encounter `-v<digit>`
        // before whitespace or the close-paren that ends the slot.
        if id_carries_version(after) {
            return true;
        }
        // Advance past this `(lens-id ` to find the next.
        search_from = absolute + needle.len();
    }
    false
}

/// Returns true iff the leading identifier (bare symbol up to whitespace
/// or `)`) contains a `-v<digit>` segment. This is the V1 instance
/// disambiguator.
fn id_carries_version(s: &str) -> bool {
    // Take the leading identifier chars.
    let id: &str = s
        .split(|c: char| c.is_whitespace() || c == ')')
        .next()
        .unwrap_or("");
    // Find a `-v<digit>` segment anywhere in the id.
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

/// Extract the head atom of the FIRST top-level `(machine <name> …)`
/// form in the file. The substrate convention is one `(machine …)` per
/// `.machine.rune`; multi-machine files (lens.machine.rune carries 5 via
/// nested grammar declaration) are admitted by reading the first.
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

/// Extract the FIRST `(lens-id <id>-v<N>…)` identifier from the content.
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

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{ImplementsRef, Status};

    fn tensor_spec(path: &str) -> Spec {
        Spec {
            path: path.to_string(),
            status: Status::Accepted,
            implements: vec![ImplementsRef::Adr(361)],
            compiles_to: Vec::new(),
        }
    }

    #[test]
    fn id_carries_version_recognizes_v_digit_segments() {
        assert!(id_carries_version("mass-energy-marginal-projection-v1)"));
        assert!(id_carries_version("foo-v2 "));
        assert!(id_carries_version("a-v9-b "));
        // No `-v<digit>` segment → false.
        assert!(!id_carries_version("just-a-name "));
        assert!(!id_carries_version("name-version-tag "));
        // Empty → false.
        assert!(!id_carries_version(""));
        // `-v` without digit → false.
        assert!(!id_carries_version("foo-vbar "));
    }

    #[test]
    fn extract_machine_head_finds_first_form() {
        let src = "(machine compound-element-lattice\n  (rosetta ...))";
        assert_eq!(
            extract_machine_head(src),
            Some("compound-element-lattice".to_string())
        );
    }

    #[test]
    fn extract_machine_head_returns_none_on_absent() {
        let src = "(adr 1 sample (status accepted))";
        assert_eq!(extract_machine_head(src), None);
    }

    #[test]
    fn extract_first_lens_id_finds_versioned() {
        let src = "intro (lens-id mass-energy-marginal-projection-v1) tail";
        assert_eq!(
            extract_first_lens_id(src),
            Some("mass-energy-marginal-projection-v1".to_string())
        );
    }

    #[test]
    fn extract_first_lens_id_skips_non_versioned() {
        // (lens-id without -v<digit>) is prose, not an instance.
        let src = "(lens-id descriptive-no-version)";
        assert_eq!(extract_first_lens_id(src), None);
    }

    #[test]
    fn is_instance_bearer_admits_worked_example() {
        let src = "\
            (machine compound-element-lattice\n\
              (lens-id mass-energy-marginal-projection-v1)\n\
              ...)";
        assert!(is_instance_bearer(src));
    }

    #[test]
    fn is_instance_bearer_refuses_grammar_declaration() {
        // lens-grammar mentions a future instance in prose; not a bearer.
        let src = "\
            (machine lens-grammar\n\
              ... future (lens-id tensor-holofractal-graph-projection-v1) ...)";
        assert!(!is_instance_bearer(src));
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
    fn is_instance_bearer_refuses_when_no_versioned_id() {
        let src = "(machine compound-element-lattice (rosetta ...))";
        assert!(!is_instance_bearer(src));
    }

    #[test]
    fn run_returns_no_instances_when_specs_empty() {
        let tmp = std::env::temp_dir().join(format!("ley-sic-empty-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(&tmp).unwrap();
        let (findings, aggregate) = run(&[], &tmp).unwrap();
        assert!(findings.is_empty());
        assert_eq!(aggregate, AggregateVerdict::NoInstances);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_grounds_well_formed_instance() {
        let tmp = std::env::temp_dir().join(format!("ley-sic-grounded-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        fs::write(
            tmp.join(spec_path),
            "(machine compound-element-lattice\n\
              (rosetta\n\
                (examples\n\
                  \"the worked instance — (lens-id mass-energy-marginal-projection-v1) \
                  + (lens-tensor-factors a b c) \
                  + (lens-cofree-extract-fn Mod.fn) \
                  + (lens-commutativity-witness witness) \
                  + (lens-rosetta-context ...) — tail\")))",
        )
        .unwrap();
        let specs = vec![tensor_spec(spec_path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].lens_id, "mass-energy-marginal-projection-v1");
        assert!(findings[0].missing_slots.is_empty());
        assert_eq!(findings[0].verdict, InstanceVerdict::Grounded);
        assert_eq!(aggregate, AggregateVerdict::AllGrounded);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_refutes_instance_missing_slot() {
        let tmp = std::env::temp_dir().join(format!("ley-sic-refuted-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        // Missing lens-commutativity-witness slot.
        fs::write(
            tmp.join(spec_path),
            "(machine compound-element-lattice\n\
              (rosetta\n\
                (examples\n\
                  \"the worked instance — (lens-id mass-energy-marginal-projection-v1) \
                  + (lens-tensor-factors a b c) \
                  + (lens-cofree-extract-fn Mod.fn) \
                  + (lens-rosetta-context ...) — tail\")))",
        )
        .unwrap();
        let specs = vec![tensor_spec(spec_path)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 1);
        assert_eq!(findings[0].verdict, InstanceVerdict::Refuted);
        assert_eq!(
            findings[0].missing_slots,
            vec!["lens-commutativity-witness"]
        );
        assert_eq!(aggregate, AggregateVerdict::SomeRefuted);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_skips_excluded_machine_families() {
        // A lens-catalog rune mentions (lens-id x-v1) in its prose
        // describing what it enumerates; it must NOT be counted as an
        // instance bearer.
        let tmp = std::env::temp_dir().join(format!("ley-sic-skip-catalog-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/lens-catalog.machine.rune";
        fs::write(
            tmp.join(spec_path),
            "(machine lens-catalog\n\
              (rosetta\n\
                (intent \"enumerates (lens-id mass-energy-marginal-projection-v1) etc\")))",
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
        // (spec …) declared in ledger but file absent → SpecFileMissing
        // per ADR-0203 refuse-not-skip. Distinct from the audit suite's
        // orphan-rune surface (ADR-0257) — this fail-closes early to
        // avoid silently dropping a declared instance from verification.
        let tmp = std::env::temp_dir().join(format!("ley-sic-missing-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
        // Do NOT create the file — only declare it.
        let specs = vec![tensor_spec(spec_path)];
        let result = run(&specs, &tmp);
        assert!(result.is_err(), "missing spec file must error, not skip");
        let errs = result.unwrap_err();
        assert!(errs
            .iter()
            .any(|e| matches!(e, SubstrateIdentityChainCheckError::SpecFileMissing { .. })));
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn run_aggregates_two_instances_deterministically() {
        // Two instance bearers, both grounded — verify the sort by path
        // produces deterministic ordering.
        let tmp = std::env::temp_dir().join(format!("ley-sic-two-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("arch").join("spec").join("tensor")).unwrap();
        let path_a = "arch/spec/tensor/compound-element-lattice.machine.rune";
        let path_b = "arch/spec/tensor/weapon-vs-forge-distinguishability.machine.rune";
        let slot_block = "(lens-tensor-factors a) (lens-cofree-extract-fn M.f) \
                          (lens-commutativity-witness w) (lens-rosetta-context r)";
        fs::write(
            tmp.join(path_a),
            format!(
                "(machine compound-element-lattice\n  (lens-id mass-energy-marginal-projection-v1) {})",
                slot_block
            ),
        )
        .unwrap();
        fs::write(
            tmp.join(path_b),
            format!(
                "(machine weapon-vs-forge-distinguishability\n  (lens-id weapon-vs-forge-joint-projection-v1) {})",
                slot_block
            ),
        )
        .unwrap();
        // Declare them in reverse order to verify path-sort kicks in.
        let specs = vec![tensor_spec(path_b), tensor_spec(path_a)];
        let (findings, aggregate) = run(&specs, &tmp).unwrap();
        assert_eq!(findings.len(), 2);
        // Ascending path order: a before b.
        assert_eq!(findings[0].spec_path, path_a);
        assert_eq!(findings[1].spec_path, path_b);
        assert_eq!(aggregate, AggregateVerdict::AllGrounded);
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn render_text_leads_with_count_per_bluf() {
        let findings = vec![InstanceFinding {
            lens_id: "x-v1".to_string(),
            spec_path: "arch/spec/tensor/x.machine.rune".to_string(),
            missing_slots: Vec::new(),
            verdict: InstanceVerdict::Grounded,
        }];
        let text = render_text(&findings, AggregateVerdict::AllGrounded);
        // BLUF — first emission line carries the tool name; second line
        // carries the count.
        let mut lines = text.lines();
        assert_eq!(lines.next(), Some("ley substrate-identity-chain-check"));
        let count_line = lines.next().unwrap();
        assert!(count_line.contains("1 lens-rune instance examined"));
        // The verdict line cites tier honesty explicitly.
        assert!(text.contains(":grounded :hold_quantum"));
        assert!(text.contains("surface-tier (V1 :hold_quantum)"));
    }

    #[test]
    fn render_text_carries_missing_slot_names_on_refuted() {
        let findings = vec![InstanceFinding {
            lens_id: "y-v1".to_string(),
            spec_path: "arch/spec/tensor/y.machine.rune".to_string(),
            missing_slots: vec![
                "lens-commutativity-witness".to_string(),
                "lens-rosetta-context".to_string(),
            ],
            verdict: InstanceVerdict::Refuted,
        }];
        let text = render_text(&findings, AggregateVerdict::SomeRefuted);
        assert!(
            text.contains(":refuted (missing: lens-commutativity-witness, lens-rosetta-context)")
        );
        assert!(text.contains("1 of 1 :grounded") == false);
        assert!(text.contains("0 of 1 :grounded"));
        assert!(text.contains("1 :refuted"));
    }

    #[test]
    fn required_slots_remain_closed_world_four_per_adr_0357() {
        // ADR-0203 closed-world: REQUIRED_SLOTS is the four named slots.
        // Adding a new substrate-floor slot earns a substrate-touching
        // ADR cycle that extends both the rune-grammar AND this check.
        assert_eq!(REQUIRED_SLOTS.len(), 4);
        for slot in &[
            "lens-cofree-extract-fn",
            "lens-tensor-factors",
            "lens-commutativity-witness",
            "lens-rosetta-context",
        ] {
            assert!(
                REQUIRED_SLOTS.contains(slot),
                "{} must be in REQUIRED_SLOTS",
                slot
            );
        }
    }

    #[test]
    fn excluded_machine_names_carry_grammar_theorem_rail_verifier_families() {
        // ADR-0203 closed-world: excluded set names the non-instance
        // substrate-rune families V1 admits. New families EARN extension.
        // V1 ships 8 entries: the seven prior substrate-floor families
        // PLUS this PT-4 tool's own companion rune (substrate-internal-
        // consistency: tool-vs-invariant distinction means the tool's
        // rune is never an instance bearer).
        for name in &[
            "lens-grammar",
            "lens-catalog",
            "smith-t6",
            "smith-t6-verifier",
            "preservation-rail",
            "distinguishability-rail",
            "substrate-identity-chain-preservation",
            "substrate-identity-chain-check",
        ] {
            assert!(
                EXCLUDED_MACHINE_NAMES.contains(name),
                "{} must be in EXCLUDED_MACHINE_NAMES",
                name
            );
        }
        assert_eq!(EXCLUDED_MACHINE_NAMES.len(), 8);
    }
}
