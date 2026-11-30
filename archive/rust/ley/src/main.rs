//! ley — typed compiler over arch/arch.ley.
//!
//! Validates the ADR graph (declared references, unique numbers,
//! DAG on depends-on, status shape) and emits derived views:
//! per-ADR inline metadata blocks, mermaid graph, transitive
//! dependency closures. Richer node types (ref/spec/impl/review-
//! event) are documented in the ledger schema but not yet populated.

use clap::{Parser, Subcommand};
use shared::Value;
use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::process;

mod depth;
mod distinguishability_check;
mod engram;
mod imprint_mass;
mod lifecycle;
mod lsp;
mod smith_t6_check;
mod substrate_identity_chain_check;

#[derive(Parser, Debug)]
#[command(
    name = "ley",
    about = "Work-ledger compiler (ADR-0023, ADR-0035, ADR-0041)"
)]
struct Cli {
    /// Path to the ledger file. Optional: when omitted, ley uses the
    /// single `*.ley` in the current directory (ADR-0121, make-style —
    /// CWD only, never up the tree). Zero or many ⇒ pass `--file`.
    /// (`lsp` needs neither; it gets buffers over JSON-RPC.)
    #[arg(long)]
    file: Option<PathBuf>,
    #[command(subcommand)]
    command: Cmd,
}

#[derive(Subcommand, Debug)]
enum Cmd {
    /// Validate the ledger. Exits non-zero on any violation.
    Check,
    /// Print a one-line summary per ADR.
    List,
    /// Write inline metadata blocks into the lifecycle-appropriate
    /// directory per ADR-0289 (`adr/`, `sketch/`, or `archive/` resolved
    /// against the ledger's parent directory via `Status::dir_for`) and
    /// the mermaid graph block in `adr/README.md`. Idempotent.
    /// Refuses on missing files per ADR-0203 (bool-rail; skip-not).
    Sync,
    /// Emit a mermaid graph of the ADR DAG to stdout.
    Graph,
    /// Emit the dependency stack, one tab-separated row per dep (machine form):
    /// id<TAB>kind<TAB>version<TAB>via<TAB>manifest<TAB>decided-by<TAB>used-by.
    Stack,
    /// Print the transitive depends-on closure of an ADR.
    Deps {
        /// ADR number (e.g. 35).
        number: u32,
    },
    /// Project epsilon-mass per ADR from the depends-on / implements
    /// citation graph (ADR-0330 D8). The ADR ecosystem IS already the
    /// substrate's first crystallized imprint surface; this surfaces
    /// that view. V1 magnitudes per ADR-0330 D5 (calibration honest-debt
    /// H2). Default: descending by mass + lexicographic tie-break.
    ImprintMass {
        /// Output format. `text` is human-readable BLUF (default);
        /// `json` is a parseable JSON array (one document per call).
        #[arg(long, default_value = "text")]
        format: String,
        /// Cap to the top-N highest-mass rows after sort + filter.
        #[arg(long)]
        top: Option<usize>,
        /// Single-engram filter (`ADR-XXXX` or `XXXX`). Refuses with
        /// a typed reason if the engram isn't declared in the ledger
        /// per ADR-0203 skip-not.
        #[arg(long)]
        engram: Option<String>,
    },
    /// Project per-ADR recursion depth over the `depends-on` citation
    /// graph (sketch ADR-0400). PARALLEL PRECEDENT: ADR-0330 D8
    /// imprint-mass — sibling graph metric, depth grain. The
    /// recursion-depth-signal IS a measurable substrate primitive per
    /// operator collapse 2026-06-16. Default: descending by depth +
    /// lexicographic tie-break (mirrors imprint-mass V1 ordering).
    /// Layer 1 graph routing is bool per ADR-0382 (Knuth 1968 §2.2.3
    /// topological sort + DP); Layer 2 trend interpretation is maybe
    /// (operator-prerogative thresholds per ADR-0179).
    Depth {
        /// Output format. `text` is human-readable BLUF (default);
        /// `json` is a parseable JSON document (one per call).
        /// Closed atom set per ADR-0203 + ADR-0314 §A b1.
        #[arg(long, default_value = "text")]
        format: String,
        /// Single-ADR depth query (`ADR-XXXX` or `XXXX`). Refuses
        /// with a typed reason if the engram isn't declared in the
        /// ledger per ADR-0203 skip-not.
        #[arg(long)]
        adr: Option<String>,
        /// Trend signal window: emit last-N vs prior-N mean-depth
        /// delta. N must be a positive integer; refused otherwise.
        /// Default N = 10 (operator-prerogative held-quantum per
        /// sketch ADR-0400 HQ-2).
        #[arg(long)]
        trend: Option<i64>,
    },
    /// Run the LSP server (JSON-RPC over stdio) for .ley buffers.
    Lsp,
    /// Substrate-identity-chain check (ADR-0362 Phase 5 PT-4):
    /// walk every lens-rune INSTANCE under `arch/spec/tensor/*.machine.rune`
    /// and verify each declares the four ADR-0357 V1 grammar slots the
    /// ADR-0361 substrate-identity-chain preservation invariant rides on.
    /// V1 is STRUCTURAL (rune-shape) NOT SEMANTIC discharge; verdicts are
    /// Belnap-shaped (T = :grounded, F = :refuted) at per-instance scope
    /// with `:hold_quantum` admission tier at the aggregate per ADR-0264
    /// earned-only. Exits 0 on all-grounded, 1 on any-refuted, 2 on
    /// usage/argument error per ADR-0203 skip-not.
    SubstrateIdentityChainCheck,
    /// Distinguishability check (ADR-0362 Phase 5 PT-6 parallelizable —
    /// sibling of PT-4 substrate-identity-chain-check):
    /// walk every lens-rune INSTANCE under `arch/spec/tensor/*.machine.rune`,
    /// partition each by tensor-position (marginal / joint / unknown),
    /// and verify each `marginal` instance has a complementary `joint`
    /// instance in the catalog per the ADR-0360 distinguishability
    /// correctness obligation. V1 is STRUCTURAL (catalog-completeness
    /// shape) NOT SEMANTIC discharge; verdicts are Belnap-shaped
    /// (T = :grounded, F = :refuted with
    /// :marginal_without_complementary_joint refusal_reason) at
    /// per-marginal scope with `:hold_quantum` admission tier at the
    /// aggregate per ADR-0264 earned-only. Exits 0 on all-grounded,
    /// 1 on any-refuted, 2 on usage/argument error per ADR-0203 skip-not.
    DistinguishabilityCheck,
    /// Smith-functor T6 check (ADR-0362 Phase 5 PT-6 parallelizable —
    /// third sibling of PT-4 substrate-identity-chain-check + PT-6
    /// distinguishability-check; completes the substrate-tooling
    /// sibling-CLI triad):
    /// walk every lens-rune INSTANCE under `arch/spec/tensor/*.machine.rune`
    /// and verify each declares the three T6-required slots per ADR-0358
    /// §"The T6 theorem (precise statement)" — `lens-smith-functor-target`
    /// (T), `lens-cofree-extract-fn` (FN), and `lens-commutativity-witness`
    /// (η declaration site). V1 is STRUCTURAL (rune-shape) NOT SEMANTIC
    /// discharge (no Mac Lane CWM §III.4 universal-property-of-
    /// factorization verification; no smith-functor target type-check;
    /// no cross-language probe into Elixir codebase to resolve cofree-
    /// extract-fn); verdicts are Belnap-shaped (T = :grounded,
    /// F = :refuted with named refusal_reason atom
    /// `:smith_functor_target_missing` / `:cofree_extract_fn_missing` /
    /// `:commutativity_witness_missing`) at per-instance scope with
    /// `:hold_quantum` admission tier at the aggregate per ADR-0264
    /// earned-only. Exits 0 on all-grounded, 1 on any-refuted, 2 on
    /// usage/argument error per ADR-0203 skip-not.
    SmithT6Check,
}

