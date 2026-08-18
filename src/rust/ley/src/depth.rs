//! `bin/ley depth` — per-ADR recursion-depth-signal over `arch.ley`'s
//! depends-on citation graph. Sibling of `imprint_mass.rs` (PARALLEL
//! PRECEDENT per ADR-0330 D8); same graph, depth grain.
//!
//! BLUF: recursion-depth-signal is a measurable substrate primitive
//! per operator collapse 2026-06-16. When recent substrate-floor work
//! grows monotonically deeper without surfacing back toward use cases,
//! that's the smoke alarm. This subcommand projects the graph metric
//! that grounds the alarm.
//!
//! Layer 1 (graph routing, ADR-0382 bool) computes per-ADR depth + the
//! trend delta over a fixed window N. Layer 2 (trend interpretation,
//! ADR-0382 maybe) is operator-prerogative per ADR-0179 — the emission
//! reports the raw metric; operator collapses on "too deep" thresholds.
//!
//! ## The metric (graph theory, Knuth 1968 §2.2.3 + DP)
//!
//! - **Per-ADR ley-depth** = longest `depends-on` chain ending at that
//!   ADR. Formally, `depth(A) = 1 + max(depth(B) for B in A.depends_on)`
//!   where leaves (no depends-on) have `depth = 1`.
//! - Computed via topological sort + reverse-DP in O(V+E). The graph
//!   IS guaranteed acyclic by `bin/ley check`'s cycle detector; this
//!   module relies on that invariant. If a cycle were present, the
//!   topological-order walk would emit fewer than V nodes — surfaced
//!   as a typed refusal per ADR-0203 skip-not + ADR-0381 halting
//!   guarantee (bounded DAG).
//!
//! ## Trend signal (window-pair delta)
//!
//! - Sort ADRs ascending by number (admission order).
//! - Take the last N (most-recently-admitted) and the prior N (the N
//!   immediately before).
//! - Compute mean depth of each window; emit (last_avg, prior_avg, delta).
//! - **Positive delta** = depth growing (substrate-floor recursion
//!   accumulating). **Zero or negative** = surfacing toward use cases.
//! - Default N = 10. The threshold for "too deep" is operator-prerogative
//!   per ADR-0179 (held-quantum entry HQ-1 in the sketch ADR).
//!
//! ## Surface
//!
//! - `bin/ley depth` — default: descending by depth + lex tie-break,
//!   one row per ADR. Mirrors imprint-mass V1 ordering.
//! - `bin/ley depth --trend N` — append a trend block. N must be a
//!   positive integer; refused otherwise per ADR-0203.
//! - `bin/ley depth --adr NNNN` — single-ADR depth query.
//! - `bin/ley depth --format text|json` — closed-world format atom set
//!   per ADR-0203 + ADR-0314 §A b1; unknown values refused (non-zero exit).
//!
//! ## Refused moves (ADR-0203 skip-not)
//!
//! - **Refuse silent unknown-engram** — `--adr ADR-XXXX` not in ledger
//!   refuses with named `EngramUnknown` reason.
//! - **Refuse silent unknown --format** — closed atom set {text, json};
//!   any other value refused at main.rs's match.
//! - **Refuse `--trend 0` or negative** — window size must be >= 1.
//! - **Refuse Belnap Both / Kleene mappings** — depth is f64-valued but
//!   the underlying graph algebra stays bool (depth IS or ISN'T at most N);
//!   no folklore-evaluator. Cite: [[project_pies_belnap_evaluator_mapping]].
//! - **Refuse `String::to_atom` on attacker-controlled strings** —
//!   format / adr params stay `&str` per ADR-0314 §A b1.
//!
//! ## Cited disciplines (ADR-0263 §3)
//!
//! - Graph theory / DAG longest-path: Knuth 1968 §2.2.3 topological sort
//!   (the deciding discipline at depth grain). Algorithm is Kahn-style
//!   in-degree decay; the topological order it produces drives the
//!   per-node DP relation `depth(A) = 1 + max(depth(B) for B in deps(A))`.
//! - ADR-0330 D8 PARALLEL PRECEDENT (sibling graph projection).
//! - ADR-0290 BLUF (depth-led emission).
//! - ADR-0203 + `feedback_bool_rail_no_skip` (closed-world refusals).
//! - ADR-0263 §3 (this cite block is the autonomy contract earning).
//! - ADR-0264 earned-only (V1 ships :hold_quantum at the trend
//!   interpretation grain; per-ADR depth is :bool — graph theorem).
//! - ADR-0381 non-Turing-completeness (bounded DAG; halting guaranteed).
//! - ADR-0382 Curry-Howard tier-split (Layer 1 graph routing = bool;
//!   Layer 2 trend interpretation = maybe).

