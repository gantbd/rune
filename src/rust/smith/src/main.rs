//! smith — schema compiler driver + LSP server.
//!
//! Clap subcommand surface plus codegen targets (Rust, Erlang,
//! Gleam, NIF). The typed IR (sexp emitted by `scry`) is the
//! contract at the smith boundary; scry is invoked as a subprocess.

use clap::{Parser, Subcommand, ValueEnum};
use sha2::{Digest, Sha256};
use std::process::Stdio;
use std::{
    collections::BTreeSet,
    io::{Read, Write},
    path::{Component, Path, PathBuf},
};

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
mod domain;
mod fmt;
mod lifecycle;
mod lsp;
mod observability;
mod semantic_compatibility;

// Keep legacy command bodies fail-fast while ensuring every explicit exit
// crosses the same terminal observation boundary.
mod process {
    pub fn exit(code: i32) -> ! {
        super::observability::finish(code);
        std::process::exit(code)
    }
}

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
    /// Compile the bounded arm64 native admission candidate. This surface is
    /// explicitly non-production and emits an object plus exact lineage files.
    NativeCandidate {
        /// Path to the .rune source.
        file: PathBuf,
        /// Override path to the Scry binary.
        #[arg(long, env = "SMITH_SCRY")]
        scry: Option<PathBuf>,
        /// Native Mach-O object output.
        #[arg(long)]
        object: PathBuf,
        /// Verified lineage manifest output.
        #[arg(long)]
        manifest: PathBuf,
        /// Canonical Rune source output.
        #[arg(long)]
        source_output: PathBuf,
        /// Exact decoded Scry typed-IR output.
        #[arg(long)]
        typed_ir_output: PathBuf,
        /// Exact normalized execution-IR output.
        #[arg(long)]
        execution_ir_output: PathBuf,
        /// Required acknowledgement that this is an admission candidate, not
        /// an admitted target or production authorization.
        #[arg(long, required = true)]
        non_production: bool,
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
    DomainRust,
    DomainTestRust,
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
            TargetKind::DomainRust => {
                unreachable!("domain artifacts use their typed domain renderer")
            }
            TargetKind::DomainTestRust => {
                unreachable!("domain-test artifacts use their typed test renderer")
            }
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
            "domain-rust" => TargetKind::DomainRust,
            "domain-test-rust" => TargetKind::DomainTestRust,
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
    let cli = match Cli::try_parse() {
        Ok(cli) => cli,
        Err(error) => {
            observability::begin("cli", "none");
            observability::category("argument-refused");
            let code = error.exit_code();
            let _ = error.print();
            smith_exit(code);
        }
    };
    let (command, target) = command_observation_labels(&cli.command);
    observability::begin(command, target);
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
        Command::Compile { file, target, scry } => {
            let scry = resolve_scry(scry);
            cmd_compile(&file, &scry, target);
        }
        Command::NativeCandidate {
            file,
            scry,
            object,
            manifest,
            source_output,
            typed_ir_output,
            execution_ir_output,
            non_production,
        } => {
            let scry = resolve_scry(scry);
            cmd_native_candidate(
                &file,
                &scry,
                &object,
                &manifest,
                &source_output,
                &typed_ir_output,
                &execution_ir_output,
                non_production,
            );
        }
        Command::Compatibility { file, target, scry } => {
            let scry = resolve_scry(scry);
            cmd_compatibility(&file, &scry, target);
        }
        Command::Build { manifest, scry } => {
            let scry = resolve_scry(scry);
            cmd_build(manifest, &scry);
        }
        Command::Roundtrip { file, target, scry } => {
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
        Command::Fmt {
            file,
            check,
            stdout,
        } => cmd_fmt(&file, check, stdout),
        Command::Lsp { scry } => {
            let scry = resolve_scry(scry);
            lsp::run(scry);
        }
    }
    observability::stage("done");
    observability::finish(0);
}

fn smith_exit(code: i32) -> ! {
    process::exit(code)
}

fn command_observation_labels(command: &Command) -> (&'static str, &'static str) {
    match command {
        Command::Parse { .. } => ("parse", "none"),
        Command::Codegen { target } => ("codegen", target_label(target)),
        Command::Compile { target, .. } => ("compile", target_kind_label(*target)),
        Command::NativeCandidate { .. } => ("native-candidate", "arm64-macos"),
        Command::Compatibility { target, .. } => ("compatibility", target_kind_label(*target)),
        Command::Build { .. } => ("build", "multiple"),
        Command::Roundtrip { target, .. } => ("roundtrip", target_kind_label(*target)),
        Command::Language { .. } => ("language", "none"),
        Command::Put { .. } => ("put", "none"),
        Command::Fmt { .. } => ("fmt", "none"),
        Command::Lsp { .. } => ("lsp", "none"),
    }
}

fn target_label(target: &Target) -> &'static str {
    match target {
        Target::Rust { .. } => "rust",
        Target::Erlang { .. } => "erlang",
        Target::Gleam { .. } => "gleam",
        Target::Nif { .. } => "nif",
        Target::Elixir { .. } => "elixir",
        Target::Typescript { .. } => "typescript",
        Target::Markdown { .. } => "markdown",
        Target::Mermaid { .. } => "mermaid",
        Target::Plantuml { .. } => "plantuml",
        Target::D2 { .. } => "d2",
        Target::Nl { .. } => "nl",
    }
}