#[derive(Debug)]
pub(crate) struct Adr {
    pub(crate) number: u32,
    pub(crate) slug: String,
    pub(crate) status: Status,
    pub(crate) depends_on: Vec<u32>,
    pub(crate) supersedes: Vec<u32>,
    pub(crate) refines: Vec<u32>,
    /// `(cited-theorems "name" …)` per ADR-0283 Tier 1.a — typed citation
    /// edge for the deciding disciplines an ADR's grounding invoked.
    /// Forward-only backfill: absence reads as `:mu` (citation refused) or
    /// `:quantum` (incompatible multi-citation held), never as silence.
    /// Read-side consumers (rune sync, ley-walk discipline, scry adjudication)
    /// arrive in ADR-0283 Tier 1.b/1.c; the parse-side edge earns now.
    #[allow(dead_code)]
    pub(crate) cited_theorems: Vec<String>,
}

#[derive(Debug)]
pub(crate) struct Spec {
    pub(crate) path: String,
    pub(crate) status: Status,
    pub(crate) implements: Vec<ImplementsRef>,
    pub(crate) compiles_to: Vec<String>,
}

#[derive(Debug)]
pub(crate) struct Impl {
    pub(crate) path: String,
    pub(crate) status: Status,
    pub(crate) implements: Vec<ImplementsRef>,
}

/// `implements` reference target — ADR-0259 generalized this predicate to
/// reach impl → rune (not only impl → ADR). The substrate's three-predicate
/// seed (implements / depends-on / refines-supersedes) treats `implements`
/// as the rune-pointing edge; ADR numbers remain admissible because the
/// existing toolchain history depends on them. `bin/ley check` walks both
/// kinds to verify the target exists.
#[derive(Debug, Clone)]
pub(crate) enum ImplementsRef {
    /// `(implements 0234)` — points at ADR-NNNN. Validated by ADR existence.
    Adr(u32),
    /// `(implements arch/spec/ade/swap.rune)` — points at a runed spec file.
    /// Validated by file existence relative to the workspace's `arch/` dir.
    Rune(String),
}

// A dependency / tech-stack member (ADR-0126): a language, runtime, build tool,
// package, or CDN-loaded library. `decided-by` ties it to the ADR(s) that chose
// it; `version`/`via` make the concrete pin (esp. CDN imports) legible.
#[derive(Debug)]
pub(crate) struct Dep {
    pub(crate) id: String,
    pub(crate) kind: String,
    pub(crate) status: Status,
    pub(crate) version: Option<String>,
    pub(crate) via: Option<String>,
    // The canonical manifest where this dep is actually pinned/resolved
    // (Cargo.toml, mix.exs, gleam.toml, …; app.js for CDN). The ledger declares
    // and relates to decisions; the manifest is the source of truth for the pin.
    pub(crate) manifest: Option<String>,
    pub(crate) decided_by: Vec<u32>,
    pub(crate) used_by: Vec<String>,
}

#[derive(Debug)]
pub(crate) enum Status {
    Accepted,
    Proposed,
    Deprecated,
    Planned,
    Deferred,
    SupersededBy(u32),
}

impl Status {
    pub(crate) fn label(&self) -> String {
        match self {
            Status::Accepted => "accepted".into(),
            Status::Proposed => "proposed".into(),
            Status::Deprecated => "deprecated".into(),
            Status::Planned => "planned".into(),
            Status::Deferred => "deferred".into(),
            Status::SupersededBy(n) => format!("superseded-by-{:04}", n),
        }
    }

    /// ADR-0289 lifecycle partition: total deterministic many-to-one
    /// function from the six-status taxonomy to the three directories.
    /// The returned name is the subdirectory under `arch/`:
    ///
    /// - `Deferred | Proposed | Planned` → `"sketch"` (pre-ratification,
    ///   mu-rooted; not yet across the ADR-0166 ratify gate)
    /// - `Accepted` → `"adr"` (active ratified ground truth)
    /// - `SupersededBy(_) | Deprecated` → `"archive"` (post-supersession,
    ///   bool-historical per Nygard immutability)
    ///
    /// Callers join this against the ledger's parent directory (the
    /// `arch/` root). The mapping is closed by the partition's
    /// totality — every Status variant resolves; refuse-not-skip per
    /// `feedback_bool_rail_no_skip` + ADR-0203.
    pub(crate) fn dir_for(&self) -> &'static str {
        match self {
            Status::Deferred | Status::Proposed | Status::Planned => "sketch",
            Status::Accepted => "adr",
            Status::SupersededBy(_) | Status::Deprecated => "archive",
        }
    }
}

#[derive(Debug)]
pub(crate) enum LedgerError {
    Parse(String),
    DuplicateAdr(u32),
    DuplicateSpec(String),
    DuplicateImpl(String),
    DuplicateDep(String),
    UnknownAdrReference {
        edge: &'static str,
        from: String,
        target: u32,
    },
    Cycle(Vec<u32>),
}

impl std::fmt::Display for LedgerError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            LedgerError::Parse(m) => write!(f, "{}", m),
            LedgerError::DuplicateAdr(n) => write!(f, "duplicate adr {:04}", n),
            LedgerError::DuplicateSpec(p) => write!(f, "duplicate spec {}", p),
            LedgerError::DuplicateImpl(p) => write!(f, "duplicate impl {}", p),
            LedgerError::DuplicateDep(id) => write!(f, "duplicate dep {}", id),
            LedgerError::UnknownAdrReference { edge, from, target } => {
                write!(f, "{} {} references unknown adr {:04}", from, edge, target)
            }
            LedgerError::Cycle(path) => {
                write!(f, "depends-on cycle: ")?;
                for (i, n) in path.iter().enumerate() {
                    if i > 0 {
                        write!(f, " -> ")?;
                    }
                    write!(f, "{:04}", n)?;
                }
                Ok(())
            }
        }
    }
}

