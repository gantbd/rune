//! forge — polyglot build orchestrator.
//!
//! Reads the workspace's root manifests at the repo root (ADR-0281's
//! categorical-coproduct un-join of the legacy `workspace.forge` tagged
//! union, Mac Lane CH.III):
//!
//!   pies.workspace.rune  — (workspace pies …) carrying (check …)
//!                          (install …) (bin …) (project …) — the
//!                          workspace's identity-declaring clauses
//!   pies.forge.rune      — (forge pies …) carrying (step …) — the
//!                          forge's build recipe
//!
//! Walks the recipe's (step …) list in order. Each step has a `kind`
//! (ocaml/cargo/codegen/gleam) that picks the dispatch:
//!
//!   ocaml   — `dune build`/`dune clean` in (path ...)
//!   cargo   — `cargo build`/`cargo clean` in (path ...); on macOS
//!             also drops .so symlinks next to any *_nif.dylib that
//!             cargo produced, because BEAM's load_nif resolves
//!             cdylibs with the .so suffix on every unix
//!   smith   — delegate codegen to `smith build`: smith reads its own order
//!             book (workspace.smith) and owns the wiring; forge just orders it
//!   gleam   — `gleam build`/`gleam clean` in (path ...)
//!
//! Future shapes (rebar3, mix, NIF target paths, runtime-version
//! installs via forge install) slot into this dispatch as new kinds.

use clap::{Parser, Subcommand};
use shared::Value;
use std::path::{Path, PathBuf};
use std::process::{self, Command};

#[derive(Parser, Debug)]
#[command(
    name = "forge",
    about = "Polyglot build orchestrator — drives dune/cargo/gleam/mix + codegen.",
    long_about = "forge — polyglot build orchestrator (ADR-0035, ADR-0037, ADR-0041).\n\n\
        Reads a workspace manifest (s-expr) and runs the native build tools in the\n\
        declared order, drives smith codegen, installs deps, and runs named tasks.",
    arg_required_else_help = true,
    after_help = "EXAMPLES (from the repo root, where pies.workspace.rune + pies.forge.rune live):\n  \
        forge build            build the whole workspace\n  \
        forge check            verify toolchains are on $PATH\n  \
        forge doctor           deep diagnosis (versions, module-shadow guard)\n  \
        forge clean            reverse the build\n\n\
        forge BUILDS; it does not run. Running the artifacts (serve, test, demos)\n\
        and codegen-only (smith build) live in `make`, the macro surface (ADR-0216).\n\
        With no --manifest, forge uses pies.workspace.rune in the current directory\n\
        (ADR-0121, make-style — CWD only, never up the tree) and reads its sibling\n\
        pies.forge.rune for the (step …) recipe (ADR-0281's coproduct split);\n\
        else pass --manifest pointing at the workspace rune."
)]
struct Cli {
    /// Path to the workspace manifest (the `pies.workspace.rune` half of
    /// ADR-0281's coproduct split). Optional: when omitted, forge uses
    /// `pies.workspace.rune` in the current directory (ADR-0121, make-style —
    /// CWD only, never up the tree, no layout baked in source per ADR-0041).
    /// The sibling `pies.forge.rune` is resolved relative to this manifest.
    #[arg(long)]
    manifest: Option<PathBuf>,
    #[command(subcommand)]
    command: Cmd,
}

#[derive(Subcommand, Debug)]
enum Cmd {
    /// Verify baseline toolchain binaries are on $PATH.
    Check,
    /// Deep diagnosis: toolchain versions, the OTP module-shadow guard
    /// (ADR-0214), orphan .beam, and NIF cdylib load-shims.
    Doctor,
    /// Install per-machine package/runtime deps (idempotent).
    Install,
    /// Build every step in declared order.
    Build,
    /// Clean every step in reverse declared order.
    Clean,
}

#[derive(Debug)]
struct Manifest {
    checks: Vec<Check>,
    installs: Vec<Install>,
    steps: Vec<Step>,
    bins: Vec<Bin>,
}

#[derive(Debug)]
struct Check {
    toolchain: String,
    binaries: Vec<String>,
    install_url: Option<String>,
}

#[derive(Debug)]
enum Install {
    Opam { packages: Vec<String> },
    Mix { path: PathBuf },
    RustupTarget { target: String },
}

#[derive(Debug)]
struct Bin {
    name: String,
    source: PathBuf,
}

#[derive(Debug)]
enum Step {
    Ocaml { path: PathBuf },
    Cargo {
        path: PathBuf,
        package: Option<String>,
        target: Option<String>,
    },
    Gleam { path: PathBuf },
    Elixir { path: PathBuf },
    Erlang { path: PathBuf },
    // Codegen delegates to `smith build` (ADR-0216/0218): smith reads its own
    // order book (workspace.smith) and owns the wiring; forge just orders it,
    // stocks the materials, and positions it before the consumers.
    Smith,
}

// The root manifest filenames (ADR-0281). The workspace half is the discovery
// marker (carries (project …) (check …) (install …) (bin …)); its sibling forge
// half carries (step …) — the build recipe — and is resolved relative to the
// workspace manifest's directory.
const WORKSPACE_MANIFEST: &str = "pies.workspace.rune";
const FORGE_MANIFEST: &str = "pies.forge.rune";