fn target_kind_label(target: TargetKind) -> &'static str {
    match target {
        TargetKind::DomainRust => "domain-rust",
        TargetKind::DomainTestRust => "domain-test-rust",
        TargetKind::Rust => "rust",
        TargetKind::Erlang => "erlang",
        TargetKind::Gleam => "gleam",
        TargetKind::Nif => "nif",
        TargetKind::Elixir => "elixir",
        TargetKind::Typescript => "typescript",
        TargetKind::Markdown => "markdown",
        TargetKind::Mermaid => "mermaid",
        TargetKind::Plantuml => "plantuml",
        TargetKind::D2 => "d2",
        TargetKind::Nl => "nl",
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
///
///   1. `--scry <path>` flag or $SMITH_SCRY env (already merged by clap)
///   2. `scry` on $PATH
///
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
    let mut command = std::process::Command::new(scry);
    command.arg(file).stderr(Stdio::inherit());
    if file.as_os_str() == "-" {
        command.stdin(Stdio::inherit());
    }
    let output = match command.output() {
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

struct ValidatedDomain {
    domain: domain::Domain,
    canonical_source: Vec<u8>,
    typed_ir: Vec<u8>,
}

fn validated_domain_from_rune(file: &PathBuf, scry: &PathBuf) -> ValidatedDomain {
    observability::stage("validated");
    if file.as_os_str() == "-" {
        observability::category("domain-stdin-refused");
        eprintln!("smith: domain executable provenance requires a stable source file");
        process::exit(3);
    }
    let source = match std::fs::read_to_string(file) {
        Ok(source) => source,
        Err(error) => {
            eprintln!(
                "smith: cannot read domain source {}: {error}",
                file.display()
            );
            process::exit(1);
        }
    };
    let output = match std::process::Command::new(scry)
        .arg(file)
        .stderr(Stdio::inherit())
        .output()
    {
        Ok(output) => output,
        Err(error) => {
            eprintln!("smith: failed to spawn scry at {}: {error}", scry.display());
            process::exit(127);
        }
    };
    if !output.status.success() {
        process::exit(output.status.code().unwrap_or(1));
    }
    let typed_ir = decode_ocaml_byte_escapes(&String::from_utf8_lossy(&output.stdout));
    let parser_source = domain::lexpr_compatible_source(&source).unwrap_or_else(|error| {
        eprintln!("smith: cannot parse Scry-accepted BCM4 domain source: {error}");
        process::exit(2)
    });
    let canonical_source = match fmt::format_source(&parser_source) {
        Ok(source) => source,
        Err(error) => {
            eprintln!("smith: cannot canonicalize Scry-accepted domain source: {error}");
            process::exit(2);
        }
    };
    let typed_ir_parser_source = domain::lexpr_compatible_source(&typed_ir).unwrap_or_else(|error| {
        eprintln!("smith: cannot parse BCM4 typed IR: {error}");
        process::exit(2)
    });
    let ir_value = match shared::parse(&typed_ir_parser_source) {
        Ok(value) => value,
        Err(error) => {
            eprintln!("smith: scry emitted invalid domain IR: {error}");
            process::exit(2);
        }
    };
    if !typed_ir.contains("(domain-expr ByteChunkMaterializeV4") {
        let canonical_parser_source = domain::lexpr_compatible_source(&canonical_source)
            .unwrap_or_else(|error| {
                eprintln!("smith: cannot parse canonical domain source: {error}");
                process::exit(2)
            });
        let source_value = shared::parse(&canonical_parser_source).unwrap_or_else(|error| {
            eprintln!("smith: canonical domain source is invalid: {error}");
            process::exit(2)
        });
        if source_value != ir_value {
            observability::category("domain-lineage-refused");
            eprintln!("smith: domain source and Scry typed IR are not the same canonical value");
            process::exit(3);
        }
    }
    let domain = match domain::parse(&ir_value) {
        Ok(domain) => domain,
        Err(error) => {
            observability::category("unsupported-domain-semantics");
            eprintln!("smith: domain compatibility refused: {error}");
            process::exit(3);
        }
    };
    ValidatedDomain {
        domain,
        canonical_source: canonical_source.into_bytes(),
        typed_ir: typed_ir.into_bytes(),
    }
}

fn render_validated_domain(validated: &ValidatedDomain) -> String {
    let smith = running_smith_bytes();
    let lineage =
        codegen_rust::Lineage::bound(&validated.canonical_source, &validated.typed_ir, &smith);
    observability::lineage(
        &lineage.source_sha256,
        &lineage.typed_ir_sha256,
        &lineage.smith_sha256,
    );
    let candidate = domain::render(
        &validated.domain,
        &lineage.source_sha256,
        &lineage.typed_ir_sha256,
        &lineage.smith_sha256,
    );
    observability::candidate(candidate.len());
    verify_rust_candidate(&candidate);
    observability::stage("domain-projected");
    candidate
}

struct ValidatedDomainTest {
    test: domain::DomainTest,
    subject: ValidatedDomain,
    canonical_source: Vec<u8>,
    typed_ir: Vec<u8>,
}

fn validated_domain_test_from_rune(file: &PathBuf, scry: &PathBuf) -> ValidatedDomainTest {
    observability::stage("validated");
    if file.as_os_str() == "-" {
        observability::category("domain-test-stdin-refused");
        eprintln!("smith: domain-test executable provenance requires a stable source file");
        process::exit(3);
    }
    let source = std::fs::read_to_string(file).unwrap_or_else(|error| {
        eprintln!(
            "smith: cannot read domain-test source {}: {error}",
            file.display()
        );
        process::exit(1)
    });
    let canonical_source = fmt::format_source(&source).unwrap_or_else(|error| {
        eprintln!("smith: cannot canonicalize domain-test source: {error}");
        process::exit(2)
    });
    let output = std::process::Command::new(scry)
        .arg(file)
        .stderr(Stdio::inherit())
        .output()
        .unwrap_or_else(|error| {
            eprintln!("smith: failed to spawn scry at {}: {error}", scry.display());
            process::exit(127)
        });
    if !output.status.success() {
        process::exit(output.status.code().unwrap_or(1));
    }
    let typed_ir = decode_ocaml_byte_escapes(&String::from_utf8_lossy(&output.stdout));
    let source_value = shared::parse(&canonical_source).unwrap_or_else(|error| {
        eprintln!("smith: canonical domain-test source is invalid: {error}");
        process::exit(2)
    });
    let ir_value = shared::parse(&typed_ir).unwrap_or_else(|error| {
        eprintln!("smith: scry emitted invalid domain-test IR: {error}");
        process::exit(2)
    });
    if source_value != ir_value {
        observability::category("domain-test-lineage-refused");
        eprintln!("smith: domain-test source and Scry typed IR are not the same canonical value");
        process::exit(3);
    }
    let top: Vec<&shared::Value> = ir_value
        .list_iter()
        .expect("Scry domain-test list")
        .collect();
    let subject_form: Vec<&shared::Value> = top
        .iter()
        .skip(2)
        .find_map(|value| {
            let values: Vec<&shared::Value> = value.list_iter()?.collect();
            (values
                .first()
                .and_then(|value| value.as_symbol().or_else(|| value.as_name()))
                == Some("subject"))
            .then_some(values)
        })
        .unwrap_or_else(|| {
            eprintln!("smith: domain-test subject binding missing");
            process::exit(3)
        });
    let subject_path = subject_form
        .get(1)
        .and_then(|value| {
            value
                .as_str()
                .or_else(|| value.as_symbol())
                .or_else(|| value.as_name())
        })
        .unwrap_or_else(|| {
            eprintln!("smith: domain-test subject path malformed");
            process::exit(3)
        });
    let subject_digest = subject_form
        .get(2)
        .and_then(|value| {
            value
                .as_str()
                .or_else(|| value.as_symbol())
                .or_else(|| value.as_name())
        })
        .unwrap_or_else(|| {
            eprintln!("smith: domain-test subject digest malformed");
            process::exit(3)
        });
    let relative = Path::new(subject_path);
    if relative.is_absolute()
        || relative
            .components()
            .any(|component| !matches!(component, Component::Normal(_)))
    {
        eprintln!("smith: domain-test subject path must be relative and traversal-free");
        process::exit(3);
    }
    let subject_file = file
        .parent()
        .unwrap_or_else(|| Path::new("."))
        .join(relative);
    let subject_bytes = std::fs::read(&subject_file).unwrap_or_else(|error| {
        eprintln!(
            "smith: cannot read domain-test subject {}: {error}",
            subject_file.display()
        );
        process::exit(1)
    });
    let actual_digest = format!("{:x}", Sha256::digest(&subject_bytes));
    let expected_digest = subject_digest.strip_prefix("sha256:").unwrap_or("");
    if actual_digest != expected_digest {
        observability::category("domain-test-subject-stale");
        eprintln!("smith: domain-test subject digest mismatch");
        process::exit(3);
    }
    let subject = validated_domain_from_rune(&subject_file, scry);
    let test = domain::parse_test(&ir_value, &subject.domain).unwrap_or_else(|error| {
        observability::category("unsupported-domain-test-semantics");
        eprintln!("smith: domain-test compatibility refused: {error}");
        process::exit(3)
    });
    if test.subject_path != subject_path || test.subject_sha256 != subject_digest {
        eprintln!("smith: domain-test subject binding changed during validation");
        process::exit(3);
    }
    ValidatedDomainTest {
        test,
        subject,
        canonical_source: canonical_source.into_bytes(),
        typed_ir: typed_ir.into_bytes(),
    }
}

fn render_validated_domain_test(validated: &ValidatedDomainTest) -> String {
    let smith = running_smith_bytes();
    let subject_lineage = codegen_rust::Lineage::bound(
        &validated.subject.canonical_source,
        &validated.subject.typed_ir,
        &smith,
    );
    let test_lineage =
        codegen_rust::Lineage::bound(&validated.canonical_source, &validated.typed_ir, &smith);
    observability::lineage(
        &test_lineage.source_sha256,
        &test_lineage.typed_ir_sha256,
        &test_lineage.smith_sha256,
    );
    let mut candidate = domain::render(
        &validated.subject.domain,
        &subject_lineage.source_sha256,
        &subject_lineage.typed_ir_sha256,
        &subject_lineage.smith_sha256,
    );
    candidate.push_str(&format!("pub const DOMAIN_TEST_SOURCE_SHA256:&str={:?};pub const DOMAIN_TEST_TYPED_IR_SHA256:&str={:?};pub const DOMAIN_TEST_SMITH_SHA256:&str={:?};\n", test_lineage.source_sha256, test_lineage.typed_ir_sha256, test_lineage.smith_sha256));
    candidate.push_str(&domain::render_test(
        &validated.test,
        domain::module_name(&validated.subject.domain),
    ));
    observability::candidate(candidate.len());
    verify_rust_candidate(&candidate);
    observability::stage("domain-test-projected");
    candidate
}

struct ValidatedActor {
    actor: shared::ir::Actor,
    exact_source: Vec<u8>,
    canonical_source: Vec<u8>,
    typed_ir: Vec<u8>,
}

fn actor_profile_bound(label: &str, len: usize) -> Result<(), String> {
    if len > shared::actor_profile::MAX_PROFILE_BYTES {
        Err(format!(
            "Actor Profile v1 {label} exceeds {} byte bound",
            shared::actor_profile::MAX_PROFILE_BYTES
        ))
    } else {
        Ok(())
    }
}

#[cfg(test)]
#[test]
fn actor_profile_bound_is_exact() {
    assert!(actor_profile_bound("source", shared::actor_profile::MAX_PROFILE_BYTES).is_ok());
    assert!(actor_profile_bound("source", shared::actor_profile::MAX_PROFILE_BYTES + 1).is_err());
}

fn enforce_actor_profile_bound(label: &str, len: usize) {
    if let Err(error) = actor_profile_bound(label, len) {
        observability::category("actor-profile-bound-refused");
        observability::saturated();
        eprintln!("smith: {error}");
        process::exit(3);
    }
}

fn admit_actor_profile_raw_ir(value: &shared::Value) -> Result<(), String> {
    let unsupported = shared::actor_profile::classify_raw_fields(value)
        .map_err(|error| format!("profile classifier refused raw typed IR: {error}"))?;
    if unsupported.is_empty() {
        Ok(())
    } else {
        Err(unsupported.join(", "))
    }
}

#[cfg(test)]
#[test]
fn actor_profile_raw_admission_preserves_invoke_diagnostic_order() {
    let value = shared::parse(
        "(actor hostile
          (states ready done) (initial ready) (events (event advance))
          (ambient world) (guards (guard guarded)) (zeta x) (alpha x)
          (transitions (transition (from ready) (to done) (on advance)
            (do mutate) (when guarded) (omega x) (beta x)))
          (rungs (rung ready compelled)) (postconditions))",
    )
    .expect("well-formed hostile typed IR");
    assert_eq!(
        admit_actor_profile_raw_ir(&value),
        Err("transitions.guard, guards, transitions.effects, ambient, unknown:alpha, unknown:beta, unknown:omega, unknown:zeta".into())
    );
}

fn validated_actor_from_rune(file: &PathBuf, scry: &PathBuf) -> ValidatedActor {
    observability::stage("validated");
    let source = if file.as_os_str() == "-" {
        let mut source = String::new();
        let limit = u64::try_from(shared::actor_profile::MAX_PROFILE_BYTES)
            .expect("profile byte bound fits u64")
            + 1;
        match std::io::stdin().take(limit).read_to_string(&mut source) {
            Ok(_) => source,
            Err(e) => {
                eprintln!("smith: cannot read source from stdin: {e}");
                process::exit(1);
            }
        }
    } else {
        if let Ok(metadata) = std::fs::metadata(file) {
            let over_bound = usize::try_from(metadata.len())
                .map(|len| len > shared::actor_profile::MAX_PROFILE_BYTES)
                .unwrap_or(true);
            if over_bound {
                enforce_actor_profile_bound("source", usize::MAX);
            }
        }
        match std::fs::read_to_string(file) {
            Ok(source) => source,
            Err(e) => {
                eprintln!("smith: cannot read source {}: {e}", file.display());
                process::exit(1);
            }
        }
    };
    enforce_actor_profile_bound("source", source.len());
    let canonical_source = match fmt::format_source(&source) {
        Ok(source) => source,
        Err(e) => {
            eprintln!("smith: cannot canonicalize source {}: {e}", file.display());
            process::exit(2);
        }
    };
    enforce_actor_profile_bound("canonical source", canonical_source.len());

    let output = if file.as_os_str() == "-" {
        let mut child = match std::process::Command::new(scry)
            .arg("-")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::inherit())
            .spawn()
        {
            Ok(child) => child,
            Err(e) => {
                eprintln!("smith: failed to spawn scry at {}: {e}", scry.display());
                process::exit(127);
            }
        };
        match child.stdin.take() {
            Some(mut stdin) => {
                if stdin.write_all(source.as_bytes()).is_err() {
                    eprintln!("smith: failed to stream exact source bytes to scry");
                    process::exit(2);
                }
            }
            None => {
                eprintln!("smith: failed to stream exact source bytes to scry");
                process::exit(2);
            }
        }
        match child.wait_with_output() {
            Ok(output) => output,
            Err(e) => {
                eprintln!("smith: failed to observe scry at {}: {e}", scry.display());
                process::exit(127);
            }
        }
    } else {
        match std::process::Command::new(scry)
            .arg(file)
            .stderr(Stdio::inherit())
            .output()
        {
            Ok(output) => output,
            Err(e) => {
                eprintln!("smith: failed to spawn scry at {}: {e}", scry.display());
                process::exit(127);
            }
        }
    };
    if !output.status.success() {
        process::exit(output.status.code().unwrap_or(1));
    }
    enforce_actor_profile_bound("typed IR transport", output.stdout.len());
    let typed_ir = decode_ocaml_byte_escapes(&String::from_utf8_lossy(&output.stdout));
    enforce_actor_profile_bound("typed IR", typed_ir.len());
    let value = match shared::parse(&typed_ir) {
        Ok(value) => value,
        Err(e) => {
            eprintln!("smith: scry emitted unparseable IR: {e}");
            process::exit(2);
        }
    };
    if let Err(error) = admit_actor_profile_raw_ir(&value) {
        observability::category("unsupported-semantics");
        eprintln!(
            "smith compile: executable target rust refused before Actor parsing — unsupported semantics: {error}"
        );
        process::exit(3);
    }
    let actor = match shared::ir::parse_actor(&value) {
        Ok(actor) => actor,
        Err(e) => {
            eprintln!("smith: scry IR malformed: {e}");
            process::exit(2);
        }
    };
    let echoed_source = match actor.source_override.as_deref() {
        Some(source) => source,
        None => {
            eprintln!(
                "smith: executable provenance refused for {} — Scry IR carries no authoritative rune-source",
                actor.name
            );
            process::exit(3);
        }
    };
    let canonical_echo = match fmt::format_source(echoed_source) {
        Ok(source) => source,
        Err(e) => {
            eprintln!("smith: Scry's authoritative rune-source is malformed: {e}");
            process::exit(2);
        }
    };
    if canonical_source != canonical_echo {
        eprintln!(
            "smith: executable provenance refused for {} — canonical source differs from Scry's authoritative rune-source",
            actor.name
        );
        process::exit(3);
    }

    ValidatedActor {
        actor,
        exact_source: source.into_bytes(),
        canonical_source: canonical_source.into_bytes(),
        typed_ir: typed_ir.into_bytes(),
    }
}