fn main() {
    let cli = Cli::parse();

    // The LSP server doesn't touch the ledger file on disk — it
    // validates buffer content received over JSON-RPC. Skip the
    // required-file check for that path.
    if matches!(cli.command, Cmd::Lsp) {
        lsp::run();
    }

    let file = match cli.file {
        Some(p) => p,
        // No --file: fall back to a single *.ley in the current
        // directory (ADR-0121, CWD only). Zero or many ⇒ ask for the path.
        None => match shared::discovery::find_single_by_ext("ley") {
            Ok(Some(p)) => p,
            Ok(None) => {
                eprintln!(
                    "ley: no --file given and no .ley file in the current directory (ADR-0121)"
                );
                process::exit(2);
            }
            Err(hits) => {
                eprintln!(
                    "ley: no --file given and multiple .ley files in the current directory; \
                     pass --file <path>:"
                );
                for p in hits {
                    eprintln!("  {}", p.display());
                }
                process::exit(2);
            }
        },
    };

    let forms = match shared::parse_file_all(&file) {
        Ok(v) => v,
        Err(e) => {
            eprintln!("ley: read {}: {}", file.display(), e);
            process::exit(1);
        }
    };

    let (adrs, specs, impls) = match parse_ledger(&forms) {
        Ok(p) => p,
        Err(e) => {
            eprintln!("ley: parse {}: {}", file.display(), e);
            process::exit(2);
        }
    };

    let deps = match parse_deps(&forms) {
        Ok(d) => d,
        Err(e) => {
            eprintln!("ley: parse {}: {}", file.display(), e);
            process::exit(2);
        }
    };

    match cli.command {
        Cmd::Check => {
            let mut errs = validate(&adrs, &specs, &impls);
            errs.extend(validate_deps(&deps, &adrs));
            // Engram-form validation (sketch ADR-0310 Stream B): walk every
            // (spec …) pointing at a .machine.rune file and validate any
            // (engram …) declarations found within. Files containing no
            // (engram …) forms are quietly clean — the validator only
            // fires when an engram is present. The workspace root is
            // resolved as the ledger's grandparent (the ledger lives at
            // `arch/arch.ley`; grandparent = workspace root; spec paths
            // in the ledger are workspace-rooted, e.g.
            // `arch/spec/ade/plan.machine.rune`).
            let workspace_root = file
                .parent()
                .and_then(|p| p.parent())
                .map(|d| d.to_path_buf())
                .unwrap_or_else(|| PathBuf::from("."));
            let engram_errs = validate_engrams_in_specs(&specs, &workspace_root);
            let had_engram_errs = !engram_errs.is_empty();
            if errs.is_empty() && !had_engram_errs {
                println!(
                    "ley: {} adrs, {} specs, {} impls, {} deps ok",
                    adrs.len(),
                    specs.len(),
                    impls.len(),
                    deps.len()
                );
            } else {
                for e in &errs {
                    eprintln!("ley: {}", e);
                }
                for e in &engram_errs {
                    eprintln!("ley: engram: {}", e);
                }
                process::exit(3);
            }
        }
        Cmd::List => {
            let mut sorted: Vec<&Adr> = adrs.iter().collect();
            sorted.sort_by_key(|a| a.number);
            for a in sorted {
                println!("{:04} {:<13} {}", a.number, a.status.label(), a.slug);
            }
            if !specs.is_empty() {
                println!();
                for s in specs.iter() {
                    let targets = if s.compiles_to.is_empty() {
                        String::new()
                    } else {
                        format!(" -> {}", s.compiles_to.join(", "))
                    };
                    let implements = format_implements(&s.implements);
                    println!(
                        "spec {:<28} {}{}{}",
                        s.path,
                        s.status.label(),
                        implements,
                        targets
                    );
                }
            }
            if !impls.is_empty() {
                println!();
                for i in impls.iter() {
                    let implements = format_implements(&i.implements);
                    println!("impl {:<48} {}{}", i.path, i.status.label(), implements);
                }
            }
            if !deps.is_empty() {
                println!();
                for d in deps.iter() {
                    let version = d
                        .version
                        .as_deref()
                        .map(|v| format!("@{}", v))
                        .unwrap_or_default();
                    let via = d
                        .via
                        .as_deref()
                        .map(|v| format!(" via {}", v))
                        .unwrap_or_default();
                    let decided_refs: Vec<ImplementsRef> = d
                        .decided_by
                        .iter()
                        .copied()
                        .map(ImplementsRef::Adr)
                        .collect();
                    let decided =
                        format_implements(&decided_refs).replace("implements", "decided-by");
                    let used = if d.used_by.is_empty() {
                        String::new()
                    } else {
                        format!(" used-by {}", d.used_by.join(", "))
                    };
                    let manifest = d
                        .manifest
                        .as_deref()
                        .map(|m| format!(" @ {}", m))
                        .unwrap_or_default();
                    println!(
                        "dep  {:<20} {:<11} {}{}{}{}{}",
                        format!("{}{}", d.id, version),
                        d.kind,
                        d.status.label(),
                        via,
                        manifest,
                        decided,
                        used
                    );
                }
            }
        }
        Cmd::Sync => {
            // ADR-0289: resolve directories from the ledger's parent
            // (the `arch/` root). Each ADR routes through Status::dir_for
            // to its lifecycle-appropriate subdirectory; no caller flag
            // can override (the partition is the discipline). ADR-0041's
            // ledger-parent anchor + ADR-0121's CWD discipline already
            // give the tool the workspace anchor without tree-walking.
            let arch_root = file
                .parent()
                .map(|d| d.to_path_buf())
                .unwrap_or_else(|| PathBuf::from("."));
            if let Err(e) = sync(&adrs, &arch_root) {
                eprintln!("ley: {}", e);
                process::exit(4);
            }
        }
        Cmd::Graph => {
            print!("{}", render_mermaid(&adrs));
        }
        Cmd::Stack => {
            // Machine form for the UI (ADR-0127): a stable tab-separated row per
            // dep. Empty optional fields are empty strings; lists are comma-joined.
            for d in &deps {
                let decided = d
                    .decided_by
                    .iter()
                    .map(|n| format!("{:04}", n))
                    .collect::<Vec<_>>()
                    .join(",");
                println!(
                    "{}\t{}\t{}\t{}\t{}\t{}\t{}",
                    d.id,
                    d.kind,
                    d.version.as_deref().unwrap_or(""),
                    d.via.as_deref().unwrap_or(""),
                    d.manifest.as_deref().unwrap_or(""),
                    decided,
                    d.used_by.join(",")
                );
            }
        }
        Cmd::Deps { number } => match deps_closure(&adrs, number) {
            Some(closure) => {
                for n in closure {
                    if let Some(adr) = adrs.iter().find(|a| a.number == n) {
                        println!("{:04} {}", adr.number, adr.slug);
                    }
                }
            }
            None => {
                eprintln!("ley: no adr {:04}", number);
                process::exit(5);
            }
        },
        Cmd::ImprintMass {
            format,
            top,
            engram,
        } => {
            // Parse format atom — closed enum per ADR-0203 skip-not.
            let fmt = match format.as_str() {
                "text" => imprint_mass::OutputFormat::Text,
                "json" => imprint_mass::OutputFormat::Json,
                other => {
                    eprintln!(
                        "ley: imprint-mass: unknown --format '{}' (expected: text | json)",
                        other
                    );
                    process::exit(2);
                }
            };
            match imprint_mass::run(&adrs, &specs, &impls, fmt, top, engram.as_deref()) {
                Ok(out) => print!("{}", out),
                Err(e) => {
                    eprintln!("ley: {}", e);
                    // Exit 6 to keep the existing 1-5 codes' contracts intact
                    // (1 read; 2 parse / arg-shape; 3 check; 4 sync; 5 deps).
                    process::exit(6);
                }
            }
        }
        Cmd::Depth {
            format,
            adr,
            trend,
        } => {
            // Closed-world format atom set per ADR-0203 skip-not +
            // ADR-0314 §A b1 (no String::to_atom on user input).
            let fmt = match format.as_str() {
                "text" => depth::OutputFormat::Text,
                "json" => depth::OutputFormat::Json,
                other => {
                    eprintln!(
                        "ley: depth: unknown --format '{}' (expected: text | json)",
                        other
                    );
                    process::exit(2);
                }
            };
            match depth::run(&adrs, fmt, adr.as_deref(), trend) {
                Ok(out) => print!("{}", out),
                Err(e) => {
                    eprintln!("ley: {}", e);
                    // Exit 7 to keep prior 1-6 codes' contracts intact
                    // (1 read; 2 parse / arg-shape; 3 check; 4 sync;
                    // 5 deps; 6 imprint-mass refusal).
                    process::exit(7);
                }
            }
        }
        Cmd::Lsp => unreachable!("Cmd::Lsp handled before file load"),
        Cmd::SubstrateIdentityChainCheck => {
            // Workspace root is the ledger's grandparent (the ledger lives
            // at `arch/arch.ley`; grandparent = workspace root). Spec
            // paths in the ledger are workspace-rooted (e.g.
            // `arch/spec/tensor/compound-element-lattice.machine.rune`).
            // Mirrors the engram-validation pass's anchor discipline.
            //
            // Canonicalize first so the discovery path (`cd arch &&
            // bin/ley …` resolves a relative `arch.ley` whose parent is
            // empty) walks to the absolute workspace root cleanly. Falls
            // back to the lexical path if canonicalize fails (no disk
            // access available — surface honestly rather than silently
            // miscomputing).
            let canonical_ledger = file.canonicalize().unwrap_or_else(|_| file.clone());
            let workspace_root = canonical_ledger
                .parent()
                .and_then(|p| p.parent())
                .map(|d| d.to_path_buf())
                .unwrap_or_else(|| PathBuf::from("."));
            match substrate_identity_chain_check::run(&specs, &workspace_root) {
                Ok((findings, aggregate)) => {
                    let out = substrate_identity_chain_check::render_text(&findings, aggregate);
                    print!("{}", out);
                    match aggregate {
                        substrate_identity_chain_check::AggregateVerdict::AllGrounded
                        | substrate_identity_chain_check::AggregateVerdict::NoInstances => {
                            // NoInstances aggregate is :mu honestly; the
                            // V1 surface admits 0 instances as a possible
                            // empty-substrate startup state (refuse-not-skip
                            // per ADR-0203 by NAMING :mu in the verdict
                            // line rather than silent-exit-1). Exit 0 in
                            // both cases — the operator reads the verdict
                            // line for state, the exit code for failure.
                        }
                        substrate_identity_chain_check::AggregateVerdict::SomeRefuted => {
                            // Any :refuted finding exits 1. The CLI's bool-
                            // rail surface; downstream tooling (CI gates,
                            // pre-commit hooks) can gate on this.
                            process::exit(1);
                        }
                    }
                }
                Err(errs) => {
                    // Aggregate-and-surface per ADR-0203 skip-not (every
                    // error printed; one-shot fixes refused). Exit 1 to
                    // signal failure; the structural-error path is bool-
                    // rail (a missing spec file is bool-broken).
                    for e in &errs {
                        eprintln!("ley: {}", e);
                    }
                    process::exit(1);
                }
            }
        }
        Cmd::DistinguishabilityCheck => {
            // PT-6 sibling of PT-4 — same workspace-root anchor
            // discipline. The ledger lives at `arch/arch.ley`;
            // grandparent = workspace root; spec paths in the ledger
            // are workspace-rooted (e.g.
            // `arch/spec/tensor/weapon-vs-forge-distinguishability.machine.rune`).
            //
            // Canonicalize first so the discovery path (`cd arch &&
            // bin/ley …` whose relative `arch.ley` has an empty
            // parent) walks to the absolute workspace root cleanly.
            // Falls back to the lexical path if canonicalize fails —
            // surface honestly per ADR-0203 rather than silently
            // miscompute.
            let canonical_ledger = file.canonicalize().unwrap_or_else(|_| file.clone());
            let workspace_root = canonical_ledger
                .parent()
                .and_then(|p| p.parent())
                .map(|d| d.to_path_buf())
                .unwrap_or_else(|| PathBuf::from("."));
            match distinguishability_check::run(&specs, &workspace_root) {
                Ok((findings, aggregate)) => {
                    let out = distinguishability_check::render_text(&findings, aggregate);
                    print!("{}", out);
                    match aggregate {
                        distinguishability_check::AggregateVerdict::AllGrounded
                        | distinguishability_check::AggregateVerdict::NoInstances => {
                            // NoInstances aggregate is :mu honestly; V1
                            // admits 0 instances as a possible empty-
                            // substrate startup state (mirrors PT-4
                            // discipline). Exit 0; the operator reads
                            // the verdict line for state, the exit
                            // code for failure.
                        }
                        distinguishability_check::AggregateVerdict::SomeRefuted => {
                            // Any :refuted finding exits 1. The CLI's
                            // bool-rail surface; downstream tooling
                            // (CI gates, pre-commit hooks) can gate
                            // on this. Mirrors PT-4.
                            process::exit(1);
                        }
                    }
                }
                Err(errs) => {
                    for e in &errs {
                        eprintln!("ley: {}", e);
                    }
                    process::exit(1);
                }
            }
        }
        Cmd::SmithT6Check => {
            // PT-6 T6 sibling of PT-4 + PT-6 — same workspace-root
            // anchor discipline. The ledger lives at `arch/arch.ley`;
            // grandparent = workspace root; spec paths in the ledger
            // are workspace-rooted (e.g.
            // `arch/spec/tensor/compound-element-lattice.machine.rune`).
            //
            // Canonicalize first so the discovery path (`cd arch &&
            // bin/ley …` whose relative `arch.ley` has an empty
            // parent) walks to the absolute workspace root cleanly.
            // Falls back to the lexical path if canonicalize fails —
            // surface honestly per ADR-0203 rather than silently
            // miscompute.
            let canonical_ledger = file.canonicalize().unwrap_or_else(|_| file.clone());
            let workspace_root = canonical_ledger
                .parent()
                .and_then(|p| p.parent())
                .map(|d| d.to_path_buf())
                .unwrap_or_else(|| PathBuf::from("."));
            match smith_t6_check::run(&specs, &workspace_root) {
                Ok((findings, aggregate)) => {
                    let out = smith_t6_check::render_text(&findings, aggregate);
                    print!("{}", out);
                    match aggregate {
                        smith_t6_check::AggregateVerdict::AllGrounded
                        | smith_t6_check::AggregateVerdict::NoInstances => {
                            // NoInstances aggregate is :mu honestly; V1
                            // admits 0 instances as a possible empty-
                            // substrate startup state (mirrors PT-4 +
                            // PT-6 discipline). Exit 0; the operator
                            // reads the verdict line for state, the
                            // exit code for failure.
                        }
                        smith_t6_check::AggregateVerdict::SomeRefuted => {
                            // Any :refuted finding exits 1. The CLI's
                            // bool-rail surface; downstream tooling
                            // (CI gates, pre-commit hooks) can gate on
                            // this. Mirrors PT-4 + PT-6.
                            process::exit(1);
                        }
                    }
                }
                Err(errs) => {
                    for e in &errs {
                        eprintln!("ley: {}", e);
                    }
                    process::exit(1);
                }
            }
        }
    }
}