fn main() {
    let cli = Cli::parse();

    // No --manifest: fall back to pies.workspace.rune in the current
    // directory (ADR-0121, CWD only — never up the tree).
    let manifest_path = match cli.manifest {
        Some(p) => p,
        None => match shared::discovery::find_in_cwd(WORKSPACE_MANIFEST) {
            Some(p) => p,
            None => fatal(format!(
                "no --manifest given and no {} in the current directory \
                 (ADR-0121); pass --manifest <path>",
                WORKSPACE_MANIFEST
            )),
        },
    };

    let manifest_root = manifest_path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .map(Path::to_path_buf)
        .unwrap_or_else(|| PathBuf::from("."));

    let value = match shared::parse_file(&manifest_path) {
        Ok(v) => v,
        Err(e) => fatal(format!("read {}: {}", manifest_path.display(), e)),
    };

    let mut manifest = match parse_manifest(&value) {
        Ok(m) => m,
        Err(e) => fatal(format!("parse {}: {}", manifest_path.display(), e)),
    };

    // Read the sibling forge recipe (ADR-0281's coproduct un-join). The
    // workspace manifest carries no (step …); the recipe lives in the forge
    // manifest. Resolved relative to the workspace manifest's directory.
    let forge_path = manifest_root.join(FORGE_MANIFEST);
    let forge_value = match shared::parse_file(&forge_path) {
        Ok(v) => v,
        Err(e) => fatal(format!("read {}: {}", forge_path.display(), e)),
    };
    manifest.steps = match parse_forge_recipe(&forge_value) {
        Ok(s) => s,
        Err(e) => fatal(format!("parse {}: {}", forge_path.display(), e)),
    };

    let ok = match cli.command {
        Cmd::Check => run_check(&manifest),
        Cmd::Doctor => run_doctor(&manifest, &manifest_root),
        Cmd::Install => run_check(&manifest) && run_install(&manifest, &manifest_root),
        Cmd::Build => run_build(&manifest, &manifest_root),
        Cmd::Clean => run_clean(&manifest, &manifest_root),
    };

    if !ok {
        process::exit(1);
    }
}

fn fatal(msg: String) -> ! {
    eprintln!("forge: {msg}");
    process::exit(1);
}

// Parse the workspace half of ADR-0281's coproduct manifest pair:
// (workspace NAME (check …)* (install …)* (bin …)* (project …)?). The
// build recipe (step …) lives in the sibling pies.forge.rune; this side
// carries the workspace's identity-declaring clauses only. Steps are
// returned empty and populated by `parse_forge_recipe` against the sibling.
fn parse_manifest(v: &Value) -> Result<Manifest, String> {
    let mut iter = v.list_iter().ok_or_else(|| "top-level must be a list".to_string())?;
    let head = iter.next().ok_or_else(|| "empty manifest".to_string())?;
    let head_sym = sym(head).ok_or_else(|| "missing head".to_string())?;
    if head_sym != "workspace" {
        return Err(format!("expected (workspace ...), got ({} ...)", head_sym));
    }
    // (workspace <name> clause1 clause2 ...)
    let _name = iter
        .next()
        .and_then(sym)
        .ok_or_else(|| "workspace name".to_string())?;

    let mut checks = Vec::new();
    let mut installs = Vec::new();
    let mut bins = Vec::new();
    for form in iter {
        let head = form
            .list_iter()
            .and_then(|mut it| it.next())
            .and_then(sym);
        match head.as_deref() {
            Some("check") => checks.push(parse_check(form)?),
            Some("install") => installs.push(parse_install(form)?),
            Some("bin") => bins.push(parse_bin(form)?),
            // (step …) does not belong in the workspace manifest under
            // ADR-0281; it lives in the sibling pies.forge.rune. The
            // (project …) clause is read by Pies.UI.Workspace (the UI),
            // not by forge; per ADR-0225 forge ignores it.
            _ => continue,
        }
    }
    Ok(Manifest {
        checks,
        installs,
        steps: Vec::new(),
        bins,
    })
}

// Parse the forge half of ADR-0281's coproduct manifest pair: the build
// recipe — (forge NAME (step …)+). Every clause must be a (step …); the
// workspace's identity-declaring clauses live in the sibling pies.workspace.rune.
fn parse_forge_recipe(v: &Value) -> Result<Vec<Step>, String> {
    let mut iter = v.list_iter().ok_or_else(|| "top-level must be a list".to_string())?;
    let head = iter.next().ok_or_else(|| "empty forge manifest".to_string())?;
    let head_sym = sym(head).ok_or_else(|| "missing head".to_string())?;
    if head_sym != "forge" {
        return Err(format!("expected (forge ...), got ({} ...)", head_sym));
    }
    let _name = iter
        .next()
        .and_then(sym)
        .ok_or_else(|| "forge name".to_string())?;

    let mut steps = Vec::new();
    for form in iter {
        let head = form
            .list_iter()
            .and_then(|mut it| it.next())
            .and_then(sym);
        match head.as_deref() {
            Some("step") => steps.push(parse_step(form)?),
            // Skip-not (ADR-0203): the forge manifest's clause-bag is closed.
            Some(other) => {
                return Err(format!(
                    "unknown clause ({} …) in forge manifest — only (step …) is admitted (ADR-0281)",
                    other
                ))
            }
            None => return Err("malformed clause in forge manifest (not a headed list)".to_string()),
        }
    }
    Ok(steps)
}

