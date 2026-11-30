//! `bin/ley imprint-mass` — project epsilon-mass per ADR from the
//! `arch.ley` depends-on / implements citation graph (ADR-0330 D8).
//!
//! BLUF: the ADR ecosystem IS the substrate's first crystallized imprint
//! surface. `arch.ley` already tracks the primitive — *count of descendants
//! that cite a given ADR* IS its citation-mass approximation. This module
//! formalizes that view as a typed projection, exposes it as a CLI
//! subcommand, and tier-weights the increments per ADR-0330 D5.
//!
//! ## V1 magnitudes (calibration is honest-debt H2 per ADR-0330)
//!
//! - `accepted_adr_depends_on`:  +10.0 — high-tier cite per D5 row 1
//! - `sketch_reference`        :  +5.0  — medium-tier per D5 row 2
//!   (citers whose own status is `proposed | planned | deferred`)
//! - `test_or_spec_impl_ref`   :  +5.0  — medium-tier per D5 row 5
//!   (specs + impls `(implements N)`)
//! - `crystallization_threshold`: 25.0  — INTENSITY-or-DURATION gate per D4/D5
//!
//! These match the W1a sibling Loom.Imprint magnitudes (synchronized in
//! the task brief). Honest-debt H2 (mass-thrash → recalibrate) named.
//!
//! ## State derivation (per ADR-0330 D4 + D6 supersession-as-refuse)
//!
//! - `:crystallized` ⟺ `epsilon_mass >= crystallization_threshold`
//! - `:faded`        ⟺ status is `superseded-by-N` OR `deprecated`
//!                     (the supersession chain IS already an explicit
//!                     refuse-crystallize per ADR-0330 D8)
//! - `:latent`       ⟺ neither of the above (covers accepted ADRs with
//!                     mass below threshold AND pure-leaf-canon ADRs
//!                     with zero descendants — they're canon-but-unstoried
//!                     per ADR-0330 D5 logarithmic-asymptotic-decay-never-zero,
//!                     not faded)
//!
//! ## Ordering (deterministic per `feedback_bool_rail_no_skip`)
//!
//! - Primary: epsilon_mass descending
//! - Tie-break: engram_id ascending (zero-padded `NNNN` lexicographic)
//!
//! ## Refused moves (ADR-0203 skip-not)
//!
//! - **Refuse `refines` / `supersedes` as citation tiers** — ADR-0330 D5
//!   enumerates only `depends-on` + `implements`-tier citations. The
//!   substrate's `refines` edge is functionally citation-like but not
//!   tier-weighted by ADR-0330 V1. Honest-debt named below the impl.
//! - **Refuse silent unknown-engram** — `--engram ADR-XXXX` not in ledger
//!   refuses with named reason per ADR-0203 (`engram_unknown` per the rune).
//! - **Refuse zero-out for accepted-leaf** — pure-leaf-canon is `:latent`
//!   per D5 asymptotic decay, NOT `:faded`. Only supersession/deprecation
//!   trigger `:faded` (the bool-explicit refuse-crystallize).
//!
//! Cite: ADR-0330 D5 + D6 + D8; ADR-0203 + `feedback_bool_rail_no_skip`;
//! ADR-0264 earned-only (V1 ships :hold_quantum per `imprint.machine.rune`
//! line 245).

use crate::{Adr, ImplementsRef, Impl, Spec, Status};

/// Citation-tier weights per ADR-0330 D5. V1 calibration magnitudes;
/// honest-debt H2 named.
pub const WEIGHT_ACCEPTED_ADR_DEPENDS_ON: f64 = 10.0;
pub const WEIGHT_SKETCH_REFERENCE: f64 = 5.0;
pub const WEIGHT_TEST_OR_SPEC_IMPL_REFERENCE: f64 = 5.0;

/// Crystallization gate threshold per ADR-0330 D4. Cited at module level
/// for test-stability + auditor-visibility.
pub const CRYSTALLIZATION_THRESHOLD: f64 = 25.0;

/// Derived state for an engram per ADR-0330 D4 + D6.
///
/// `:generated` (the ADR-0050 provisional re-derivation state) is NOT a
/// projection-time state — it's runtime per the rune. The projection
/// derives only `:crystallized | :latent | :faded`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ImprintState {
    Crystallized,
    Latent,
    Faded,
}