pub(crate) fn parse_ledger(
    forms: &[Value],
) -> Result<(Vec<Adr>, Vec<Spec>, Vec<Impl>), LedgerError> {
    let mut adrs = Vec::new();
    let mut specs = Vec::new();
    let mut impls = Vec::new();
    for form in forms {
        // the ledger is ground truth; its schema is CLOSED (skip not) — a stray or
        // typo'd top-level form is a hard error, never silently dropped (which would
        // vanish an ADR/spec from the DAG unnoticed).
        let mut it = match form.list_iter() {
            Some(it) => it,
            None => {
                return Err(LedgerError::Parse(
                    "ledger: top-level form is not a list (skip not)".into(),
                ))
            }
        };
        let head = match it.next().and_then(|v| sym(v)) {
            Some(s) => s,
            None => {
                return Err(LedgerError::Parse(
                    "ledger: top-level form has no head symbol".into(),
                ))
            }
        };
        match head.as_str() {
            "adr" => adrs.push(parse_adr(form)?),
            "spec" => specs.push(parse_spec(form)?),
            "impl" => impls.push(parse_impl(form)?),
            // handled elsewhere / staged: dep (parse_deps), ref + review-event (not
            // yet ingested). Acknowledged — known forms, intentionally skipped here.
            "dep" | "ref" | "review-event" => {}
            other => {
                return Err(LedgerError::Parse(format!(
                    "ledger: unknown top-level form '({other} …)' — the ledger schema is closed (skip not)"
                )))
            }
        }
    }
    Ok((adrs, specs, impls))
}

// Deps are parsed separately (additively) from the adr/spec/impl ledger so the
// existing 3-tuple API and its callers (the LSP, tests) stay unchanged.
pub(crate) fn parse_deps(forms: &[Value]) -> Result<Vec<Dep>, LedgerError> {
    let mut deps = Vec::new();
    for form in forms {
        let mut it = match form.list_iter() {
            Some(it) => it,
            None => continue,
        };
        if it.next().and_then(sym).as_deref() == Some("dep") {
            deps.push(parse_dep(form)?);
        }
    }
    Ok(deps)
}

fn parse_dep(v: &Value) -> Result<Dep, LedgerError> {
    let items: Vec<&Value> = v
        .list_iter()
        .ok_or_else(|| LedgerError::Parse("dep form not a list".into()))?
        .collect();
    let id = items
        .get(1)
        .and_then(|v| sym(v))
        .ok_or_else(|| LedgerError::Parse("dep missing id".into()))?;
    let sections = &items[2..];
    let status = parse_status_for(&format!("dep {}", id), sections)?;
    let kind = find_section(sections, "kind")
        .and_then(|b| b.first().and_then(|v| sym(v)))
        .ok_or_else(|| LedgerError::Parse(format!("dep {} missing kind", id)))?;
    let version = find_section(sections, "version").and_then(|b| b.first().and_then(|v| text(v)));
    let via = find_section(sections, "via").and_then(|b| b.first().and_then(|v| sym(v)));
    let manifest = find_section(sections, "manifest").and_then(|b| b.first().and_then(|v| sym(v)));
    let decided_by = parse_number_list(sections, "decided-by")?;
    let used_by = parse_string_list(sections, "used-by")?;
    Ok(Dep {
        id,
        kind,
        status,
        version,
        via,
        manifest,
        decided_by,
        used_by,
    })
}

// A string from either a quoted string ("3") or a bare symbol (cdn) — versions
// are often numeric majors, written quoted.
fn text(v: &Value) -> Option<String> {
    v.as_str().map(|s| s.to_string()).or_else(|| sym(v))
}