fn parse_check(v: &Value) -> Result<Check, String> {
    let items: Vec<&Value> = v
        .list_iter()
        .ok_or_else(|| "check must be a list".to_string())?
        .collect();
    let toolchain = items
        .get(1)
        .and_then(|h| sym(h))
        .ok_or_else(|| "check missing toolchain name".to_string())?;
    let binaries_body = find_section(&items[2..], "binaries")
        .ok_or_else(|| format!("check {}: missing binaries", toolchain))?;
    let binaries: Vec<String> = binaries_body.iter().filter_map(|v| sym(v)).collect();
    if binaries.is_empty() {
        return Err(format!("check {}: empty binaries list", toolchain));
    }
    let install_url = section_string(&items[2..], "install-url");
    Ok(Check {
        toolchain,
        binaries,
        install_url,
    })
}

fn parse_install(v: &Value) -> Result<Install, String> {
    let items: Vec<&Value> = v
        .list_iter()
        .ok_or_else(|| "install must be a list".to_string())?
        .collect();
    let kind = section_atom(&items[1..], "kind")
        .ok_or_else(|| "install missing kind".to_string())?;
    match kind.as_str() {
        "opam" => {
            let packages_body = find_section(&items[1..], "packages")
                .ok_or_else(|| "opam install missing packages".to_string())?;
            let packages: Vec<String> = packages_body
                .iter()
                .filter_map(|v| sym(v))
                .collect();
            if packages.is_empty() {
                return Err("opam install: empty packages list".to_string());
            }
            Ok(Install::Opam { packages })
        }
        "mix" => {
            let path = section_atom(&items[1..], "path")
                .ok_or_else(|| "mix install missing path".to_string())?;
            Ok(Install::Mix {
                path: PathBuf::from(path),
            })
        }
        "rustup-target" => {
            let target = section_atom(&items[1..], "target")
                .ok_or_else(|| "rustup-target install missing target".to_string())?;
            Ok(Install::RustupTarget { target })
        }
        other => Err(format!("unknown install kind: {}", other)),
    }
}

fn parse_bin(v: &Value) -> Result<Bin, String> {
    let items: Vec<&Value> = v
        .list_iter()
        .ok_or_else(|| "bin must be a list".to_string())?
        .collect();
    let name = items
        .get(1)
        .and_then(|h| sym(h))
        .ok_or_else(|| "bin missing name".to_string())?;
    let source = items
        .get(2)
        .and_then(|h| value_to_string(h))
        .ok_or_else(|| format!("bin {} missing source path", name))?;
    Ok(Bin {
        name,
        source: PathBuf::from(source),
    })
}

fn value_to_string(v: &Value) -> Option<String> {
    if let Some(s) = v.as_str() {
        return Some(s.to_string());
    }
    sym(v)
}

fn section_string(items: &[&Value], key: &str) -> Option<String> {
    items.iter().find_map(|x| {
        let mut it = x.list_iter()?;
        let head = it.next().and_then(sym)?;
        if head == key {
            it.next().and_then(value_to_string)
        } else {
            None
        }
    })
}

fn parse_step(v: &Value) -> Result<Step, String> {
    let items: Vec<&Value> = v
        .list_iter()
        .ok_or_else(|| "step must be a list".to_string())?
        .collect();
    let head = items
        .first()
        .and_then(|h| sym(h))
        .ok_or_else(|| "step head".to_string())?;
    if head != "step" {
        return Err(format!("expected (step ...), got ({} ...)", head));
    }
    let kind = section_atom(&items[1..], "kind").ok_or_else(|| "step missing kind".to_string())?;
    match kind.as_str() {
        "ocaml" | "cargo" | "gleam" | "elixir" | "erlang" => {
            let path = section_atom(&items[1..], "path")
                .ok_or_else(|| format!("{} step missing path", kind))?;
            let path = PathBuf::from(path);
            Ok(match kind.as_str() {
                "ocaml" => Step::Ocaml { path },
                "cargo" => Step::Cargo {
                    path,
                    package: section_atom(&items[1..], "package"),
                    target: section_atom(&items[1..], "target"),
                },
                "gleam" => Step::Gleam { path },
                "elixir" => Step::Elixir { path },
                "erlang" => Step::Erlang { path },
                _ => unreachable!(),
            })
        }
        "smith" => Ok(Step::Smith),
        other => Err(format!("unknown step kind: {}", other)),
    }
}

fn sym(v: &Value) -> Option<String> {
    v.as_symbol().or_else(|| v.as_name()).map(|s| s.to_string())
}

fn section_atom(items: &[&Value], key: &str) -> Option<String> {
    items
        .iter()
        .filter_map(|x| x.list_iter())
        .find_map(|mut it| {
            let head = it.next().and_then(sym)?;
            if head == key {
                it.next().and_then(sym)
            } else {
                None
            }
        })
}

fn find_section<'a>(items: &[&'a Value], key: &str) -> Option<Vec<&'a Value>> {
    items
        .iter()
        .find_map(|x| {
            let mut it = x.list_iter()?;
            let head = it.next().and_then(sym)?;
            if head == key {
                Some(it.collect())
            } else {
                None
            }
        })
}

fn run_check(m: &Manifest) -> bool {
    if m.checks.is_empty() {
        println!("forge: no (check ...) entries in manifest");
        return true;
    }
    println!("==> check (baseline toolchains)");
    let mut any_missing = false;
    let mut report = Vec::new();
    for c in &m.checks {
        let missing: Vec<&str> = c
            .binaries
            .iter()
            .filter(|b| which(b).is_none())
            .map(|s| s.as_str())
            .collect();
        if missing.is_empty() {
            println!("    {:<10} ok  ({})", c.toolchain, c.binaries.join(" "));
        } else {
            println!(
                "    {:<10} MISSING: {}",
                c.toolchain,
                missing.join(" ")
            );
            any_missing = true;
            report.push((c, missing));
        }
    }
    if any_missing {
        eprintln!("\nforge: missing baseline toolchains:");
        for (c, missing) in &report {
            eprintln!("  {} (missing: {})", c.toolchain, missing.join(", "));
            if let Some(url) = &c.install_url {
                eprintln!("      install: {}", url);
            }
        }
        eprintln!("forge: aborting; satisfy the prerequisites above and re-run.");
        false
    } else {
        true
    }
}