use crate::Adr;
use std::collections::HashMap;

/// Output format. Closed atom set per ADR-0203 skip-not + ADR-0314 §A b1.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OutputFormat {
    Text,
    Json,
}

/// One projected depth row: a single ADR's recursion depth + ledger status.
#[derive(Debug, Clone)]
pub struct Depth {
    pub engram_id: String, // zero-padded "NNNN" — substrate-floor format
    pub depth: u32,
    pub direct_deps: u32,
    pub status_label: String,
}

/// Trend signal: last-N vs prior-N mean-depth comparison.
///
/// Emitted when `--trend N` is requested. When the ledger has fewer
/// than `2 * window` ADRs, the trend admits gracefully with
/// `enough_data = false` (the metric is honest-mu per ADR-0264 at
/// startup-ledger scale; refuse-not-skip per ADR-0203 by NAMING the
/// state rather than silent-zero).
#[derive(Debug, Clone)]
pub struct Trend {
    pub window: usize,
    pub enough_data: bool,
    pub last_window_avg: f64,
    pub prior_window_avg: f64,
    pub delta: f64,
    pub last_window_ids: Vec<String>,
    pub prior_window_ids: Vec<String>,
    pub max_depth_overall: u32,
    pub mean_depth_overall: f64,
    pub median_depth_overall: f64,
}

/// Refusals surfaced from `run`. Caller maps to process exit code.
#[derive(Debug)]
pub enum DepthError {
    EngramUnknown { engram_id: String },
    EngramFilterMalformed { raw: String },
    InvalidWindow { window: i64 },
    CycleDetected, // bin/ley check should have caught this; surface honestly if not.
}

impl std::fmt::Display for DepthError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            DepthError::EngramUnknown { engram_id } => write!(
                f,
                "depth: engram_unknown — ADR-{} is not declared in the ledger \
                 (refuse-not-skip per ADR-0203)",
                engram_id
            ),
            DepthError::EngramFilterMalformed { raw } => write!(
                f,
                "depth: --adr value '{}' is not a recognized ADR id \
                 (expected ADR-NNNN or NNNN)",
                raw
            ),
            DepthError::InvalidWindow { window } => write!(
                f,
                "depth: --trend window must be a positive integer (got {}); \
                 refuse-not-skip per ADR-0203",
                window
            ),
            DepthError::CycleDetected => write!(
                f,
                "depth: depends-on cycle detected during topological sort — \
                 bin/ley check should have refused first; this is a substrate \
                 invariant violation (ADR-0381 halting guarantee assumes DAG)"
            ),
        }
    }
}