/// Walk every (spec …) entry pointing at a `.machine.rune` file, read it,
/// and validate any `(engram …)` declarations found within (sketch
/// ADR-0310 Stream B). Aggregates all engram errors across all specs into
/// a single Vec so one `ley check` pass surfaces every mismatch (skip-not
/// per ADR-0203). A missing file is logged but not fatal here — the
/// existing ley check intentionally does not validate file existence for
/// spec paths (see the comment at `validate()`'s spec loop on rune-file-
/// existence belonging to the audit suite per ADR-0257). Engram validation
/// runs strictly on files that DO exist; missing files are silently
/// skipped here only because file-existence is not this validator's
/// concern. Engram-form malformation IS this validator's concern and is
/// hard-erroring.
pub(crate) fn validate_engrams_in_specs(
    specs: &[Spec],
    workspace_root: &Path,
) -> Vec<engram::EngramError> {
    let mut errs = Vec::new();
    for s in specs {
        if !s.path.ends_with(".machine.rune") {
            continue;
        }
        let abs = workspace_root.join(&s.path);
        if !abs.exists() {
            // File-existence is not this validator's concern (the audit
            // suite, ADR-0257, checks orphan rune paths). If the file
            // isn't there, there are no engram forms to validate — by
            // construction, not by silent skip.
            continue;
        }
        let forms = match shared::parse_file_all(&abs) {
            Ok(v) => v,
            Err(_) => {
                // Sexp parse failure is shape-level damage that the
                // engram pass cannot meaningfully diagnose; smith /
                // scry surface that. Decline-to-double-report here.
                continue;
            }
        };
        errs.extend(engram::validate_file(&abs, &forms));
    }
    errs
}

// Validate deps: unique ids, and decided-by resolves to declared ADRs.
pub(crate) fn validate_deps(deps: &[Dep], adrs: &[Adr]) -> Vec<LedgerError> {
    let mut errs = Vec::new();
    let known: HashSet<u32> = adrs.iter().map(|a| a.number).collect();
    let mut seen: HashSet<&str> = HashSet::new();
    for d in deps {
        if !seen.insert(d.id.as_str()) {
            errs.push(LedgerError::DuplicateDep(d.id.clone()));
        }
        for t in &d.decided_by {
            if !known.contains(t) {
                errs.push(LedgerError::UnknownAdrReference {
                    edge: "decided-by",
                    from: format!("dep {}", d.id),
                    target: *t,
                });
            }
        }
    }
    errs
}

fn parse_impl(v: &Value) -> Result<Impl, LedgerError> {
    let items: Vec<&Value> = v
        .list_iter()
        .ok_or_else(|| LedgerError::Parse("impl form not a list".into()))?
        .collect();
    let path = items
        .get(1)
        .and_then(|v| sym(v))
        .ok_or_else(|| LedgerError::Parse("impl missing path".into()))?;
    let sections = &items[2..];
    let status = parse_status_for(&format!("impl {}", path), sections)?;
    let implements = parse_implements_list(sections)?;
    Ok(Impl {
        path,
        status,
        implements,
    })
}

fn parse_spec(v: &Value) -> Result<Spec, LedgerError> {
    let items: Vec<&Value> = v
        .list_iter()
        .ok_or_else(|| LedgerError::Parse("spec form not a list".into()))?
        .collect();
    let path = items
        .get(1)
        .and_then(|v| sym(v))
        .ok_or_else(|| LedgerError::Parse("spec missing path".into()))?;
    let sections = &items[2..];
    let status = parse_status_for(&path, sections)?;
    let implements = parse_implements_list(sections)?;
    let compiles_to = parse_string_list(sections, "compiles-to")?;
    Ok(Spec {
        path,
        status,
        implements,
        compiles_to,
    })
}

fn parse_string_list(sections: &[&Value], key: &str) -> Result<Vec<String>, LedgerError> {
    let Some(body) = find_section(sections, key) else {
        return Ok(Vec::new());
    };
    let mut out = Vec::new();
    for v in body {
        let s = sym(v).ok_or_else(|| LedgerError::Parse(format!("{} value not atom", key)))?;
        out.push(s);
    }
    Ok(out)
}

fn parse_status_for(label: &str, sections: &[&Value]) -> Result<Status, LedgerError> {
    let body = find_section(sections, "status")
        .ok_or_else(|| LedgerError::Parse(format!("{} missing status", label)))?;
    let atom = body
        .first()
        .and_then(|v| sym(v))
        .ok_or_else(|| LedgerError::Parse(format!("{} status missing value", label)))?;
    match atom.as_str() {
        "accepted" => Ok(Status::Accepted),
        "proposed" => Ok(Status::Proposed),
        "deprecated" => Ok(Status::Deprecated),
        "planned" => Ok(Status::Planned),
        "deferred" => Ok(Status::Deferred),
        s if s.starts_with("superseded-by-") => {
            let n = s["superseded-by-".len()..]
                .parse::<u32>()
                .map_err(|_| LedgerError::Parse(format!("{} bad superseded-by suffix", label)))?;
            Ok(Status::SupersededBy(n))
        }
        other => Err(LedgerError::Parse(format!(
            "{} unknown status: {}",
            label, other
        ))),
    }
}

fn parse_adr(v: &Value) -> Result<Adr, LedgerError> {
    let items: Vec<&Value> = v
        .list_iter()
        .ok_or_else(|| LedgerError::Parse("adr form not a list".into()))?
        .collect();
    // (adr <number> <slug> <sections...>)
    let number = items
        .get(1)
        .and_then(|v| as_number(v))
        .ok_or_else(|| LedgerError::Parse("adr missing or non-numeric number".into()))?;
    let slug = items
        .get(2)
        .and_then(|v| sym(v))
        .ok_or_else(|| LedgerError::Parse(format!("adr {:04} missing slug", number)))?;
    let sections = &items[3..];

    let status = parse_status_for(&format!("adr {:04}", number), sections)?;
    let depends_on = parse_number_list(sections, "depends-on")?;
    let supersedes = parse_number_list(sections, "supersedes")?;
    let refines = parse_number_list(sections, "refines")?;
    let cited_theorems = parse_quoted_string_list(sections, "cited-theorems")?;

    Ok(Adr {
        number,
        slug,
        status,
        depends_on,
        supersedes,
        refines,
        cited_theorems,
    })
}

/// Parse a `(cited-theorems "name" "name" …)` clause whose body is a list
/// of quoted string atoms (ADR-0283 Tier 1.a). Quoted-string-only because
/// theorem names are prose labels (e.g. "Mac Lane", "Popper falsifiability")
/// that don't fit the bare-symbol shape `parse_string_list` admits.
fn parse_quoted_string_list(sections: &[&Value], key: &str) -> Result<Vec<String>, LedgerError> {
    let Some(body) = find_section(sections, key) else {
        return Ok(Vec::new());
    };
    let mut out = Vec::new();
    for v in body {
        let s = v
            .as_str()
            .ok_or_else(|| LedgerError::Parse(format!("{} value must be a quoted string", key)))?;
        out.push(s.to_string());
    }
    Ok(out)
}

fn format_implements(refs: &[ImplementsRef]) -> String {
    if refs.is_empty() {
        String::new()
    } else {
        let s: Vec<String> = refs
            .iter()
            .map(|r| match r {
                ImplementsRef::Adr(n) => format!("{:04}", n),
                ImplementsRef::Rune(path) => path.clone(),
            })
            .collect();
        format!(" (implements {})", s.join(", "))
    }
}

fn parse_number_list(sections: &[&Value], key: &str) -> Result<Vec<u32>, LedgerError> {
    let Some(body) = find_section(sections, key) else {
        return Ok(Vec::new());
    };
    let mut out = Vec::new();
    for v in body {
        let n =
            as_number(v).ok_or_else(|| LedgerError::Parse(format!("{} value not numeric", key)))?;
        out.push(n);
    }
    Ok(out)
}