impl ImprintState {
    pub fn label(self) -> &'static str {
        match self {
            ImprintState::Crystallized => "crystallized",
            ImprintState::Latent => "latent",
            ImprintState::Faded => "faded",
        }
    }
}

/// One projected imprint row: a single ADR's epsilon-mass + derived state.
#[derive(Debug, Clone)]
pub struct ImprintMass {
    pub engram_id: String, // zero-padded "NNNN" — substrate-floor format
    pub epsilon_mass: f64,
    pub cite_count: u32,
    pub state: ImprintState,
    pub status_label: String, // ADR's own ledger status (orthogonal to derived state)
}

/// Output format. JSON form is a JSON array (one parseable document per
/// invocation; standard tooling-friendly). Text is human-readable BLUF.
/// `--format jsonl` deliberately NOT V1 — operator-collapse on array per
/// single-parse-roundtrip discipline; JSON-lines earns if streaming
/// becomes load-bearing (honest-debt named in commit body).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OutputFormat {
    Text,
    Json,
}

/// Project epsilon-mass over the full ADR ecosystem.
///
/// Walks every ADR's `depends-on` list + every spec/impl's `implements`
/// list, accumulating tier-weighted mass on the CITED side (ADR-0330 D5:
/// mass accumulates on the engram being cited, NOT the citer). Returns
/// one row per ADR in the ledger, sorted by mass-descending +
/// engram_id-ascending tie-break.
pub fn project(adrs: &[Adr], specs: &[Spec], impls: &[Impl]) -> Vec<ImprintMass> {
    // Index ADRs by number for status-tier resolution on the citer side.
    let mut status_by_number: std::collections::HashMap<u32, &Status> =
        std::collections::HashMap::with_capacity(adrs.len());
    for a in adrs {
        status_by_number.insert(a.number, &a.status);
    }

    // Accumulator: engram_id (ADR number) → (mass, cite_count).
    // Every declared ADR seeds at 0.0/0 so pure-leaf-canon ADRs appear
    // in the output (refuse-not-skip per ADR-0203 — never drop an engram
    // because its incoming-citation count is zero).
    let mut acc: std::collections::HashMap<u32, (f64, u32)> =
        std::collections::HashMap::with_capacity(adrs.len());
    for a in adrs {
        acc.insert(a.number, (0.0, 0));
    }

    // Walk ADR depends-on edges. Tier per the CITER's status:
    //   accepted → accepted_adr_depends_on (high)
    //   proposed/planned/deferred → sketch_reference (medium)
    //   superseded-by-N / deprecated → also sketch_reference tier (medium)
    //     — these are still real depends-on edges; the citer being archived
    //     doesn't retroactively erase the citation (skip-not). Treated as
    //     sketch-tier rather than accepted-tier because the citer is no
    //     longer load-bearing canon. Cite: ADR-0330 D5 + D6.
    for citer in adrs {
        let weight = match citer.status {
            Status::Accepted => WEIGHT_ACCEPTED_ADR_DEPENDS_ON,
            Status::Proposed
            | Status::Planned
            | Status::Deferred
            | Status::SupersededBy(_)
            | Status::Deprecated => WEIGHT_SKETCH_REFERENCE,
        };
        for &cited in &citer.depends_on {
            // Only credit cites to ADRs declared in the ledger.
            // Unknown-target cases are caught by `ley check`'s
            // UnknownAdrReference (bool-rail upstream); refuse silent
            // accumulation here.
            if let Some(entry) = acc.get_mut(&cited) {
                entry.0 += weight;
                entry.1 += 1;
            }
        }
    }

    // Walk spec `(implements N)` edges — test_or_spec_impl_reference tier.
    for spec in specs {
        for r in &spec.implements {
            if let ImplementsRef::Adr(n) = r {
                if let Some(entry) = acc.get_mut(n) {
                    entry.0 += WEIGHT_TEST_OR_SPEC_IMPL_REFERENCE;
                    entry.1 += 1;
                }
            }
        }
    }

    // Walk impl `(implements N)` edges — same tier as specs per D5 row 5.
    for i in impls {
        for r in &i.implements {
            if let ImplementsRef::Adr(n) = r {
                if let Some(entry) = acc.get_mut(n) {
                    entry.0 += WEIGHT_TEST_OR_SPEC_IMPL_REFERENCE;
                    entry.1 += 1;
                }
            }
        }
    }

    // Materialize rows + derive state.
    let mut rows: Vec<ImprintMass> = adrs
        .iter()
        .map(|a| {
            let (mass, cite_count) = *acc.get(&a.number).expect("seeded above");
            let state = derive_state(&a.status, mass);
            ImprintMass {
                engram_id: format!("{:04}", a.number),
                epsilon_mass: mass,
                cite_count,
                state,
                status_label: a.status.label(),
            }
        })
        .collect();

    // Sort: mass descending, engram_id ascending (lexicographic on
    // zero-padded NNNN is identical to numeric ordering).
    rows.sort_by(|a, b| {
        b.epsilon_mass
            .partial_cmp(&a.epsilon_mass)
            .unwrap_or(std::cmp::Ordering::Equal)
            .then_with(|| a.engram_id.cmp(&b.engram_id))
    });

    rows
}