fn running_smith_bytes() -> Vec<u8> {
    let executable = match std::env::current_exe() {
        Ok(path) => path,
        Err(e) => {
            eprintln!("smith: cannot resolve running executable for provenance: {e}");
            process::exit(3);
        }
    };
    match std::fs::read(&executable) {
        Ok(bytes) => bytes,
        Err(e) => {
            eprintln!(
                "smith: cannot read running executable {} for provenance: {e}",
                executable.display()
            );
            process::exit(3);
        }
    }
}

fn render_validated_target(target: TargetKind, validated: &ValidatedActor) -> String {
    if target == TargetKind::Rust {
        observability::stage("lineage-bound");
        let smith = running_smith_bytes();
        let lineage = codegen_rust::Lineage::bound_with_profile_source(
            &validated.canonical_source,
            &validated.exact_source,
            &validated.typed_ir,
            &smith,
        );
        observability::lineage(
            &lineage.source_sha256,
            &lineage.typed_ir_sha256,
            &lineage.smith_sha256,
        );
        let candidate = codegen_rust::render_with_lineage(&validated.actor, &lineage);
        observability::candidate(candidate.len());
        verify_rust_candidate(&candidate);
        observability::stage("projected");
        candidate
    } else {
        let candidate = target.render()(&validated.actor);
        observability::candidate(candidate.len());
        observability::stage("projected");
        candidate
    }
}