/// Project per-ADR depth across the full ledger.
///
/// Algorithm: Kahn-style topological sort yielding nodes in dependency
/// order (deepest dependencies first), then forward DP
/// `depth(A) = 1 + max(depth(B) for B in deps(A))`.
///
/// Per ADR-0381 the graph is bounded DAG; halting is guaranteed. Per
/// ADR-0382 Layer 1 this is bool (the graph theorem). Returns rows
/// sorted depth-descending + engram_id-ascending tie-break per the
/// imprint-mass precedent. Cycle detection returns `Err(CycleDetected)`
/// rather than panicking — `bin/ley check` is the upstream bool-rail
/// guard, but refuse-not-skip per ADR-0203 means we name the violation
/// here too rather than silently emit partial output.
pub fn project(adrs: &[Adr]) -> Result<Vec<Depth>, DepthError> {
    // Index status by ADR number for label resolution at emission time.
    let mut status_by_number: HashMap<u32, String> = HashMap::with_capacity(adrs.len());
    for a in adrs {
        status_by_number.insert(a.number, a.status.label());
    }

    // Build the dependency map: ADR-number → its depends-on list.
    // Only depends-on edges count toward depth (refines / supersedes /
    // implements are orthogonal axes; ADR-0330 D8 imprint-mass uses
    // depends-on + implements as citation tiers but at DEPTH grain we
    // restrict to depends-on because depth measures architectural-stack
    // recursion, not citation breadth).
    let mut deps_of: HashMap<u32, Vec<u32>> = HashMap::with_capacity(adrs.len());
    let mut in_degree: HashMap<u32, usize> = HashMap::with_capacity(adrs.len());
    for a in adrs {
        deps_of.insert(a.number, a.depends_on.clone());
        // in_degree of A = number of A's depends-on that are declared
        // in the ledger (skip unknown deps; bin/ley check is upstream
        // guard for those).
        let known_deps = a
            .depends_on
            .iter()
            .filter(|d| status_by_number.contains_key(d))
            .count();
        in_degree.insert(a.number, known_deps);
    }

    // Build the reverse map: cited → list of citers that depend on it.
    // Skip references to ADRs not in the ledger — `bin/ley check` is the
    // upstream guard; if it ran clean, all deps resolve.
    let mut citers_of: HashMap<u32, Vec<u32>> = HashMap::with_capacity(adrs.len());
    for a in adrs {
        for &dep in &a.depends_on {
            if status_by_number.contains_key(&dep) {
                citers_of.entry(dep).or_default().push(a.number);
            }
        }
    }

    // Kahn's: seed queue with all zero-in-degree ADRs (the leaves of
    // depends-on — they cite nothing in-ledger). Process in topological
    // order; for each node, when finalized, decay its citers' in-degree.
    let mut queue: std::collections::VecDeque<u32> = std::collections::VecDeque::new();
    for (&n, &d) in in_degree.iter() {
        if d == 0 {
            queue.push_back(n);
        }
    }

    // depth[A] = 1 + max over A's deps (which are already finalized when
    // we process A in topological order).
    let mut depth: HashMap<u32, u32> = HashMap::with_capacity(adrs.len());
    let mut processed_count: usize = 0;

    while let Some(node) = queue.pop_front() {
        processed_count += 1;
        // Compute depth: leaves (in-ledger) get 1; otherwise
        // 1 + max(in-ledger dep depth). Out-of-ledger deps don't
        // contribute (bin/ley check is the upstream guard).
        let d = match deps_of.get(&node) {
            Some(deps) if !deps.is_empty() => {
                let mut max_dep = 0u32;
                let mut any_known = false;
                for dep in deps {
                    if let Some(&dd) = depth.get(dep) {
                        any_known = true;
                        if dd > max_dep {
                            max_dep = dd;
                        }
                    }
                }
                if any_known {
                    1 + max_dep
                } else {
                    1 // all deps out-of-ledger; treat as leaf
                }
            }
            _ => 1,
        };
        depth.insert(node, d);

        // Decay citers' in-degree; enqueue when zero.
        if let Some(citers) = citers_of.get(&node) {
            for &citer in citers {
                if let Some(d) = in_degree.get_mut(&citer) {
                    if *d > 0 {
                        *d -= 1;
                        if *d == 0 {
                            queue.push_back(citer);
                        }
                    }
                }
            }
        }
    }

    // If processed_count < adrs.len(), Kahn's couldn't drain — there's
    // a cycle. bin/ley check is the upstream guard; refuse here per
    // ADR-0203 skip-not.
    if processed_count < adrs.len() {
        return Err(DepthError::CycleDetected);
    }

    // Materialize rows.
    let mut rows: Vec<Depth> = adrs
        .iter()
        .map(|a| Depth {
            engram_id: format!("{:04}", a.number),
            depth: *depth.get(&a.number).expect("Kahn's drained all nodes"),
            direct_deps: a.depends_on.len() as u32,
            status_label: a.status.label(),
        })
        .collect();

    // Sort: depth descending, engram_id ascending tie-break (mirrors
    // imprint-mass V1 ordering).
    rows.sort_by(|a, b| {
        b.depth
            .cmp(&a.depth)
            .then_with(|| a.engram_id.cmp(&b.engram_id))
    });

    Ok(rows)
}