/// Derive `ImprintState` from the ADR's ledger status + projected mass.
/// Per ADR-0330 D6: supersession IS already an explicit refuse-crystallize;
/// `:faded` is set by status alone for superseded/deprecated ADRs,
/// regardless of incoming citation mass (chronicle retains historical
/// reference, but the state is bool-faded). Per ADR-0330 D5
/// logarithmic-asymptotic-decay-never-zero: accepted-but-uncited
/// ADRs are `:latent`, never `:faded`.
fn derive_state(status: &Status, epsilon_mass: f64) -> ImprintState {
    match status {
        Status::SupersededBy(_) | Status::Deprecated => ImprintState::Faded,
        _ if epsilon_mass >= CRYSTALLIZATION_THRESHOLD => ImprintState::Crystallized,
        _ => ImprintState::Latent,
    }
}

/// Run the `imprint-mass` subcommand: format + emit selected rows.
///
/// Returns the formatted output as a `String` (caller writes to stdout).
/// `engram_filter` of `Some("ADR-XXXX" | "XXXX" | "xxxx")` selects a single
/// engram; `None` returns all rows. `top_n` caps the result count
/// post-filter+sort.
///
/// Refuses unknown engrams with a typed `ImprintMassError::EngramUnknown`
/// per ADR-0203 + the rune's `engram_unknown` refusal-reason.
pub fn run(
    adrs: &[Adr],
    specs: &[Spec],
    impls: &[Impl],
    format: OutputFormat,
    top_n: Option<usize>,
    engram_filter: Option<&str>,
) -> Result<String, ImprintMassError> {
    let rows = project(adrs, specs, impls);

    let filtered: Vec<&ImprintMass> = match engram_filter {
        Some(raw) => {
            let parsed = parse_engram_id(raw).ok_or_else(|| {
                ImprintMassError::EngramFilterMalformed {
                    raw: raw.to_string(),
                }
            })?;
            let target = format!("{:04}", parsed);
            let hit: Vec<&ImprintMass> =
                rows.iter().filter(|r| r.engram_id == target).collect();
            if hit.is_empty() {
                return Err(ImprintMassError::EngramUnknown { engram_id: target });
            }
            hit
        }
        None => rows.iter().collect(),
    };

    let limited: Vec<&ImprintMass> = match top_n {
        Some(n) => filtered.into_iter().take(n).collect(),
        None => filtered,
    };

    Ok(match format {
        OutputFormat::Text => render_text(&limited),
        OutputFormat::Json => render_json(&limited),
    })
}

/// Refusals surfaced from `run`. Caller maps to process exit code.
///
/// Per ADR-0203 skip-not + ADR-0330's `engram_unknown` refusal-reason: every
/// refusal carries the engram_id and a discipline-cited reason; there is no
/// silent-skip path.
#[derive(Debug)]
pub enum ImprintMassError {
    EngramUnknown { engram_id: String },
    EngramFilterMalformed { raw: String },
}

impl std::fmt::Display for ImprintMassError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            ImprintMassError::EngramUnknown { engram_id } => write!(
                f,
                "imprint-mass: engram_unknown — ADR-{} is not declared in the ledger \
                 (refuse-not-skip per ADR-0203 + imprint.machine.rune refusal-reason \
                 :engram_unknown)",
                engram_id
            ),
            ImprintMassError::EngramFilterMalformed { raw } => write!(
                f,
                "imprint-mass: --engram value '{}' is not a recognized ADR id \
                 (expected ADR-NNNN or NNNN)",
                raw
            ),
        }
    }
}