fn verify_rust_candidate(candidate: &str) {
    let nonce = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    let directory = std::env::temp_dir().join(format!(
        "smith-rust-verify-{}-{nonce:x}",
        std::process::id()
    ));
    if std::fs::create_dir(&directory).is_err() {
        observability::category("temporary-storage-refused");
        observability::resource_error();
        process::exit(3);
    }
    let source = directory.join("candidate.rs");
    let metadata = directory.join("candidate.rmeta");
    let compiler_output = std::fs::write(&source, candidate).ok().and_then(|()| {
        std::process::Command::new("rustc")
            .args(["--edition=2021", "--crate-type=lib", "--emit=metadata"])
            .arg(&source)
            .arg("-o")
            .arg(&metadata)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::piped())
            .output()
            .ok()
    });
    let verified = compiler_output
        .as_ref()
        .is_some_and(|output| output.status.success());
    let source_removed = std::fs::remove_file(&source).is_ok() || !source.exists();
    let metadata_removed = std::fs::remove_file(&metadata).is_ok() || !metadata.exists();
    let directory_removed = std::fs::remove_dir(&directory).is_ok();
    let cleanup_complete = source_removed && metadata_removed && directory_removed;
    if !verified || !cleanup_complete {
        if !cleanup_complete {
            observability::resource_error();
        }
        let category = if verified {
            eprintln!("smith compile: temporary verification cleanup refused before emission");
            "temporary-storage-cleanup-refused"
        } else {
            if let Some(output) = &compiler_output {
                let diagnostic = String::from_utf8_lossy(&output.stderr);
                if !diagnostic.trim().is_empty() {
                    eprintln!("{diagnostic}");
                }
            }
            eprintln!(
                "smith compile: Rust target verification refused before emission; ensure rustc is available and the candidate is valid"
            );
            "target-verification-refused"
        };
        observability::category(category);
        process::exit(3);
    }
}