/// Compute the trend signal: last-N vs prior-N mean depth + overall
/// aggregates. Window N must be positive.
pub fn compute_trend(rows: &[Depth], adrs: &[Adr], window: usize) -> Trend {
    // Order by admission number ascending. The rows arg is sorted by
    // depth; we re-sort a working copy by number for the trend.
    let mut by_number: Vec<(&Depth, u32)> = rows
        .iter()
        .map(|r| {
            // Parse the zero-padded engram_id back to u32 for sort.
            // engram_id was constructed from a known-valid u32 via
            // format!("{:04}", n); parsing is total here.
            let n: u32 = r.engram_id.parse().unwrap_or(0);
            (r, n)
        })
        .collect();
    by_number.sort_by_key(|(_, n)| *n);

    let total = by_number.len();
    let enough_data = total >= 2 * window && window > 0;

    let (last_avg, prior_avg, last_ids, prior_ids) = if enough_data {
        let last_slice = &by_number[total - window..];
        let prior_slice = &by_number[total - 2 * window..total - window];
        let last_sum: u32 = last_slice.iter().map(|(d, _)| d.depth).sum();
        let prior_sum: u32 = prior_slice.iter().map(|(d, _)| d.depth).sum();
        let last_avg = last_sum as f64 / window as f64;
        let prior_avg = prior_sum as f64 / window as f64;
        let last_ids: Vec<String> = last_slice.iter().map(|(d, _)| d.engram_id.clone()).collect();
        let prior_ids: Vec<String> = prior_slice
            .iter()
            .map(|(d, _)| d.engram_id.clone())
            .collect();
        (last_avg, prior_avg, last_ids, prior_ids)
    } else {
        (0.0, 0.0, Vec::new(), Vec::new())
    };

    // Overall aggregates: max, mean, median across the FULL ledger.
    let max_depth_overall = rows.iter().map(|r| r.depth).max().unwrap_or(0);
    let mean_depth_overall = if rows.is_empty() {
        0.0
    } else {
        rows.iter().map(|r| r.depth as f64).sum::<f64>() / rows.len() as f64
    };
    let median_depth_overall = if rows.is_empty() {
        0.0
    } else {
        let mut depths: Vec<u32> = rows.iter().map(|r| r.depth).collect();
        depths.sort_unstable();
        let mid = depths.len() / 2;
        if depths.len() % 2 == 0 {
            (depths[mid - 1] as f64 + depths[mid] as f64) / 2.0
        } else {
            depths[mid] as f64
        }
    };

    // adrs is kept in the signature for future extension (admission-
    // time status grouping). Mark it read so warnings stay clean.
    let _ = adrs;

    Trend {
        window,
        enough_data,
        last_window_avg: last_avg,
        prior_window_avg: prior_avg,
        delta: last_avg - prior_avg,
        last_window_ids: last_ids,
        prior_window_ids: prior_ids,
        max_depth_overall,
        mean_depth_overall,
        median_depth_overall,
    }
}

