//! smith — schema compiler driver + LSP server.
//!
//! Clap subcommand surface plus codegen targets (Rust, Erlang,
//! Gleam, NIF). The typed IR (sexp emitted by `scry`) is the
//! contract at the smith boundary; scry is invoked as a subprocess.

use clap::{Parser, Subcommand, ValueEnum};
use std::path::PathBuf;
use std::process::{self, Stdio};

mod codegen_d2;
mod codegen_elixir;
mod codegen_erlang;
mod codegen_gleam;
mod codegen_markdown;
mod codegen_mermaid;
mod codegen_nif;
mod codegen_nl;
mod codegen_plantuml;
mod codegen_rust;
mod codegen_typescript;
mod fmt;
mod lifecycle;
mod lsp;
mod semantic_compatibility;

#[cfg(test)]
mod semantic_baseline;

#[derive(Parser, Debug)]
#[command(
    name = "smith",
    about = "Schema compiler driver + LSP server (ADR-0035, refined by ADR-0037)"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand, Debug)]
enum Command {
    /// Parse a sexp file and re-emit it (debug aid).
    Parse {
        /// Path to a sexp file.
        file: PathBuf,
    },
    /// Generate code for a target from typed IR.
    Codegen {
        #[command(subcommand)]
        target: Target,
    },
    /// Compile a .rune source end-to-end: run scry, then codegen.
    Compile {
        /// Path to the .rune source.
        file: PathBuf,
        /// Codegen target.
        #[arg(long, value_enum)]
        target: TargetKind,
        /// Override path to the scry binary. Resolution precedence
        /// (ADR-0041): this flag → $SMITH_SCRY → `scry` on $PATH.
        #[arg(long, env = "SMITH_SCRY")]
        scry: Option<PathBuf>,
    },
    /// Inspect which authored semantics an executable target currently
    /// preserves or cannot enforce. This is read-only and does not emit code.
    Compatibility {
        /// Path to the .rune source.
        file: PathBuf,
        /// Executable codegen target to assess.
        #[arg(long, value_enum)]
        target: TargetKind,
        /// Override path to the scry binary.
        #[arg(long, env = "SMITH_SCRY")]
        scry: Option<PathBuf>,
    },
    /// Craft every order in the order book (workspace.smith): apply the
    /// rune-functor per declared material and write the output (ADR-0216/0218).
    /// The declarative replacement for forge driving `smith compile` per output —
    /// smith owns codegen; forge stocks the materials and stays out of the wiring.
    Build {
        /// Path to the order book. Default: workspace.smith in the current dir.
        #[arg(long)]
        manifest: Option<PathBuf>,
        /// Override path to the scry binary (see Compile).
        #[arg(long, env = "SMITH_SCRY")]
        scry: Option<PathBuf>,
    },
    /// Round-trip a .rune through a presentation target and back, verifying
    /// semantic fidelity (ADR-0183 §5). The presentation targets (markdown /
    /// mermaid / plantuml / d2 / nl) embed the authoritative rune in an
    /// `@rune:source` block; this projects, recovers, and compares. Exits 0 on
    /// a semantic match (presentation loss is allowed), 1 on drift.
    Roundtrip {
        /// Path to the .rune source.
        file: PathBuf,
        /// Presentation target to project through.
        #[arg(long, value_enum)]
        target: TargetKind,
        /// Override path to the scry binary (see Compile).
        #[arg(long, env = "SMITH_SCRY")]
        scry: Option<PathBuf>,
    },
    /// Read a .rune as its domain language (ADR-0153): verbs (events),
    /// conditions (guards), authority (gates), goals (states).
    Language {
        /// Path to the .rune source.
        file: PathBuf,
        /// Override path to the scry binary (see Compile).
        #[arg(long, env = "SMITH_SCRY")]
        scry: Option<PathBuf>,
    },
    /// Reconstruct a .rune from a generated target's @rune:context region
    /// plus the source rune's FSM — the lens `put` (ADR-0150). Prints the rune.
    Put {
        /// The generated target file carrying the @rune:context comment region.
        target: PathBuf,
        /// The source .rune the target was projected from (supplies the FSM).
        source: PathBuf,
        /// Override path to the scry binary (see Compile).
        #[arg(long, env = "SMITH_SCRY")]
        scry: Option<PathBuf>,
    },
    /// Format a .rune source canonically (Lisp/Scheme idiom, width-based). The
    /// same layout the LSP formatting handler uses. Rewrites in place unless
    /// --check (exit 1 if it would change) or --stdout (print, don't write).
    Fmt {
        /// Path to the .rune source.
        file: PathBuf,
        /// Verify formatting without writing; exit 1 if it would change.
        #[arg(long)]
        check: bool,
        /// Print the formatted source to stdout instead of writing in place.
        #[arg(long)]
        stdout: bool,
    },
    /// Run the LSP server (JSON-RPC over stdio).
    Lsp {
        /// Override path to the scry binary. Resolution precedence
        /// (ADR-0041): this flag → $SMITH_SCRY → `scry` on $PATH.
        #[arg(long, env = "SMITH_SCRY")]
        scry: Option<PathBuf>,
    },
}

