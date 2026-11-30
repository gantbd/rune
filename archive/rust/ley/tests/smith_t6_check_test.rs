//! Integration tests for `bin/ley smith-t6-check`
//! (ADR-0362 Phase 5 PT-6 parallelizable — T6 sibling of PT-4
//! substrate-identity-chain-check + PT-6 distinguishability-check;
//! completes the substrate-tooling sibling-CLI triad).
//!
//! These tests drive the compiled `ley` binary against synthetic
//! `arch.ley` + `.machine.rune` fixtures laid out in a temp directory,
//! matching the workspace-root → arch/ → arch.ley layout the tool
//! expects. The CLI surface is the contract; testing the binary
//! directly exercises every wire — argument parsing, file discovery,
//! ledger parsing, tensor-spec filtering, instance-bearer
//! discrimination, T6-slot extraction (target / cofree-extract /
//! commutativity-witness), refusal_reason atom emission, exit code.
//!
//! Cite: ADR-0362 §"Phase 5 sequencing proposed" PT-6 parallelizable;
//! ADR-0358 smith-functor T6 theorem;
//! ADR-0366 PT-4 + ADR-0370 PT-6 sibling precedents (mirror discipline);
//! ADR-0357 lens-rune V1 grammar;
//! ADR-0203 + `[[feedback_bool_rail_no_skip]]` (refuse-not-skip — any
//! refused instance exits non-zero, never silently passed).

use std::fs;
use std::path::PathBuf;
use std::process::{Command, Output};

fn ley_bin() -> &'static str {
    env!("CARGO_BIN_EXE_ley")
}

fn fresh_workspace(label: &str) -> PathBuf {
    let p = std::env::temp_dir().join(format!("ley-t6-it-{}-{}", label, std::process::id()));
    let _ = fs::remove_dir_all(&p);
    fs::create_dir_all(p.join("arch").join("spec").join("tensor")).unwrap();
    p
}

fn run_check(workspace: &PathBuf) -> Output {
    let ledger = workspace.join("arch").join("arch.ley");
    Command::new(ley_bin())
        .args(["--file"])
        .arg(&ledger)
        .arg("smith-t6-check")
        .output()
        .expect("failed to spawn ley binary")
}

/// A grounded T6-slot bearer — declares lens-id + all three T6 slots
/// with non-empty values. Mirrors the substrate's V1 worked-instance
/// shape (mass-energy-marginal-projection-v1 +
/// weapon-vs-forge-joint-projection-v1).
fn grounded_bearer(machine_name: &str, lens_id: &str, target: &str, extract: &str) -> String {
    format!(
        "(machine {}\n  (lens-id {})\n  \
           (lens-smith-functor-target {})\n  \
           (lens-cofree-extract-fn {})\n  \
           (lens-commutativity-witness named-witness-here))",
        machine_name, lens_id, target, extract
    )
}