/// Run the `depth` subcommand.
///
/// `engram_filter` of `Some("ADR-XXXX" | "XXXX")` selects a single ADR.
/// `trend_window` of `Some(N)` appends a trend block; `N` must be > 0.
pub fn run(
    adrs: &[Adr],
    format: OutputFormat,
    engram_filter: Option<&str>,
    trend_window: Option<i64>,
) -> Result<String, DepthError> {
    let rows = project(adrs)?;

    // Validate trend window if supplied.
    let trend_n: Option<usize> = match trend_window {
        Some(n) if n > 0 => Some(n as usize),
        Some(n) => return Err(DepthError::InvalidWindow { window: n }),
        None => None,
    };

    let filtered: Vec<&Depth> = match engram_filter {
        Some(raw) => {
            let parsed = parse_engram_id(raw)
                .ok_or_else(|| DepthError::EngramFilterMalformed { raw: raw.to_string() })?;
            let target = format!("{:04}", parsed);
            let hit: Vec<&Depth> = rows.iter().filter(|r| r.engram_id == target).collect();
            if hit.is_empty() {
                return Err(DepthError::EngramUnknown { engram_id: target });
            }
            hit
        }
        None => rows.iter().collect(),
    };

    let trend = trend_n.map(|n| compute_trend(&rows, adrs, n));

    Ok(match format {
        OutputFormat::Text => render_text(&filtered, trend.as_ref()),
        OutputFormat::Json => render_json(&filtered, trend.as_ref()),
    })
}

/// Parse `--adr` as either `ADR-XXXX`, `adr-XXXX`, or `XXXX`.
/// Refuse `String::to_atom` on user input per ADR-0314 §A b1 — we
/// stay on `&str` + u32 parse.
fn parse_engram_id(raw: &str) -> Option<u32> {
    let stripped = raw
        .strip_prefix("ADR-")
        .or_else(|| raw.strip_prefix("adr-"))
        .unwrap_or(raw);
    stripped.parse::<u32>().ok()
}

fn render_text(rows: &[&Depth], trend: Option<&Trend>) -> String {
    let mut out = String::new();
    // BLUF header: depth-led per ADR-0290.
    out.push_str("engram   depth  direct-deps  status\n");
    for r in rows {
        out.push_str(&format!(
            "ADR-{}  {:>5}  {:>11}  {}\n",
            r.engram_id, r.depth, r.direct_deps, r.status_label,
        ));
    }
    if let Some(t) = trend {
        out.push('\n');
        out.push_str(&render_trend_text(t));
    }
    out
}

fn render_trend_text(t: &Trend) -> String {
    let mut out = String::new();
    out.push_str("trend signal (depends-on recursion depth)\n");
    out.push_str("=========================================\n");
    out.push_str(&format!("window:           {}\n", t.window));
    out.push_str(&format!("max depth:        {}\n", t.max_depth_overall));
    out.push_str(&format!("mean depth:       {:.2}\n", t.mean_depth_overall));
    out.push_str(&format!("median depth:     {:.2}\n", t.median_depth_overall));
    if t.enough_data {
        let arrow = if t.delta > 0.0 {
            "growing (substrate-floor recursion accumulating)"
        } else if t.delta < 0.0 {
            "surfacing (recent work shallower)"
        } else {
            "flat"
        };
        out.push_str(&format!(
            "last-{} avg depth:  {:.2}\n",
            t.window, t.last_window_avg
        ));
        out.push_str(&format!(
            "prior-{} avg depth: {:.2}\n",
            t.window, t.prior_window_avg
        ));
        out.push_str(&format!("delta:            {:+.2}  ({})\n", t.delta, arrow));
        if !t.last_window_ids.is_empty() {
            out.push_str(&format!(
                "last-{} ids:       {}\n",
                t.window,
                t.last_window_ids
                    .iter()
                    .map(|s| format!("ADR-{}", s))
                    .collect::<Vec<_>>()
                    .join(" ")
            ));
        }
    } else {
        // Refuse-not-skip per ADR-0203: NAME the :mu rather than emit zeros.
        out.push_str(&format!(
            "trend: :mu — ledger has fewer than 2 * window = {} ADRs; \
             trend signal is honest-mu at startup-ledger scale per ADR-0264\n",
            2 * t.window
        ));
    }
    out
}