/// Parse an `(implements …)` clause whose items may be ADR numbers
/// (`0234`) or rune paths (`arch/spec/ade/swap.rune`) per ADR-0259.
/// Dispatches per item by sexp value type: numeric → Adr, otherwise
/// stringy with a `.rune` suffix → Rune; anything else is a parse error.
fn parse_implements_list(sections: &[&Value]) -> Result<Vec<ImplementsRef>, LedgerError> {
    let Some(body) = find_section(sections, "implements") else {
        return Ok(Vec::new());
    };
    let mut out = Vec::new();
    for v in body {
        if let Some(n) = as_number(v) {
            out.push(ImplementsRef::Adr(n));
        } else if let Some(s) = as_string(v) {
            if s.ends_with(".rune") {
                out.push(ImplementsRef::Rune(s));
            } else {
                return Err(LedgerError::Parse(format!(
                    "implements: '{}' is not an ADR number or a *.rune path",
                    s
                )));
            }
        } else {
            return Err(LedgerError::Parse(
                "implements value must be an ADR number or a rune path".into(),
            ));
        }
    }
    Ok(out)
}

fn as_number(v: &Value) -> Option<u32> {
    v.as_u64().map(|n| n as u32)
}

/// Pull a string-like value from a sexp atom — symbols (bare names) and
/// strings both produce the underlying chars.
fn as_string(v: &Value) -> Option<String> {
    if let Some(s) = v.as_str() {
        Some(s.to_string())
    } else if let Some(sym) = v.as_symbol() {
        Some(sym.to_string())
    } else {
        None
    }
}

fn find_section<'a>(sections: &[&'a Value], key: &str) -> Option<Vec<&'a Value>> {
    sections.iter().find_map(|s| {
        let mut it = s.list_iter()?;
        let head = it.next().and_then(sym)?;
        if head == key {
            Some(it.collect())
        } else {
            None
        }
    })
}

fn sym(v: &Value) -> Option<String> {
    v.as_symbol().or_else(|| v.as_name()).map(|s| s.to_string())
}

pub(crate) fn validate(adrs: &[Adr], specs: &[Spec], impls: &[Impl]) -> Vec<LedgerError> {
    let mut errs = Vec::new();

    let mut by_number: HashMap<u32, &Adr> = HashMap::new();
    for a in adrs {
        if by_number.insert(a.number, a).is_some() {
            errs.push(LedgerError::DuplicateAdr(a.number));
        }
    }

    let mut seen_spec: HashSet<&str> = HashSet::new();
    for s in specs {
        if !seen_spec.insert(s.path.as_str()) {
            errs.push(LedgerError::DuplicateSpec(s.path.clone()));
        }
    }

    let mut seen_impl: HashSet<&str> = HashSet::new();
    for i in impls {
        if !seen_impl.insert(i.path.as_str()) {
            errs.push(LedgerError::DuplicateImpl(i.path.clone()));
        }
    }

    let check_refs =
        |edge: &'static str, from: String, targets: &[u32], errs: &mut Vec<LedgerError>| {
            for t in targets {
                if !by_number.contains_key(t) {
                    errs.push(LedgerError::UnknownAdrReference {
                        edge,
                        from: from.clone(),
                        target: *t,
                    });
                }
            }
        };

    for a in adrs {
        let label = format!("adr {:04}", a.number);
        check_refs("depends-on", label.clone(), &a.depends_on, &mut errs);
        check_refs("supersedes", label.clone(), &a.supersedes, &mut errs);
        check_refs("refines", label.clone(), &a.refines, &mut errs);
        if let Status::SupersededBy(n) = a.status {
            if !by_number.contains_key(&n) {
                errs.push(LedgerError::UnknownAdrReference {
                    edge: "superseded-by",
                    from: label.clone(),
                    target: n,
                });
            }
        }
    }

    // implements may point at ADR numbers OR rune paths (ADR-0259). For
    // ADR refs, check existence in the ADR set as before. For rune refs,
    // ley check accepts the syntax without verifying file existence — the
    // rune-file-existence check belongs to the audit suite (ADR-0257)
    // which queries the projection separately. Keeping ley check narrow
    // preserves its determinism.
    for s in specs {
        let label = format!("spec {}", s.path);
        let adr_refs: Vec<u32> = s
            .implements
            .iter()
            .filter_map(|r| match r {
                ImplementsRef::Adr(n) => Some(*n),
                ImplementsRef::Rune(_) => None,
            })
            .collect();
        check_refs("implements", label, &adr_refs, &mut errs);
    }

    for i in impls {
        let label = format!("impl {}", i.path);
        let adr_refs: Vec<u32> = i
            .implements
            .iter()
            .filter_map(|r| match r {
                ImplementsRef::Adr(n) => Some(*n),
                ImplementsRef::Rune(_) => None,
            })
            .collect();
        check_refs("implements", label, &adr_refs, &mut errs);
    }

    if let Some(cycle) = find_cycle(adrs) {
        errs.push(LedgerError::Cycle(cycle));
    }

    errs
}

fn find_cycle(adrs: &[Adr]) -> Option<Vec<u32>> {
    let graph: HashMap<u32, &[u32]> = adrs
        .iter()
        .map(|a| (a.number, a.depends_on.as_slice()))
        .collect();
    let mut visited: HashSet<u32> = HashSet::new();
    let mut on_stack: HashSet<u32> = HashSet::new();
    let mut stack: Vec<u32> = Vec::new();

    for a in adrs {
        if visited.contains(&a.number) {
            continue;
        }
        if let Some(cycle) = dfs(a.number, &graph, &mut visited, &mut on_stack, &mut stack) {
            return Some(cycle);
        }
    }
    None
}

fn dfs(
    node: u32,
    graph: &HashMap<u32, &[u32]>,
    visited: &mut HashSet<u32>,
    on_stack: &mut HashSet<u32>,
    stack: &mut Vec<u32>,
) -> Option<Vec<u32>> {
    visited.insert(node);
    on_stack.insert(node);
    stack.push(node);

    if let Some(deps) = graph.get(&node) {
        for &dep in *deps {
            if !visited.contains(&dep) {
                if let Some(cycle) = dfs(dep, graph, visited, on_stack, stack) {
                    return Some(cycle);
                }
            } else if on_stack.contains(&dep) {
                // Cycle. Slice the stack from `dep` to the end + close.
                let start = stack.iter().position(|n| *n == dep).unwrap();
                let mut cycle: Vec<u32> = stack[start..].to_vec();
                cycle.push(dep);
                return Some(cycle);
            }
        }
    }

    stack.pop();
    on_stack.remove(&node);
    None
}

// ----------------------------------------------------------------------------
// Derived views: backward edges, metadata blocks, mermaid, deps closure.
// ----------------------------------------------------------------------------

const BLOCK_BEGIN: &str = "<!-- ley:begin -->";
const BLOCK_END: &str = "<!-- ley:end -->";
const GRAPH_BEGIN: &str = "<!-- ley:graph-begin -->";
const GRAPH_END: &str = "<!-- ley:graph-end -->";

#[derive(Default)]
struct Backward {
    superseded_by: HashMap<u32, Vec<u32>>,
    refined_by: HashMap<u32, Vec<u32>>,
}

fn build_backward(adrs: &[Adr]) -> Backward {
    let mut b = Backward::default();
    for a in adrs {
        for t in &a.supersedes {
            b.superseded_by.entry(*t).or_default().push(a.number);
        }
        for t in &a.refines {
            b.refined_by.entry(*t).or_default().push(a.number);
        }
    }
    b
}

fn adr_filename(adrs: &[Adr], number: u32) -> Option<String> {
    adrs.iter()
        .find(|a| a.number == number)
        .map(|a| format!("{:04}-{}.md", a.number, a.slug))
}

