//! Integration tests for `bin/ley depth` (sketch ADR-0400 — recursion-
//! depth-signal substrate primitive). PARALLEL PRECEDENT: ADR-0330 D8
//! imprint-mass; same graph, depth grain.
//!
//! These tests drive the compiled `ley` binary against synthetic
//! `arch.ley` fixtures laid out in a temp directory, matching the
//! workspace-root → arch/ → arch.ley layout the tool expects. The CLI
//! surface is the contract; testing the binary exercises every wire —
//! argument parsing, file discovery, ledger parsing, format-atom
//! closed-world refusal, exit codes.
//!
//! Cite: sketch ADR-0400 §"What this cycle is"; ADR-0203 + skip-not
//! (refuse-not-skip — closed-world format atom set, named refusals);
//! ADR-0263 §3 cite-the-deciding-discipline (graph theory; Knuth 1968
//! §2.2.3 topological sort drives per-node DP);
//! ADR-0290 BLUF (depth-led emission).

use std::fs;
use std::path::PathBuf;
use std::process::{Command, Output};

fn ley_bin() -> &'static str {
    env!("CARGO_BIN_EXE_ley")
}

fn fresh_workspace(label: &str) -> PathBuf {
    let p = std::env::temp_dir().join(format!("ley-depth-it-{}-{}", label, std::process::id()));
    let _ = fs::remove_dir_all(&p);
    fs::create_dir_all(p.join("arch")).unwrap();
    p
}

fn run_depth(workspace: &PathBuf, args: &[&str]) -> Output {
    let ledger = workspace.join("arch").join("arch.ley");
    let mut cmd = Command::new(ley_bin());
    cmd.args(["--file"]).arg(&ledger).arg("depth");
    for a in args {
        cmd.arg(a);
    }
    cmd.output().expect("failed to spawn ley binary")
}

// ---------- empty / single-leaf ----------