// ----------------------------------------------------------------------------
// doctor — deeper than `check`. `check` proves the toolchains are *present*;
// doctor proves the environment is *coherent*: it reports versions (so a silent
// drift like the OTP 28→29 bump that birthed ADR-0214 is at least visible), and
// it enforces the standing rule from ADR-0214 — no project module may shadow an
// OTP module, because that collision is a silent, load-order-dependent boot
// crash (the graph→holograph story). It also flags stale orphan .beam (left by a
// rename) and NIF cdylibs missing their .so load-shim.
// ----------------------------------------------------------------------------

fn run_doctor(m: &Manifest, root: &Path) -> bool {
    println!("forge doctor — environment coherence (ADR-0214)\n");
    let mut failed = false;
    let mut warned = false;

    // § toolchains: presence (fatal) + version (informational visibility).
    println!("==> toolchains");
    let mut erlang_present = false;
    for c in &m.checks {
        let missing: Vec<&str> = c
            .binaries
            .iter()
            .filter(|b| which(b).is_none())
            .map(|s| s.as_str())
            .collect();
        if missing.is_empty() {
            let ver = tool_version(&c.toolchain).unwrap_or_else(|| "(version unknown)".to_string());
            println!("    {:<8} ok    {}", c.toolchain, ver);
            if c.toolchain == "erlang" {
                erlang_present = true;
            }
        } else {
            println!("    {:<8} MISSING: {}", c.toolchain, missing.join(" "));
            if let Some(url) = &c.install_url {
                println!("             install: {}", url);
            }
            failed = true;
        }
    }

    // § module hygiene: the stdlib-shadow guard (ADR-0214). Ask the live OTP
    // what modules it ships and intersect with the project's flat gleam module
    // names. Version-accurate by construction — no stdlib list to go stale.
    println!("\n==> module hygiene  (no project module may shadow an OTP module — ADR-0214)");
    if !erlang_present {
        println!("    skip  erl not on PATH — cannot enumerate OTP modules");
        warned = true;
    } else {
        match otp_available_modules() {
            Ok(otp) => {
                let mut project: Vec<(String, PathBuf)> = Vec::new();
                for step in &m.steps {
                    if let Step::Gleam { path } = step {
                        project.extend(gleam_flat_modules(&root.join(path).join("src")));
                    }
                }
                let names: Vec<String> = project.iter().map(|(n, _)| n.clone()).collect();
                let shadows = shadow_intersection(&names, &otp);
                if shadows.is_empty() {
                    println!(
                        "    ok    {} project modules, none shadow OTP's {} available modules",
                        names.len(),
                        otp.len()
                    );
                } else {
                    for s in &shadows {
                        let at = project
                            .iter()
                            .find(|(n, _)| n == s)
                            .map(|(_, p)| p.display().to_string())
                            .unwrap_or_default();
                        println!("    SHADOW `{}` collides with an OTP module   ({})", s, at);
                    }
                    println!("           rename it — a distinct name retires the collision (ADR-0214).");
                    failed = true;
                }
            }
            Err(e) => {
                println!("    warn  could not enumerate OTP modules: {}", e);
                warned = true;
            }
        }
    }

    // § build artifacts: orphan .beam (stale after a rename) + NIF .so shims.
    println!("\n==> build artifacts");
    let mut noted = false;
    for step in &m.steps {
        if let Step::Gleam { path } = step {
            let orphans = orphan_beams(&root.join(path));
            if !orphans.is_empty() {
                noted = true;
                println!(
                    "    warn  {} orphan .beam under {} (no .gleam source — stale from a rename):",
                    orphans.len(),
                    path.display()
                );
                for o in &orphans {
                    println!("            {}.beam", o);
                }
                println!("            `gleam clean && gleam build` (or `forge build`) drops them.");
                warned = true;
            }
        }
    }
    // native cargo steps only (a cross-target build has no host .dylib to shim);
    // dedup by path — several cargo steps may share one target dir.
    let mut scanned: std::collections::HashSet<PathBuf> = std::collections::HashSet::new();
    for step in &m.steps {
        if let Step::Cargo { path, target: None, .. } = step {
            if !scanned.insert(path.clone()) {
                continue;
            }
            let (built, unshimmed) = nif_shim_status(&root.join(path));
            for n in &built {
                noted = true;
                println!("    ok    NIF {} (+ .so load-shim)", n);
            }
            for n in &unshimmed {
                noted = true;
                println!("    warn  NIF {}.dylib has no .so load-shim — `forge build` drops it", n);
                warned = true;
            }
        }
    }
    if !noted {
        println!("    none  nothing built yet — run `forge build`");
    }

    println!();
    if failed {
        eprintln!("forge: doctor found problems that will break the build — fix the above and re-run.");
        false
    } else if warned {
        println!("forge: doctor ok with warnings (boot works; warnings are hygiene).");
        true
    } else {
        println!("forge: doctor clean — the environment is coherent.");
        true
    }
}

