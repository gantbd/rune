use sha2::{Digest, Sha256};
use shared::byte_chunk_materialize_v4::{
    encode_binding, encode_request, engrave, parse_typed_ir, Channel, ParseError, Source, TypedIr,
    MAX_OUTPUT, RC4_PREFIX_LEN, TYPED_IR_TAG,
};

const RQ: &[u8; 8] = b"RBCMRQ04";
const BI: &[u8; 8] = b"RBCMBI04";

fn digest(bytes: &[u8]) -> [u8; 32] {
    Sha256::digest(bytes).into()
}

fn literal(n: u32, bytes: &[u8]) -> Vec<u8> {
    let mut request = Vec::from(RQ.as_slice());
    request.extend_from_slice(&4u16.to_be_bytes());
    request.push(0);
    request.extend_from_slice(&n.to_be_bytes());
    request.extend_from_slice(bytes);
    request
}

fn resource(identity: [u8; 32], resource_length: u64, offset: u64, n: u64) -> Vec<u8> {
    encode_request(&TypedIr {
        tag: TYPED_IR_TAG,
        source: Source::ResourceSlice {
            identity,
            resource_length,
            offset,
            length: n,
        },
    })
}

fn facts(result: &shared::byte_chunk_materialize_v4::Engraved) -> (Channel, u8, u64, u64) {
    (
        result.outcome.channel,
        result.outcome.code,
        result.outcome.fact0,
        result.outcome.fact1,
    )
}

fn assert_failure(result: &shared::byte_chunk_materialize_v4::Engraved) {
    assert_ne!(result.outcome.channel, Channel::Success);
    assert!(result.output.is_empty());
    assert_eq!(result.receipt.len(), RC4_PREFIX_LEN);
    assert_eq!(&result.receipt[..8], b"RBCMRC04");
    assert_eq!(
        u64::from_be_bytes(result.receipt[92..100].try_into().unwrap()),
        0
    );
    assert_eq!(result.counters.output_memory, 100);
    assert_eq!(result.counters.terminal_count, 1);
    assert!(result.counters.structural_phase_steps <= 16);
}

#[test]
fn closed_parser_and_typed_tag() {
    assert_eq!(
        parse_typed_ir("(byte-chunk-materialize-v4 (literal (hex 00ff)))").unwrap(),
        TypedIr {
            tag: 0x4243_4d34,
            source: Source::Literal(vec![0, 255]),
        }
    );
    let id = "ab".repeat(32);
    let source = format!(
        "(byte-chunk-materialize-v4 (resource-slice (identity (sha256 {id})) (resource-length (u64 9)) (offset (u64 8)) (length (u64 1))))"
    );
    assert!(matches!(
        parse_typed_ir(&source).unwrap().source,
        Source::ResourceSlice {
            resource_length: 9,
            offset: 8,
            length: 1,
            ..
        }
    ));
    assert_eq!(
        parse_typed_ir("(byte-chunk-materialize-v4 (literal (hex FF)))"),
        Err(ParseError::NonCanonicalHex)
    );
    assert_eq!(
        parse_typed_ir(&format!(
            "(byte-chunk-materialize-v4 (literal (hex {})))",
            "00".repeat(4098)
        )),
        Err(ParseError::LiteralTooLong)
    );
    let leading_zero = format!(
        "(byte-chunk-materialize-v4 (resource-slice (identity (sha256 {id})) (resource-length (u64 09)) (offset (u64 0)) (length (u64 1))))"
    );
    assert_eq!(
        parse_typed_ir(&leading_zero),
        Err(ParseError::NonCanonicalU64)
    );
}

#[test]
fn rc4_success_total_is_100_plus_n() {
    for n in [0usize, 1, 4096] {
        let bytes = vec![0x5a; n];
        let result = engrave(&literal(n as u32, &bytes), None);
        assert_eq!(facts(&result), (Channel::Success, 0, n as u64, MAX_OUTPUT));
        assert_eq!(result.receipt.len(), 100 + n);
        assert_eq!(&result.receipt[100..], bytes);
        assert_eq!(result.counters.payload_work, n as u64 + 1);
        assert_eq!(result.counters.output_memory, n as u64 + 100);
        assert_eq!(&result.receipt[42..74], &[0; 32]);
    }
}

