//! Integration tests for `bin/ley substrate-identity-chain-check`
//! (ADR-0362 Phase 5 PT-4 — substrate-tooling V1).
//!
//! These tests drive the compiled `ley` binary against synthetic
//! `arch.ley` + `.machine.rune` fixtures laid out in a temp directory,
//! matching the workspace-root → arch/ → arch.ley layout the tool
//! expects. The CLI surface is the contract; testing the binary
//! directly exercises every wire — argument parsing, file discovery,
//! ledger parsing, tensor-spec filtering, instance-bearer
//! discrimination, slot-presence check, exit code.
//!
//! Cite: ADR-0362 §"Phase 5 sequencing proposed" PT-4 verbatim;
//! ADR-0361 substrate-identity-chain preservation invariant;
//! ADR-0357 lens-rune V1 7-slot grammar;
//! ADR-0203 + `[[feedback_bool_rail_no_skip]]` (refuse-not-skip — any
//! refused instance exits non-zero, never silently passed).

use std::fs;
use std::path::PathBuf;
use std::process::{Command, Output};

fn ley_bin() -> &'static str {
    env!("CARGO_BIN_EXE_ley")
}

fn fresh_workspace(label: &str) -> PathBuf {
    let p = std::env::temp_dir().join(format!("ley-sic-it-{}-{}", label, std::process::id()));
    let _ = fs::remove_dir_all(&p);
    fs::create_dir_all(p.join("arch").join("spec").join("tensor")).unwrap();
    p
}

fn run_check(workspace: &PathBuf) -> Output {
    let ledger = workspace.join("arch").join("arch.ley");
    Command::new(ley_bin())
        .args(["--file"])
        .arg(&ledger)
        .arg("substrate-identity-chain-check")
        .output()
        .expect("failed to spawn ley binary")
}

/// Build a well-formed bearer rune declaring `lens-id <id>` plus all four
/// required slots. Shared across happy-path tests.
fn well_formed_bearer(machine_name: &str, lens_id: &str) -> String {
    format!(
        "(machine {}\n\
           (rosetta\n\
             (examples\n\
               \"the worked instance — (lens-id {}) \
               + (lens-tensor-factors a b c) \
               + (lens-cofree-extract-fn Mod.fn) \
               + (lens-commutativity-witness witness) \
               + (lens-rosetta-context (rosetta (intent \\\"...\\\"))) — tail\")))",
        machine_name, lens_id
    )
}