/// Short version string per toolchain (best-effort; `None` if the probe fails).
fn tool_version(toolchain: &str) -> Option<String> {
    let (cmd, args): (&str, Vec<&str>) = match toolchain {
        "erlang" => (
            "erl",
            vec![
                "-noshell",
                "-eval",
                "io:format(\"OTP ~s (erts ~s)\", [erlang:system_info(otp_release), erlang:system_info(version)]), halt().",
            ],
        ),
        "elixir" => ("elixir", vec!["--version"]),
        "gleam" => ("gleam", vec!["--version"]),
        "rust" => ("cargo", vec!["--version"]),
        "ocaml" => ("ocaml", vec!["-version"]),
        _ => return None,
    };
    let out = Command::new(cmd).args(&args).output().ok()?;
    let mut text = String::from_utf8_lossy(&out.stdout).into_owned();
    if text.trim().is_empty() {
        text = String::from_utf8_lossy(&out.stderr).into_owned();
    }
    let want_elixir = toolchain == "elixir";
    let line = text
        .lines()
        .find(|l| !want_elixir || l.contains("Elixir"))
        .or_else(|| text.lines().next())
        .unwrap_or("")
        .trim()
        .to_string();
    if line.is_empty() {
        None
    } else {
        Some(line)
    }
}

/// Ask the live OTP for every module it makes available on a bare node — the
/// version-accurate stdlib/kernel/app universe. A bare `erl` carries no project
/// ebins, so this is OTP alone.
fn otp_available_modules() -> Result<std::collections::HashSet<String>, String> {
    let out = Command::new("erl")
        .args([
            "-noshell",
            "-eval",
            "lists:foreach(fun({M,_,_}) -> io:format(\"~s~n\", [M]) end, code:all_available()), halt().",
        ])
        .output()
        .map_err(|e| format!("spawn erl: {}", e))?;
    if !out.status.success() {
        return Err(format!("erl exited {}", out.status));
    }
    Ok(String::from_utf8_lossy(&out.stdout)
        .lines()
        .map(|l| l.trim().to_string())
        .filter(|l| !l.is_empty())
        .collect())
}

/// Project gleam module names that could collide with a flat OTP atom: only
/// top-level `src/*.gleam` (a nested `a/b.gleam` emits beam `a@b`, which cannot
/// equal a flat OTP module name).
fn gleam_flat_modules(src_dir: &Path) -> Vec<(String, PathBuf)> {
    let mut out = Vec::new();
    if let Ok(rd) = std::fs::read_dir(src_dir) {
        for e in rd.flatten() {
            let p = e.path();
            if p.extension().and_then(|s| s.to_str()) == Some("gleam") {
                if let Some(stem) = p.file_stem().and_then(|s| s.to_str()) {
                    out.push((stem.to_string(), p.clone()));
                }
            }
        }
    }
    out.sort();
    out
}

/// Pure: which project module names also appear in the OTP module set.
fn shadow_intersection(
    project: &[String],
    otp: &std::collections::HashSet<String>,
) -> Vec<String> {
    let mut hits: Vec<String> = project.iter().filter(|m| otp.contains(*m)).cloned().collect();
    hits.sort();
    hits.dedup();
    hits
}

/// .beam files in the package's own ebin with no matching .gleam under src/ or
/// test/ — the residue a rename leaves behind (gleam build does not prune).
fn orphan_beams(proj_dir: &Path) -> Vec<String> {
    let Some(pkg) = gleam_package_name(proj_dir) else {
        return Vec::new();
    };
    let ebin = proj_dir
        .join("build")
        .join("dev")
        .join("erlang")
        .join(&pkg)
        .join("ebin");
    let mut sources: std::collections::HashSet<String> = std::collections::HashSet::new();
    for sub in ["src", "test"] {
        let d = proj_dir.join(sub);
        collect_gleam_stems(&d, &d, &mut sources);
    }
    let mut beams: Vec<String> = Vec::new();
    if let Ok(rd) = std::fs::read_dir(&ebin) {
        for e in rd.flatten() {
            let p = e.path();
            if p.extension().and_then(|s| s.to_str()) != Some("beam") {
                continue;
            }
            if let Some(stem) = p.file_stem().and_then(|s| s.to_str()) {
                beams.push(stem.to_string());
            }
        }
    }
    find_orphans(&beams, &sources)
}

/// Pure: beam stems with no source stem. `@@`-bearing names are gleam-internal
/// synthetics (e.g. `runtime@@main`) with no .gleam of their own — never orphans.
fn find_orphans(
    beam_stems: &[String],
    source_stems: &std::collections::HashSet<String>,
) -> Vec<String> {
    let mut out: Vec<String> = beam_stems
        .iter()
        .filter(|b| !b.contains("@@"))
        .filter(|b| !source_stems.contains(*b))
        .cloned()
        .collect();
    out.sort();
    out.dedup();
    out
}

/// Recursively collect gleam module stems in `@`-form (the beam naming) under
/// `dir`, relative to `base`: `src/a/b.gleam` → `a@b`, `src/foo.gleam` → `foo`.
fn collect_gleam_stems(dir: &Path, base: &Path, acc: &mut std::collections::HashSet<String>) {
    let Ok(rd) = std::fs::read_dir(dir) else {
        return;
    };
    for e in rd.flatten() {
        let p = e.path();
        if p.is_dir() {
            collect_gleam_stems(&p, base, acc);
        } else if p.extension().and_then(|s| s.to_str()) == Some("gleam") {
            if let Ok(rel) = p.strip_prefix(base) {
                let joined = rel
                    .with_extension("")
                    .components()
                    .filter_map(|c| c.as_os_str().to_str())
                    .collect::<Vec<_>>()
                    .join("@");
                if !joined.is_empty() {
                    acc.insert(joined);
                }
            }
        }
    }
}