#[derive(Copy, Clone, Debug, PartialEq, Eq, ValueEnum)]
enum TargetKind {
    Rust,
    Erlang,
    Gleam,
    Nif,
    Elixir,
    Typescript,
    Markdown,
    Mermaid,
    Plantuml,
    D2,
    Nl,
}

impl TargetKind {
    fn render(self) -> fn(&shared::ir::Actor) -> String {
        match self {
            TargetKind::Rust => codegen_rust::render,
            TargetKind::Erlang => codegen_erlang::render,
            TargetKind::Gleam => codegen_gleam::render,
            TargetKind::Nif => codegen_nif::render,
            TargetKind::Elixir => codegen_elixir::render,
            TargetKind::Typescript => codegen_typescript::render,
            TargetKind::Markdown => codegen_markdown::render,
            TargetKind::Mermaid => codegen_mermaid::render,
            TargetKind::Plantuml => codegen_plantuml::render,
            TargetKind::D2 => codegen_d2::render,
            TargetKind::Nl => codegen_nl::render,
        }
    }

    /// Map an order-book material name to its target. `None` = unstocked
    /// (smith build screams rather than silently skipping — ADR-0203/0218).
    fn from_material(name: &str) -> Option<TargetKind> {
        Some(match name {
            "rust" => TargetKind::Rust,
            "erlang" => TargetKind::Erlang,
            "gleam" => TargetKind::Gleam,
            "nif" => TargetKind::Nif,
            "elixir" => TargetKind::Elixir,
            "typescript" => TargetKind::Typescript,
            "markdown" => TargetKind::Markdown,
            "mermaid" => TargetKind::Mermaid,
            "plantuml" => TargetKind::Plantuml,
            "d2" => TargetKind::D2,
            "nl" => TargetKind::Nl,
            _ => return None,
        })
    }
}

