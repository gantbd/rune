//! Integration tests for `bin/ley distinguishability-check`
//! (ADR-0362 Phase 5 PT-6 parallelizable — distinguishability sibling
//! of PT-4 substrate-tooling V1).
//!
//! These tests drive the compiled `ley` binary against synthetic
//! `arch.ley` + `.machine.rune` fixtures laid out in a temp
//! directory, matching the workspace-root → arch/ → arch.ley layout
//! the tool expects. The CLI surface is the contract; testing the
//! binary directly exercises every wire — argument parsing, file
//! discovery, ledger parsing, tensor-spec filtering, instance-bearer
//! discrimination, tensor-position partitioning, marginal-vs-joint
//! pairing logic, exit code.
//!
//! Cite: ADR-0362 §"Phase 5 sequencing proposed" PT-6 parallelizable;
//! ADR-0360 weapon-vs-forge distinguishability correctness obligation;
//! ADR-0366 PT-4 sibling precedent (mirror discipline);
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
    let p = std::env::temp_dir().join(format!("ley-dc-it-{}-{}", label, std::process::id()));
    let _ = fs::remove_dir_all(&p);
    fs::create_dir_all(p.join("arch").join("spec").join("tensor")).unwrap();
    p
}

fn run_check(workspace: &PathBuf) -> Output {
    let ledger = workspace.join("arch").join("arch.ley");
    Command::new(ley_bin())
        .args(["--file"])
        .arg(&ledger)
        .arg("distinguishability-check")
        .output()
        .expect("failed to spawn ley binary")
}

/// A minimal marginal bearer — declares lens-id only, position is
/// inferred from name fallback (V1 honest detection per cycle brief
/// HALT 1).
fn marginal_bearer(machine_name: &str, lens_id: &str) -> String {
    format!("(machine {}\n  (lens-id {}))", machine_name, lens_id)
}

/// A minimal joint bearer — declares lens-id + explicit
/// (lens-tensor-position joint-…) slot.
fn joint_bearer(machine_name: &str, lens_id: &str) -> String {
    format!(
        "(machine {}\n  (lens-id {})\n  (lens-tensor-position joint-rank-2-over-elements-balance))",
        machine_name, lens_id
    )
}

#[test]
fn distinguishability_check_passes_when_no_tensor_specs() {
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
fn distinguishability_check_grounds_marginal_paired_with_joint() {
    let ws = fresh_workspace("paired");
    let path_marg = "arch/spec/tensor/compound-element-lattice.machine.rune";
    let path_joint = "arch/spec/tensor/weapon-vs-forge-distinguishability.machine.rune";
    fs::write(
        ws.join("arch").join("arch.ley"),
        format!(
            "(adr 1 sample (status accepted))\n\
             (spec {} (status accepted) (implements 1))\n\
             (spec {} (status accepted) (implements 1))\n",
            path_marg, path_joint
        ),
    )
    .unwrap();
    fs::write(
        ws.join(path_marg),
        marginal_bearer(
            "compound-element-lattice",
            "mass-energy-marginal-projection-v1",
        ),
    )
    .unwrap();
    fs::write(
        ws.join(path_joint),
        joint_bearer(
            "weapon-vs-forge-distinguishability",
            "weapon-vs-forge-joint-projection-v1",
        ),
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        out.status.success(),
        "marginal paired with joint → exit 0.\nstdout: {}",
        stdout
    );
    assert!(stdout.contains("2 lens-rune instances examined"));
    assert!(stdout.contains("1 marginal + 1 joint"));
    assert!(stdout.contains("mass-energy-marginal-projection-v1"));
    assert!(stdout.contains("weapon-vs-forge-joint-projection-v1"));
    assert!(stdout.contains("(paired: weapon-vs-forge-joint-projection-v1)"));
    assert!(stdout.contains("1 of 1 marginal-instances :grounded"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn distinguishability_check_refutes_orphan_marginal_and_exits_one() {
    let ws = fresh_workspace("orphan");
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
        marginal_bearer(
            "compound-element-lattice",
            "mass-energy-marginal-projection-v1",
        ),
    )
    .unwrap();
    let out = run_check(&ws);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(
        !out.status.success(),
        "orphan marginal → non-zero exit.\nstdout: {}",
        stdout
    );
    assert_eq!(out.status.code(), Some(1), "must exit 1 on refused finding");
    assert!(stdout.contains(":refuted"));
    assert!(stdout.contains(":marginal_without_complementary_joint"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn distinguishability_check_skips_excluded_machine_families() {
    let ws = fresh_workspace("excluded");
    let path = "arch/spec/tensor/lens-catalog.machine.rune";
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
        "(machine lens-catalog\n\
           (rosetta\n\
             (intent \"enumerates (lens-id mass-energy-marginal-projection-v1)\")))",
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
fn distinguishability_check_refuses_missing_spec_file() {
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
        stderr.contains("distinguishability-check"),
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
fn distinguishability_check_on_real_arch_ley_grounds_marginal_paired_with_joint() {
    // The decisive regression check against the substrate's actual
    // arch/arch.ley + tensor-spec runes. V1 substrate ships TWO
    // instance bearers; the marginal (mass-energy-marginal-projection-v1)
    // pairs with the joint (weapon-vs-forge-joint-projection-v1).
    // Pairing-by-name detection (HALT 1 V1 honest path) admits the
    // marginal because its lens-id contains "marginal"; the joint
    // declares (lens-tensor-position joint-rank-2-over-elements-balance)
    // explicitly.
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
        .arg("distinguishability-check")
        .output()
        .expect("failed to spawn ley binary");
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        out.status.success(),
        "real arch/arch.ley must ground marginal-vs-joint.\nstdout: {}\nstderr: {}",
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
        stdout.contains("1 of 1 marginal-instances :grounded"),
        "expected '1 of 1 marginal-instances :grounded': {}",
        stdout
    );
}