/// The package name from a gleam.toml (`name = "runtime"`), without a TOML dep.
fn gleam_package_name(proj_dir: &Path) -> Option<String> {
    let toml = std::fs::read_to_string(proj_dir.join("gleam.toml")).ok()?;
    for line in toml.lines() {
        let line = line.trim();
        if let Some(rest) = line.strip_prefix("name") {
            if let Some(val) = rest.trim_start().strip_prefix('=') {
                let v = val.trim().trim_matches('"').trim();
                if !v.is_empty() {
                    return Some(v.to_string());
                }
            }
        }
    }
    None
}

/// Built NIF cdylibs under `<cargo>/target/debug`, split into (shimmed,
/// unshimmed): BEAM's load_nif resolves `.so` on every unix, so a macOS
/// `*_nif.dylib` needs a `.so` sibling (forge build drops it). Naturally empty
/// on Linux, where cargo emits `.so` directly and there is no `.dylib` to find.
fn nif_shim_status(cargo_root: &Path) -> (Vec<String>, Vec<String>) {
    let mut built = Vec::new();
    let mut unshimmed = Vec::new();
    let dir = cargo_root.join("target").join("debug");
    if let Ok(rd) = std::fs::read_dir(&dir) {
        for e in rd.flatten() {
            let p = e.path();
            let Some(name) = p.file_name().and_then(|n| n.to_str()) else {
                continue;
            };
            if name.ends_with("_nif.dylib") {
                let stem = name.trim_end_matches(".dylib").to_string();
                if p.with_extension("so").exists() {
                    built.push(stem);
                } else {
                    unshimmed.push(stem);
                }
            }
        }
    }
    built.sort();
    unshimmed.sort();
    (built, unshimmed)
}

fn report_opam_switch(root: &Path) {
    let output = Command::new("sh")
        .arg("-c")
        .arg("opam switch show")
        .current_dir(root)
        .output();
    match output {
        Ok(o) if o.status.success() => {
            let s = String::from_utf8_lossy(&o.stdout);
            let switch = s.trim();
            if switch.is_empty() {
                println!("    (no active opam switch — run `opam switch list`)");
            } else {
                println!("    active opam switch: {}", switch);
            }
        }
        _ => {
            println!("    (opam switch show failed; opam may not be initialised)");
        }
    }
}

fn which(bin: &str) -> Option<PathBuf> {
    use std::os::unix::fs::PermissionsExt;
    let path = std::env::var_os("PATH")?;
    for dir in std::env::split_paths(&path) {
        let candidate = dir.join(bin);
        if let Ok(meta) = std::fs::metadata(&candidate) {
            if meta.is_file() && meta.permissions().mode() & 0o111 != 0 {
                return Some(candidate);
            }
        }
    }
    None
}

fn run_install(m: &Manifest, root: &Path) -> bool {
    if m.installs.is_empty() {
        println!("forge: no (install ...) entries in manifest");
        return true;
    }
    for entry in &m.installs {
        match entry {
            Install::Opam { packages } => {
                println!("==> install (opam)");
                report_opam_switch(root);
                // Install each package in its own opam invocation so a
                // single bad package surfaces clearly and doesn't roll
                // back the others. opam install is fast on no-ops.
                for pkg in packages {
                    let cmd = format!("opam install -y {}", pkg);
                    println!("    {}", cmd);
                    if !shell_in(&cmd, root, "opam") {
                        eprintln!(
                            "forge: opam install of '{}' failed.\n\
                             \n\
                             Common causes:\n\
                               - no active opam switch (run `opam switch list`)\n\
                               - opam-repository out of date (run `opam update`)\n\
                               - package version constraints unmet by the\n\
                                 current switch's compiler version",
                            pkg
                        );
                        return false;
                    }
                }
            }
            Install::Mix { path } => {
                let dir = root.join(path);
                println!("==> install (mix in {})", path.display());
                // `mix setup` is the project's hook for everything
                // dependency-time — at minimum deps.get, plus any
                // post-fetch fixups the user adds via aliases (e.g.
                // copying Phoenix JS assets when esbuild isn't wired).
                if !shell_in("mix setup", &dir, "mix") {
                    return false;
                }
            }
            Install::RustupTarget { target } => {
                println!("==> install (rustup target add {})", target);
                let cmd = format!("rustup target add {}", target);
                if !shell_in(&cmd, root, "rustup") {
                    return false;
                }
            }
        }
    }
    println!("\nforge: install complete");
    true
}

fn run_build(m: &Manifest, root: &Path) -> bool {
    for step in &m.steps {
        if !run_step(step, &m.bins, root, StepOp::Build) {
            return false;
        }
    }
    if !link_bins(&m.bins, root) {
        return false;
    }
    println!("\nforge: build complete");
    true
}