#[test]
fn smith_t6_check_passes_when_no_tensor_specs() {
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
fn smith_t6_check_grounds_instance_with_all_three_slots() {
    let ws = fresh_workspace("grounded");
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
    fs::write(
        ws.join(path),
        grounded_bearer(
            "compound-element-lattice",
            "mass-energy-marginal-projection-v1",
            "elixir-genserver-state-projection",
            "Pies.Tensordb.Lens.MassEnergyMarginal.extract",
        ),
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        out.status.success(),
        "grounded instance → exit 0.\nstdout: {}",
        stdout
    );
    assert!(stdout.contains("1 lens-rune instance examined"));
    assert!(stdout.contains("mass-energy-marginal-projection-v1"));
    assert!(stdout.contains(":grounded :hold_quantum"));
    assert!(stdout.contains("(target: elixir-genserver-state-projection;"));
    assert!(stdout.contains("extract: Pies.Tensordb.Lens.MassEnergyMarginal.extract)"));
    assert!(stdout.contains("1 of 1 :grounded"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn smith_t6_check_refutes_missing_smith_functor_target_and_exits_one() {
    let ws = fresh_workspace("no-target");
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
    // Bearer declares 2 of 3 T6 slots — missing lens-smith-functor-target.
    fs::write(
        ws.join(path),
        "(machine compound-element-lattice\n\
          (lens-id mass-energy-marginal-projection-v1)\n\
          (lens-cofree-extract-fn Pies.Tensordb.Lens.MassEnergyMarginal.extract)\n\
          (lens-commutativity-witness witness))",
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        !out.status.success(),
        "missing T6 slot → non-zero exit.\nstdout: {}",
        stdout
    );
    assert_eq!(out.status.code(), Some(1), "must exit 1 on refused finding");
    assert!(stdout.contains(":refuted"));
    assert!(stdout.contains(":smith_functor_target_missing"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn smith_t6_check_refutes_missing_cofree_extract_fn() {
    let ws = fresh_workspace("no-extract");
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
    // Missing lens-cofree-extract-fn.
    fs::write(
        ws.join(path),
        "(machine compound-element-lattice\n\
          (lens-id mass-energy-marginal-projection-v1)\n\
          (lens-smith-functor-target elixir-genserver-state-projection)\n\
          (lens-commutativity-witness witness))",
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert_eq!(out.status.code(), Some(1));
    assert!(stdout.contains(":cofree_extract_fn_missing"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn smith_t6_check_skips_excluded_machine_families() {
    let ws = fresh_workspace("excluded");
    let path = "arch/spec/tensor/smith-t6-verifier.machine.rune";
    fs::write(
        ws.join("arch").join("arch.ley"),
        format!(
            "(adr 1 sample (status accepted))\n\
             (spec {} (status accepted) (implements 1))\n",
            path
        ),
    )
    .unwrap();
    // smith-t6-verifier mentions slot names in its describing prose;
    // it must NOT be counted as an instance bearer per the closed-world
    // EXCLUDED_MACHINE_NAMES set.
    fs::write(
        ws.join(path),
        "(machine smith-t6-verifier\n\
          (rosetta\n\
            (intent \"verifies (lens-smith-functor-target T) factorization for (lens-id sample-v1)\")))",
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
fn smith_t6_check_refuses_missing_spec_file() {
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
        stderr.contains("smith-t6-check"),
        "stderr must name the tool: {}",
        stderr
    );
    assert!(
        stderr.contains("missing"),
        "stderr must name the failure mode: {}",
        stderr
    );
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn smith_t6_check_on_real_arch_ley_grounds_both_v1_instances() {
    // The decisive regression check against the substrate's actual
    // arch/arch.ley + tensor-spec runes. V1 substrate ships TWO
    // instance bearers (compound-element-lattice's
    // mass-energy-marginal-projection-v1 +
    // weapon-vs-forge-distinguishability's
    // weapon-vs-forge-joint-projection-v1); both declare all three
    // T6 slots in their rosetta examples blocks per ADR-0357 §Examples.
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
        .arg("smith-t6-check")
        .output()
        .expect("failed to spawn ley binary");
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        out.status.success(),
        "real arch/arch.ley must ground both V1 instances at T6 slots.\nstdout: {}\nstderr: {}",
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
        stdout.contains("(target: elixir-genserver-state-projection;"),
        "expected extracted smith-functor-target in output: {}",
        stdout
    );
    assert!(
        stdout.contains("extract: Pies.Tensordb.Lens.MassEnergyMarginal.extract"),
        "expected extracted cofree-extract-fn for marginal: {}",
        stdout
    );
    assert!(
        stdout.contains("extract: Pies.Tensordb.Lens.WeaponVsForgeJoint.extract"),
        "expected extracted cofree-extract-fn for joint: {}",
        stdout
    );
    assert!(
        stdout.contains("2 of 2 :grounded"),
        "expected '2 of 2 :grounded': {}",
        stdout
    );
}
