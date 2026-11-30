//! Integration tests for `bin/ley check`'s engram-grammar validation
//! (sketch ADR-0310 Stream B).
//!
//! These tests drive the compiled `ley` binary against synthetic
//! `arch.ley` + `.machine.rune` fixtures laid out in a temp directory,
//! matching the workspace-root → arch/ → arch.ley layout `ley check`
//! expects. The CLI surface is the contract; testing the binary directly
//! exercises every wire — argument parsing, file discovery, sexp parsing,
//! engram parsing, validation, exit code.
//!
//! Cite: ADR-0310 Stream B (engram-form validation in Rust ley); ADR-0203
//! + `feedback_bool_rail_no_skip` (refuse-not-skip — bad engrams exit
//! non-zero, never silently passed).

use std::fs;
use std::path::PathBuf;
use std::process::{Command, Output};

/// Path to the compiled `ley` binary for this crate (provided by Cargo
/// during test compilation via the `CARGO_BIN_EXE_<bin-name>` env var).
fn ley_bin() -> &'static str {
    env!("CARGO_BIN_EXE_ley")
}

/// Build a unique temp directory for one test. Each test layout looks
/// like:
///   <tmp>/                       ← workspace root
///   <tmp>/arch/arch.ley          ← ledger
///   <tmp>/arch/spec/x.machine.rune
fn fresh_workspace(label: &str) -> PathBuf {
    let p = std::env::temp_dir().join(format!(
        "ley-engram-test-{}-{}",
        label,
        std::process::id()
    ));
    let _ = fs::remove_dir_all(&p);
    fs::create_dir_all(p.join("arch").join("spec")).unwrap();
    p
}

fn run_check(workspace: &PathBuf) -> Output {
    let ledger = workspace.join("arch").join("arch.ley");
    Command::new(ley_bin())
        .args(["--file"])
        .arg(&ledger)
        .arg("check")
        .output()
        .expect("failed to spawn ley binary")
}

#[test]
fn check_passes_when_no_engrams_present() {
    // Regression guard: the existing substrate has no engrams; the engram
    // validator must NOT fire on a clean ledger + clean rune. This is the
    // exact shape ADR-0310's REGRESSION line names.
    let ws = fresh_workspace("clean");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n\
         (spec arch/spec/x.machine.rune (status accepted) (implements 1))\n",
    )
    .unwrap();
    fs::write(
        ws.join("arch").join("spec").join("x.machine.rune"),
        "(machine x (epistemic-tier maybe))\n",
    )
    .unwrap();

    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        out.status.success(),
        "ley check should pass on clean fixture.\nstdout: {}\nstderr: {}",
        stdout,
        stderr
    );
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn check_passes_when_engram_is_well_formed() {
    let ws = fresh_workspace("well-formed");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n\
         (spec arch/spec/x.machine.rune (status accepted) (implements 1))\n",
    )
    .unwrap();
    fs::write(
        ws.join("arch").join("spec").join("x.machine.rune"),
        "(machine x (epistemic-tier maybe)\n\
           (engram alpha (extract-of M F1) (commutes-with beta))\n\
           (engram beta (extract-of M F2)))\n",
    )
    .unwrap();

    let out = run_check(&ws);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        out.status.success(),
        "well-formed engrams should pass.\nstderr: {}",
        stderr
    );
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn check_fails_on_unresolved_commutes_with() {
    let ws = fresh_workspace("unresolved-commutes");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n\
         (spec arch/spec/x.machine.rune (status accepted) (implements 1))\n",
    )
    .unwrap();
    fs::write(
        ws.join("arch").join("spec").join("x.machine.rune"),
        "(engram alpha (extract-of M F1) (commutes-with ghost))\n",
    )
    .unwrap();

    let out = run_check(&ws);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        !out.status.success(),
        "unresolved commutes-with must fail check"
    );
    assert!(
        stderr.contains("engram"),
        "stderr should name engram failure: {}",
        stderr
    );
    assert!(
        stderr.contains("ghost"),
        "stderr should name the unresolved target: {}",
        stderr
    );
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn check_fails_on_malformed_engram() {
    let ws = fresh_workspace("malformed");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n\
         (spec arch/spec/x.machine.rune (status accepted) (implements 1))\n",
    )
    .unwrap();
    // missing (extract-of …) — required by the contract.
    fs::write(
        ws.join("arch").join("spec").join("x.machine.rune"),
        "(engram alpha (commutes-with beta))\n",
    )
    .unwrap();

    let out = run_check(&ws);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        !out.status.success(),
        "malformed engram must fail check"
    );
    assert!(
        stderr.contains("extract-of"),
        "stderr should name the missing clause: {}",
        stderr
    );
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn check_against_real_arch_ley_is_clean() {
    // The decisive regression check named in ADR-0310: the substrate's
    // current `arch/arch.ley` (which has NO engram declarations anywhere
    // yet) must still pass `bin/ley check` after this Stream B change.
    // This test runs the actual ledger to prove the new validator stays
    // silent on the existing substrate.
    let repo_root = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .and_then(|p| p.parent())
        .and_then(|p| p.parent())
        .and_then(|p| p.parent())
        .map(PathBuf::from)
        .unwrap();
    let ledger = repo_root.join("arch").join("arch.ley");
    if !ledger.exists() {
        // If the test is being run from an unexpected layout (e.g. a
        // packaged source distribution), skip-with-explanation rather
        // than fail. The other tests cover the validator's behavior;
        // this one is a substrate-level smoke check.
        eprintln!(
            "skipping real-arch-ley regression: {} not found",
            ledger.display()
        );
        return;
    }
    let out = Command::new(ley_bin())
        .args(["--file"])
        .arg(&ledger)
        .arg("check")
        .output()
        .expect("failed to spawn ley binary");
    let stderr = String::from_utf8_lossy(&out.stderr);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        out.status.success(),
        "the real arch/arch.ley must still pass ley check.\nstdout: {}\nstderr: {}",
        stdout,
        stderr
    );
}