/// Parse `--engram` as either `ADR-XXXX`, `adr-XXXX`, or `XXXX`.
fn parse_engram_id(raw: &str) -> Option<u32> {
    let stripped = raw
        .strip_prefix("ADR-")
        .or_else(|| raw.strip_prefix("adr-"))
        .unwrap_or(raw);
    stripped.parse::<u32>().ok()
}

fn render_text(rows: &[&ImprintMass]) -> String {
    let mut out = String::new();
    // Header BLUF — leads with the schema per ADR-0290.
    out.push_str("engram   state         mass    cites   status\n");
    for r in rows {
        out.push_str(&format!(
            "ADR-{}  {:<13} {:>6.1}   {:>5}   {}\n",
            r.engram_id,
            r.state.label(),
            r.epsilon_mass,
            r.cite_count,
            r.status_label,
        ));
    }
    out
}

fn render_json(rows: &[&ImprintMass]) -> String {
    // Manual JSON emission keeps the row schema explicit + audit-visible.
    // serde_json is in the workspace but the row schema is tiny + V1; the
    // hand-roll mirrors the existing `stack` subcommand's explicit format
    // discipline (see main.rs Cmd::Stack).
    let mut out = String::from("[\n");
    for (i, r) in rows.iter().enumerate() {
        if i > 0 {
            out.push_str(",\n");
        }
        out.push_str(&format!(
            "  {{\"engram_id\":\"ADR-{}\",\"epsilon_mass\":{},\"cite_count\":{},\"state\":\"{}\",\"status\":\"{}\"}}",
            r.engram_id,
            format_mass_for_json(r.epsilon_mass),
            r.cite_count,
            r.state.label(),
            r.status_label,
        ));
    }
    out.push_str("\n]\n");
    out
}