#[derive(Subcommand, Debug)]
enum Target {
    /// Emit a Rust state enum + transition function.
    Rust {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit an Erlang transition-table module.
    Erlang {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit a Gleam typed-boundary module.
    Gleam {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit the FSM portion of a Rust NIF crate (rustler::NifUnitEnum
    /// derives, INITIAL, transition fn). NIF wrapping stays handwritten.
    Nif {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit an Elixir FSM module (`<Actor>.Fsm`: state/event types, step/2).
    Elixir {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit a TypeScript FSM module (string-union types, INITIAL, step).
    Typescript {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit a Markdown doc (rosetta + transition table + embedded source).
    Markdown {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit a Mermaid stateDiagram-v2.
    Mermaid {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit a PlantUML state machine.
    Plantuml {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit a D2 state graph.
    D2 {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
    /// Emit a Montague-lawful natural-language projection.
    Nl {
        /// Path to a typed-IR sexp file (output of `scry`).
        file: PathBuf,
    },
}

fn main() {
    let cli = Cli::parse();
    match cli.command {
        Command::Parse { file } => cmd_parse(&file),
        Command::Codegen { target } => match target {
            Target::Rust { file } => cmd_codegen(&file, TargetKind::Rust),
            Target::Erlang { file } => cmd_codegen(&file, TargetKind::Erlang),
            Target::Gleam { file } => cmd_codegen(&file, TargetKind::Gleam),
            Target::Nif { file } => cmd_codegen(&file, TargetKind::Nif),
            Target::Elixir { file } => cmd_codegen(&file, TargetKind::Elixir),
            Target::Typescript { file } => cmd_codegen(&file, TargetKind::Typescript),
            Target::Markdown { file } => cmd_codegen(&file, TargetKind::Markdown),
            Target::Mermaid { file } => cmd_codegen(&file, TargetKind::Mermaid),
            Target::Plantuml { file } => cmd_codegen(&file, TargetKind::Plantuml),
            Target::D2 { file } => cmd_codegen(&file, TargetKind::D2),
            Target::Nl { file } => cmd_codegen(&file, TargetKind::Nl),
        },
        Command::Compile {
            file,
            target,
            scry,
        } => {
            let scry = resolve_scry(scry);
            cmd_compile(&file, &scry, target);
        }
        Command::Compatibility { file, target, scry } => {
            let scry = resolve_scry(scry);
            cmd_compatibility(&file, &scry, target);
        }
        Command::Build { manifest, scry } => {
            let scry = resolve_scry(scry);
            cmd_build(manifest, &scry);
        }
        Command::Roundtrip {
            file,
            target,
            scry,
        } => {
            let scry = resolve_scry(scry);
            cmd_roundtrip(&file, &scry, target);
        }
        Command::Language { file, scry } => {
            let scry = resolve_scry(scry);
            cmd_language(&file, &scry);
        }
        Command::Put {
            target,
            source,
            scry,
        } => {
            let scry = resolve_scry(scry);
            cmd_put(&target, &source, &scry);
        }
        Command::Fmt { file, check, stdout } => cmd_fmt(&file, check, stdout),
        Command::Lsp { scry } => {
            let scry = resolve_scry(scry);
            lsp::run(scry);
        }
    }
}

/// Format a .rune canonically (fmt::format_source). Default: rewrite in place.
/// --check: exit 1 if it would change. --stdout: print, don't write.
fn cmd_fmt(file: &PathBuf, check: bool, stdout: bool) {
    let src = match std::fs::read_to_string(file) {
        Ok(s) => s,
        Err(e) => {
            eprintln!("smith fmt: cannot read {}: {e}", file.display());
            process::exit(1);
        }
    };
    let formatted = match fmt::format_source(&src) {
        Ok(s) => s,
        Err(e) => {
            eprintln!("smith fmt: {}: {e}", file.display());
            process::exit(1);
        }
    };
    if check {
        if src != formatted {
            eprintln!("smith fmt: {} is not formatted", file.display());
            process::exit(1);
        }
    } else if stdout {
        print!("{formatted}");
    } else if src != formatted {
        if let Err(e) = std::fs::write(file, &formatted) {
            eprintln!("smith fmt: cannot write {}: {e}", file.display());
            process::exit(1);
        }
        eprintln!("smith fmt: formatted {}", file.display());
    }
}

/// Resolve the scry binary. Precedence (ADR-0041):
///   1. `--scry <path>` flag or $SMITH_SCRY env (already merged by clap)
///   2. `scry` on $PATH
/// Exits non-zero with a clear message if neither resolves.
fn resolve_scry(explicit: Option<PathBuf>) -> PathBuf {
    if let Some(p) = explicit {
        return p;
    }
    match shared::discovery::find_on_path("scry") {
        Some(p) => p,
        None => {
            eprintln!("smith: scry binary not found");
            eprintln!("  resolve via --scry <path>, $SMITH_SCRY, or by putting `scry` on $PATH.");
            process::exit(127);
        }
    }
}

fn cmd_parse(file: &PathBuf) {
    match shared::parse_file(file) {
        Ok(value) => println!("{}", shared::pretty(&value)),
        Err(e) => {
            eprintln!("smith: failed to parse {}: {}", file.display(), e);
            process::exit(1);
        }
    }
}

/// Run scry on a .rune source and parse its typed IR into an Actor.
/// Exits the process (with scry's code) on any failure.
/// Decode OCaml/sexplib `\ddd` (three-decimal-digit) byte escapes that scry
/// emits for non-ASCII (e.g. an em-dash → `\226\128\148`) back into raw UTF-8,
/// which smith's `lexpr` parser reads. Only `\` + exactly three ASCII digits is
/// decoded; every other escape (`\\`, `\n`, `\"`, …) passes through untouched for
/// `lexpr`. The scry↔smith IR contract over Unicode.
fn decode_ocaml_byte_escapes(s: &str) -> String {
    let b = s.as_bytes();
    let mut out: Vec<u8> = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'\\'
            && i + 3 < b.len()
            && b[i + 1].is_ascii_digit()
            && b[i + 2].is_ascii_digit()
            && b[i + 3].is_ascii_digit()
        {
            let n = (b[i + 1] - b'0') as u16 * 100
                + (b[i + 2] - b'0') as u16 * 10
                + (b[i + 3] - b'0') as u16;
            if n <= 255 {
                out.push(n as u8);
                i += 4;
                continue;
            }
        }
        out.push(b[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn scry_value_from_rune(file: &PathBuf, scry: &PathBuf) -> shared::Value {
    let output = match std::process::Command::new(scry)
        .arg(file)
        .stderr(Stdio::inherit())
        .output()
    {
        Ok(o) => o,
        Err(e) => {
            eprintln!("smith: failed to spawn scry at {}: {}", scry.display(), e);
            process::exit(127);
        }
    };
    if !output.status.success() {
        process::exit(output.status.code().unwrap_or(1));
    }
    let ir_text = decode_ocaml_byte_escapes(&String::from_utf8_lossy(&output.stdout));
    let value = match shared::parse(&ir_text) {
        Ok(v) => v,
        Err(e) => {
            eprintln!("smith: scry emitted unparseable IR: {}", e);
            process::exit(2);
        }
    };
    value
}

fn actor_from_rune(file: &PathBuf, scry: &PathBuf) -> shared::ir::Actor {
    match shared::ir::parse_actor(&scry_value_from_rune(file, scry)) {
        Ok(a) => a,
        Err(e) => {
            eprintln!("smith: scry IR malformed: {}", e);
            process::exit(2);
        }
    }
}

fn cmd_compile(file: &PathBuf, scry: &PathBuf, target: TargetKind) {
    let actor = actor_from_rune(file, scry);
    enforce_semantic_compatibility(&actor, target, "compile");
    print!("{}", target.render()(&actor));
}

fn executable_target(target: TargetKind) -> bool {
    matches!(
        target,
        TargetKind::Rust
            | TargetKind::Erlang
            | TargetKind::Gleam
            | TargetKind::Nif
            | TargetKind::Elixir
            | TargetKind::Typescript
    )
}

fn compatibility_report(
    actor: &shared::ir::Actor,
    target: TargetKind,
) -> semantic_compatibility::Report {
    semantic_compatibility::analyze(actor, target == TargetKind::Gleam)
}

fn enforce_semantic_compatibility(actor: &shared::ir::Actor, target: TargetKind, operation: &str) {
    if !executable_target(target) {
        return;
    }
    let report = compatibility_report(actor, target);
    if report.unsupported.is_empty() {
        return;
    }
    eprintln!(
        "smith {operation}: executable target {} refused for {} — unsupported semantics: {}",
        format!("{target:?}").to_lowercase(),
        actor.name,
        report.unsupported.join(", ")
    );
    eprintln!(
        "next: run `smith compatibility <source.rune> --target {} --scry <scry>` for versioned decision evidence; implement and qualify the missing semantics rather than removing source obligations",
        format!("{target:?}").to_lowercase()
    );
    process::exit(3);
}

fn cmd_compatibility(file: &PathBuf, scry: &PathBuf, target: TargetKind) {
    if matches!(
        target,
        TargetKind::Markdown
            | TargetKind::Mermaid
            | TargetKind::Plantuml
            | TargetKind::D2
            | TargetKind::Nl
    ) {
        eprintln!(
            "smith compatibility: {:?} is a presentation target, not an executable transition authority",
            target
        );
        process::exit(1);
    }

    let actor = actor_from_rune(file, scry);
    let report = compatibility_report(&actor, target);
    println!(
        "{}",
        serde_json::to_string_pretty(&serde_json::json!({
            "version": 1,
            "source": file.display().to_string(),
            "actor": actor.name,
            "target": format!("{target:?}").to_lowercase(),
            "status": if report.unsupported.is_empty() { "complete" } else { "incomplete" },
            "preserved": report.preserved,
            "unsupported": report.unsupported,
            "boundary": "read-only compatibility evidence; not code generation, authority, or runtime qualification"
        }))
        .expect("smith compatibility JSON serialization")
    );
}

/// One craft order: a rune (blueprint) and the materials it is projected into.
/// The rune is material-blind (ADR-0218); the materials are direction, declared
/// here in the order book.
struct Order {
    rune: PathBuf,
    outputs: Vec<(String, PathBuf)>,
}

/// `smith build` — craft the whole order book (workspace.smith): scry each rune
/// once, then apply the functor for each declared material and write the output
/// (ADR-0216/0218). Equivalent to forge's old per-output `smith compile … >
/// file`, byte for byte; the difference is smith owns the wiring and forge just
/// stocks the materials. An unstocked material is skip-not — it screams (0203).
fn cmd_build(manifest: Option<PathBuf>, scry: &PathBuf) {
    let manifest_path = match manifest {
        Some(p) => p,
        None => match shared::discovery::find_in_cwd("workspace.smith") {
            Some(p) => p,
            None => {
                eprintln!(
                    "smith build: no --manifest given and no workspace.smith in the current directory"
                );
                process::exit(1);
            }
        },
    };
    let root = manifest_path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .map(|p| p.to_path_buf())
        .unwrap_or_else(|| PathBuf::from("."));

    let value = match shared::parse_file(&manifest_path) {
        Ok(v) => v,
        Err(e) => {
            eprintln!("smith build: read {}: {}", manifest_path.display(), e);
            process::exit(1);
        }
    };
    let orders = match parse_order_book(&value) {
        Ok(o) => o,
        Err(e) => {
            eprintln!("smith build: parse {}: {}", manifest_path.display(), e);
            process::exit(1);
        }
    };

    // Validate the complete material set before writing any output. A semantic
    // refusal or unknown material therefore leaves no partial generated set.
    for order in &orders {
        let actor = actor_from_rune(&root.join(&order.rune), scry);
        for (material, _) in &order.outputs {
            let target = match TargetKind::from_material(material) {
                Some(target) => target,
                None => {
                    eprintln!(
                        "smith build: unstocked material '{}' for {} — forge must stock it (skip-not, ADR-0203/0218)",
                        material,
                        order.rune.display()
                    );
                    process::exit(2);
                }
            };
            enforce_semantic_compatibility(&actor, target, "build");
        }
    }

    println!("==> smith build ({} crafts from {})", orders.len(), manifest_path.display());
    for order in &orders {
        // scry the rune once; render each material from the one Actor.
        let actor = actor_from_rune(&root.join(&order.rune), scry);
        for (material, out) in &order.outputs {
            let render = match TargetKind::from_material(material) {
                Some(t) => t.render(),
                None => {
                    eprintln!(
                        "smith build: unstocked material '{}' for {} — forge must stock it (skip-not, ADR-0203/0218)",
                        material,
                        order.rune.display()
                    );
                    process::exit(2);
                }
            };
            let text = render(&actor);
            let dest = root.join(out);
            if let Some(parent) = dest.parent() {
                if let Err(e) = std::fs::create_dir_all(parent) {
                    eprintln!("smith build: create {}: {}", parent.display(), e);
                    process::exit(1);
                }
            }
            if let Err(e) = std::fs::write(&dest, &text) {
                eprintln!("smith build: write {}: {}", dest.display(), e);
                process::exit(1);
            }
            println!("    {} -> {} ({})", order.rune.display(), out.display(), material);
        }
    }
}

/// Parse the order book: `(smith <name> (craft <rune> (<material> <path>)…)…)`.
fn parse_order_book(v: &shared::Value) -> Result<Vec<Order>, String> {
    let mut iter = v.list_iter().ok_or("top-level must be a list")?;
    let head = iter.next().and_then(ob_sym).ok_or("missing head")?;
    if head != "smith" {
        return Err(format!("expected (smith …), got ({} …)", head));
    }
    let _name = iter.next().and_then(ob_sym).ok_or("order book missing name")?;
    let mut orders = Vec::new();
    for form in iter {
        let items: Vec<&shared::Value> = form
            .list_iter()
            .ok_or("each order must be a list")?
            .collect();
        let h = items.first().and_then(|x| ob_sym(x)).ok_or("order head")?;
        if h != "craft" {
            return Err(format!("unrecognized order head '{}' (expected craft)", h));
        }
        let rune = items
            .get(1)
            .and_then(|x| ob_string(x))
            .ok_or("craft missing rune path")?;
        let mut outputs = Vec::new();
        for o in &items[2..] {
            let pair: Vec<&shared::Value> = o
                .list_iter()
                .ok_or("output must be a list (material path)")?
                .collect();
            if pair.len() != 2 {
                return Err(format!("output of {} expects (material path)", rune));
            }
            let material = ob_sym(pair[0]).ok_or("output material")?;
            let path = ob_string(pair[1]).ok_or("output path")?;
            outputs.push((material, PathBuf::from(path)));
        }
        if outputs.is_empty() {
            return Err(format!("craft {} declares no outputs", rune));
        }
        orders.push(Order {
            rune: PathBuf::from(rune),
            outputs,
        });
    }
    Ok(orders)
}

fn ob_sym(v: &shared::Value) -> Option<String> {
    v.as_symbol().or_else(|| v.as_name()).map(|s| s.to_string())
}

fn ob_string(v: &shared::Value) -> Option<String> {
    if let Some(s) = v.as_str() {
        Some(s.to_string())
    } else {
        ob_sym(v)
    }
}

/// Project a rune through a presentation target, recover it from the embedded
/// `@rune:source` block, and assert semantic equality (ADR-0183 §5). The body
/// (table / diagram / prose) may differ; the recovered FSM must not.
fn cmd_roundtrip(file: &PathBuf, scry: &PathBuf, target: TargetKind) {
    let value = scry_value_from_rune(file, scry);
    if let Some(name) = grounding_name(&value) {
        roundtrip_grounding(file, target, &value, &name);
        return;
    }
    let actor = match shared::ir::parse_actor(&value) {
        Ok(actor) => actor,
        Err(e) => {
            eprintln!("smith: scry IR malformed: {}", e);
            process::exit(2);
        }
    };
    let projected = target.render()(&actor);
    // A node-derived projection embeds the original node source — one of the
    // honest constructors `(machine …)`/`(state …)`/`(gate …)` (ADR-0191), not
    // an actor — so recover it by *re-scrying* the embedded source (which lowers
    // the node back to this same actor), rather than parsing it as an actor.
    // Actor projections still recover via the lens reparse below.
    if let Some(src) = shared::ir::extract_source(&projected) {
        let s = src.trim_start();
        if s.starts_with("(machine") || s.starts_with("(state") || s.starts_with("(gate") {
            let tmp = std::env::temp_dir().join("smith-roundtrip.rune");
            if std::fs::write(&tmp, &src).is_err() {
                eprintln!("roundtrip FAILED: {} via {:?} — could not stage the embedded node", actor.name, target);
                process::exit(1);
            }
            let recovered = actor_from_rune(&tmp, scry); // re-scry: node → this actor
            if recovered == actor {
                println!("roundtrip ok: {} via {:?} — node source re-scrys to the same actor (lossless; presentation only is lossy)", actor.name, target);
            } else {
                eprintln!("roundtrip DRIFT: {} via {:?} — re-scried node differs", actor.name, target);
                process::exit(1);
            }
            return;
        }
    }
    match shared::ir::reparse_source(&projected) {
        Ok(recovered) if recovered == actor => {
            println!("roundtrip ok: {} via {:?} — semantics preserved (presentation only is lossy)", actor.name, target);
        }
        Ok(recovered) => {
            eprintln!("roundtrip DRIFT: {} via {:?} — recovered FSM differs", actor.name, target);
            eprintln!("  source:    {:?}", actor);
            eprintln!("  recovered: {:?}", recovered);
            process::exit(1);
        }
        Err(e) => {
            eprintln!(
                "roundtrip FAILED: {} via {:?} — no recoverable @rune:source ({}). \
                 Only presentation targets (markdown/mermaid/plantuml/d2/nl) carry it.",
                actor.name, target, e
            );
            process::exit(1);
        }
    }
}

fn grounding_name(value: &shared::Value) -> Option<String> {
    let mut items = value.list_iter()?;
    if items.next().and_then(ob_sym).as_deref() != Some("grounding") {
        return None;
    }
    items.next().and_then(ob_sym)
}

fn roundtrip_grounding(file: &PathBuf, target: TargetKind, canonical: &shared::Value, name: &str) {
    if target != TargetKind::Markdown {
        eprintln!(
            "smith: grounding roundtrip supports Markdown only; {:?} requires actor/FSM semantics",
            target
        );
        process::exit(2);
    }

    let source = match std::fs::read_to_string(file) {
        Ok(source) => source,
        Err(e) => {
            eprintln!("smith: failed to read {}: {}", file.display(), e);
            process::exit(1);
        }
    };
    let projected = grounding_markdown(name, &source);
    let recovered_source = match shared::ir::extract_source(&projected) {
        Some(source) => source,
        None => {
            eprintln!(
                "roundtrip FAILED: {} via Markdown — no recoverable @rune:source",
                name
            );
            process::exit(1);
        }
    };
    let recovered = match shared::parse(&recovered_source) {
        Ok(value) => value,
        Err(e) => {
            eprintln!(
                "roundtrip FAILED: {} via Markdown — recovered grounding is malformed: {}",
                name, e
            );
            process::exit(1);
        }
    };

    if &recovered == canonical {
        println!(
            "roundtrip ok: {} via Markdown — grounding source recovers to the same Scry value (lossless; presentation only is lossy)",
            name
        );
    } else {
        eprintln!(
            "roundtrip DRIFT: {} via Markdown — recovered grounding differs from Scry's canonical value",
            name
        );
        process::exit(1);
    }
}

fn grounding_markdown(name: &str, source: &str) -> String {
    format!(
        "# {name}\n\n> _Projected by smith from `{name}.grounding.rune`. The rune is authoritative; this is a presentation (ADR-0183)._\n\n## Source\n\n```rune\n@rune:source — the authoritative rune this projects; presentation above is lossy (format only), this is not (ADR-0150/0183).\n{}\n@rune:end-source\n```\n",
        source.trim_end()
    )
}

fn cmd_put(target: &PathBuf, source: &PathBuf, scry: &PathBuf) {
    let target_text = match std::fs::read_to_string(target) {
        Ok(t) => t,
        Err(e) => {
            eprintln!("smith: failed to read target {}: {}", target.display(), e);
            process::exit(1);
        }
    };
    // The lens `put` (ADR-0150/0183): a projection embeds the *authoritative*
    // rune as `@rune:source`, so recovering it is exact and grammar-faithful
    // (the honest node grammar, full rosettas — never the lowered actor IR).
    // Prefer it; fall back to the legacy IR-merge only for a target with no
    // embedded source (a pre-0183 projection carrying only the residual).
    if let Some(src_text) = shared::ir::extract_source(&target_text) {
        match crate::fmt::format_source(&src_text) {
            Ok(canonical) => print!("{canonical}"),
            // an embedded source that won't format is malformed — surface it.
            Err(e) => {
                eprintln!("smith put: embedded @rune:source is malformed: {e}");
                process::exit(2);
            }
        }
        return;
    }
    let src = actor_from_rune(source, scry);
    match shared::ir::put(&target_text, &src) {
        Ok(reconstructed) => print!("{}", reconstructed.to_rune()),
        Err(e) => {
            eprintln!("smith put: {e}");
            process::exit(2);
        }
    }
}

fn cmd_language(file: &PathBuf, scry: &PathBuf) {
    let actor = actor_from_rune(file, scry);
    let lang = actor.affordances();
    println!("# {} — domain language (ADR-0153)", actor.name);
    println!("verbs (events)      : {}", lang.verbs.join(", "));
    println!("goals (states)      : {}", lang.goals.join(", "));
    if !lang.conditions.is_empty() {
        println!("conditions (guards) : {}", lang.conditions.join(", "));
    }
    for (party, vs) in &lang.authority {
        println!("authority [{}] : {}", party, vs.join(", "));
    }
}

fn cmd_codegen(file: &PathBuf, target: TargetKind) {
    let value = match shared::parse_file(file) {
        Ok(v) => v,
        Err(e) => {
            eprintln!("smith: failed to parse {}: {}", file.display(), e);
            process::exit(1);
        }
    };
    let actor = match shared::ir::parse_actor(&value) {
        Ok(a) => a,
        Err(e) => {
            eprintln!("smith: malformed IR in {}: {}", file.display(), e);
            process::exit(2);
        }
    };
    enforce_semantic_compatibility(&actor, target, "codegen");
    print!("{}", target.render()(&actor));
}