#[test]
fn rq4_first_refusal_facts_are_total() {
    let bad_magic = engrave(b"RX", None);
    assert_eq!(facts(&bad_magic), (Channel::Refusal, 2, 1, u64::from(b'X')));

    let missing_magic = engrave(b"RBC", None);
    assert_eq!(facts(&missing_magic), (Channel::Refusal, 2, 3, 256));

    let mut no_version = Vec::from(RQ.as_slice());
    assert_eq!(
        facts(&engrave(&no_version, None)),
        (Channel::Refusal, 3, 0, 0)
    );
    no_version.push(0x12);
    assert_eq!(
        facts(&engrave(&no_version, None)),
        (Channel::Refusal, 3, 0x1200, 1)
    );
    no_version.push(0x34);
    assert_eq!(
        facts(&engrave(&no_version, None)),
        (Channel::Refusal, 3, 0x1234, 2)
    );

    let mut missing_tag = Vec::from(RQ.as_slice());
    missing_tag.extend_from_slice(&4u16.to_be_bytes());
    assert_eq!(
        facts(&engrave(&missing_tag, None)),
        (Channel::Refusal, 4, 256, 0)
    );
    missing_tag.push(9);
    assert_eq!(
        facts(&engrave(&missing_tag, None)),
        (Channel::Refusal, 4, 9, 0)
    );

    let mut short_literal = Vec::from(RQ.as_slice());
    short_literal.extend_from_slice(&4u16.to_be_bytes());
    short_literal.push(0);
    short_literal.extend_from_slice(&[0, 0]);
    assert_eq!(
        facts(&engrave(&short_literal, None)),
        (Channel::Refusal, 5, 4, 2)
    );

    let mut short_resource = Vec::from(RQ.as_slice());
    short_resource.extend_from_slice(&4u16.to_be_bytes());
    short_resource.push(1);
    short_resource.extend_from_slice(&[0; 55]);
    assert_eq!(
        facts(&engrave(&short_resource, None)),
        (Channel::Refusal, 5, 56, 55)
    );

    assert_eq!(
        facts(&engrave(&literal(4098, &[]), None)),
        (Channel::Refusal, 6, 4098, 0)
    );
    assert_eq!(
        facts(&engrave(&literal(2, &[1]), None)),
        (Channel::Refusal, 6, 2, 1)
    );
    assert_eq!(
        facts(&engrave(&literal(1, &[1, 2]), None)),
        (Channel::Refusal, 7, 16, 17)
    );
    let mut trailing_resource = resource([0; 32], 0, 0, 0);
    trailing_resource.push(0);
    assert_eq!(
        facts(&engrave(&trailing_resource, None)),
        (Channel::Refusal, 7, 67, 68)
    );
}