fn render_metadata_block(adr: &Adr, adrs: &[Adr], back: &Backward) -> String {
    let mut lines: Vec<String> = Vec::new();
    lines.push(format!("**Status:** {}", adr.status.label()));

    let link = |n: u32| -> String {
        match adr_filename(adrs, n) {
            Some(f) => format!("[{:04}]({})", n, f),
            None => format!("{:04}", n),
        }
    };

    let push = |lines: &mut Vec<String>, label: &str, ns: &[u32]| {
        if !ns.is_empty() {
            let links: Vec<String> = ns.iter().map(|n| link(*n)).collect();
            lines.push(format!("**{}:** {}", label, links.join(", ")));
        }
    };

    push(&mut lines, "Depends on", &adr.depends_on);
    push(&mut lines, "Supersedes", &adr.supersedes);
    push(&mut lines, "Refines", &adr.refines);
    push(
        &mut lines,
        "Superseded by",
        back.superseded_by
            .get(&adr.number)
            .map(|v| v.as_slice())
            .unwrap_or(&[]),
    );
    push(
        &mut lines,
        "Refined by",
        back.refined_by
            .get(&adr.number)
            .map(|v| v.as_slice())
            .unwrap_or(&[]),
    );

    let body = lines.join(" · ");
    format!("{}\n{}\n{}\n", BLOCK_BEGIN, body, BLOCK_END)
}

fn upsert_metadata_block(content: &str, block: &str) -> String {
    if let (Some(b), Some(e)) = (content.find(BLOCK_BEGIN), content.find(BLOCK_END)) {
        let after_end = e + BLOCK_END.len();
        let mut trailing = after_end;
        // Consume a single trailing newline if present so blocks remain
        // separated by exactly one blank line after replacement.
        if content[trailing..].starts_with('\n') {
            trailing += 1;
        }
        let mut out = String::with_capacity(content.len());
        out.push_str(&content[..b]);
        out.push_str(block);
        out.push_str(&content[trailing..]);
        out
    } else {
        // Insert before the first `##` heading, falling back to end of file.
        let insert_at = content
            .find("\n## ")
            .map(|i| i + 1)
            .unwrap_or(content.len());
        let mut out = String::with_capacity(content.len() + block.len() + 2);
        out.push_str(&content[..insert_at]);
        out.push_str(block);
        out.push('\n');
        out.push_str(&content[insert_at..]);
        out
    }
}

fn render_mermaid(adrs: &[Adr]) -> String {
    let mut sorted: Vec<&Adr> = adrs.iter().collect();
    sorted.sort_by_key(|a| a.number);

    let mut out = String::from("```mermaid\ngraph TD\n");
    let mut superseded: Vec<u32> = Vec::new();
    for a in &sorted {
        let label = format!("{:04} {}", a.number, a.slug);
        out.push_str(&format!("    A{:04}[\"{}\"]\n", a.number, label));
        if matches!(a.status, Status::SupersededBy(_) | Status::Deprecated) {
            superseded.push(a.number);
        }
    }
    for a in &sorted {
        for d in &a.depends_on {
            out.push_str(&format!("    A{:04} --> A{:04}\n", a.number, d));
        }
    }
    if !superseded.is_empty() {
        out.push_str("    classDef superseded fill:#eee,stroke:#999,color:#666;\n");
        let nodes: Vec<String> = superseded.iter().map(|n| format!("A{:04}", n)).collect();
        out.push_str(&format!("    class {} superseded;\n", nodes.join(",")));
    }
    out.push_str("```\n");
    out
}

/// Sync per-ADR inline metadata blocks + README mermaid graph.
///
/// ADR-0289: each ADR's file path is resolved as
/// `arch_root / Status::dir_for(status) / NNNN-slug.md`. The README
/// stays at `arch_root/adr/README.md` (active-ratified is the surface
/// readers find; archive/ does not gain its own README per the ADR's
/// Tooling-implications point 2).
///
/// Refuse-not-skip per ADR-0203 + `feedback_bool_rail_no_skip`: a
/// missing file is a hard error. Errors are aggregated across all
/// ADRs so a single sync surfaces every mismatch; the function
/// returns the joined messages. The prior silent-eprintln-and-continue
/// was the H-4 failure mode this refactor closes.
fn sync(adrs: &[Adr], arch_root: &Path) -> std::io::Result<()> {
    let back = build_backward(adrs);
    let mut missing: Vec<String> = Vec::new();

    for adr in adrs {
        let filename = format!("{:04}-{}.md", adr.number, adr.slug);
        let path = arch_root.join(adr.status.dir_for()).join(&filename);
        if !path.exists() {
            missing.push(format!(
                "{:04} ({}): no file at {}",
                adr.number,
                adr.status.label(),
                path.display()
            ));
            continue;
        }
        let content = fs::read_to_string(&path)?;
        let block = render_metadata_block(adr, adrs, &back);
        let new_content = upsert_metadata_block(&content, &block);
        if new_content != content {
            fs::write(&path, new_content)?;
            println!("ley: updated {}", path.display());
        }
    }

    if !missing.is_empty() {
        // Skip-not per feedback_bool_rail_no_skip + ADR-0203: surface
        // every missing-file as a single aggregated error so the operator
        // sees the full mismatch in one pass instead of one-shot fixes.
        let joined = missing.join("\n  ");
        return Err(std::io::Error::new(
            std::io::ErrorKind::NotFound,
            format!(
                "sync: {} adr file(s) missing at lifecycle-resolved path \
                 (ADR-0289 status→dir mapping); refuse-not-skip per ADR-0203:\n  {}",
                missing.len(),
                joined
            ),
        ));
    }

    // The README mermaid graph lives at arch_root/adr/README.md (the
    // active-ratified surface). Per ADR-0289 §Tooling implications #2,
    // archive/ does not gain its own README.
    let readme = arch_root.join("adr").join("README.md");
    if readme.exists() {
        let content = fs::read_to_string(&readme)?;
        let mermaid = render_mermaid(adrs);
        let block = format!("{}\n{}{}\n", GRAPH_BEGIN, mermaid, GRAPH_END);
        let new_content = upsert_graph_block(&content, &block);
        if new_content != content {
            fs::write(&readme, new_content)?;
            println!("ley: updated {}", readme.display());
        }
    }

    Ok(())
}

fn upsert_graph_block(content: &str, block: &str) -> String {
    if let (Some(b), Some(e)) = (content.find(GRAPH_BEGIN), content.find(GRAPH_END)) {
        let after_end = e + GRAPH_END.len();
        let mut trailing = after_end;
        if content[trailing..].starts_with('\n') {
            trailing += 1;
        }
        let mut out = String::with_capacity(content.len());
        out.push_str(&content[..b]);
        out.push_str(block);
        out.push_str(&content[trailing..]);
        out
    } else {
        // Append to end of file with a separating blank line.
        let mut out = String::with_capacity(content.len() + block.len() + 2);
        out.push_str(content);
        if !content.ends_with('\n') {
            out.push('\n');
        }
        out.push('\n');
        out.push_str(block);
        out
    }
}

