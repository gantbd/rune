//! Generation-N Rust target for the one bounded BCM4 bootstrap constructor.
//!
//! The surface here is deliberately closed: one parser/typed node, RQ4 and
//! BI4 codecs, the total Invoke classifier, and RC4 Engrave output. It is not
//! a general byte, resource, or codec framework.

use sha2::{Digest, Sha256};

pub const TYPED_IR_TAG: u32 = 0x4243_4d34;
pub const VERSION: u16 = 4;
pub const MAX_OUTPUT: u64 = 4096;
pub const MAX_LITERAL_INPUT: u64 = 4097;
pub const RC4_PREFIX_LEN: usize = 100;

const RQ4_MAGIC: &[u8; 8] = b"RBCMRQ04";
const IR4_MAGIC: &[u8; 8] = b"RBCMIR04";
const BI4_MAGIC: &[u8; 8] = b"RBCMBI04";
const RC4_MAGIC: &[u8; 8] = b"RBCMRC04";
const ZERO32: [u8; 32] = [0; 32];

pub type Digest32 = [u8; 32];

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Source {
    Literal(Vec<u8>),
    ResourceSlice {
        identity: Digest32,
        resource_length: u64,
        offset: u64,
        length: u64,
    },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TypedIr {
    pub tag: u32,
    pub source: Source,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Ir4 {
    bytes: Vec<u8>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Ir4Error {
    BadMagic,
    UnsupportedVersion,
    WrongTypedTag,
    UnknownSourceTag,
    MalformedPayload,
    TrailingBytes,
}

impl Ir4 {
    pub fn from_typed_ir(ir: &TypedIr) -> Self {
        let mut bytes = Vec::new();
        bytes.extend_from_slice(IR4_MAGIC);
        bytes.extend_from_slice(&VERSION.to_be_bytes());
        bytes.extend_from_slice(&TYPED_IR_TAG.to_be_bytes());
        match &ir.source {
            Source::Literal(payload) => {
                bytes.push(0);
                bytes.extend_from_slice(&(payload.len() as u32).to_be_bytes());
                bytes.extend_from_slice(payload);
            }
            Source::ResourceSlice {
                identity,
                resource_length,
                offset,
                length,
            } => {
                bytes.push(1);
                bytes.extend_from_slice(identity);
                bytes.extend_from_slice(&resource_length.to_be_bytes());
                bytes.extend_from_slice(&offset.to_be_bytes());
                bytes.extend_from_slice(&length.to_be_bytes());
            }
        }
        Self { bytes }
    }

    pub fn decode(bytes: &[u8]) -> Result<Self, Ir4Error> {
        if bytes.len() < 8 || &bytes[..8] != IR4_MAGIC {
            return Err(Ir4Error::BadMagic);
        }
        if bytes.len() < 10 || bytes[8..10] != VERSION.to_be_bytes() {
            return Err(Ir4Error::UnsupportedVersion);
        }
        if bytes.len() < 14 || bytes[10..14] != TYPED_IR_TAG.to_be_bytes() {
            return Err(Ir4Error::WrongTypedTag);
        }
        let tag = *bytes.get(14).ok_or(Ir4Error::UnknownSourceTag)?;
        let payload = &bytes[15..];
        match tag {
            0 => {
                let encoded = payload.get(..4).ok_or(Ir4Error::MalformedPayload)?;
                let n = u32::from_be_bytes(encoded.try_into().expect("four bytes")) as usize;
                if n > MAX_LITERAL_INPUT as usize {
                    return Err(Ir4Error::MalformedPayload);
                }
                if payload.len() < 4usize.saturating_add(n) {
                    return Err(Ir4Error::MalformedPayload);
                }
                if payload.len() != 4 + n {
                    return Err(Ir4Error::TrailingBytes);
                }
            }
            1 => {
                if payload.len() < 56 {
                    return Err(Ir4Error::MalformedPayload);
                }
                if payload.len() != 56 {
                    return Err(Ir4Error::TrailingBytes);
                }
            }
            _ => return Err(Ir4Error::UnknownSourceTag),
        }
        Ok(Self {
            bytes: bytes.to_vec(),
        })
    }

    pub fn as_bytes(&self) -> &[u8] {
        &self.bytes
    }

    pub fn node_identity(&self) -> Digest32 {
        sha256(&self.bytes)
    }

    pub fn derive_request(&self) -> Vec<u8> {
        let mut request = Vec::with_capacity(self.bytes.len().saturating_sub(4));
        request.extend_from_slice(RQ4_MAGIC);
        request.extend_from_slice(&VERSION.to_be_bytes());
        request.extend_from_slice(&self.bytes[14..]);
        request
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ParseError {
    Malformed,
    NonCanonicalHex,
    LiteralTooLong,
    NonCanonicalU64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Channel {
    Success = 0,
    Identity = 1,
    Range = 2,
    Refusal = 3,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Outcome {
    pub channel: Channel,
    pub code: u8,
    pub fact0: u64,
    pub fact1: u64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Counters {
    pub structural_phase_steps: u8,
    pub payload_work: u64,
    pub output_memory: u64,
    pub terminal_count: u8,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Engraved {
    pub receipt: Vec<u8>,
    pub outcome: Outcome,
    pub output: Vec<u8>,
    pub counters: Counters,
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct Request {
    source: Source,
    requested_n: u64,
    decode_steps: u8,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Failure {
    outcome: Outcome,
    steps: u8,
}

/// Parse the exact closed BCM4 source form into its typed IR node.
pub fn parse_typed_ir(input: &str) -> Result<TypedIr, ParseError> {
    let tokens = tokenize(input)?;
    let source = match tokens.as_slice() {
        [a, b, c, literal, d, hex, value, e, f, g]
            if a == "("
                && b == "byte-chunk-materialize-v4"
                && c == "("
                && literal == "literal"
                && d == "("
                && hex == "hex"
                && e == ")"
                && f == ")"
                && g == ")" =>
        {
            Source::Literal(parse_hex(value, Some(MAX_LITERAL_INPUT as usize))?)
        }
        [a, b, c, literal, d, hex, e, f, g]
            if a == "("
                && b == "byte-chunk-materialize-v4"
                && c == "("
                && literal == "literal"
                && d == "("
                && hex == "hex"
                && e == ")"
                && f == ")"
                && g == ")" =>
        {
            Source::Literal(Vec::new())
        }
        _ => parse_resource(&tokens)?,
    };
    Ok(TypedIr {
        tag: TYPED_IR_TAG,
        source,
    })
}

fn parse_resource(tokens: &[String]) -> Result<Source, ParseError> {
    let mut at = 0;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "byte-chunk-materialize-v4")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "resource-slice")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "identity")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "sha256")?;
    let digest = atom(tokens, &mut at)?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "resource-length")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "u64")?;
    let resource_length = atom(tokens, &mut at)?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "offset")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "u64")?;
    let offset = atom(tokens, &mut at)?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "length")?;
    expect(tokens, &mut at, "(")?;
    expect(tokens, &mut at, "u64")?;
    let length = atom(tokens, &mut at)?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, ")")?;
    expect(tokens, &mut at, ")")?;
    if at != tokens.len() {
        return Err(ParseError::Malformed);
    }
    let digest = parse_hex(digest, None)?;
    if digest.len() != 32 {
        return Err(ParseError::NonCanonicalHex);
    }
    let mut identity = [0; 32];
    identity.copy_from_slice(&digest);
    Ok(Source::ResourceSlice {
        identity,
        resource_length: parse_u64(resource_length)?,
        offset: parse_u64(offset)?,
        length: parse_u64(length)?,
    })
}

fn tokenize(input: &str) -> Result<Vec<String>, ParseError> {
    let mut tokens = Vec::new();
    let mut atom = String::new();
    for byte in input.bytes() {
        match byte {
            b'(' | b')' => {
                if !atom.is_empty() {
                    tokens.push(std::mem::take(&mut atom));
                }
                tokens.push(char::from(byte).to_string());
            }
            b' ' | b'\t' | b'\r' | b'\n' => {
                if !atom.is_empty() {
                    tokens.push(std::mem::take(&mut atom));
                }
            }
            0x21..=0x7e => atom.push(char::from(byte)),
            _ => return Err(ParseError::Malformed),
        }
    }
    if !atom.is_empty() {
        tokens.push(atom);
    }
    Ok(tokens)
}

fn expect(tokens: &[String], at: &mut usize, value: &str) -> Result<(), ParseError> {
    if tokens.get(*at).map(String::as_str) != Some(value) {
        return Err(ParseError::Malformed);
    }
    *at += 1;
    Ok(())
}

fn atom<'a>(tokens: &'a [String], at: &mut usize) -> Result<&'a str, ParseError> {
    let value = tokens.get(*at).ok_or(ParseError::Malformed)?;
    if value == "(" || value == ")" {
        return Err(ParseError::Malformed);
    }
    *at += 1;
    Ok(value)
}