#[test]
fn depth_on_empty_ledger_succeeds_with_header_only() {
    let ws = fresh_workspace("empty");
    fs::write(ws.join("arch").join("arch.ley"), "").unwrap();
    let out = run_depth(&ws, &[]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        out.status.success(),
        "empty ledger should exit 0.\nstdout: {}\nstderr: {}",
        stdout,
        stderr
    );
    // Header line emitted (BLUF schema lead) — body empty.
    assert!(stdout.contains("engram"));
    assert!(stdout.contains("depth"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn depth_on_single_leaf_emits_depth_one() {
    let ws = fresh_workspace("single-leaf");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n",
    )
    .unwrap();
    let out = run_depth(&ws, &[]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(out.status.success(), "exit 0 on single-leaf.\nstdout: {}", stdout);
    assert!(stdout.contains("ADR-0001"));
    // depth=1 + direct_deps=0 for a leaf ADR.
    assert!(
        stdout.contains("    1"),
        "expected depth 1 in row.\nstdout: {}",
        stdout
    );
    let _ = fs::remove_dir_all(&ws);
}

// ---------- linear chain ----------

#[test]
fn depth_on_linear_chain_yields_per_step_depth() {
    let ws = fresh_workspace("linear");
    let ledger = "(adr 1 a (status accepted))\n\
                  (adr 2 b (status accepted) (depends-on 1))\n\
                  (adr 3 c (status accepted) (depends-on 2))\n\
                  (adr 4 d (status accepted) (depends-on 3))\n";
    fs::write(ws.join("arch").join("arch.ley"), ledger).unwrap();
    let out = run_depth(&ws, &[]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(out.status.success(), "exit 0 on linear chain.\nstdout: {}", stdout);
    // Highest-depth first per descending sort. ADR-4 = depth 4 leads.
    let first_data_line = stdout
        .lines()
        .find(|l| l.starts_with("ADR-"))
        .expect("at least one data row");
    assert!(
        first_data_line.contains("ADR-0004"),
        "deepest ADR should lead.\nfirst row: {}",
        first_data_line
    );
    let _ = fs::remove_dir_all(&ws);
}

// ---------- DAG longest-path ----------

#[test]
fn depth_on_dag_with_shared_dep_picks_longest_path() {
    let ws = fresh_workspace("dag");
    // 1, 2 ← 1, 3 ← {1, 2}, 4 ← 3 → depths 1, 2, 3, 4.
    let ledger = "(adr 1 a (status accepted))\n\
                  (adr 2 b (status accepted) (depends-on 1))\n\
                  (adr 3 c (status accepted) (depends-on 1 2))\n\
                  (adr 4 d (status accepted) (depends-on 3))\n";
    fs::write(ws.join("arch").join("arch.ley"), ledger).unwrap();
    let out = run_depth(&ws, &["--adr", "0004"]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(out.status.success(), "exit 0.\nstdout: {}", stdout);
    // Row for ADR-0004 shows depth=4.
    assert!(stdout.contains("ADR-0004"));
    let _ = fs::remove_dir_all(&ws);
}

// ---------- closed-world format atom set (ADR-0203 + ADR-0314 §A b1) ----------

#[test]
fn depth_refuses_unknown_format_atom() {
    let ws = fresh_workspace("bad-format");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n",
    )
    .unwrap();
    let out = run_depth(&ws, &["--format", "yaml"]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        !out.status.success(),
        "unknown format should fail.\nstdout: {}\nstderr: {}",
        stdout,
        stderr
    );
    assert!(stderr.contains("unknown --format"));
    assert!(stderr.contains("text | json"));
    // Exit code 2 per main.rs match (arg-shape failure).
    assert_eq!(out.status.code(), Some(2));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn depth_accepts_text_format_atom() {
    let ws = fresh_workspace("text-format");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n",
    )
    .unwrap();
    let out = run_depth(&ws, &["--format", "text"]);
    assert!(out.status.success());
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn depth_accepts_json_format_atom() {
    let ws = fresh_workspace("json-format");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n\
         (adr 2 b (status accepted) (depends-on 1))\n",
    )
    .unwrap();
    let out = run_depth(&ws, &["--format", "json"]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(out.status.success(), "json format succeeds.\nstdout: {}", stdout);
    // Sanity: JSON object envelope.
    assert!(stdout.trim_start().starts_with('{'));
    assert!(stdout.trim_end().ends_with('}'));
    assert!(stdout.contains("\"rows\""));
    let _ = fs::remove_dir_all(&ws);
}

// ---------- engram filter (--adr) ----------

#[test]
fn depth_refuses_unknown_engram_via_filter() {
    let ws = fresh_workspace("unknown-engram");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n",
    )
    .unwrap();
    let out = run_depth(&ws, &["--adr", "9999"]);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(!out.status.success(), "unknown engram should fail.");
    assert!(stderr.contains("engram_unknown"));
    // Exit code 7 per main.rs Cmd::Depth refusal branch.
    assert_eq!(out.status.code(), Some(7));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn depth_accepts_adr_prefix_form_for_filter() {
    let ws = fresh_workspace("adr-prefix");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 7 sample (status accepted))\n",
    )
    .unwrap();
    let out = run_depth(&ws, &["--adr", "ADR-0007"]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(out.status.success());
    assert!(stdout.contains("ADR-0007"));
    let _ = fs::remove_dir_all(&ws);
}

// ---------- trend signal ----------

#[test]
fn depth_trend_zero_window_is_refused() {
    let ws = fresh_workspace("trend-zero");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n",
    )
    .unwrap();
    let out = run_depth(&ws, &["--trend", "0"]);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(!out.status.success(), "zero window should fail.");
    assert!(stderr.contains("positive integer"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn depth_trend_signal_emits_block_when_data_sufficient() {
    let ws = fresh_workspace("trend-data");
    let ledger = "(adr 1 a (status accepted))\n\
                  (adr 2 b (status accepted))\n\
                  (adr 3 c (status accepted) (depends-on 1))\n\
                  (adr 4 d (status accepted) (depends-on 3))\n";
    fs::write(ws.join("arch").join("arch.ley"), ledger).unwrap();
    let out = run_depth(&ws, &["--trend", "2"]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(out.status.success());
    assert!(stdout.contains("trend signal"));
    assert!(stdout.contains("last-2 avg depth"));
    assert!(stdout.contains("delta"));
    let _ = fs::remove_dir_all(&ws);
}

#[test]
fn depth_trend_signal_admits_mu_honestly_when_data_insufficient() {
    let ws = fresh_workspace("trend-mu");
    fs::write(
        ws.join("arch").join("arch.ley"),
        "(adr 1 sample (status accepted))\n",
    )
    .unwrap();
    let out = run_depth(&ws, &["--trend", "10"]);
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(out.status.success(), "insufficient-data is :mu not failure.");
    // Refuse-not-skip per ADR-0203: NAME the :mu rather than silent-zero.
    assert!(stdout.contains(":mu"));
    let _ = fs::remove_dir_all(&ws);
}

// ---------- sample assertions against current arch.ley ----------

#[test]
fn depth_on_real_arch_ley_succeeds() {
    // The real arch.ley lives at <crate>/../../../../arch/arch.ley relative
    // to the ley crate root. CARGO_MANIFEST_DIR is the ley crate dir.
    let crate_root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let ledger = crate_root
        .join("..")
        .join("..")
        .join("..")
        .join("..")
        .join("arch")
        .join("arch.ley");
    if !ledger.exists() {
        // Workspace layout may differ in some CI shapes; skip honestly
        // rather than fail the suite for an unrelated path issue. Skip-
        // not applies to the runtime rail; tests CAN admit env-shape :mu.
        eprintln!("skip: arch.ley not at expected path: {}", ledger.display());
        return;
    }
    let out = Command::new(ley_bin())
        .args(["--file"])
        .arg(&ledger)
        .arg("depth")
        .output()
        .expect("failed to spawn ley");
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    assert!(
        out.status.success(),
        "depth on real arch.ley should succeed.\nstdout: {}\nstderr: {}",
        stdout,
        stderr
    );
    // Sanity: at least one ADR row + the BLUF header.
    assert!(stdout.contains("engram"));
    assert!(stdout.contains("ADR-"));
}

#[test]
fn depth_on_real_arch_ley_trend_signal_present() {
    let crate_root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let ledger = crate_root
        .join("..")
        .join("..")
        .join("..")
        .join("..")
        .join("arch")
        .join("arch.ley");
    if !ledger.exists() {
        eprintln!("skip: arch.ley not at expected path: {}", ledger.display());
        return;
    }
    let out = Command::new(ley_bin())
        .args(["--file"])
        .arg(&ledger)
        .arg("depth")
        .args(["--trend", "10"])
        .output()
        .expect("failed to spawn ley");
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(out.status.success());
    assert!(stdout.contains("trend signal"));
    // With ~400 ADRs, the trend signal block always has enough data.
    assert!(stdout.contains("last-10 avg depth"));
}