/// JSON numeric emit — render integral masses as integers (e.g. `10` not
/// `10.0`), fractional masses with one decimal. Keeps the array parseable
/// while staying compact + grep-able. V1 magnitudes are integer-multiples
/// of 5.0 so the integer path dominates today; fractional path stays
/// honest for future calibration moves.
fn format_mass_for_json(mass: f64) -> String {
    if mass.fract() == 0.0 {
        format!("{}", mass as i64)
    } else {
        format!("{:.1}", mass)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Status;

    fn adr(number: u32, status: Status, depends_on: &[u32]) -> Adr {
        Adr {
            number,
            slug: format!("a{}", number),
            status,
            depends_on: depends_on.to_vec(),
            supersedes: Vec::new(),
            refines: Vec::new(),
            cited_theorems: Vec::new(),
        }
    }

    fn spec(path: &str, implements: &[u32]) -> Spec {
        Spec {
            path: path.to_string(),
            status: Status::Accepted,
            implements: implements
                .iter()
                .copied()
                .map(ImplementsRef::Adr)
                .collect(),
            compiles_to: Vec::new(),
        }
    }

    fn imp(path: &str, implements: &[u32]) -> Impl {
        Impl {
            path: path.to_string(),
            status: Status::Accepted,
            implements: implements
                .iter()
                .copied()
                .map(ImplementsRef::Adr)
                .collect(),
        }
    }

    // ---------- mass computation ----------

    #[test]
    fn accepted_depends_on_adds_high_tier_weight() {
        // ADR-2 cited by ADR-1 (accepted depends-on) → +10.0
        let adrs = vec![
            adr(1, Status::Accepted, &[2]),
            adr(2, Status::Accepted, &[]),
        ];
        let rows = project(&adrs, &[], &[]);
        let row2 = rows.iter().find(|r| r.engram_id == "0002").unwrap();
        assert_eq!(row2.epsilon_mass, WEIGHT_ACCEPTED_ADR_DEPENDS_ON);
        assert_eq!(row2.cite_count, 1);
    }

    #[test]
    fn sketch_depends_on_adds_medium_tier_weight() {
        let adrs = vec![
            adr(1, Status::Proposed, &[2]),
            adr(2, Status::Accepted, &[]),
        ];
        let rows = project(&adrs, &[], &[]);
        let row2 = rows.iter().find(|r| r.engram_id == "0002").unwrap();
        assert_eq!(row2.epsilon_mass, WEIGHT_SKETCH_REFERENCE);
        assert_eq!(row2.cite_count, 1);
    }

    #[test]
    fn spec_implements_adds_medium_tier_weight() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let specs = vec![spec("arch/spec/x.machine.rune", &[1])];
        let rows = project(&adrs, &specs, &[]);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert_eq!(row1.epsilon_mass, WEIGHT_TEST_OR_SPEC_IMPL_REFERENCE);
        assert_eq!(row1.cite_count, 1);
    }

    #[test]
    fn impl_implements_adds_medium_tier_weight() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let impls = vec![imp("src/x.ex", &[1])];
        let rows = project(&adrs, &[], &impls);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert_eq!(row1.epsilon_mass, WEIGHT_TEST_OR_SPEC_IMPL_REFERENCE);
    }

    #[test]
    fn masses_sum_across_multiple_tiers() {
        // ADR-1 cited by: ADR-2 (accepted depends-on, +10), ADR-3 (sketch, +5),
        // a spec (+5), an impl (+5) → total 25
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Proposed, &[1]),
        ];
        let specs = vec![spec("arch/spec/x.machine.rune", &[1])];
        let impls = vec![imp("src/x.ex", &[1])];
        let rows = project(&adrs, &specs, &impls);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert_eq!(row1.epsilon_mass, 25.0);
        assert_eq!(row1.cite_count, 4);
    }

    // ---------- sort + tie-break ----------

    #[test]
    fn sorted_descending_by_mass_with_lexicographic_tiebreak() {
        // ADR-3 cited 3x = 30.0
        // ADR-2 cited 2x = 20.0
        // ADR-1 cited 1x = 10.0
        // ADR-4 cited 0x = 0.0
        // ADR-5 cited 1x = 10.0 (ties with ADR-1; ADR-1 < ADR-5 lex)
        let adrs = vec![
            adr(1, Status::Accepted, &[3]),
            adr(2, Status::Accepted, &[3, 1, 5]),
            adr(3, Status::Accepted, &[2]),
            adr(4, Status::Accepted, &[3, 2]),
            adr(5, Status::Accepted, &[]),
        ];
        let rows = project(&adrs, &[], &[]);
        // Expected:
        //   ADR-3: cited by 1, 2, 4 → 30.0
        //   ADR-2: cited by 3, 4    → 20.0
        //   ADR-1: cited by 2       → 10.0 (tied with ADR-5)
        //   ADR-5: cited by 2       → 10.0
        //   ADR-4: 0.0
        let ids: Vec<&str> = rows.iter().map(|r| r.engram_id.as_str()).collect();
        assert_eq!(ids, vec!["0003", "0002", "0001", "0005", "0004"]);
    }

    // ---------- state derivation ----------

    #[test]
    fn high_mass_crystallizes() {
        // 3 accepted citers + 1 spec + 1 impl = 30 + 5 + 5 = 40 ≥ 25
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[1]),
            adr(4, Status::Accepted, &[1]),
        ];
        let specs = vec![spec("arch/spec/x.machine.rune", &[1])];
        let impls = vec![imp("src/x.ex", &[1])];
        let rows = project(&adrs, &specs, &impls);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert!(row1.epsilon_mass >= CRYSTALLIZATION_THRESHOLD);
        assert_eq!(row1.state, ImprintState::Crystallized);
    }

    #[test]
    fn low_mass_accepted_is_latent_not_faded() {
        // Pure-leaf-canon: accepted with 0 incoming citation → latent
        // (logarithmic-asymptotic per ADR-0330 D5; not faded).
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let rows = project(&adrs, &[], &[]);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert_eq!(row1.epsilon_mass, 0.0);
        assert_eq!(row1.state, ImprintState::Latent);
    }

    #[test]
    fn superseded_is_faded_regardless_of_mass() {
        // ADR-2 cites ADR-1 with high-tier weight (+10), but ADR-1 is
        // superseded by ADR-3 → still :faded. Per ADR-0330 D6 supersession
        // IS the explicit refuse-crystallize; status overrides mass.
        let adrs = vec![
            adr(1, Status::SupersededBy(3), &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[]),
        ];
        let rows = project(&adrs, &[], &[]);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert_eq!(row1.epsilon_mass, WEIGHT_ACCEPTED_ADR_DEPENDS_ON);
        assert_eq!(row1.state, ImprintState::Faded);
    }

    #[test]
    fn superseded_with_zero_mass_is_faded() {
        let adrs = vec![adr(1, Status::SupersededBy(2), &[]), adr(2, Status::Accepted, &[])];
        let rows = project(&adrs, &[], &[]);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert_eq!(row1.state, ImprintState::Faded);
    }

    #[test]
    fn deprecated_is_faded() {
        let adrs = vec![adr(1, Status::Deprecated, &[])];
        let rows = project(&adrs, &[], &[]);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert_eq!(row1.state, ImprintState::Faded);
    }

    // ---------- filter + top_n ----------

    #[test]
    fn engram_filter_returns_only_named_row() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
        ];
        let out = run(&adrs, &[], &[], OutputFormat::Text, None, Some("0001")).unwrap();
        assert!(out.contains("ADR-0001"));
        assert!(!out.contains("ADR-0002"));
    }

    #[test]
    fn engram_filter_accepts_adr_prefix_form() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let out = run(&adrs, &[], &[], OutputFormat::Text, None, Some("ADR-0001")).unwrap();
        assert!(out.contains("ADR-0001"));
    }

    #[test]
    fn engram_filter_refuses_unknown_engram() {
        // Per ADR-0203 skip-not + imprint.machine.rune :engram_unknown
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let err = run(&adrs, &[], &[], OutputFormat::Text, None, Some("9999")).unwrap_err();
        match err {
            ImprintMassError::EngramUnknown { engram_id } => assert_eq!(engram_id, "9999"),
            other => panic!("expected EngramUnknown, got {:?}", other),
        }
    }

    #[test]
    fn engram_filter_refuses_malformed_id() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let err = run(&adrs, &[], &[], OutputFormat::Text, None, Some("not-a-number")).unwrap_err();
        match err {
            ImprintMassError::EngramFilterMalformed { raw } => assert_eq!(raw, "not-a-number"),
            other => panic!("expected EngramFilterMalformed, got {:?}", other),
        }
    }

    #[test]
    fn top_n_caps_output_count() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[1, 2]),
            adr(4, Status::Accepted, &[1, 2, 3]),
        ];
        let out = run(&adrs, &[], &[], OutputFormat::Text, Some(2), None).unwrap();
        // Highest masses: ADR-1 (30) and ADR-2 (20). ADR-3 + ADR-4 excluded.
        assert!(out.contains("ADR-0001"));
        assert!(out.contains("ADR-0002"));
        assert!(!out.contains("ADR-0003"));
        assert!(!out.contains("ADR-0004"));
    }

    // ---------- JSON output ----------

    #[test]
    fn json_output_is_parseable_array() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
        ];
        let out = run(&adrs, &[], &[], OutputFormat::Json, None, None).unwrap();
        // Sanity: starts with "[" + ends with "]"; contains expected fields.
        assert!(out.trim_start().starts_with('['));
        assert!(out.trim_end().ends_with(']'));
        assert!(out.contains("\"engram_id\":\"ADR-0001\""));
        assert!(out.contains("\"epsilon_mass\":10"));
        assert!(out.contains("\"state\":\"latent\""));

        // Validate it actually parses via serde_json (the workspace dep).
        let parsed: serde_json::Value = serde_json::from_str(&out).expect("valid JSON");
        let arr = parsed.as_array().expect("top-level is array");
        assert_eq!(arr.len(), 2);
    }

    #[test]
    fn json_emits_fractional_mass_with_one_decimal() {
        // Synthetic: monkey-patch by constructing a row directly to exercise the
        // formatter — the production path stays integer with V1 magnitudes.
        assert_eq!(format_mass_for_json(7.5), "7.5");
        assert_eq!(format_mass_for_json(10.0), "10");
        assert_eq!(format_mass_for_json(0.0), "0");
    }

    // ---------- known high-mass sanity (matches expected real-arch sentinels) ----------

    #[test]
    fn high_descendant_count_crystallizes_as_expected() {
        // Synthesize an ADR with 3 accepted descendants → 30.0 ≥ 25 → crystallized.
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[1]),
            adr(4, Status::Accepted, &[1]),
        ];
        let rows = project(&adrs, &[], &[]);
        let row1 = rows.iter().find(|r| r.engram_id == "0001").unwrap();
        assert_eq!(row1.epsilon_mass, 30.0);
        assert_eq!(row1.state, ImprintState::Crystallized);
        assert_eq!(row1.cite_count, 3);
    }
}