fn parse_hex(value: &str, max: Option<usize>) -> Result<Vec<u8>, ParseError> {
    if !value.len().is_multiple_of(2)
        || !value
            .bytes()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
    {
        return Err(ParseError::NonCanonicalHex);
    }
    if max.is_some_and(|bound| value.len() / 2 > bound) {
        return Err(ParseError::LiteralTooLong);
    }
    let nibble = |byte: u8| {
        if byte <= b'9' {
            byte - b'0'
        } else {
            byte - b'a' + 10
        }
    };
    Ok(value
        .as_bytes()
        .chunks_exact(2)
        .map(|pair| (nibble(pair[0]) << 4) | nibble(pair[1]))
        .collect())
}

fn parse_u64(value: &str) -> Result<u64, ParseError> {
    if value.is_empty()
        || (value.len() > 1 && value.starts_with('0'))
        || !value.bytes().all(|byte| byte.is_ascii_digit())
    {
        return Err(ParseError::NonCanonicalU64);
    }
    value.parse().map_err(|_| ParseError::NonCanonicalU64)
}

/// Encode the typed node as canonical RQ4 bytes.
pub fn encode_request(ir: &TypedIr) -> Vec<u8> {
    let mut out = Vec::new();
    out.extend_from_slice(RQ4_MAGIC);
    out.extend_from_slice(&VERSION.to_be_bytes());
    match &ir.source {
        Source::Literal(bytes) => {
            out.push(0);
            out.extend_from_slice(&(bytes.len() as u32).to_be_bytes());
            out.extend_from_slice(bytes);
        }
        Source::ResourceSlice {
            identity,
            resource_length,
            offset,
            length,
        } => {
            out.push(1);
            out.extend_from_slice(identity);
            out.extend_from_slice(&resource_length.to_be_bytes());
            out.extend_from_slice(&offset.to_be_bytes());
            out.extend_from_slice(&length.to_be_bytes());
        }
    }
    out
}

