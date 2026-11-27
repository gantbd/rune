#![cfg(unix)]

use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::atomic::{AtomicU64, Ordering};

static NONCE: AtomicU64 = AtomicU64::new(0);

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}

fn embedded_literal(payload: &[u8]) -> String {
    let mut ir4 = Vec::from(b"RBCMIR04".as_slice());
    ir4.extend_from_slice(&4u16.to_be_bytes());
    ir4.extend_from_slice(&0x4243_4d34u32.to_be_bytes());
    ir4.push(0);
    ir4.extend_from_slice(&(payload.len() as u32).to_be_bytes());
    ir4.extend_from_slice(payload);
    let mut embedded = Vec::from((ir4.len() as u32).to_be_bytes());
    embedded.extend_from_slice(&ir4);
    hex(&embedded)
}

fn embedded_resource(identity: [u8; 32], resource_length: u64, offset: u64, n: u64) -> String {
    let mut ir4 = Vec::from(b"RBCMIR04".as_slice());
    ir4.extend_from_slice(&4u16.to_be_bytes());
    ir4.extend_from_slice(&0x4243_4d34u32.to_be_bytes());
    ir4.push(1);
    ir4.extend_from_slice(&identity);
    ir4.extend_from_slice(&resource_length.to_be_bytes());
    ir4.extend_from_slice(&offset.to_be_bytes());
    ir4.extend_from_slice(&n.to_be_bytes());
    let mut embedded = Vec::from((ir4.len() as u32).to_be_bytes());
    embedded.extend_from_slice(&ir4);
    hex(&embedded)
}

fn typed_domain(embedded: &str) -> String {
    format!("(domain bridge (version 1) (module bridge) (functions (function entry (args) (returns ByteChunkMaterializeResultV4) (body (domain-expr ByteChunkMaterializeV4 {embedded})))))")
}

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

fn assert_compile(label: &str, source: String, embedded: String) {
    let output = compile_source(label, &source, &typed_domain(&embedded));
    assert!(
        output.status.success(),
        "stderr: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    let generated = String::from_utf8(output.stdout).expect("generated Rust is UTF-8");
    assert!(generated.contains("ByteChunkMaterializeResultV4::from_ir4"));
    assert!(!generated.contains("byte-chunk-materialize-v4"));
}

#[test]
fn smith_compile_consumes_literal_one_embedded_ir4() {
    assert_compile(
        "literal-one",
        "(domain bridge (version 1) (module bridge) (functions (function entry (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex 01)))))))".into(),
        embedded_literal(&[1]),
    );
}

#[test]
fn smith_compile_consumes_resource_one_embedded_ir4() {
    let digest = "4bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a";
    let mut identity = [0; 32];
    for (index, pair) in digest.as_bytes().chunks_exact(2).enumerate() {
        identity[index] = u8::from_str_radix(std::str::from_utf8(pair).unwrap(), 16).unwrap();
    }
    assert_compile(
        "resource-one",
        format!("(domain bridge (version 1) (module bridge) (functions (function entry (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (resource-slice (identity (sha256 {digest})) (resource-length (u64 1)) (offset (u64 0)) (length (u64 1))))))))"),
        embedded_resource(identity, 1, 0, 1),
    );
}

#[test]
fn smith_compile_consumes_literal_4097_embedded_ir4() {
    let zeros = vec![0; 4097];
    assert_compile(
        "literal-over",
        format!("(domain bridge (version 1) (module bridge) (functions (function entry (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex {})))))))", hex(&zeros)),
        embedded_literal(&zeros),
    );
}

#[test]
fn comment_refusal_belongs_to_scry_before_smith_canonicalization() {
    let output = compile_source(
        "comment-refusal",
        "; forbidden by Scry\n(domain bridge (version 1) (module bridge) (functions))",
        &typed_domain(&embedded_literal(&[1])),
    );
    assert_eq!(output.status.code(), Some(7));
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(stderr.contains("SCRY_COMMENTS_FORBIDDEN"));
    assert!(!stderr.contains("cannot canonicalize"));
}
