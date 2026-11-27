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

fn run_generated_artifact(label: &str, program: &str) -> std::process::Output {
    let directory = temp_dir(label);
    let source_directory = directory.join("src");
    std::fs::create_dir(&source_directory).expect("create generated artifact crate");
    let shared = Path::new(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .expect("Smith and shared are workspace siblings")
        .join("shared");
    std::fs::write(
        directory.join("Cargo.toml"),
        format!(
            "[package]\nname='bcm4-generated-artifact-test'\nversion='0.0.0'\nedition='2021'\n[dependencies]\nshared={{path={:?}}}\n",
            shared
        ),
    )
    .expect("write generated artifact manifest");
    std::fs::write(
        source_directory.join("main.rs"),
        format!("{}\n{}", compile_real_scry_capture(label), program),
    )
    .expect("write generated artifact program");
    let output = Command::new("cargo")
        .args(["run", "--quiet", "--offline"])
        .current_dir(&directory)
        .output()
        .expect("compile and run generated artifact");
    std::fs::remove_dir_all(&directory).expect("remove generated artifact crate");
    output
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
fn generated_artifact_public_engrave_path_is_complete_rc4() {
    let program = r#"
fn be(bytes:&[u8])->u64{u64::from_be_bytes(bytes.try_into().unwrap())}
fn check(receipt:&[u8],channel:u8,code:u8,fact0:u64,fact1:u64,output:&[u8]){
    assert_eq!(&receipt[..8],b"RBCMRC04");
    assert_eq!(&receipt[8..10],&4u16.to_be_bytes());
    assert_eq!(receipt[74],channel);assert_eq!(receipt[75],code);
    assert_eq!(be(&receipt[76..84]),fact0);assert_eq!(be(&receipt[84..92]),fact1);
    assert_eq!(be(&receipt[92..100]),output.len() as u64);assert_eq!(&receipt[100..],output);
}
fn exact(value:&BcmBridge::ByteChunkMaterializeResultV4,binding:Option<&[u8]>)->Vec<u8>{
    let ir4=shared::byte_chunk_materialize_v4::Ir4::decode(value.ir4()).unwrap();
    let expected=shared::byte_chunk_materialize_v4::engrave(&ir4.derive_request(),binding).receipt;
    let actual=value.engrave(binding).unwrap();assert_eq!(actual,expected);actual
}
fn main(){
    let literal=exact(&BcmBridge::literal_one(),None);
    check(&literal,0,0,1,4096,&[1]);

    let identity:[u8;32]=[0x4b,0xf5,0x12,0x2f,0x34,0x45,0x54,0xc5,0x3b,0xde,0x2e,0xbb,0x8c,0xd2,0xb7,0xe3,0xd1,0x60,0x0a,0xd6,0x31,0xc3,0x85,0xa5,0xd7,0xcc,0xe2,0x3c,0x77,0x85,0x45,0x9a];
    let mut binding=Vec::new();binding.extend_from_slice(b"RBCMBI04");binding.extend_from_slice(&4u16.to_be_bytes());binding.extend_from_slice(&identity);binding.extend_from_slice(&1u64.to_be_bytes());binding.extend_from_slice(&0u64.to_be_bytes());binding.extend_from_slice(&1u64.to_be_bytes());binding.extend_from_slice(&1u32.to_be_bytes());binding.push(1);
    let resource=exact(&BcmBridge::resource_one(),Some(&binding));
    check(&resource,0,0,1,4096,&[1]);

    let over=exact(&BcmBridge::literal_over(),None);
    check(&over,3,1,4097,4096,&[]);
}
"#;
    let output = run_generated_artifact("public-engrave", program);
    assert!(
        output.status.success(),
        "generated artifact stderr: {}",
        String::from_utf8_lossy(&output.stderr)
    );
}

#[test]
fn generated_artifact_refuses_invalid_binding_arity_without_rc4() {
    let program = r#"
fn main(){
    let surplus=BcmBridge::literal_one().engrave(Some(b"not-a-binding"));
    assert_eq!(surplus,Err(BcmBridge::ByteChunkMaterializeBindingRefusalV4::SurplusBinding));
    let missing=BcmBridge::resource_one().engrave(None);
    assert_eq!(missing,Err(BcmBridge::ByteChunkMaterializeBindingRefusalV4::MissingBinding));
}
"#;
    let output = run_generated_artifact("binding-arity-refusal", program);
    assert!(
        output.status.success(),
        "generated artifact stderr: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    assert!(output.stdout.is_empty(), "binding refusal emitted artifact bytes");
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