/// Encode canonical BI4 bytes for a resource observation.
pub fn encode_binding(
    identity: Digest32,
    resource_length: u64,
    offset: u64,
    requested_n: u64,
    encoded_length: u32,
    observed: &[u8],
) -> Vec<u8> {
    let mut out = Vec::with_capacity(70usize.saturating_add(observed.len()));
    out.extend_from_slice(BI4_MAGIC);
    out.extend_from_slice(&VERSION.to_be_bytes());
    out.extend_from_slice(&identity);
    out.extend_from_slice(&resource_length.to_be_bytes());
    out.extend_from_slice(&offset.to_be_bytes());
    out.extend_from_slice(&requested_n.to_be_bytes());
    out.extend_from_slice(&encoded_length.to_be_bytes());
    out.extend_from_slice(observed);
    out
}

/// Execute the total BCM4 Invoke classifier.
pub fn invoke(request: &[u8], binding: Option<&[u8]>) -> (Outcome, Vec<u8>, Counters) {
    let request = match decode_request(request) {
        Ok(request) => request,
        Err(failure) => return failure_result(failure.outcome, failure.steps, 1),
    };
    match request.source {
        Source::Literal(output) => {
            if request.requested_n > MAX_OUTPUT {
                failure_result(
                    outcome(Channel::Refusal, 1, request.requested_n, MAX_OUTPUT),
                    request.decode_steps + 1,
                    request.requested_n.saturating_add(1),
                )
            } else {
                success_result(output, request.decode_steps + 2)
            }
        }
        Source::ResourceSlice {
            identity,
            resource_length,
            offset,
            length,
        } => invoke_resource(
            request.decode_steps,
            identity,
            resource_length,
            offset,
            length,
            binding,
        ),
    }
}