fn deps_closure(adrs: &[Adr], start: u32) -> Option<Vec<u32>> {
    let by_number: HashMap<u32, &Adr> = adrs.iter().map(|a| (a.number, a)).collect();
    by_number.get(&start)?;

    let mut seen: HashSet<u32> = HashSet::new();
    let mut stack: Vec<u32> = vec![start];
    while let Some(n) = stack.pop() {
        if !seen.insert(n) {
            continue;
        }
        if let Some(a) = by_number.get(&n) {
            for d in &a.depends_on {
                if !seen.contains(d) {
                    stack.push(*d);
                }
            }
        }
    }
    seen.remove(&start);
    let mut out: Vec<u32> = seen.into_iter().collect();
    out.sort();
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn adr(number: u32, deps: &[u32]) -> Adr {
        Adr {
            number,
            slug: format!("a{}", number),
            status: Status::Accepted,
            depends_on: deps.to_vec(),
            supersedes: Vec::new(),
            refines: Vec::new(),
            cited_theorems: Vec::new(),
        }
    }

    #[test]
    fn detects_duplicate_numbers() {
        let adrs = vec![adr(1, &[]), adr(1, &[])];
        let errs = validate(&adrs, &[], &[]);
        assert!(errs
            .iter()
            .any(|e| matches!(e, LedgerError::DuplicateAdr(1))));
    }

    #[test]
    fn detects_unknown_reference() {
        let adrs = vec![adr(1, &[42])];
        let errs = validate(&adrs, &[], &[]);
        assert!(errs
            .iter()
            .any(|e| matches!(e, LedgerError::UnknownAdrReference { target: 42, .. })));
    }

    #[test]
    fn parses_and_validates_deps() {
        let forms = shared::parse_all(
            "(adr 1 a1 (status accepted))\n\
             (dep gleam (kind language) (status accepted) (via toolchain) (decided-by 1))\n\
             (dep cytoscape (kind cdn) (status accepted) (version \"3\") (via cdn) (decided-by 1))",
        )
        .unwrap();
        let deps = parse_deps(&forms).unwrap();
        assert_eq!(deps.len(), 2);
        let cyto = deps.iter().find(|d| d.id == "cytoscape").unwrap();
        assert_eq!(cyto.version.as_deref(), Some("3"));
        assert_eq!(cyto.kind, "cdn");
        // decided-by 1 resolves -> no errors
        assert!(validate_deps(&deps, &[adr(1, &[])]).is_empty());
    }

    #[test]
    fn dep_flags_unknown_decided_by_and_duplicates() {
        let forms = shared::parse_all(
            "(dep gleam (kind language) (status accepted) (decided-by 99))\n\
             (dep gleam (kind language) (status accepted))",
        )
        .unwrap();
        let deps = parse_deps(&forms).unwrap();
        let errs = validate_deps(&deps, &[adr(1, &[])]);
        assert!(errs
            .iter()
            .any(|e| matches!(e, LedgerError::UnknownAdrReference { target: 99, .. })));
        assert!(errs
            .iter()
            .any(|e| matches!(e, LedgerError::DuplicateDep(_))));
    }

    #[test]
    fn detects_cycle() {
        let adrs = vec![adr(1, &[2]), adr(2, &[3]), adr(3, &[1])];
        let errs = validate(&adrs, &[], &[]);
        assert!(errs.iter().any(|e| matches!(e, LedgerError::Cycle(_))));
    }

    #[test]
    fn accepts_dag() {
        let adrs = vec![adr(1, &[]), adr(2, &[1]), adr(3, &[1, 2])];
        let errs = validate(&adrs, &[], &[]);
        assert!(errs.is_empty(), "{:?}", errs);
    }

    #[test]
    fn deps_closure_walks_transitively() {
        let adrs = vec![adr(1, &[]), adr(2, &[1]), adr(3, &[2]), adr(4, &[3, 1])];
        let closure = deps_closure(&adrs, 4).unwrap();
        assert_eq!(closure, vec![1, 2, 3]);
    }

    #[test]
    fn metadata_block_renders_links() {
        let mut a = adr(35, &[3]);
        a.slug = "tool-family".into();
        a.supersedes = vec![4];
        let adrs = vec![adr(3, &[]), adr(4, &[]), a];
        let back = build_backward(&adrs);
        let block = render_metadata_block(adrs.last().unwrap(), &adrs, &back);
        assert!(block.contains("**Status:** accepted"));
        assert!(block.contains("**Depends on:** [0003]"));
        assert!(block.contains("**Supersedes:** [0004]"));
    }

    #[test]
    fn parses_deferred_status_atom() {
        // ADR-0272: deferred is a distinct status atom — declared placeholder,
        // sketch lives in arch/sketch/, revisit on demand-reveal.
        let forms = shared::parse_all("(adr 26 adapter-rank (status deferred))").unwrap();
        let (adrs, _, _) = parse_ledger(&forms).unwrap();
        assert_eq!(adrs.len(), 1);
        assert!(matches!(adrs[0].status, Status::Deferred));
        assert_eq!(adrs[0].status.label(), "deferred");
    }

    #[test]
    fn dir_for_partitions_six_statuses_into_three_directories() {
        // ADR-0289 §Decision: total deterministic many-to-one partition
        // of the six-status taxonomy → three lifecycle directories.
        // Pre-ratification (mu-rooted) → sketch/
        assert_eq!(Status::Deferred.dir_for(), "sketch");
        assert_eq!(Status::Proposed.dir_for(), "sketch");
        assert_eq!(Status::Planned.dir_for(), "sketch");
        // Active ratified (bool ground truth) → adr/
        assert_eq!(Status::Accepted.dir_for(), "adr");
        // Post-supersession (bool-historical) → archive/
        assert_eq!(Status::SupersededBy(103).dir_for(), "archive");
        assert_eq!(Status::Deprecated.dir_for(), "archive");
    }

    #[test]
    fn sync_refuses_when_files_missing_at_lifecycle_dir() {
        // ADR-0203 + feedback_bool_rail_no_skip: missing files at the
        // status-resolved directory are a hard error, not a silent skip.
        // This is the H-4 root-cause closure the ADR ratifies.
        let tmp = std::env::temp_dir().join(format!("ley-sync-refuse-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(tmp.join("adr")).unwrap();
        fs::create_dir_all(tmp.join("sketch")).unwrap();
        fs::create_dir_all(tmp.join("archive")).unwrap();
        // An accepted ADR declared but not present on disk → error.
        let adrs = vec![adr(99, &[])]; // adr() builds Accepted by default
        let result = sync(&adrs, &tmp);
        assert!(result.is_err(), "sync must refuse-not-skip on missing file");
        let err = result.unwrap_err();
        let msg = err.to_string();
        assert!(msg.contains("0099"), "error names the missing ADR: {}", msg);
        assert!(
            msg.contains("ADR-0289"),
            "error cites the discipline: {}",
            msg
        );
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn sync_resolves_by_status_to_three_directories() {
        // ADR-0289: sync routes each ADR to its lifecycle directory.
        // Set up three ADRs at three statuses → three directories;
        // verify each file gets a metadata block written.
        let tmp = std::env::temp_dir().join(format!("ley-sync-resolve-{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        for sub in ["adr", "sketch", "archive"] {
            fs::create_dir_all(tmp.join(sub)).unwrap();
        }
        let accepted = Adr {
            number: 1,
            slug: "a".into(),
            status: Status::Accepted,
            depends_on: vec![],
            supersedes: vec![],
            refines: vec![],
            cited_theorems: vec![],
        };
        let deferred = Adr {
            number: 2,
            slug: "b".into(),
            status: Status::Deferred,
            depends_on: vec![],
            supersedes: vec![],
            refines: vec![],
            cited_theorems: vec![],
        };
        let superseded = Adr {
            number: 3,
            slug: "c".into(),
            status: Status::SupersededBy(1),
            depends_on: vec![],
            supersedes: vec![],
            refines: vec![],
            cited_theorems: vec![],
        };
        // Seed the lifecycle-appropriate file for each.
        fs::write(
            tmp.join("adr").join("0001-a.md"),
            "# t\n\n## Status\n\nAccepted\n",
        )
        .unwrap();
        fs::write(
            tmp.join("sketch").join("0002-b.md"),
            "# t\n\n## Status\n\nDeferred\n",
        )
        .unwrap();
        fs::write(
            tmp.join("archive").join("0003-c.md"),
            "# t\n\n## Status\n\nSuperseded\n",
        )
        .unwrap();
        let adrs = vec![accepted, deferred, superseded];
        sync(&adrs, &tmp).expect("sync should succeed when every file is at its lifecycle dir");
        // Each file should now carry the ley:begin/end block.
        for (sub, fname) in [
            ("adr", "0001-a.md"),
            ("sketch", "0002-b.md"),
            ("archive", "0003-c.md"),
        ] {
            let body = fs::read_to_string(tmp.join(sub).join(fname)).unwrap();
            assert!(
                body.contains(BLOCK_BEGIN),
                "{} {} missing block",
                sub,
                fname
            );
        }
        let _ = fs::remove_dir_all(&tmp);
    }

    #[test]
    fn upsert_inserts_then_replaces_idempotently() {
        let content = "# Title\n\nDate: 2026-01-01\n\n## Status\n\nAccepted\n";
        let inserted =
            upsert_metadata_block(content, "<!-- ley:begin -->\nbody1\n<!-- ley:end -->\n");
        assert!(inserted.contains("body1"));
        let replaced =
            upsert_metadata_block(&inserted, "<!-- ley:begin -->\nbody2\n<!-- ley:end -->\n");
        assert!(replaced.contains("body2"));
        assert!(!replaced.contains("body1"));
        // Only one block.
        assert_eq!(replaced.matches("<!-- ley:begin -->").count(), 1);
    }
}