fn render_json(rows: &[&Depth], trend: Option<&Trend>) -> String {
    let mut out = String::from("{\n  \"rows\": [\n");
    for (i, r) in rows.iter().enumerate() {
        if i > 0 {
            out.push_str(",\n");
        }
        out.push_str(&format!(
            "    {{\"engram_id\":\"ADR-{}\",\"depth\":{},\"direct_deps\":{},\"status\":\"{}\"}}",
            r.engram_id, r.depth, r.direct_deps, r.status_label,
        ));
    }
    out.push_str("\n  ]");
    if let Some(t) = trend {
        out.push_str(",\n  \"trend\": ");
        out.push_str(&render_trend_json(t));
    }
    out.push_str("\n}\n");
    out
}

fn render_trend_json(t: &Trend) -> String {
    let last_ids = t
        .last_window_ids
        .iter()
        .map(|s| format!("\"ADR-{}\"", s))
        .collect::<Vec<_>>()
        .join(",");
    let prior_ids = t
        .prior_window_ids
        .iter()
        .map(|s| format!("\"ADR-{}\"", s))
        .collect::<Vec<_>>()
        .join(",");
    format!(
        "{{\"window\":{},\"enough_data\":{},\"last_window_avg\":{},\"prior_window_avg\":{},\"delta\":{},\"max_depth_overall\":{},\"mean_depth_overall\":{},\"median_depth_overall\":{},\"last_window_ids\":[{}],\"prior_window_ids\":[{}]}}",
        t.window,
        t.enough_data,
        format_f64(t.last_window_avg),
        format_f64(t.prior_window_avg),
        format_f64(t.delta),
        t.max_depth_overall,
        format_f64(t.mean_depth_overall),
        format_f64(t.median_depth_overall),
        last_ids,
        prior_ids,
    )
}