#[test]
fn substrate_identity_chain_check_passes_when_no_tensor_specs() {
    // No tensor-spec declarations → :mu aggregate, exit 0 (the verdict
    // line names :mu honestly per ADR-0203; the operator reads state
    // from the verdict, not the exit code).
    let ws = fresh_workspace("no-specs");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n",
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        out.status.success(),
        "no instances → exit 0.\nstdout: {}\nstderr: {}",
        stdout,
        stderr
    );
    assert!(stdout.contains("0 lens-rune instances examined"));
    assert!(stdout.contains("1 :mu"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn substrate_identity_chain_check_grounds_one_well_formed_instance() {
    let ws = fresh_workspace("one-grounded");
    let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
    fs::write(
        ws.join("arch").join("arch.ley"),
        format!(
            "(adr 1 sample (status accepted))\n\
             (spec {} (status accepted) (implements 1))\n",
            spec_path
        ),
    )
    .unwrap();
    fs::write(
        ws.join(spec_path),
        well_formed_bearer(
            "compound-element-lattice",
            "mass-energy-marginal-projection-v1",
        ),
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        out.status.success(),
        "one grounded instance → exit 0.\nstdout: {}",
        stdout
    );
    assert!(stdout.contains("1 lens-rune instance examined"));
    assert!(stdout.contains("mass-energy-marginal-projection-v1"));
    assert!(stdout.contains(":grounded :hold_quantum"));
    assert!(stdout.contains("1 of 1 :grounded"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn substrate_identity_chain_check_refutes_missing_slot_and_exits_one() {
    // A bearer missing `lens-commutativity-witness` → :refuted, exit 1.
    let ws = fresh_workspace("refuted");
    let spec_path = "arch/spec/tensor/compound-element-lattice.machine.rune";
    fs::write(
        ws.join("arch").join("arch.ley"),
        format!(
            "(adr 1 sample (status accepted))\n\
             (spec {} (status accepted) (implements 1))\n",
            spec_path
        ),
    )
    .unwrap();
    fs::write(
        ws.join(spec_path),
        "(machine compound-element-lattice\n\
           (rosetta\n\
             (examples\n\
               \"(lens-id mass-energy-marginal-projection-v1) \
               + (lens-tensor-factors a) \
               + (lens-cofree-extract-fn Mod.fn) \
               + (lens-rosetta-context ...)\")))",
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        !out.status.success(),
        "refuted instance → non-zero exit.\nstdout: {}",
        stdout
    );
    assert_eq!(out.status.code(), Some(1), "must exit 1 on refused finding");
    assert!(stdout.contains(":refuted"));
    assert!(stdout.contains("lens-commutativity-witness"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn substrate_identity_chain_check_aggregates_two_grounded() {
    // Mirrors the brief's expected output shape — two bearers, both
    // grounded, deterministic path-sort order.
    let ws = fresh_workspace("two-grounded");
    let path_a = "arch/spec/tensor/compound-element-lattice.machine.rune";
    let path_b = "arch/spec/tensor/weapon-vs-forge-distinguishability.machine.rune";
    fs::write(
        ws.join("arch").join("arch.ley"),
        format!(
            "(adr 1 sample (status accepted))\n\
             (spec {} (status accepted) (implements 1))\n\
             (spec {} (status accepted) (implements 1))\n",
            path_a, path_b
        ),
    )
    .unwrap();
    fs::write(
        ws.join(path_a),
        well_formed_bearer(
            "compound-element-lattice",
            "mass-energy-marginal-projection-v1",
        ),
    )
    .unwrap();
    fs::write(
        ws.join(path_b),
        well_formed_bearer(
            "weapon-vs-forge-distinguishability",
            "weapon-vs-forge-joint-projection-v1",
        ),
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        out.status.success(),
        "two grounded instances → exit 0.\nstdout: {}",
        stdout
    );
    assert!(stdout.contains("2 lens-rune instances examined"));
    assert!(stdout.contains("mass-energy-marginal-projection-v1"));
    assert!(stdout.contains("weapon-vs-forge-joint-projection-v1"));
    assert!(stdout.contains("2 of 2 :grounded"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn substrate_identity_chain_check_skips_excluded_machine_families() {
    // A lens-catalog rune mentions instance lens-ids in its enumeration
    // prose but is NOT an instance bearer; it must NOT be counted.
    let ws = fresh_workspace("excluded");
    let cat = "arch/spec/tensor/lens-catalog.machine.rune";
    fs::write(
        ws.join("arch").join("arch.ley"),
        format!(
            "(adr 1 sample (status accepted))\n\
             (spec {} (status accepted) (implements 1))\n",
            cat
        ),
    )
    .unwrap();
    fs::write(
        ws.join(cat),
        "(machine lens-catalog\n\
           (rosetta\n\
             (intent \"V1 catalog entries — \
               (lens-id mass-energy-marginal-projection-v1) + slot bag\")))",
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        out.status.success(),
        "excluded family → :mu :grounded, exit 0.\nstdout: {}",
        stdout
    );
    assert!(stdout.contains("0 lens-rune instances examined"));
    assert!(stdout.contains("1 :mu"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn substrate_identity_chain_check_refuses_missing_spec_file() {
    // (spec …) declared in ledger but file absent → exit 1, named error.
    let ws = fresh_workspace("missing-file");
    let path = "arch/spec/tensor/compound-element-lattice.machine.rune";
    fs::write(
        ws.join("arch").join("arch.ley"),
        format!(
            "(adr 1 sample (status accepted))\n\
             (spec {} (status accepted) (implements 1))\n",
            path
        ),
    )
    .unwrap();
    // Do NOT create the file.
    let out = run_check(&ws);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        !out.status.success(),
        "missing spec file must exit non-zero"
    );
    assert!(
        stderr.contains("substrate-identity-chain-check"),
        "stderr must name the tool: {}",
        stderr
    );
    assert!(
        stderr.contains("spec file missing") || stderr.contains("missing"),
        "stderr must name the failure mode: {}",
        stderr
    );
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn substrate_identity_chain_check_on_real_arch_ley_grounds_both_v1_instances() {
    // The decisive regression check against the substrate's actual
    // arch/arch.ley + tensor-spec runes. V1 substrate ships TWO
    // instance bearers (mass-energy-marginal-projection-v1 +
    // weapon-vs-forge-joint-projection-v1); the tool MUST surface
    // both as :grounded against the live substrate.
    let repo_root = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .and_then(|p| p.parent())
        .and_then(|p| p.parent())
        .and_then(|p| p.parent())
        .map(PathBuf::from)
        .unwrap();
    let ledger = repo_root.join("arch").join("arch.ley");
    if !ledger.exists() {
        eprintln!(
            "skipping real-arch-ley regression: {} not found",
            ledger.display()
        );
        return;
    }
    let out = Command::new(ley_bin())
        .args(["--file"])
        .arg(&ledger)
        .arg("substrate-identity-chain-check")
        .output()
        .expect("failed to spawn ley binary");
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        out.status.success(),
        "real arch/arch.ley must produce grounded verdicts.\nstdout: {}\nstderr: {}",
        stdout,
        stderr
    );
    assert!(
        stdout.contains("mass-energy-marginal-projection-v1"),
        "expected marginal lens instance in output: {}",
        stdout
    );
    assert!(
        stdout.contains("weapon-vs-forge-joint-projection-v1"),
        "expected joint lens instance in output: {}",
        stdout
    );
    assert!(
        stdout.contains("2 of 2 :grounded"),
        "expected aggregate '2 of 2 :grounded': {}",
        stdout
    );
}