fn emit_stdout(candidate: &str) {
    observability::stage("output-commit");
    let mut stdout = std::io::stdout().lock();
    if stdout
        .write_all(candidate.as_bytes())
        .and_then(|()| stdout.flush())
        .is_err()
    {
        observability::category("output-commit-refused");
        observability::resource_error();
        process::exit(3);
    }
    observability::output_committed();
}

fn cmd_compile(file: &PathBuf, scry: &PathBuf, target: TargetKind) {
    if target == TargetKind::DomainRust {
        let validated = validated_domain_from_rune(file, scry);
        observability::stage("compatibility-assessed");
        emit_stdout(&render_validated_domain(&validated));
    } else if target == TargetKind::DomainTestRust {
        let validated = validated_domain_test_from_rune(file, scry);
        observability::stage("compatibility-assessed");
        emit_stdout(&render_validated_domain_test(&validated));
    } else if target == TargetKind::Rust {
        let validated = validated_actor_from_rune(file, scry);
        observability::stage("compatibility-assessed");
        enforce_semantic_compatibility(&validated.actor, target, "compile");
        emit_stdout(&render_validated_target(target, &validated));
    } else {
        let actor = actor_from_rune(file, scry);
        observability::stage("compatibility-assessed");
        enforce_semantic_compatibility(&actor, target, "compile");
        let candidate = target.render()(&actor);
        observability::candidate(candidate.len());
        emit_stdout(&candidate);
    }
}