#[test]
fn identity_fact_matrix_is_exact() {
    let observed = b"x";
    let id = digest(observed);
    let request = resource(id, 1, 0, 1);

    let missing = engrave(&request, None);
    assert_eq!(facts(&missing), (Channel::Identity, 1, 1, 0));

    let canonical = encode_binding(id, 1, 0, 1, 1, observed);
    let fields = [
        (1, 0usize, 8usize),
        (2, 8, 2),
        (3, 10, 32),
        (4, 42, 8),
        (5, 50, 8),
        (6, 58, 8),
    ];
    for (ordinal, start, width) in fields {
        for index in [0usize, width - 1] {
            let mut changed = canonical.clone();
            changed[start + index] ^= 0xff;
            assert_eq!(
                facts(&engrave(&request, Some(&changed))),
                (Channel::Identity, 2, ordinal, index as u64)
            );
        }
        for available in 0..width {
            let truncated = &canonical[..start + available];
            assert_eq!(
                facts(&engrave(&request, Some(truncated))),
                (Channel::Identity, 2, ordinal, available as u64)
            );
        }
    }
    for available in 0..4usize {
        let truncated = &canonical[..66 + available];
        assert_eq!(
            facts(&engrave(&request, Some(truncated))),
            (Channel::Identity, 2, 7, available as u64)
        );
    }

    let encoded_vs_actual = encode_binding(id, 1, 0, 1, 2, observed);
    assert_eq!(
        facts(&engrave(&request, Some(&encoded_vs_actual))),
        (Channel::Identity, 3, 2, 1)
    );

    let request_two = resource(id, 2, 0, 2);
    let actual_vs_requested = encode_binding(id, 2, 0, 2, 1, observed);
    assert_eq!(
        facts(&engrave(&request_two, Some(&actual_vs_requested))),
        (Channel::Identity, 3, 1, 2)
    );

    let bad_digest_request = resource([0; 32], 1, 0, 1);
    let bad_digest_binding = encode_binding([0; 32], 1, 0, 1, 1, observed);
    assert_eq!(
        facts(&engrave(&bad_digest_request, Some(&bad_digest_binding))),
        (Channel::Identity, 4, 1, 0)
    );
}

#[test]
fn identity_precedes_range_and_range_precedes_bound() {
    let observed = vec![0x33; 4097];
    let id = digest(&observed);
    let request = resource(id, 4097, 0, 4097);

    let bad_length = encode_binding(id, 4097, 0, 4097, 4096, &observed);
    assert_eq!(
        facts(&engrave(&request, Some(&bad_length))),
        (Channel::Identity, 3, 4096, 4097)
    );

    let oob_request = resource(id, 4096, 0, 4097);
    let oob_binding = encode_binding(id, 4096, 0, 4097, 4097, &observed);
    assert_eq!(
        facts(&engrave(&oob_request, Some(&oob_binding))),
        (Channel::Range, 2, 4097, 4096)
    );

    let valid_binding = encode_binding(id, 4097, 0, 4097, 4097, &observed);
    let bounded = engrave(&request, Some(&valid_binding));
    assert_eq!(facts(&bounded), (Channel::Refusal, 1, 4097, 4096));
    assert_failure(&bounded);
}

#[test]
fn range_facts_and_resource_success_are_exact() {
    let observed = b"z";
    let id = digest(observed);

    let overflow_request = resource(id, u64::MAX, u64::MAX, 1);
    let overflow_binding = encode_binding(id, u64::MAX, u64::MAX, 1, 1, observed);
    assert_eq!(
        facts(&engrave(&overflow_request, Some(&overflow_binding))),
        (Channel::Range, 1, u64::MAX, 1)
    );

    let request = resource(id, 7, 6, 1);
    let binding = encode_binding(id, 7, 6, 1, 1, observed);
    let success = engrave(&request, Some(&binding));
    assert_eq!(facts(&success), (Channel::Success, 0, 1, 4096));
    assert_eq!(success.output, observed);
    assert_eq!(success.receipt.len(), 101);
    assert_eq!(&success.receipt[10..42], digest(&request));
    assert_eq!(&success.receipt[42..74], digest(&binding));
    assert_eq!(success.counters.payload_work, 2);
}

#[test]
fn every_failure_has_zero_output_and_100_bytes() {
    let cases = [
        engrave(b"", None),
        engrave(&literal(4097, &vec![0; 4097]), None),
        engrave(&resource([0; 32], 0, 0, 0), None),
    ];
    for result in &cases {
        assert_failure(result);
    }
}

#[test]
fn descriptor_uses_lowest_ordinal_then_lowest_byte() {
    let observed = b"x";
    let id = digest(observed);
    let request = resource(id, 1, 0, 1);
    let mut binding = encode_binding(id, 1, 0, 1, 1, observed);
    binding[1] ^= 1;
    binding[0] ^= 1;
    binding[10] ^= 1;
    assert_eq!(
        facts(&engrave(&request, Some(&binding))),
        (Channel::Identity, 2, 1, 0)
    );
    assert_eq!(&binding[..8].len(), &BI.len());
}