fn link_bins(bins: &[Bin], root: &Path) -> bool {
    if bins.is_empty() {
        return true;
    }
    let bin_dir = root.join("bin");
    if let Err(e) = std::fs::create_dir_all(&bin_dir) {
        eprintln!("forge: create {}: {}", bin_dir.display(), e);
        return false;
    }
    println!("==> bin/ symlinks");
    for b in bins {
        let target = root.join(&b.source);
        let link = bin_dir.join(&b.name);
        // Refresh the link unconditionally so a moved/renamed source
        // path in the manifest is reflected on the next build.
        match std::fs::symlink_metadata(&link) {
            Ok(meta) if meta.file_type().is_symlink() => {
                let _ = std::fs::remove_file(&link);
            }
            Ok(_) => {
                // Existing non-symlink at that path — leave it; the user
                // put it there. Skip rather than clobber.
                eprintln!(
                    "    {} already exists (not a symlink) — skipping",
                    link.display()
                );
                continue;
            }
            Err(_) => {}
        }
        // Compute target as a path relative to bin_dir so the symlink
        // stays portable if the workspace is relocated.
        let rel_target = pathdiff(&target, &bin_dir);
        if let Err(e) = std::os::unix::fs::symlink(&rel_target, &link) {
            eprintln!("    failed to link {}: {}", link.display(), e);
            return false;
        }
        println!("    {} -> {}", b.name, rel_target.display());
    }
    true
}

// Compute a relative path from `from_dir` to `to` (similar to
// std::path::Path::strip_prefix but bidirectional).
fn pathdiff(to: &Path, from_dir: &Path) -> PathBuf {
    let to = to
        .canonicalize()
        .unwrap_or_else(|_| to.to_path_buf());
    let from_dir = from_dir
        .canonicalize()
        .unwrap_or_else(|_| from_dir.to_path_buf());

    let mut from_iter = from_dir.components();
    let mut to_iter = to.components();
    let mut shared = 0usize;
    let from_vec: Vec<_> = from_iter.by_ref().collect();
    let to_vec: Vec<_> = to_iter.by_ref().collect();

    for (a, b) in from_vec.iter().zip(to_vec.iter()) {
        if a == b {
            shared += 1;
        } else {
            break;
        }
    }

    let mut out = PathBuf::new();
    for _ in shared..from_vec.len() {
        out.push("..");
    }
    for comp in &to_vec[shared..] {
        out.push(comp.as_os_str());
    }
    out
}

fn run_clean(m: &Manifest, root: &Path) -> bool {
    let mut cleaned: std::collections::HashSet<PathBuf> = Default::default();
    for step in m.steps.iter().rev() {
        if let Some(path) = step_path(step) {
            if !cleaned.insert(path.clone()) {
                continue;
            }
        }
        if !run_step(step, &m.bins, root, StepOp::Clean) {
            return false;
        }
    }
    true
}

fn step_path(step: &Step) -> Option<&PathBuf> {
    match step {
        Step::Ocaml { path }
        | Step::Cargo { path, .. }
        | Step::Gleam { path }
        | Step::Elixir { path }
        | Step::Erlang { path } => Some(path),
        Step::Smith => None,
    }
}

#[derive(Copy, Clone)]
enum StepOp {
    Build,
    Clean,
}

fn run_step(step: &Step, bins: &[Bin], root: &Path, op: StepOp) -> bool {
    match (step, op) {
        (Step::Ocaml { path }, StepOp::Build) => {
            // `opam exec --` sets up OCAMLPATH / OPAM_SWITCH_PREFIX so
            // dune finds opam-installed libraries (parsexp, sexplib0)
            // regardless of whether the user has `eval $(opam env)`
            // in their shell. Idempotent overhead when env is already
            // set up; the only thing that prevents
            //   "Error: Library sexplib0 not found"
            // on fresh-machine builds.
            shell_in("opam exec -- dune build", &root.join(path), "ocaml")
        }
        (Step::Ocaml { path }, StepOp::Clean) => {
            shell_in("opam exec -- dune clean", &root.join(path), "ocaml")
        }
        (
            Step::Cargo {
                path,
                package,
                target,
            },
            StepOp::Build,
        ) => {
            let mut cmd = String::from("cargo build");
            if let Some(p) = package {
                cmd.push_str(&format!(" -p {}", p));
            }
            if let Some(t) = target {
                cmd.push_str(&format!(" --target {}", t));
            }
            if !shell_in(&cmd, &root.join(path), "cargo") {
                return false;
            }
            // The .so shim only applies to native NIF builds; cross-
            // target builds (e.g. wasm32-wasip1) have no .dylib to
            // shim, so the helper short-circuits.
            macos_nif_so_shim(&root.join(path))
        }
        (
            Step::Cargo {
                path,
                package: _,
                target: _,
            },
            StepOp::Clean,
        ) => shell_in("cargo clean", &root.join(path), "cargo"),
        (Step::Gleam { path }, StepOp::Build) => {
            shell_in("gleam build", &root.join(path), "gleam")
        }
        (Step::Gleam { path }, StepOp::Clean) => {
            shell_in("gleam clean", &root.join(path), "gleam")
        }
        (Step::Elixir { path }, StepOp::Build) => {
            shell_in("mix compile", &root.join(path), "elixir")
        }
        (Step::Elixir { path }, StepOp::Clean) => {
            shell_in("mix clean", &root.join(path), "elixir")
        }
        (Step::Erlang { path }, StepOp::Build) => {
            shell_in("rebar3 compile", &root.join(path), "erlang")
        }
        (Step::Erlang { path }, StepOp::Clean) => {
            shell_in("rebar3 clean", &root.join(path), "erlang")
        }
        (Step::Smith, StepOp::Build) => run_smith(bins, root),
        (Step::Smith, StepOp::Clean) => true,
    }
}