fn executable_target(target: TargetKind) -> bool {
    matches!(
        target,
        TargetKind::DomainRust
            | TargetKind::DomainTestRust
            | TargetKind::Rust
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
    let support = match target {
        TargetKind::DomainRust | TargetKind::DomainTestRust => {
            unreachable!("domain compatibility uses the domain analyzer")
        }
        TargetKind::Rust => semantic_compatibility::TargetSupport::Rust,
        TargetKind::Gleam => semantic_compatibility::TargetSupport::Gleam,
        _ => semantic_compatibility::TargetSupport::Structural,
    };
    semantic_compatibility::analyze(actor, support)
}

fn enforce_semantic_compatibility(actor: &shared::ir::Actor, target: TargetKind, operation: &str) {
    if !executable_target(target) {
        return;
    }
    let report = compatibility_report(actor, target);
    if report.unsupported.is_empty() {
        return;
    }
    observability::category("unsupported-semantics");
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
    if target == TargetKind::DomainRust {
        let validated = validated_domain_from_rune(file, scry);
        println!(
            "{}",
            serde_json::to_string_pretty(&domain::compatibility(&validated.domain))
                .expect("domain compatibility JSON serialization")
        );
        return;
    }
    if target == TargetKind::DomainTestRust {
        let validated = validated_domain_test_from_rune(file, scry);
        println!("{}", serde_json::to_string_pretty(&serde_json::json!({
            "version": 1, "artifact_kind": "domain-test", "target": "domain-test-rust",
            "status": "complete", "subject": validated.test.subject_path,
            "subject_sha256": validated.test.subject_sha256,
            "unsupported": [],
            "boundary": "material-bound executable closed domain tests; no live effects or host-language escape"
        })).expect("domain-test compatibility JSON serialization"));
        return;
    }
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

struct PreparedOutput {
    rune: PathBuf,
    material: String,
    destination: PathBuf,
    bytes: String,
}

struct StagedOutput {
    prepared: PreparedOutput,
    temporary: PathBuf,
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
        let domain_test_material = order.outputs.iter().any(|(material, _)| {
            TargetKind::from_material(material) == Some(TargetKind::DomainTestRust)
        });
        if domain_test_material {
            if order.outputs.iter().any(|(material, _)| {
                TargetKind::from_material(material) != Some(TargetKind::DomainTestRust)
            }) {
                observability::category("cross-kind-material-refused");
                eprintln!(
                    "smith build: a domain-test rune may produce only domain-test-rust materials"
                );
                process::exit(3);
            }
            let _ = validated_domain_test_from_rune(&root.join(&order.rune), scry);
            continue;
        }
        let domain_material = order.outputs.iter().any(|(material, _)| {
            TargetKind::from_material(material) == Some(TargetKind::DomainRust)
        });
        if domain_material {
            if order.outputs.iter().any(|(material, _)| {
                TargetKind::from_material(material) != Some(TargetKind::DomainRust)
            }) {
                observability::category("cross-kind-material-refused");
                eprintln!("smith build: a domain rune may produce only domain-rust materials");
                process::exit(3);
            }
            let _ = validated_domain_from_rune(&root.join(&order.rune), scry);
            continue;
        }
        let requires_lineage = order
            .outputs
            .iter()
            .any(|(material, _)| TargetKind::from_material(material) == Some(TargetKind::Rust));
        let validated =
            requires_lineage.then(|| validated_actor_from_rune(&root.join(&order.rune), scry));
        let presentation_actor;
        let actor = if let Some(validated) = validated.as_ref() {
            &validated.actor
        } else {
            // Presentation-only builds retain the existing Scry → Actor path;
            // executable provenance is required only when bytes can execute.
            presentation_actor = actor_from_rune(&root.join(&order.rune), scry);
            &presentation_actor
        };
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
            enforce_semantic_compatibility(actor, target, "build");
        }
    }

    // Render and target-verify the complete candidate set in memory before the
    // first filesystem effect. A later semantic or target-verification refusal
    // therefore cannot leave an earlier material visible.
    let mut prepared = Vec::new();
    for order in &orders {
        let domain_test_material = order.outputs.iter().any(|(material, _)| {
            TargetKind::from_material(material) == Some(TargetKind::DomainTestRust)
        });
        if domain_test_material {
            let validated = validated_domain_test_from_rune(&root.join(&order.rune), scry);
            let text = render_validated_domain_test(&validated);
            for (material, out) in &order.outputs {
                if TargetKind::from_material(material) != Some(TargetKind::DomainTestRust) {
                    observability::category("cross-kind-material-refused");
                    process::exit(3);
                }
                validate_output_path(&order.rune, out);
                prepared.push(PreparedOutput {
                    rune: order.rune.clone(),
                    material: material.clone(),
                    destination: root.join(out),
                    bytes: text.clone(),
                });
            }
            continue;
        }
        let domain_material = order.outputs.iter().any(|(material, _)| {
            TargetKind::from_material(material) == Some(TargetKind::DomainRust)
        });
        if domain_material {
            let validated = validated_domain_from_rune(&root.join(&order.rune), scry);
            let text = render_validated_domain(&validated);
            for (material, out) in &order.outputs {
                if TargetKind::from_material(material) != Some(TargetKind::DomainRust) {
                    observability::category("cross-kind-material-refused");
                    process::exit(3);
                }
                validate_output_path(&order.rune, out);
                prepared.push(PreparedOutput {
                    rune: order.rune.clone(),
                    material: material.clone(),
                    destination: root.join(out),
                    bytes: text.clone(),
                });
            }
            continue;
        }
        let requires_lineage = order
            .outputs
            .iter()
            .any(|(material, _)| TargetKind::from_material(material) == Some(TargetKind::Rust));
        let validated =
            requires_lineage.then(|| validated_actor_from_rune(&root.join(&order.rune), scry));
        let presentation_actor;
        let actor = if let Some(validated) = validated.as_ref() {
            &validated.actor
        } else {
            presentation_actor = actor_from_rune(&root.join(&order.rune), scry);
            &presentation_actor
        };
        for (material, out) in &order.outputs {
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
            let text = match validated.as_ref() {
                Some(validated) => render_validated_target(target, validated),
                None => target.render()(actor),
            };
            if validated.is_none() {
                observability::candidate(text.len());
            }
            validate_output_path(&order.rune, out);
            prepared.push(PreparedOutput {
                rune: order.rune.clone(),
                material: material.clone(),
                destination: root.join(out),
                bytes: text,
            });
        }
    }

    let mut destinations = BTreeSet::new();
    if prepared
        .iter()
        .any(|output| !destinations.insert(output.destination.clone()))
    {
        observability::category("duplicate-output-refused");
        eprintln!("smith build: duplicate output destination refused");
        process::exit(2);
    }

    // Stage every complete candidate beside its destination. A preparation or
    // write failure removes all staged bytes before any destination is renamed.
    let mut staged: Vec<StagedOutput> = Vec::with_capacity(prepared.len());
    for (index, output) in prepared.into_iter().enumerate() {
        let dest = &output.destination;
        let Some(parent) = dest.parent() else {
            observability::category("output-path-refused");
            process::exit(2);
        };
        if let Err(error) = std::fs::create_dir_all(parent) {
            cleanup_staged(&staged);
            observability::category("output-staging-refused");
            observability::resource_error();
            eprintln!("smith build: create {}: {error}", parent.display());
            process::exit(1);
        }
        let file_name = dest
            .file_name()
            .expect("normal output path has a file name")
            .to_string_lossy();
        let temporary = parent.join(format!(
            ".{file_name}.smith-stage-{}-{index}",
            std::process::id()
        ));
        let staged_result = std::fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&temporary)
            .and_then(|mut file| {
                file.write_all(output.bytes.as_bytes())?;
                file.sync_all()
            });
        if let Err(error) = staged_result {
            let _ = std::fs::remove_file(&temporary);
            cleanup_staged(&staged);
            observability::category("output-staging-refused");
            observability::resource_error();
            eprintln!("smith build: stage output: {error}");
            process::exit(1);
        }
        staged.push(StagedOutput {
            prepared: output,
            temporary,
        });
    }

    println!(
        "==> smith build ({} crafts from {})",
        orders.len(),
        manifest_path.display()
    );
    observability::stage("output-commit");
    while !staged.is_empty() {
        let output = staged.remove(0);
        if let Err(error) = std::fs::rename(&output.temporary, &output.prepared.destination) {
            cleanup_staged(&staged);
            observability::category("output-commit-refused");
            observability::resource_error();
            eprintln!("smith build: commit output: {error}");
            process::exit(1);
        }
        observability::output_committed();
        println!(
            "    {} -> {} ({})",
            output.prepared.rune.display(),
            output.prepared.destination.display(),
            output.prepared.material
        );
    }
}

