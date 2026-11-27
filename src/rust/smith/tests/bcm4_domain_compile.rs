#![cfg(unix)]

use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::atomic::{AtomicU64, Ordering};

static NONCE: AtomicU64 = AtomicU64::new(0);

const REAL_SCRY_IR: &str = include_str!("fixtures/bcm4-real-scry.ir");
const REAL_SOURCE: &str = include_str!("fixtures/bcm4-real-source.rune");

fn temp_dir(label: &str) -> PathBuf {
    let nonce = NONCE.fetch_add(1, Ordering::Relaxed);
    let path = std::env::temp_dir().join(format!(
        "smith-bcm4-domain-{}-{nonce}-{label}",
        std::process::id()
    ));
    std::fs::create_dir(&path).expect("create isolated Smith test directory");
    path
}

fn write_scry_stub(directory: &Path, typed_ir: &str) -> PathBuf {
    let typed_ir_path = directory.join("typed-ir.sexp");
    std::fs::write(&typed_ir_path, typed_ir).expect("write authority-shaped typed IR");
    let script = directory.join("scry-stub");
    std::fs::write(
        &script,
        format!(
            "#!/bin/sh\nif /usr/bin/grep -q ';' \"$1\"; then echo SCRY_COMMENTS_FORBIDDEN >&2; exit 7; fi\n/bin/cat {}\n",
            typed_ir_path.display()
        ),
    )
    .expect("write Scry boundary stub");
    let mut permissions = std::fs::metadata(&script).unwrap().permissions();
    permissions.set_mode(0o700);
    std::fs::set_permissions(&script, permissions).unwrap();
    script
}

fn compile_source(label: &str, source: &str, typed_ir: &str) -> std::process::Output {
    let directory = temp_dir(label);
    let source_path = directory.join("fixture.rune");
    std::fs::write(&source_path, source).expect("write Rune source fixture");
    let scry = write_scry_stub(&directory, typed_ir);
    let output = Command::new(env!("CARGO_BIN_EXE_smith"))
        .args(["compile"])
        .arg(&source_path)
        .args(["--target", "domain-rust", "--scry"])
        .arg(&scry)
        .output()
        .expect("invoke Smith compile end to end");
    std::fs::remove_dir_all(&directory).expect("remove isolated Smith test directory");
    output
}

fn compile_real_scry_capture(label: &str) -> String {
    let output = compile_source(label, REAL_SOURCE, REAL_SCRY_IR);
    assert!(
        output.status.success(),
        "stderr: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    let generated = String::from_utf8(output.stdout).expect("generated Rust is UTF-8");
    assert!(generated.contains("ByteChunkMaterializeResultV4::from_ir4"));
    assert!(!generated.contains("byte-chunk-materialize-v4"));
    generated
}

#[test]
fn smith_compile_consumes_literal_one_embedded_ir4() {
    let generated = compile_real_scry_capture("literal-one");
    assert!(generated.contains("pub fn literal_one"));
}

#[test]
fn smith_compile_consumes_resource_one_embedded_ir4() {
    let generated = compile_real_scry_capture("resource-one");
    assert!(generated.contains("pub fn resource_one"));
}

#[test]
fn smith_compile_consumes_literal_4097_embedded_ir4() {
    let generated = compile_real_scry_capture("literal-over");
    assert!(generated.contains("pub fn literal_over"));
}

#[test]
fn smith_compile_validates_real_scry_static_type() {
    let invalid = REAL_SCRY_IR.replacen(
        "(static-type ByteChunkMaterializeResultV4)",
        "(static-type Unit)",
        1,
    );
    let output = compile_source("invalid-static-type", REAL_SOURCE, &invalid);
    assert!(!output.status.success());
    assert!(String::from_utf8_lossy(&output.stderr).contains("invalid static type"));
}

#[test]
fn smith_compile_validates_real_scry_node_identity() {
    let invalid = REAL_SCRY_IR.replacen(
        "9a0e35dad85524cd807b8b647aec1c2a228d36dcdde05c62446ccbc53c236370",
        "0a0e35dad85524cd807b8b647aec1c2a228d36dcdde05c62446ccbc53c236370",
        1,
    );
    let output = compile_source("invalid-node-identity", REAL_SOURCE, &invalid);
    assert!(!output.status.success());
    assert!(String::from_utf8_lossy(&output.stderr).contains("does not match embedded IR4"));
}

#[test]
fn comment_refusal_belongs_to_scry_before_smith_canonicalization() {
    let output = compile_source(
        "comment-refusal",
        "; forbidden by Scry\n(domain bridge (version 1) (module bridge) (functions))",
        REAL_SCRY_IR,
    );
    assert_eq!(output.status.code(), Some(7));
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(stderr.contains("SCRY_COMMENTS_FORBIDDEN"));
    assert!(!stderr.contains("cannot canonicalize"));
}