fn invoke_resource(
    steps: u8,
    identity: Digest32,
    resource_length: u64,
    offset: u64,
    requested_n: u64,
    binding: Option<&[u8]>,
) -> (Outcome, Vec<u8>, Counters) {
    let Some(binding) = binding else {
        return failure_result(outcome(Channel::Identity, 1, requested_n, 0), steps + 1, 1);
    };
    if let Some((ordinal, index)) =
        descriptor_mismatch(binding, identity, resource_length, offset, requested_n)
    {
        return failure_result(outcome(Channel::Identity, 2, ordinal, index), steps + 2, 1);
    }
    let encoded_length = u32::from_be_bytes(binding[66..70].try_into().expect("checked BI4"));
    let observed = &binding[70..];
    let actual_length = u64::try_from(observed.len()).unwrap_or(u64::MAX);
    if u64::from(encoded_length) != actual_length {
        return failure_result(
            outcome(
                Channel::Identity,
                3,
                u64::from(encoded_length),
                actual_length,
            ),
            steps + 3,
            1,
        );
    }
    if actual_length != requested_n {
        return failure_result(
            outcome(Channel::Identity, 3, actual_length, requested_n),
            steps + 4,
            1,
        );
    }
    let work = actual_length.saturating_add(1);
    if sha256(observed) != identity {
        return failure_result(
            outcome(Channel::Identity, 4, requested_n, 0),
            steps + 5,
            work,
        );
    }
    let Some(end) = offset.checked_add(requested_n) else {
        return failure_result(
            outcome(Channel::Range, 1, offset, requested_n),
            steps + 6,
            work,
        );
    };
    if end > resource_length {
        return failure_result(
            outcome(Channel::Range, 2, end, resource_length),
            steps + 7,
            work,
        );
    }
    if requested_n > MAX_OUTPUT {
        return failure_result(
            outcome(Channel::Refusal, 1, requested_n, MAX_OUTPUT),
            steps + 8,
            work,
        );
    }
    success_result(observed.to_vec(), steps + 9)
}

fn descriptor_mismatch(
    binding: &[u8],
    identity: Digest32,
    resource_length: u64,
    offset: u64,
    requested_n: u64,
) -> Option<(u64, u64)> {
    let fields: [(u64, usize, &[u8]); 6] = [
        (1, 0, BI4_MAGIC),
        (2, 8, &VERSION.to_be_bytes()),
        (3, 10, &identity),
        (4, 42, &resource_length.to_be_bytes()),
        (5, 50, &offset.to_be_bytes()),
        (6, 58, &requested_n.to_be_bytes()),
    ];
    for (ordinal, start, expected) in fields {
        for (index, expected_byte) in expected.iter().enumerate() {
            if binding.get(start + index) != Some(expected_byte) {
                return Some((ordinal, index as u64));
            }
        }
    }
    if binding.len() < 70 {
        return Some((7, binding.len().saturating_sub(66) as u64));
    }
    None
}

/// Execute Invoke and serialize its exact RC4 Engrave receipt.
pub fn engrave(request: &[u8], binding: Option<&[u8]>) -> Engraved {
    let request_digest = sha256(request);
    let binding_digest = binding.map_or(ZERO32, sha256);
    let (outcome, output, counters) = invoke(request, binding);
    let receipt = encode_receipt(request_digest, binding_digest, outcome, &output);
    Engraved {
        receipt,
        outcome,
        output,
        counters,
    }
}