fn validate_output_path(rune: &Path, out: &Path) {
    if out.as_os_str().is_empty()
        || out.is_absolute()
        || out
            .components()
            .any(|component| !matches!(component, Component::Normal(_)))
    {
        observability::category("output-path-refused");
        eprintln!(
            "smith build: output path for {} must be a relative normal path",
            rune.display()
        );
        process::exit(2);
    }
}

fn cleanup_staged(staged: &[StagedOutput]) {
    for output in staged {
        let _ = std::fs::remove_file(&output.temporary);
    }
}

/// Parse the order book: `(smith <name> (craft <rune> (<material> <path>)…)…)`.
fn parse_order_book(v: &shared::Value) -> Result<Vec<Order>, String> {
    let mut iter = v.list_iter().ok_or("top-level must be a list")?;
    let head = iter.next().and_then(ob_sym).ok_or("missing head")?;
    if head != "smith" {
        return Err(format!("expected (smith …), got ({} …)", head));
    }
    let _name = iter
        .next()
        .and_then(ob_sym)
        .ok_or("order book missing name")?;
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
                eprintln!(
                    "roundtrip FAILED: {} via {:?} — could not stage the embedded node",
                    actor.name, target
                );
                process::exit(1);
            }
            let recovered = actor_from_rune(&tmp, scry); // re-scry: node → this actor
            if recovered == actor {
                println!("roundtrip ok: {} via {:?} — node source re-scrys to the same actor (lossless; presentation only is lossy)", actor.name, target);
            } else {
                eprintln!(
                    "roundtrip DRIFT: {} via {:?} — re-scried node differs",
                    actor.name, target
                );
                process::exit(1);
            }
            return;
        }
    }
    match shared::ir::reparse_source(&projected) {
        Ok(recovered) if recovered == actor => {
            println!(
                "roundtrip ok: {} via {:?} — semantics preserved (presentation only is lossy)",
                actor.name, target
            );
        }
        Ok(recovered) => {
            eprintln!(
                "roundtrip DRIFT: {} via {:?} — recovered FSM differs",
                actor.name, target
            );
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
    if executable_target(target) {
        observability::category("provenance-refused");
        eprintln!(
            "smith codegen: executable target {} refused — raw typed IR has no independently verifiable Scry/source provenance; use `smith compile` or a future signed provenance bundle",
            format!("{target:?}").to_lowercase()
        );
        process::exit(3);
    }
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
    let candidate = target.render()(&actor);
    observability::candidate(candidate.len());
    observability::stage("projected");
    emit_stdout(&candidate);
}

#[allow(clippy::too_many_arguments)]
fn cmd_native_candidate(
    file: &Path,
    scry: &Path,
    object: &Path,
    manifest: &Path,
    source_output: &Path,
    typed_ir_output: &Path,
    execution_ir_output: &Path,
    non_production: bool,
) {
    if !non_production {
        observability::category("admission-boundary-refused");
        eprintln!("smith native-candidate: refused — --non-production acknowledgement is required");
        process::exit(3);
    }
    observability::stage("non-production-acknowledged");
    if let Err(error) = smith::native_aot::compile(
        file,
        scry,
        object,
        manifest,
        Some(source_output),
        Some(typed_ir_output),
        Some(execution_ir_output),
    ) {
        observability::category("native-candidate-refused");
        eprintln!("smith native-candidate: refused before emission: {error}");
        process::exit(3);
    }
    match std::fs::metadata(object) {
        Ok(metadata) => {
            observability::candidate(usize::try_from(metadata.len()).unwrap_or(usize::MAX))
        }
        Err(error) => {
            observability::category("published-artifact-unreadable");
            eprintln!(
                "smith native-candidate: emitted object cannot be measured at {}: {error}",
                object.display()
            );
            process::exit(4);
        }
    }
    observability::stage("native-candidate-emitted");
}