/// JSON numeric format — integer when integral, two decimals otherwise.
/// Keeps the array parseable while staying compact + grep-able. Mirrors
/// imprint_mass::format_mass_for_json discipline.
fn format_f64(v: f64) -> String {
    if v.fract() == 0.0 {
        format!("{}", v as i64)
    } else {
        format!("{:.2}", v)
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

    // ---------- depth computation ----------

    #[test]
    fn empty_ledger_returns_empty_rows() {
        let rows = project(&[]).unwrap();
        assert!(rows.is_empty());
    }

    #[test]
    fn single_leaf_adr_has_depth_one() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let rows = project(&adrs).unwrap();
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0].engram_id, "0001");
        assert_eq!(rows[0].depth, 1);
        assert_eq!(rows[0].direct_deps, 0);
    }

    #[test]
    fn linear_chain_yields_per_step_depth() {
        // 1 ← 2 ← 3 ← 4 (4 depends on 3 depends on 2 depends on 1)
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[2]),
            adr(4, Status::Accepted, &[3]),
        ];
        let rows = project(&adrs).unwrap();
        let by_id: HashMap<String, u32> =
            rows.iter().map(|r| (r.engram_id.clone(), r.depth)).collect();
        assert_eq!(by_id["0001"], 1);
        assert_eq!(by_id["0002"], 2);
        assert_eq!(by_id["0003"], 3);
        assert_eq!(by_id["0004"], 4);
    }

    #[test]
    fn dag_with_shared_dependency_picks_longest_path() {
        // 1, 2 ← both depend on 1 (depth 2 each)
        // 3 depends on both 1 and 2 → depth 3 (longest path through 2)
        // 4 depends on 3 only → depth 4
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[1, 2]),
            adr(4, Status::Accepted, &[3]),
        ];
        let rows = project(&adrs).unwrap();
        let by_id: HashMap<String, u32> =
            rows.iter().map(|r| (r.engram_id.clone(), r.depth)).collect();
        assert_eq!(by_id["0001"], 1);
        assert_eq!(by_id["0002"], 2);
        assert_eq!(by_id["0003"], 3);
        assert_eq!(by_id["0004"], 4);
    }

    #[test]
    fn sorted_descending_by_depth_with_lexicographic_tiebreak() {
        // ADR-1 depth 1
        // ADR-2 depth 2 (deps: 1)
        // ADR-3 depth 2 (deps: 1) — tied with ADR-2
        // ADR-4 depth 3 (deps: 2)
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[1]),
            adr(4, Status::Accepted, &[2]),
        ];
        let rows = project(&adrs).unwrap();
        let ids: Vec<&str> = rows.iter().map(|r| r.engram_id.as_str()).collect();
        assert_eq!(ids, vec!["0004", "0002", "0003", "0001"]);
    }

    #[test]
    fn direct_deps_count_reflects_depends_on_arity() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[]),
            adr(3, Status::Accepted, &[1, 2]),
        ];
        let rows = project(&adrs).unwrap();
        let by_id: HashMap<String, &Depth> =
            rows.iter().map(|r| (r.engram_id.clone(), r)).collect();
        assert_eq!(by_id["0001"].direct_deps, 0);
        assert_eq!(by_id["0002"].direct_deps, 0);
        assert_eq!(by_id["0003"].direct_deps, 2);
    }

    // ---------- trend signal ----------

    #[test]
    fn trend_with_insufficient_data_is_honest_mu() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
        ];
        let rows = project(&adrs).unwrap();
        let trend = compute_trend(&rows, &adrs, 5);
        assert!(!trend.enough_data);
        assert_eq!(trend.last_window_avg, 0.0);
        assert_eq!(trend.delta, 0.0);
    }

    #[test]
    fn trend_signal_detects_growing_recursion() {
        // 4 ADRs: depth pattern (1, 1, 2, 3). Window 2:
        // last-2 = ADRs 3 + 4 → avg = (2+3)/2 = 2.5
        // prior-2 = ADRs 1 + 2 → avg = (1+1)/2 = 1.0
        // delta = +1.5 (growing)
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[]),
            adr(3, Status::Accepted, &[1]),
            adr(4, Status::Accepted, &[3]),
        ];
        let rows = project(&adrs).unwrap();
        let trend = compute_trend(&rows, &adrs, 2);
        assert!(trend.enough_data);
        assert_eq!(trend.last_window_avg, 2.5);
        assert_eq!(trend.prior_window_avg, 1.0);
        assert_eq!(trend.delta, 1.5);
    }

    #[test]
    fn trend_signal_detects_surfacing() {
        // Reverse: 4 ADRs but new ones are shallower (depth 1 each),
        // old ones are deeper. Inverted history shape — synthetic
        // because admission order = ADR number ascending.
        // ADRs 1, 2 form a chain: depth 1, 2
        // ADRs 3, 4 are leaves: depth 1, 1
        // last-2 avg = 1.0, prior-2 avg = 1.5 → delta = -0.5 (surfacing)
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[]),
            adr(4, Status::Accepted, &[]),
        ];
        let rows = project(&adrs).unwrap();
        let trend = compute_trend(&rows, &adrs, 2);
        assert!(trend.enough_data);
        assert_eq!(trend.last_window_avg, 1.0);
        assert_eq!(trend.prior_window_avg, 1.5);
        assert_eq!(trend.delta, -0.5);
    }

    #[test]
    fn trend_overall_aggregates_are_computed() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[2]),
        ];
        let rows = project(&adrs).unwrap();
        let trend = compute_trend(&rows, &adrs, 1);
        assert_eq!(trend.max_depth_overall, 3);
        assert!((trend.mean_depth_overall - 2.0).abs() < 1e-9);
        assert!((trend.median_depth_overall - 2.0).abs() < 1e-9);
    }

    // ---------- run + filter + format ----------

    #[test]
    fn engram_filter_returns_only_named_row() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
        ];
        let out = run(&adrs, OutputFormat::Text, Some("0001"), None).unwrap();
        assert!(out.contains("ADR-0001"));
        assert!(!out.contains("ADR-0002"));
    }

    #[test]
    fn engram_filter_accepts_adr_prefix_form() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let out = run(&adrs, OutputFormat::Text, Some("ADR-0001"), None).unwrap();
        assert!(out.contains("ADR-0001"));
    }

    #[test]
    fn engram_filter_refuses_unknown_engram() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let err = run(&adrs, OutputFormat::Text, Some("9999"), None).unwrap_err();
        match err {
            DepthError::EngramUnknown { engram_id } => assert_eq!(engram_id, "9999"),
            other => panic!("expected EngramUnknown, got {:?}", other),
        }
    }

    #[test]
    fn engram_filter_refuses_malformed_id() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let err = run(&adrs, OutputFormat::Text, Some("not-a-number"), None).unwrap_err();
        match err {
            DepthError::EngramFilterMalformed { raw } => assert_eq!(raw, "not-a-number"),
            other => panic!("expected EngramFilterMalformed, got {:?}", other),
        }
    }

    #[test]
    fn trend_zero_window_is_refused() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let err = run(&adrs, OutputFormat::Text, None, Some(0)).unwrap_err();
        match err {
            DepthError::InvalidWindow { window } => assert_eq!(window, 0),
            other => panic!("expected InvalidWindow, got {:?}", other),
        }
    }

    #[test]
    fn trend_negative_window_is_refused() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let err = run(&adrs, OutputFormat::Text, None, Some(-3)).unwrap_err();
        match err {
            DepthError::InvalidWindow { window } => assert_eq!(window, -3),
            other => panic!("expected InvalidWindow, got {:?}", other),
        }
    }

    #[test]
    fn json_output_is_parseable() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
        ];
        let out = run(&adrs, OutputFormat::Json, None, None).unwrap();
        let parsed: serde_json::Value = serde_json::from_str(&out).expect("valid JSON");
        assert!(parsed.is_object());
        let rows = parsed.get("rows").expect("rows key").as_array().unwrap();
        assert_eq!(rows.len(), 2);
    }

    #[test]
    fn json_with_trend_block_is_parseable() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[]),
            adr(3, Status::Accepted, &[1]),
            adr(4, Status::Accepted, &[3]),
        ];
        let out = run(&adrs, OutputFormat::Json, None, Some(2)).unwrap();
        let parsed: serde_json::Value = serde_json::from_str(&out).expect("valid JSON");
        let trend = parsed.get("trend").expect("trend key").as_object().unwrap();
        assert_eq!(trend["window"], 2);
        assert_eq!(trend["enough_data"], true);
    }

    #[test]
    fn text_output_includes_trend_block_when_requested() {
        let adrs = vec![
            adr(1, Status::Accepted, &[]),
            adr(2, Status::Accepted, &[1]),
            adr(3, Status::Accepted, &[2]),
            adr(4, Status::Accepted, &[3]),
        ];
        let out = run(&adrs, OutputFormat::Text, None, Some(2)).unwrap();
        assert!(out.contains("trend signal"));
        assert!(out.contains("last-2 avg depth"));
    }

    #[test]
    fn text_trend_names_mu_when_data_insufficient() {
        let adrs = vec![adr(1, Status::Accepted, &[])];
        let out = run(&adrs, OutputFormat::Text, None, Some(5)).unwrap();
        // Refuse-not-skip: ":mu" must appear honestly per ADR-0203.
        assert!(out.contains(":mu"));
    }

    // ---------- closed-world format atom set ----------
    // The format-string parsing happens in main.rs (the CLI surface);
    // run/4 takes OutputFormat directly. The closed-world refusal is
    // verified at the CLI integration test layer.

    // ---------- known-pattern sanity ----------

    #[test]
    fn deep_substrate_pattern_recognized() {
        // Synthetic substrate-floor recursion: a chain of 10 ADRs each
        // depending on the prior. The terminal ADR has depth 10.
        let adrs: Vec<Adr> = (1..=10)
            .map(|n| {
                let deps: Vec<u32> = if n > 1 { vec![n - 1] } else { Vec::new() };
                adr(n, Status::Accepted, &deps)
            })
            .collect();
        let rows = project(&adrs).unwrap();
        let terminal = rows.iter().find(|r| r.engram_id == "0010").unwrap();
        assert_eq!(terminal.depth, 10);
    }
}