fn shell_in(cmd: &str, dir: &Path, label: &str) -> bool {
    println!("==> {} ({})", label, dir.display());
    println!("    {}", cmd);
    let mut command = Command::new("sh");
    command.arg("-c").arg(cmd).current_dir(dir);
    apply_cargo_path_priority(&mut command);
    let status = command.status();
    match status {
        Ok(s) if s.success() => true,
        Ok(s) => {
            eprintln!("forge: {} exited with {}", label, s);
            false
        }
        Err(e) => {
            eprintln!("forge: failed to run {}: {}", label, e);
            false
        }
    }
}

/// Prepend ~/.cargo/bin to PATH so rustup-managed cargo wins over a
/// system package's cargo (e.g. homebrew rust) that may shadow it.
/// Cross-target builds (wasm32-wasip1 for Zed extensions, etc.) need
/// the rustup proxy because that's where `rustup target add` installed
/// the cross-compile std. Harmless when only one toolchain is present.
fn apply_cargo_path_priority(cmd: &mut Command) {
    let Some(home) = std::env::var_os("HOME") else {
        return;
    };
    let cargo_bin = Path::new(&home).join(".cargo").join("bin");
    if !cargo_bin.is_dir() {
        return;
    }
    let current_path = std::env::var_os("PATH").unwrap_or_default();
    let new_path = std::env::join_paths(
        std::iter::once(cargo_bin).chain(std::env::split_paths(&current_path)),
    );
    if let Ok(p) = new_path {
        cmd.env("PATH", p);
    }
}

fn macos_nif_so_shim(cargo_root: &Path) -> bool {
    if !cfg!(target_os = "macos") {
        return true;
    }
    for profile in ["debug", "release"] {
        let dir = cargo_root.join("target").join(profile);
        let entries = match std::fs::read_dir(&dir) {
            Ok(e) => e,
            Err(_) => continue,
        };
        for entry in entries.flatten() {
            let p = entry.path();
            let name = match p.file_name().and_then(|n| n.to_str()) {
                Some(n) => n,
                None => continue,
            };
            if name.ends_with("_nif.dylib") {
                let so = p.with_extension("so");
                if !so.exists() {
                    if let Err(e) = std::os::unix::fs::symlink(name, &so) {
                        eprintln!("forge: failed to symlink {}: {}", so.display(), e);
                        return false;
                    }
                }
            }
        }
    }
    true
}

// Delegate codegen to `smith build` (ADR-0216/0218): smith reads its own order
// book (workspace.smith) and owns the per-rune wiring; forge only orders the
// step (before the consumers) and stocks the materials. Symmetric with the
// dune/cargo/gleam steps — forge runs a tool's own build, not its internals.
fn run_smith(bins: &[Bin], root: &Path) -> bool {
    let smith = root.join("src/rust/target/debug/smith");
    if !smith.exists() {
        eprintln!(
            "forge: smith binary not found at {} (run `forge build` to get it)",
            smith.display()
        );
        return false;
    }
    // scry's path is workspace-authored (a (bin scry ...) entry), not hardcoded
    // (ADR-0041); hand it to smith via $SMITH_SCRY so smith's own resolution
    // precedence picks it up. smith discovers workspace.smith from cwd=root.
    let scry_hint = bins
        .iter()
        .find(|b| b.name == "scry")
        .map(|b| root.join(&b.source));
    println!("==> smith build (codegen — order book)");
    let mut cmd = Command::new(&smith);
    cmd.arg("build").current_dir(root);
    if let Some(p) = &scry_hint {
        cmd.env("SMITH_SCRY", p);
    }
    match cmd.status() {
        Ok(s) if s.success() => true,
        Ok(s) => {
            eprintln!("forge: smith build exited with {}", s);
            false
        }
        Err(e) => {
            eprintln!("forge: failed to run smith build: {}", e);
            false
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashSet;

    fn set(items: &[&str]) -> HashSet<String> {
        items.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn shadow_intersection_flags_only_collisions() {
        // the exact ADR-0214 case: `graph` shadows OTP, `holograph` does not.
        let otp = set(&["graph", "lists", "maps", "queue", "digraph"]);
        let project = vec![
            "graph".into(),
            "world".into(),
            "holograph".into(),
            "queue".into(),
            "affinity".into(),
        ];
        let hits = shadow_intersection(&project, &otp);
        assert_eq!(hits, vec!["graph".to_string(), "queue".to_string()]);
        assert!(!hits.contains(&"holograph".to_string()));
    }

    #[test]
    fn shadow_intersection_clean_when_no_overlap() {
        let otp = set(&["graph", "lists", "queue"]);
        let project = vec!["holograph".into(), "world".into(), "affinity".into()];
        assert!(shadow_intersection(&project, &otp).is_empty());
    }

    #[test]
    fn find_orphans_skips_synthetics_and_live_sources() {
        // `graph.beam` lingers after the rename (orphan); the synthetic
        // `runtime@@main` and nested `a@b` (source present) are not orphans.
        let sources = set(&["world", "affinity", "holograph", "a@b"]);
        let beams = vec![
            "world".into(),
            "graph".into(),
            "runtime@@main".into(),
            "a@b".into(),
            "holograph".into(),
        ];
        assert_eq!(find_orphans(&beams, &sources), vec!["graph".to_string()]);
    }

    #[test]
    fn find_orphans_clean_when_sources_match() {
        let sources = set(&["world", "holograph"]);
        let beams = vec!["world".into(), "holograph".into(), "runtime@@main".into()];
        assert!(find_orphans(&beams, &sources).is_empty());
    }
}
