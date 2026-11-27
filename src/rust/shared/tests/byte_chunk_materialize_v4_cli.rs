use sha2::{Digest, Sha256};
use shared::byte_chunk_materialize_v4::{
    encode_binding, encode_request, engrave, Source, TypedIr, TYPED_IR_TAG,
};
use std::path::PathBuf;
use std::process::Command;
use std::sync::atomic::{AtomicU64, Ordering};

const RQ4_MAGIC: &[u8; 8] = b"RBCMRQ04";
static NONCE: AtomicU64 = AtomicU64::new(0);

fn literal_request(n: u32, payload: &[u8]) -> Vec<u8> {
    let mut request = Vec::from(RQ4_MAGIC.as_slice());
    request.extend_from_slice(&4u16.to_be_bytes());
    request.push(0);
    request.extend_from_slice(&n.to_be_bytes());
    request.extend_from_slice(payload);
    request
}

fn fixture_path(label: &str) -> PathBuf {
    let nonce = NONCE.fetch_add(1, Ordering::Relaxed);
    std::env::temp_dir().join(format!(
        "bcm4-rust-cli-{}-{nonce}-{label}.bin",
        std::process::id()
    ))
}

fn assert_cli_matches_library(label: &str, request: &[u8]) {
    let path = fixture_path(label);
    std::fs::write(&path, request).expect("write isolated request fixture");
    let output = Command::new(env!("CARGO_BIN_EXE_bcm4-engrave"))
        .arg(&path)
        .output()
        .expect("invoke BCM4 Rust CLI");
    std::fs::remove_file(&path).expect("remove isolated request fixture");

    assert!(
        output.status.success(),
        "stderr: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    assert!(output.stderr.is_empty());
    assert_eq!(output.stdout, engrave(request, None).receipt);
}

fn assert_cli_with_binding_matches_library(label: &str, request: &[u8], binding: &[u8]) {
    let request_path = fixture_path(&format!("{label}-request"));
    let binding_path = fixture_path(&format!("{label}-binding"));
    std::fs::write(&request_path, request).expect("write isolated request fixture");
    std::fs::write(&binding_path, binding).expect("write isolated binding fixture");
    let output = Command::new(env!("CARGO_BIN_EXE_bcm4-engrave"))
        .arg(&request_path)
        .arg(&binding_path)
        .output()
        .expect("invoke BCM4 Rust CLI with binding");
    std::fs::remove_file(&request_path).expect("remove isolated request fixture");
    std::fs::remove_file(&binding_path).expect("remove isolated binding fixture");

    assert!(
        output.status.success(),
        "stderr: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    assert!(output.stderr.is_empty());
    assert_eq!(output.stdout, engrave(request, Some(binding)).receipt);
}

#[test]
fn cli_receipts_equal_library_at_literal_boundaries() {
    for n in [0usize, 1, 4096, 4097] {
        let payload = vec![0x5a; n];
        assert_cli_matches_library(
            &format!("literal-{n}"),
            &literal_request(n as u32, &payload),
        );
    }
}

#[test]
fn cli_refusal_receipt_equals_library() {
    assert_cli_matches_library("bad-magic", b"not-RQ4");
}

#[test]
fn cli_optional_binding_receipt_equals_library() {
    let observed = b"x";
    let identity: [u8; 32] = Sha256::digest(observed).into();
    let request = encode_request(&TypedIr {
        tag: TYPED_IR_TAG,
        source: Source::ResourceSlice {
            identity,
            resource_length: 1,
            offset: 0,
            length: 1,
        },
    });
    let binding = encode_binding(identity, 1, 0, 1, 1, observed);
    assert_cli_with_binding_matches_library("resource-one", &request, &binding);
}