fn decode_request(input: &[u8]) -> Result<Request, Failure> {
    for (index, expected) in RQ4_MAGIC.iter().enumerate() {
        match input.get(index) {
            Some(observed) if observed == expected => {}
            Some(observed) => {
                return Err(failure(
                    Channel::Refusal,
                    2,
                    index as u64,
                    u64::from(*observed),
                    1,
                ))
            }
            None => return Err(failure(Channel::Refusal, 2, index as u64, 256, 1)),
        }
    }
    let available_version = input.len().saturating_sub(8).min(2);
    let mut version_bytes = [0; 2];
    version_bytes[..available_version].copy_from_slice(&input[8..8 + available_version]);
    if available_version < 2 || version_bytes != VERSION.to_be_bytes() {
        return Err(failure(
            Channel::Refusal,
            3,
            u64::from(u16::from_be_bytes(version_bytes)),
            available_version as u64,
            2,
        ));
    }
    let Some(tag) = input.get(10).copied() else {
        return Err(failure(Channel::Refusal, 4, 256, 0, 3));
    };
    if tag > 1 {
        return Err(failure(Channel::Refusal, 4, u64::from(tag), 0, 3));
    }
    let payload = &input[11..];
    let required = if tag == 0 { 4 } else { 56 };
    if payload.len() < required {
        return Err(failure(
            Channel::Refusal,
            5,
            required as u64,
            payload.len() as u64,
            4,
        ));
    }
    if tag == 0 {
        let requested_n = u64::from(u32::from_be_bytes(
            payload[..4].try_into().expect("literal prefix checked"),
        ));
        let available = payload.len() - 4;
        if requested_n > MAX_LITERAL_INPUT || available < requested_n as usize {
            return Err(failure(
                Channel::Refusal,
                6,
                requested_n,
                available as u64,
                5,
            ));
        }
        let expected_total = 15u64 + requested_n;
        if input.len() as u64 != expected_total {
            return Err(failure(
                Channel::Refusal,
                7,
                expected_total,
                input.len() as u64,
                6,
            ));
        }
        Ok(Request {
            source: Source::Literal(payload[4..].to_vec()),
            requested_n,
            decode_steps: 6,
        })
    } else {
        if input.len() != 67 {
            return Err(failure(Channel::Refusal, 7, 67, input.len() as u64, 5));
        }
        let mut identity = [0; 32];
        identity.copy_from_slice(&payload[..32]);
        let resource_length = be_u64(&payload[32..40]);
        let offset = be_u64(&payload[40..48]);
        let requested_n = be_u64(&payload[48..56]);
        Ok(Request {
            source: Source::ResourceSlice {
                identity,
                resource_length,
                offset,
                length: requested_n,
            },
            requested_n,
            decode_steps: 5,
        })
    }
}

fn outcome(channel: Channel, code: u8, fact0: u64, fact1: u64) -> Outcome {
    Outcome {
        channel,
        code,
        fact0,
        fact1,
    }
}

fn failure(channel: Channel, code: u8, fact0: u64, fact1: u64, steps: u8) -> Failure {
    Failure {
        outcome: outcome(channel, code, fact0, fact1),
        steps,
    }
}

fn success_result(output: Vec<u8>, steps: u8) -> (Outcome, Vec<u8>, Counters) {
    let n = output.len() as u64;
    (
        outcome(Channel::Success, 0, n, MAX_OUTPUT),
        output,
        Counters {
            structural_phase_steps: steps,
            payload_work: n + 1,
            output_memory: RC4_PREFIX_LEN as u64 + n,
            terminal_count: 1,
        },
    )
}

fn failure_result(outcome: Outcome, steps: u8, work: u64) -> (Outcome, Vec<u8>, Counters) {
    (
        outcome,
        Vec::new(),
        Counters {
            structural_phase_steps: steps,
            payload_work: work,
            output_memory: RC4_PREFIX_LEN as u64,
            terminal_count: 1,
        },
    )
}

fn encode_receipt(
    request_digest: Digest32,
    binding_digest: Digest32,
    result: Outcome,
    output: &[u8],
) -> Vec<u8> {
    let total = RC4_PREFIX_LEN
        .checked_add(output.len())
        .expect("BCM4 output is bounded");
    let mut receipt = Vec::with_capacity(total);
    receipt.extend_from_slice(RC4_MAGIC);
    receipt.extend_from_slice(&VERSION.to_be_bytes());
    receipt.extend_from_slice(&request_digest);
    receipt.extend_from_slice(&binding_digest);
    receipt.push(result.channel as u8);
    receipt.push(result.code);
    receipt.extend_from_slice(&result.fact0.to_be_bytes());
    receipt.extend_from_slice(&result.fact1.to_be_bytes());
    receipt.extend_from_slice(&(output.len() as u64).to_be_bytes());
    debug_assert_eq!(receipt.len(), RC4_PREFIX_LEN);
    receipt.extend_from_slice(output);
    receipt
}

fn be_u64(bytes: &[u8]) -> u64 {
    u64::from_be_bytes(bytes.try_into().expect("eight-byte field"))
}

fn sha256(bytes: &[u8]) -> Digest32 {
    Sha256::digest(bytes).into()
}
