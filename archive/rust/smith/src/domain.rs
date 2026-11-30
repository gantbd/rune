//! Closed generic domain artifact and deterministic Rust projection.
//!
//! The accepted algebra has no raw target text, templates, recursion, loops,
//! dynamic dispatch, reflection, or ambient effects. Scry validates its closed
//! syntax; this boundary resolves all named types and emits only known forms.

use shared::Value;
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
enum Ty {
    U8,
    U16,
    U32,
    U64,
    Bool,
    Unit,
    Named(String),
    Option(Box<Ty>),
    Result(Box<Ty>, Box<Ty>),
    Array(Box<Ty>, usize),
    BoundedSeq(Box<Ty>, usize),
    BoundedSet(Box<Ty>, usize),
    BoundedMap(Box<Ty>, Box<Ty>, usize),
    Pair(Box<Ty>, Box<Ty>),
    EffectRequest(String),
    ByteChunkMaterializeResultV4,
}
#[derive(Clone, Debug)]
struct Field {
    name: String,
    ty: Ty,
}
#[derive(Clone, Debug)]
enum ConstValue {
    U64(u64),
    Bytes(Vec<u8>),
}
#[derive(Clone, Debug)]
enum Decl {
    Newtype(String, Ty),
    Fixed(String, usize),
    Record(String, Vec<Field>),
    Enum(String, Vec<(String, Option<Ty>)>),
    Constant(String, Ty, ConstValue),
}
#[derive(Clone, Debug)]
struct Method {
    name: String,
    args: Vec<Field>,
    returns: Ty,
}
#[derive(Clone, Debug)]
struct Port {
    name: String,
    methods: Vec<Method>,
}
#[derive(Clone, Debug)]
enum Expr {
    Arg(String),
    Bool(bool),
    U64(u64),
    Construct(String, Vec<(String, Expr)>),
    Get(Box<Expr>, String),
    Variant(String, String, Option<Box<Expr>>),
    Newtype(String, Box<Expr>),
    Constant(String),
    Pair(Box<Expr>, Box<Expr>),
    First(Box<Expr>),
    Second(Box<Expr>),
    Eq(Box<Expr>, Box<Expr>),
    And(Vec<Expr>),
    Or(Vec<Expr>),
    Not(Box<Expr>),
    CheckedAdd(Box<Expr>, Box<Expr>),
    CheckedSub(Box<Expr>, Box<Expr>),
    Order(&'static str, Box<Expr>, Box<Expr>),
    If(Box<Expr>, Box<Expr>, Box<Expr>),
    Let(String, Box<Expr>, Box<Expr>),
    Match(Box<Expr>, Vec<(String, Option<String>, Expr)>),
    Call(String, Vec<Expr>),
    CallMethod(String, String, Vec<Expr>),
    EffectRequest(String, String, Vec<Expr>),
    Empty,
    SeqPush(Box<Expr>, Box<Expr>),
    SetInsert(Box<Expr>, Box<Expr>),
    SetRemove(Box<Expr>, Box<Expr>),
    MapInsert(Box<Expr>, Box<Expr>, Box<Expr>),
    MapGet(Box<Expr>, Box<Expr>),
    MapRemove(Box<Expr>, Box<Expr>),
    Contains(Box<Expr>, Box<Expr>),
    Len(Box<Expr>),
    Fold {
        collection: Box<Expr>,
        accumulator: String,
        initial: Box<Expr>,
        item: String,
        body: Box<Expr>,
    },
    Some(Box<Expr>),
    None,
    Ok(Box<Expr>),
    Err(Box<Expr>),
    ByteChunkMaterializeV4(shared::byte_chunk_materialize_v4::Ir4),
}
#[derive(Clone, Debug)]
struct Function {
    owner: Option<String>,
    name: String,
    args: Vec<Field>,
    returns: Ty,
    body: Expr,
}
#[derive(Clone, Debug)]
struct Codec {
    ty: Ty,
    encode: String,
    decode: String,
}
#[derive(Clone, Debug)]
pub struct Domain {
    name: String,
    module: String,
    decls: Vec<Decl>,
    ports: Vec<Port>,
    functions: Vec<Function>,
    codecs: Vec<Codec>,
}

impl Domain {
    pub fn bcm4_ir4(
        &self,
        entry: &str,
    ) -> Result<&shared::byte_chunk_materialize_v4::Ir4, String> {
        let function = self
            .functions
            .iter()
            .find(|function| function.owner.is_none() && function.name == entry)
            .ok_or_else(|| format!("unknown BCM4 entry {entry}"))?;
        if !function.args.is_empty()
            || function.returns != Ty::ByteChunkMaterializeResultV4
        {
            return Err(format!(
                "BCM4 entry {entry} must be zero-argument and return ByteChunkMaterializeResultV4"
            ));
        }
        match &function.body {
            Expr::ByteChunkMaterializeV4(ir4) => Ok(ir4),
            _ => Err(format!("BCM4 entry {entry} must evaluate exactly one BCM4 node")),
        }
    }

    pub fn bcm4_engrave(
        &self,
        entry: &str,
        binding: Option<&[u8]>,
    ) -> Result<shared::byte_chunk_materialize_v4::Engraved, String> {
        let request = self.bcm4_ir4(entry)?.derive_request();
        Ok(shared::byte_chunk_materialize_v4::engrave(
            &request, binding,
        ))
    }

    pub fn bcm4_embedded_ir4(&self, entry: &str) -> Result<Vec<u8>, String> {
        let ir4 = self.bcm4_ir4(entry)?;
        let length = u32::try_from(ir4.as_bytes().len())
            .map_err(|_| "BCM4 IR4 length exceeds U32".to_owned())?;
        let mut embedded = Vec::with_capacity(4 + ir4.as_bytes().len());
        embedded.extend_from_slice(&length.to_be_bytes());
        embedded.extend_from_slice(ir4.as_bytes());
        Ok(embedded)
    }

    pub fn bcm4_node_identity(
        &self,
        entry: &str,
    ) -> Result<shared::byte_chunk_materialize_v4::Digest32, String> {
        Ok(self.bcm4_ir4(entry)?.node_identity())
    }
}

fn list(v: &Value) -> Result<Vec<&Value>, String> {
    v.list_iter()
        .ok_or_else(|| "expected list".into())
        .map(|i| i.collect())
}
fn atom(v: &Value) -> Result<String, String> {
    if let Some(value) = v.as_symbol().or_else(|| v.as_name()) {
        return Ok(value.to_owned());
    }
    if let Some(value) = v.as_u64() {
        return Ok(value.to_string());
    }
    if let Some(value) = v.as_i64() {
        return Ok(value.to_string());
    }
    if let Some(value) = v.as_str() {
        return Ok(value.to_owned());
    }
    Err("expected atom".into())
}
fn form_head(xs: &[&Value]) -> Result<String, String> {
    xs.first()
        .ok_or_else(|| "empty form".into())
        .and_then(|v| atom(v))
}
fn ident(v: &str) -> Result<String, String> {
    let mut chars = v.chars();
    let Some(first) = chars.next() else {
        return Err("empty identifier".into());
    };
    if !(first.is_ascii_alphabetic() || first == '_')
        || !chars.all(|c| c.is_ascii_alphanumeric() || c == '_')
    {
        return Err(format!("invalid closed identifier {v:?}"));
    }
    if matches!(
        v,
        "self"
            | "Self"
            | "super"
            | "crate"
            | "mod"
            | "type"
            | "fn"
            | "enum"
            | "struct"
            | "trait"
            | "impl"
            | "match"
            | "loop"
            | "while"
            | "for"
            | "unsafe"
    ) {
        return Err(format!("reserved identifier {v:?}"));
    }
    Ok(v.into())
}
fn ty(v: &Value) -> Result<Ty, String> {
    if let Ok(a) = atom(v) {
        return Ok(match a.as_str() {
            "u8" => Ty::U8,
            "u16" => Ty::U16,
            "u32" => Ty::U32,
            "u64" => Ty::U64,
            "bool" => Ty::Bool,
            "unit" => Ty::Unit,
            "ByteChunkMaterializeResultV4" => Ty::ByteChunkMaterializeResultV4,
            _ => Ty::Named(ident(&a)?),
        });
    }
    let xs = list(v)?;
    match (form_head(&xs)?.as_str(), xs.as_slice()) {
        ("option", [_, a]) => Ok(Ty::Option(Box::new(ty(a)?))),
        ("result", [_, a, b]) => Ok(Ty::Result(Box::new(ty(a)?), Box::new(ty(b)?))),
        ("array", [_, a, n]) => {
            let n = atom(n)?
                .parse::<usize>()
                .map_err(|_| "array bound must be integer")?;
            if n == 0 || n > 1_048_576 {
                return Err("array bound outside 1..=1048576".into());
            }
            let inner = ty(a)?;
            if inner != Ty::U8 {
                return Err("version-one arrays are bounded byte arrays only".into());
            }
            Ok(Ty::Array(Box::new(inner), n))
        }
        ("bounded-seq", [_, a, n]) | ("bounded-set", [_, a, n]) => {
            let bound = atom(n)?
                .parse::<usize>()
                .map_err(|_| "collection bound must be integer")?;
            if bound == 0 || bound > 65_536 {
                return Err("collection bound outside 1..=65536".into());
            }
            let inner = Box::new(ty(a)?);
            Ok(if form_head(&xs)? == "bounded-seq" {
                Ty::BoundedSeq(inner, bound)
            } else {
                Ty::BoundedSet(inner, bound)
            })
        }
        ("bounded-map", [_, k, value, n]) => {
            let bound = atom(n)?
                .parse::<usize>()
                .map_err(|_| "map bound must be integer")?;
            if bound == 0 || bound > 65_536 {
                return Err("map bound outside 1..=65536".into());
            }
            Ok(Ty::BoundedMap(
                Box::new(ty(k)?),
                Box::new(ty(value)?),
                bound,
            ))
        }
        ("pair", [_, left, right]) => Ok(Ty::Pair(Box::new(ty(left)?), Box::new(ty(right)?))),
        ("effect-request", [_, port]) => Ok(Ty::EffectRequest(ident(&atom(port)?)?)),
        _ => Err("unknown type expression".into()),
    }
}
fn field(v: &Value, expected: &str) -> Result<Field, String> {
    let xs = list(v)?;
    if form_head(&xs)? != expected || xs.len() != 3 {
        return Err(format!("expected ({expected} NAME TYPE)"));
    }
    Ok(Field {
        name: ident(&atom(xs[1])?)?,
        ty: ty(xs[2])?,
    })
}
fn expr(v: &Value) -> Result<Expr, String> {
    let xs = list(v)?;
    let h = form_head(&xs)?;
    match (h.as_str(), xs.as_slice()) {
        ("domain-expr", [_, kind, static_type, embedded, node_identity])
            if atom(kind)? == "ByteChunkMaterializeV4" =>
        {
            bcm4_ir_expr(static_type, embedded, node_identity)
        }
        ("byte-chunk-materialize-v4", [_, source]) => bcm4_expr(source),
        ("arg", [_, n]) => Ok(Expr::Arg(ident(&atom(n)?)?)),
        ("bool", [_, v]) => match atom(v)?.as_str() {
            "true" => Ok(Expr::Bool(true)),
            "false" => Ok(Expr::Bool(false)),
            _ => Err("invalid bool".into()),
        },
        ("u64", [_, v]) => Ok(Expr::U64(atom(v)?.parse().map_err(|_| "invalid u64")?)),
        ("construct", [_, n, rest @ ..]) => {
            let mut fs = Vec::new();
            for f in rest {
                let p = list(f)?;
                if form_head(&p)? != "field" || p.len() != 3 {
                    return Err("construct field malformed".into());
                }
                fs.push((ident(&atom(p[1])?)?, expr(p[2])?));
            }
            Ok(Expr::Construct(ident(&atom(n)?)?, fs))
        }
        ("get", [_, base, n]) => Ok(Expr::Get(Box::new(expr(base)?), ident(&atom(n)?)?)),
        ("variant", [_, t, n]) => Ok(Expr::Variant(ident(&atom(t)?)?, ident(&atom(n)?)?, None)),
        ("variant", [_, t, n, p]) => Ok(Expr::Variant(
            ident(&atom(t)?)?,
            ident(&atom(n)?)?,
            Some(Box::new(expr(p)?)),
        )),
        ("newtype", [_, t, value]) => Ok(Expr::Newtype(ident(&atom(t)?)?, Box::new(expr(value)?))),
        ("constant", [_, name]) => Ok(Expr::Constant(ident(&atom(name)?)?)),
        ("pair", [_, left, right]) => Ok(Expr::Pair(Box::new(expr(left)?), Box::new(expr(right)?))),
        ("first", [_, pair]) => Ok(Expr::First(Box::new(expr(pair)?))),
        ("second", [_, pair]) => Ok(Expr::Second(Box::new(expr(pair)?))),
        ("eq", [_, a, b]) => Ok(Expr::Eq(Box::new(expr(a)?), Box::new(expr(b)?))),
        ("checked-add", [_, a, b]) => Ok(Expr::CheckedAdd(Box::new(expr(a)?), Box::new(expr(b)?))),
        ("checked-sub", [_, a, b]) => Ok(Expr::CheckedSub(Box::new(expr(a)?), Box::new(expr(b)?))),
        (op @ ("lt" | "le" | "gt" | "ge"), [_, a, b]) => Ok(Expr::Order(
            match op {
                "lt" => "<",
                "le" => "<=",
                "gt" => ">",
                _ => ">=",
            },
            Box::new(expr(a)?),
            Box::new(expr(b)?),
        )),
        ("if", [_, condition, yes, no]) => Ok(Expr::If(
            Box::new(expr(condition)?),
            Box::new(expr(yes)?),
            Box::new(expr(no)?),
        )),
        ("let", [_, binding, body]) => {
            let binding = list(binding)?;
            if form_head(&binding)? != "bind" || binding.len() != 3 {
                return Err("let requires (bind NAME VALUE)".into());
            }
            Ok(Expr::Let(
                ident(&atom(binding[1])?)?,
                Box::new(expr(binding[2])?),
                Box::new(expr(body)?),
            ))
        }
        ("match", [_, scrutinee, cases @ ..]) if !cases.is_empty() => {
            let mut parsed = Vec::new();
            for case in cases {
                let case = list(case)?;
                if form_head(&case)? != "case" || !(case.len() == 3 || case.len() == 4) {
                    return Err("match case requires tag, optional binder, and body".into());
                }
                let tag = ident(&atom(case[1])?)?;
                let (binder, body) = if case.len() == 3 {
                    (None, case[2])
                } else {
                    let binding = list(case[2])?;
                    if form_head(&binding)? != "bind" || binding.len() != 2 {
                        return Err("match payload requires (bind NAME)".into());
                    }
                    (Some(ident(&atom(binding[1])?)?), case[3])
                };
                parsed.push((tag, binder, expr(body)?));
            }
            Ok(Expr::Match(Box::new(expr(scrutinee)?), parsed))
        }
        ("call", [_, name, args @ ..]) => Ok(Expr::Call(
            ident(&atom(name)?)?,
            args.iter().map(|x| expr(x)).collect::<Result<_, _>>()?,
        )),
        ("call-method", [_, owner, name, args @ ..]) => Ok(Expr::CallMethod(
            ident(&atom(owner)?)?,
            ident(&atom(name)?)?,
            args.iter().map(|x| expr(x)).collect::<Result<_, _>>()?,
        )),
        ("request", [_, port, method, args @ ..]) => Ok(Expr::EffectRequest(
            ident(&atom(port)?)?,
            ident(&atom(method)?)?,
            args.iter().map(|x| expr(x)).collect::<Result<_, _>>()?,
        )),
        ("empty", [_]) => Ok(Expr::Empty),
        ("seq-push", [_, collection, value]) => Ok(Expr::SeqPush(
            Box::new(expr(collection)?),
            Box::new(expr(value)?),
        )),
        ("set-insert", [_, collection, value]) => Ok(Expr::SetInsert(
            Box::new(expr(collection)?),
            Box::new(expr(value)?),
        )),
        ("set-remove", [_, collection, value]) => Ok(Expr::SetRemove(
            Box::new(expr(collection)?),
            Box::new(expr(value)?),
        )),
        ("map-insert", [_, collection, key, value]) => Ok(Expr::MapInsert(
            Box::new(expr(collection)?),
            Box::new(expr(key)?),
            Box::new(expr(value)?),
        )),
        ("map-get", [_, collection, key]) => Ok(Expr::MapGet(
            Box::new(expr(collection)?),
            Box::new(expr(key)?),
        )),
        ("map-remove", [_, collection, key]) => Ok(Expr::MapRemove(
            Box::new(expr(collection)?),
            Box::new(expr(key)?),
        )),
        ("contains", [_, collection, value]) => Ok(Expr::Contains(
            Box::new(expr(collection)?),
            Box::new(expr(value)?),
        )),
        ("len", [_, collection]) => Ok(Expr::Len(Box::new(expr(collection)?))),
        ("fold", [_, collection, accumulator, item, body]) => {
            let accumulator = list(accumulator)?;
            let item = list(item)?;
            if form_head(&accumulator)? != "acc"
                || accumulator.len() != 3
                || form_head(&item)? != "item"
                || item.len() != 2
            {
                return Err("fold requires (acc NAME INITIAL) (item NAME) BODY".into());
            }
            let accumulator_name = ident(&atom(accumulator[1])?)?;
            let item_name = ident(&atom(item[1])?)?;
            if accumulator_name == item_name {
                return Err("fold accumulator and item names must differ".into());
            }
            Ok(Expr::Fold {
                collection: Box::new(expr(collection)?),
                accumulator: accumulator_name,
                initial: Box::new(expr(accumulator[2])?),
                item: item_name,
                body: Box::new(expr(body)?),
            })
        }
        ("not", [_, a]) => Ok(Expr::Not(Box::new(expr(a)?))),
        ("some", [_, a]) => Ok(Expr::Some(Box::new(expr(a)?))),
        ("none", [_]) => Ok(Expr::None),
        ("ok", [_, a]) => Ok(Expr::Ok(Box::new(expr(a)?))),
        ("err", [_, a]) => Ok(Expr::Err(Box::new(expr(a)?))),
        ("and", [_, rest @ ..]) if !rest.is_empty() => Ok(Expr::And(
            rest.iter().map(|x| expr(x)).collect::<Result<_, _>>()?,
        )),
        ("or", [_, rest @ ..]) if !rest.is_empty() => Ok(Expr::Or(
            rest.iter().map(|x| expr(x)).collect::<Result<_, _>>()?,
        )),
        _ => Err(format!("unsupported expression {h}")),
    }
}

fn bcm4_ir_expr(
    static_type: &Value,
    embedded: &Value,
    node_identity: &Value,
) -> Result<Expr, String> {
    let static_type = list(static_type)?;
    let [static_type_head, static_type_value] = static_type.as_slice() else {
        return Err("BCM4 domain expression has invalid static type".into());
    };
    if atom(static_type_head)? != "static-type"
        || atom(static_type_value)? != "ByteChunkMaterializeResultV4"
    {
        return Err("BCM4 domain expression has invalid static type".into());
    }

    let embedded = list(embedded)?;
    let [embedded_head, encoded] = embedded.as_slice() else {
        return Err("BCM4 domain expression has malformed embedded IR4".into());
    };
    if atom(embedded_head)? != "embedded-ir4" {
        return Err("BCM4 domain expression is missing embedded IR4".into());
    }
    let encoded = list(encoded)?;
    let [hex_head, encoded] = encoded.as_slice() else {
        return Err("BCM4 embedded IR4 must be exactly (hex HEX)".into());
    };
    if atom(hex_head)? != "hex" {
        return Err("BCM4 embedded IR4 must be encoded as hex".into());
    }
    let encoded = atom(encoded)?;
    if encoded.len() % 2 != 0
        || !encoded
            .bytes()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
    {
        return Err("BCM4 embedded IR must be lowercase even hexadecimal".into());
    }
    let nibble = |byte: u8| {
        if byte <= b'9' {
            byte - b'0'
        } else {
            byte - b'a' + 10
        }
    };
    let bytes: Vec<u8> = encoded
        .as_bytes()
        .chunks_exact(2)
        .map(|pair| (nibble(pair[0]) << 4) | nibble(pair[1]))
        .collect();
    let length_bytes = bytes
        .get(..4)
        .ok_or("BCM4 embedded IR is missing U32BE length")?;
    let length = u32::from_be_bytes(length_bytes.try_into().expect("four bytes")) as usize;
    if bytes.len() != 4usize.saturating_add(length) {
        return Err("BCM4 embedded IR length mismatch".into());
    }
    let ir4 = shared::byte_chunk_materialize_v4::Ir4::decode(&bytes[4..])
        .map_err(|error| format!("BCM4 embedded IR refused: {error:?}"))?;

    let node_identity = list(node_identity)?;
    let [identity_head, identity] = node_identity.as_slice() else {
        return Err("BCM4 domain expression has malformed node identity".into());
    };
    if atom(identity_head)? != "node-identity-v4" {
        return Err("BCM4 domain expression is missing node identity".into());
    }
    let identity = list(identity)?;
    let [sha256_head, identity] = identity.as_slice() else {
        return Err("BCM4 node identity must be exactly (sha256 DIGEST)".into());
    };
    if atom(sha256_head)? != "sha256" {
        return Err("BCM4 node identity must be encoded as sha256".into());
    }
    let identity = atom(identity)?;
    if identity.len() != 64
        || !identity
            .bytes()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
    {
        return Err("BCM4 node identity must be 32 lowercase hexadecimal bytes".into());
    }
    let expected: Vec<u8> = identity
        .as_bytes()
        .chunks_exact(2)
        .map(|pair| (nibble(pair[0]) << 4) | nibble(pair[1]))
        .collect();
    if expected.as_slice() != ir4.node_identity() {
        return Err("BCM4 node identity does not match embedded IR4".into());
    }
    Ok(Expr::ByteChunkMaterializeV4(ir4))
}

fn bcm4_expr(value: &Value) -> Result<Expr, String> {
    use shared::byte_chunk_materialize_v4::{Ir4, Source, TypedIr, TYPED_IR_TAG};

    let source = list(value)?;
    let parsed = match (form_head(&source)?.as_str(), source.as_slice()) {
        ("literal", [_, hex]) => {
            let hex = list(hex)?;
            if form_head(&hex)? != "hex" || hex.len() != 2 {
                return Err("BCM4 literal requires exact (hex H)".into());
            }
            let mut text = atom(hex[1])?;
            if hex[1].as_u64().is_some() && text.len() % 2 == 1 {
                text.insert(0, '0');
            }
            if text.len() % 2 != 0
                || !text
                    .bytes()
                    .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
            {
                return Err("BCM4 literal hex must be lowercase and even".into());
            }
            if text.len() / 2 > 4097 {
                return Err("BCM4 literal exceeds 4097 decoded bytes".into());
            }
            let nibble = |byte: u8| {
                if byte <= b'9' {
                    byte - b'0'
                } else {
                    byte - b'a' + 10
                }
            };
            let payload = text
                .as_bytes()
                .chunks_exact(2)
                .map(|pair| (nibble(pair[0]) << 4) | nibble(pair[1]))
                .collect();
            Source::Literal(payload)
        }
        ("resource-slice", [_, identity, resource_length, offset, length]) => {
            let identity = list(identity)?;
            let digest = list(*identity.get(1).ok_or("BCM4 identity missing digest")?)?;
            if form_head(&identity)? != "identity"
                || identity.len() != 2
                || form_head(&digest)? != "sha256"
                || digest.len() != 2
            {
                return Err("BCM4 identity requires exact (identity (sha256 D))".into());
            }
            let digest_text = atom(digest[1])?;
            if digest_text.len() != 64
                || !digest_text
                    .bytes()
                    .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
            {
                return Err("BCM4 digest must be 64 lowercase hexadecimal digits".into());
            }
            let mut digest_bytes = [0; 32];
            for (index, pair) in digest_text.as_bytes().chunks_exact(2).enumerate() {
                let nibble = |byte: u8| {
                    if byte <= b'9' {
                        byte - b'0'
                    } else {
                        byte - b'a' + 10
                    }
                };
                digest_bytes[index] = (nibble(pair[0]) << 4) | nibble(pair[1]);
            }
            Source::ResourceSlice {
                identity: digest_bytes,
                resource_length: bcm4_u64(resource_length, "resource-length")?,
                offset: bcm4_u64(offset, "offset")?,
                length: bcm4_u64(length, "length")?,
            }
        }
        _ => return Err("BCM4 source variant must be literal or resource-slice".into()),
    };
    Ok(Expr::ByteChunkMaterializeV4(Ir4::from_typed_ir(
        &TypedIr {
            tag: TYPED_IR_TAG,
            source: parsed,
        },
    )))
}

fn bcm4_u64(value: &Value, field: &str) -> Result<u64, String> {
    let form = list(value)?;
    if form_head(&form)? != field || form.len() != 2 {
        return Err(format!("BCM4 requires exact ({field} (u64 N))"));
    }
    let number = list(form[1])?;
    if form_head(&number)? != "u64" || number.len() != 2 {
        return Err(format!("BCM4 requires exact ({field} (u64 N))"));
    }
    let text = atom(number[1])?;
    if text.is_empty()
        || (text.len() > 1 && text.starts_with('0'))
        || !text.bytes().all(|byte| byte.is_ascii_digit())
    {
        return Err(format!("BCM4 {field} is not canonical U64"));
    }
    text.parse()
        .map_err(|_| format!("BCM4 {field} is not canonical U64"))
}

pub fn parse(v: &Value) -> Result<Domain, String> {
    let top = list(v)?;
    if form_head(&top)? != "domain" || top.len() < 3 {
        return Err("expected domain artifact".into());
    }
    let name = ident(&atom(top[1])?)?;
    let mut module = None;
    let mut version = false;
    let mut decls = Vec::new();
    let mut ports = Vec::new();
    let mut functions = Vec::new();
    let mut codecs = Vec::new();
    let mut sections = BTreeSet::new();
    for c in &top[2..] {
        let xs = list(c)?;
        let h = form_head(&xs)?;
        if !sections.insert(h.clone()) {
            return Err(format!("duplicate section {h}"));
        }
        match h.as_str() {
            "version" if xs.len() == 2 && atom(xs[1])? == "1" => version = true,
            "module" if xs.len() == 2 => module = Some(ident(&atom(xs[1])?)?),
            "types" => {
                for d in &xs[1..] {
                    let ds = list(d)?;
                    let dh = form_head(&ds)?;
                    decls.push(match dh.as_str() {
                        "newtype" if ds.len() == 3 => {
                            Decl::Newtype(ident(&atom(ds[1])?)?, ty(ds[2])?)
                        }
                        "fixed-bytes" if ds.len() == 3 => {
                            let n = atom(ds[2])?
                                .parse::<usize>()
                                .map_err(|_| "invalid fixed width")?;
                            if n == 0 || n > 1_048_576 {
                                return Err("fixed width outside 1..=1048576".into());
                            }
                            Decl::Fixed(ident(&atom(ds[1])?)?, n)
                        }
                        "record" if ds.len() >= 3 => Decl::Record(
                            ident(&atom(ds[1])?)?,
                            ds[2..]
                                .iter()
                                .map(|v| field(v, "field"))
                                .collect::<Result<_, _>>()?,
                        ),
                        "enum" if ds.len() >= 3 => {
                            let mut vs = Vec::new();
                            for v in &ds[2..] {
                                let p = list(v)?;
                                if form_head(&p)? != "variant" || !(p.len() == 2 || p.len() == 3) {
                                    return Err("malformed variant".into());
                                }
                                vs.push((
                                    ident(&atom(p[1])?)?,
                                    if p.len() == 3 { Some(ty(p[2])?) } else { None },
                                ));
                            }
                            Decl::Enum(ident(&atom(ds[1])?)?, vs)
                        }
                        "constant" if ds.len() == 4 => {
                            let name = ident(&atom(ds[1])?)?;
                            let value_form = list(ds[3])?;
                            let value =
                                match (form_head(&value_form)?.as_str(), value_form.as_slice()) {
                                    ("u64", [_, v]) => ConstValue::U64(
                                        atom(v)?.parse().map_err(|_| "invalid constant u64")?,
                                    ),
                                    ("bytes", [_, v]) => ConstValue::Bytes(atom(v)?.into_bytes()),
                                    _ => {
                                        return Err(
                                            "constant value must be (u64 N) or (bytes STRING)"
                                                .into(),
                                        )
                                    }
                                };
                            Decl::Constant(name, ty(ds[2])?, value)
                        }
                        _ => return Err(format!("unsupported type declaration {dh}")),
                    })
                }
            }
            "ports" => {
                for p in &xs[1..] {
                    let ps = list(p)?;
                    if form_head(&ps)? != "port" || ps.len() < 3 {
                        return Err("malformed port".into());
                    }
                    let mut ms = Vec::new();
                    for m in &ps[2..] {
                        let q = list(m)?;
                        if form_head(&q)? != "method" || q.len() != 4 {
                            return Err("malformed method".into());
                        }
                        let args = list(q[2])?;
                        let returns = list(q[3])?;
                        if form_head(&args)? != "args"
                            || form_head(&returns)? != "returns"
                            || returns.len() != 2
                        {
                            return Err("malformed method contract".into());
                        }
                        ms.push(Method {
                            name: ident(&atom(q[1])?)?,
                            args: args[1..]
                                .iter()
                                .map(|v| field(v, "arg"))
                                .collect::<Result<_, _>>()?,
                            returns: ty(returns[1])?,
                        });
                    }
                    ports.push(Port {
                        name: ident(&atom(ps[1])?)?,
                        methods: ms,
                    });
                }
            }
            "functions" => {
                for f in &xs[1..] {
                    let fs = list(f)?;
                    let h = form_head(&fs)?;
                    let (owner, name, offset) = match (h.as_str(), fs.as_slice()) {
                        ("function", [_, name, ..]) => (None, ident(&atom(name)?)?, 2usize),
                        ("method", [_, owner, name, ..]) => {
                            (Some(ident(&atom(owner)?)?), ident(&atom(name)?)?, 3usize)
                        }
                        _ => return Err("malformed function or method".into()),
                    };
                    if fs.len() != offset + 3 {
                        return Err("malformed function contract".into());
                    }
                    let args = list(fs[offset])?;
                    let returns = list(fs[offset + 1])?;
                    let body = list(fs[offset + 2])?;
                    if form_head(&args)? != "args"
                        || form_head(&returns)? != "returns"
                        || returns.len() != 2
                        || form_head(&body)? != "body"
                        || body.len() != 2
                    {
                        return Err("malformed function contract".into());
                    }
                    let value_args = args[1..]
                        .iter()
                        .map(|argument| field(argument, "arg"))
                        .collect::<Result<_, _>>()?;
                    functions.push(Function {
                        owner,
                        name,
                        args: value_args,
                        returns: ty(returns[1])?,
                        body: expr(body[1])?,
                    });
                }
            }
            "codecs" => {
                for c in &xs[1..] {
                    let cs = list(c)?;
                    if form_head(&cs)? != "codec" || cs.len() != 4 {
                        return Err("codec requires TYPE (encode NAME) (decode NAME)".into());
                    }
                    let en = list(cs[2])?;
                    let de = list(cs[3])?;
                    if form_head(&en)? != "encode"
                        || en.len() != 2
                        || form_head(&de)? != "decode"
                        || de.len() != 2
                    {
                        return Err("malformed named codec".into());
                    }
                    codecs.push(Codec {
                        ty: ty(cs[1])?,
                        encode: ident(&atom(en[1])?)?,
                        decode: ident(&atom(de[1])?)?,
                    });
                }
            }
            _ => return Err(format!("unknown domain section {h}")),
        }
    }
    if !version {
        return Err("version 1 required".into());
    }
    let domain = Domain {
        name,
        module: module.ok_or("module required")?,
        decls,
        ports,
        functions,
        codecs,
    };
    validate(&domain)?;
    Ok(domain)
}

/// Parse a Rune domain source fixture while preserving BCM4 lexical atoms that
/// `lexpr` would otherwise treat as numbers. Production execution consumes the
/// resulting typed `Domain`; it never reparses this source.
pub fn parse_source(input: &str) -> Result<Domain, String> {
    let quoted = lexpr_compatible_source(input)?;
    let value = shared::parse(&quoted).map_err(|error| format!("domain parse failed: {error}"))?;
    parse(&value)
}

pub(crate) fn lexpr_compatible_source(input: &str) -> Result<String, String> {
    if !input.contains("byte-chunk-materialize-v4")
        && !input.contains("(domain-expr ByteChunkMaterializeV4")
    {
        return Ok(input.to_owned());
    }
    let bytes = input.as_bytes();
    let mut output = String::with_capacity(input.len() + 16);
    let mut index = 0usize;
    let mut in_string = false;
    while index < bytes.len() {
        let byte = bytes[index];
        if byte == b'"' {
            in_string = !in_string;
            output.push('"');
            index += 1;
            continue;
        }
        if !in_string {
            let marker = [b"(hex ".as_slice(), b"(sha256 ".as_slice(), b"(u64 ".as_slice()]
                .into_iter()
                .find(|marker| bytes[index..].starts_with(marker));
            if let Some(marker) = marker {
                output.push_str(std::str::from_utf8(marker).expect("ASCII marker"));
                index += marker.len();
                let start = index;
                while index < bytes.len()
                    && !bytes[index].is_ascii_whitespace()
                    && bytes[index] != b')'
                {
                    index += 1;
                }
                if start == index {
                    return Err("BCM4 lexical atom is missing".into());
                }
                output.push('"');
                output.push_str(
                    std::str::from_utf8(&bytes[start..index])
                        .map_err(|_| "BCM4 lexical atom is not ASCII")?,
                );
                output.push('"');
                continue;
            }
            let at_boundary = index == 0
                || bytes[index - 1].is_ascii_whitespace()
                || bytes[index - 1] == b'(';
            if at_boundary && byte.is_ascii_digit() {
                let start = index;
                while index < bytes.len()
                    && !bytes[index].is_ascii_whitespace()
                    && bytes[index] != b')'
                {
                    index += 1;
                }
                let token = &bytes[start..index];
                let is_lower_hex = token
                    .iter()
                    .all(|value| value.is_ascii_digit() || (b'a'..=b'f').contains(value));
                let numeric_ambiguity = token.len() > 1 && token[0] == b'0'
                    || token.iter().any(|value| (b'a'..=b'f').contains(value));
                if is_lower_hex && numeric_ambiguity {
                    output.push('"');
                    output.push_str(
                        std::str::from_utf8(token)
                            .map_err(|_| "BCM4 typed IR atom is not ASCII")?,
                    );
                    output.push('"');
                    continue;
                }
                output.push_str(
                    std::str::from_utf8(token)
                        .map_err(|_| "BCM4 typed IR atom is not ASCII")?,
                );
                continue;
            }
        }
        output.push(char::from(byte));
        index += 1;
    }
    if in_string {
        return Err("unterminated domain string".into());
    }
    Ok(output)
}

fn decl_name(d: &Decl) -> &str {
    match d {
        Decl::Newtype(n, _)
        | Decl::Fixed(n, _)
        | Decl::Record(n, _)
        | Decl::Enum(n, _)
        | Decl::Constant(n, _, _) => n,
    }
}
fn type_refs(t: &Ty, names: &BTreeSet<String>) -> Result<(), String> {
    match t {
        Ty::Named(n) if !names.contains(n) => Err(format!("unknown type {n}")),
        Ty::Option(t) | Ty::Array(t, _) | Ty::BoundedSeq(t, _) | Ty::BoundedSet(t, _) => {
            type_refs(t, names)
        }
        Ty::EffectRequest(_) => Ok(()),
        Ty::Result(a, b) => {
            type_refs(a, names)?;
            type_refs(b, names)
        }
        Ty::BoundedMap(key, value, _) => {
            type_refs(key, names)?;
            type_refs(value, names)
        }
        Ty::Pair(left, right) => {
            type_refs(left, names)?;
            type_refs(right, names)
        }
        _ => Ok(()),
    }
}
fn validate(d: &Domain) -> Result<(), String> {
    let mut all = BTreeSet::new();
    for x in &d.decls {
        if !all.insert(decl_name(x).to_owned()) {
            return Err(format!("duplicate declaration {}", decl_name(x)));
        }
    }
    for p in &d.ports {
        if !all.insert(p.name.clone()) {
            return Err(format!("duplicate declaration {}", p.name));
        }
    }
    for f in &d.functions {
        if !all.insert(f.name.clone()) {
            return Err(format!("duplicate declaration {}", f.name));
        }
    }
    let mut codec_types = BTreeSet::new();
    for codec in &d.codecs {
        if !codec_types.insert(codec.ty.clone()) {
            return Err(format!("duplicate codec for {:?}", codec.ty));
        }
        for name in [&codec.encode, &codec.decode] {
            if !all.insert(name.clone()) {
                return Err(format!("duplicate generated item {name}"));
            }
        }
    }
    let names = d
        .decls
        .iter()
        .filter(|x| !matches!(x, Decl::Constant(..)))
        .map(|x| decl_name(x).to_owned())
        .collect();
    for x in &d.decls {
        match x {
            Decl::Newtype(_, t) => type_refs(t, &names)?,
            Decl::Record(name, fs) => {
                require_unique(fs.iter().map(|field| field.name.as_str()), "field", name)?;
                for f in fs {
                    type_refs(&f.ty, &names)?
                }
            }
            Decl::Enum(name, vs) => {
                require_unique(
                    vs.iter().map(|(variant, _)| variant.as_str()),
                    "variant",
                    name,
                )?;
                for (_, t) in vs {
                    if let Some(t) = t {
                        type_refs(t, &names)?
                    }
                }
            }
            Decl::Constant(_, t, value) => {
                type_refs(t, &names)?;
                match (t, value) {
                    (Ty::U64, ConstValue::U64(_)) => {}
                    (Ty::Array(inner, n), ConstValue::Bytes(bytes))
                        if **inner == Ty::U8 && *n == bytes.len() => {}
                    _ => return Err("constant value does not exactly match its closed type".into()),
                }
            }
            Decl::Fixed(_, _) => {}
        }
    }
    for p in &d.ports {
        require_unique(
            p.methods.iter().map(|method| method.name.as_str()),
            "method",
            &p.name,
        )?;
        for m in &p.methods {
            require_unique(
                m.args.iter().map(|arg| arg.name.as_str()),
                "argument",
                &m.name,
            )?;
            for a in &m.args {
                type_refs(&a.ty, &names)?
            }
            type_refs(&m.returns, &names)?
        }
    }
    for f in &d.functions {
        if let Some(owner) = &f.owner {
            if !names.contains(owner) {
                return Err(format!("method owner {owner} is not a declared type"));
            }
        }
        require_unique(
            f.args.iter().map(|arg| arg.name.as_str()),
            "argument",
            &f.name,
        )?;
        for a in &f.args {
            type_refs(&a.ty, &names)?
        }
        if let Ty::EffectRequest(port) = &f.returns {
            if !d.ports.iter().any(|candidate| candidate.name == *port) {
                return Err(format!("unknown effect request port {port}"));
            }
        }
        type_refs(&f.returns, &names)?;
        validate_expr(&f.body, f, d)?
    }
    for c in &d.codecs {
        type_refs(&c.ty, &names)?
    }
    validate_call_graph(d)?;
    Ok(())
}

fn validate_call_graph(d: &Domain) -> Result<(), String> {
    fn key(owner: &Option<String>, name: &str) -> String {
        owner
            .as_ref()
            .map_or_else(|| name.to_owned(), |owner| format!("{owner}::{name}"))
    }
    fn calls(expr: &Expr, out: &mut Vec<String>) {
        match expr {
            Expr::Call(name, args) => {
                out.push(name.clone());
                for arg in args {
                    calls(arg, out);
                }
            }
            Expr::CallMethod(owner, name, args) => {
                out.push(format!("{owner}::{name}"));
                for arg in args {
                    calls(arg, out);
                }
            }
            Expr::Construct(_, fields) => {
                for (_, value) in fields {
                    calls(value, out);
                }
            }
            Expr::Get(value, _)
            | Expr::Newtype(_, value)
            | Expr::First(value)
            | Expr::Second(value)
            | Expr::Not(value)
            | Expr::Some(value)
            | Expr::Ok(value)
            | Expr::Err(value)
            | Expr::Len(value) => calls(value, out),
            Expr::Variant(_, _, Some(value)) => calls(value, out),
            Expr::Pair(left, right)
            | Expr::Eq(left, right)
            | Expr::CheckedAdd(left, right)
            | Expr::CheckedSub(left, right)
            | Expr::Order(_, left, right)
            | Expr::SetRemove(left, right)
            | Expr::MapGet(left, right)
            | Expr::MapRemove(left, right)
            | Expr::Contains(left, right)
            | Expr::SeqPush(left, right)
            | Expr::SetInsert(left, right) => {
                calls(left, out);
                calls(right, out);
            }
            Expr::And(values) | Expr::Or(values) => {
                for value in values {
                    calls(value, out);
                }
            }
            Expr::If(condition, yes, no) => {
                calls(condition, out);
                calls(yes, out);
                calls(no, out);
            }
            Expr::Let(_, value, body) => {
                calls(value, out);
                calls(body, out);
            }
            Expr::Match(value, cases) => {
                calls(value, out);
                for (_, _, body) in cases {
                    calls(body, out);
                }
            }
            Expr::EffectRequest(_, _, args) => {
                for arg in args {
                    calls(arg, out);
                }
            }
            Expr::MapInsert(collection, key, value) => {
                calls(collection, out);
                calls(key, out);
                calls(value, out);
            }
            Expr::Fold {
                collection,
                initial,
                body,
                ..
            } => {
                calls(collection, out);
                calls(initial, out);
                calls(body, out);
            }
            Expr::Arg(_)
            | Expr::Bool(_)
            | Expr::U64(_)
            | Expr::Constant(_)
            | Expr::Variant(_, _, None)
            | Expr::Empty
            | Expr::None
            | Expr::ByteChunkMaterializeV4(_) => {}
        }
    }
    let graph: BTreeMap<String, Vec<String>> = d
        .functions
        .iter()
        .map(|function| {
            let mut edges = Vec::new();
            calls(&function.body, &mut edges);
            (key(&function.owner, &function.name), edges)
        })
        .collect();
    fn visit(
        node: &str,
        graph: &BTreeMap<String, Vec<String>>,
        active: &mut BTreeSet<String>,
        done: &mut BTreeSet<String>,
    ) -> Result<(), String> {
        if done.contains(node) {
            return Ok(());
        }
        if !active.insert(node.to_owned()) {
            return Err(format!("recursive domain call cycle at {node}"));
        }
        if let Some(edges) = graph.get(node) {
            for edge in edges {
                visit(edge, graph, active, done)?;
            }
        }
        active.remove(node);
        done.insert(node.to_owned());
        Ok(())
    }
    let mut active = BTreeSet::new();
    let mut done = BTreeSet::new();
    for node in graph.keys() {
        visit(node, &graph, &mut active, &mut done)?;
    }
    Ok(())
}

fn require_unique<'a>(
    values: impl Iterator<Item = &'a str>,
    kind: &str,
    owner: &str,
) -> Result<(), String> {
    let mut seen = BTreeSet::new();
    for value in values {
        if !seen.insert(value) {
            return Err(format!("duplicate {kind} {owner}.{value}"));
        }
    }
    Ok(())
}
fn validate_expr(e: &Expr, f: &Function, d: &Domain) -> Result<(), String> {
    let env: BTreeMap<_, _> = f
        .args
        .iter()
        .map(|a| (a.name.clone(), a.ty.clone()))
        .collect();
    let effect_arguments = BTreeMap::new();
    check_expr(e, &f.returns, &env, &effect_arguments, d)
}

fn check_expr(
    e: &Expr,
    expected: &Ty,
    env: &BTreeMap<String, Ty>,
    port_env: &BTreeMap<String, String>,
    d: &Domain,
) -> Result<(), String> {
    let records: BTreeMap<_, _> = d
        .decls
        .iter()
        .filter_map(|x| {
            if let Decl::Record(n, fs) = x {
                Some((n, fs))
            } else {
                None
            }
        })
        .collect();
    let enums: BTreeMap<_, _> = d
        .decls
        .iter()
        .filter_map(|x| {
            if let Decl::Enum(n, vs) = x {
                Some((n, vs))
            } else {
                None
            }
        })
        .collect();
    let actual = match e {
        Expr::Arg(name) => (env
            .get(name.as_str())
            .ok_or_else(|| format!("unknown argument {name}"))?)
        .clone(),
        Expr::Bool(_) => Ty::Bool,
        Expr::U64(_) => Ty::U64,
        Expr::Construct(name, fields) => {
            let declared = records
                .get(name)
                .ok_or_else(|| format!("unknown record {name}"))?;
            for field in declared.iter() {
                let (_, value) = fields
                    .iter()
                    .find(|(n, _)| n == &field.name)
                    .ok_or_else(|| format!("missing field {}", field.name))?;
                check_expr(value, &field.ty, env, port_env, d)?;
            }
            Ty::Named(name.clone())
        }
        Expr::Get(base, field) => {
            let base_ty = infer_expr(base, env, port_env, d)?;
            let Ty::Named(name) = base_ty else {
                return Err("field access requires a named record".into());
            };
            records
                .get(&name)
                .and_then(|fs| fs.iter().find(|f| f.name == *field))
                .map(|f| f.ty.clone())
                .ok_or_else(|| format!("unknown field {name}.{field}"))?
        }
        Expr::Variant(name, variant, payload) => {
            let declared = enums
                .get(name)
                .ok_or_else(|| format!("unknown enum {name}"))?;
            let (_, payload_ty) = declared
                .iter()
                .find(|(v, _)| v == variant)
                .ok_or_else(|| format!("unknown variant {name}::{variant}"))?;
            match (payload_ty, payload) {
                (Some(t), Some(e)) => check_expr(e, t, env, port_env, d)?,
                (None, None) => {}
                _ => return Err("variant payload mismatch".into()),
            };
            Ty::Named(name.clone())
        }
        Expr::Newtype(name, value) => {
            let inner = d
                .decls
                .iter()
                .find_map(|decl| match decl {
                    Decl::Newtype(candidate, inner) if candidate == name => Some(inner),
                    _ => None,
                })
                .ok_or_else(|| format!("unknown newtype {name}"))?;
            check_expr(value, inner, env, port_env, d)?;
            Ty::Named(name.clone())
        }
        Expr::Constant(name) => d
            .decls
            .iter()
            .find_map(|decl| match decl {
                Decl::Constant(candidate, ty, _) if candidate == name => Some(ty.clone()),
                _ => None,
            })
            .ok_or_else(|| format!("unknown constant {name}"))?,
        Expr::Pair(left, right) => Ty::Pair(
            Box::new(infer_expr(left, env, port_env, d)?),
            Box::new(infer_expr(right, env, port_env, d)?),
        ),
        Expr::First(pair) => match infer_expr(pair, env, port_env, d)? {
            Ty::Pair(left, _) => *left,
            _ => return Err("first requires pair".into()),
        },
        Expr::Second(pair) => match infer_expr(pair, env, port_env, d)? {
            Ty::Pair(_, right) => *right,
            _ => return Err("second requires pair".into()),
        },
        Expr::Eq(a, b) => {
            let at = infer_expr(a, env, port_env, d)?;
            check_expr(b, &at, env, port_env, d)?;
            Ty::Bool
        }
        Expr::And(xs) | Expr::Or(xs) => {
            for x in xs {
                check_expr(x, &Ty::Bool, env, port_env, d)?
            }
            Ty::Bool
        }
        Expr::Not(x) => {
            check_expr(x, &Ty::Bool, env, port_env, d)?;
            Ty::Bool
        }
        Expr::CheckedAdd(a, b) => {
            check_expr(a, &Ty::U64, env, port_env, d)?;
            check_expr(b, &Ty::U64, env, port_env, d)?;
            Ty::Option(Box::new(Ty::U64))
        }
        Expr::CheckedSub(a, b) => {
            check_expr(a, &Ty::U64, env, port_env, d)?;
            check_expr(b, &Ty::U64, env, port_env, d)?;
            Ty::Option(Box::new(Ty::U64))
        }
        Expr::Order(_, a, b) => {
            check_expr(a, &Ty::U64, env, port_env, d)?;
            check_expr(b, &Ty::U64, env, port_env, d)?;
            Ty::Bool
        }
        Expr::If(condition, yes, no) => {
            check_expr(condition, &Ty::Bool, env, port_env, d)?;
            check_expr(yes, expected, env, port_env, d)?;
            check_expr(no, expected, env, port_env, d)?;
            expected.clone()
        }
        Expr::Let(name, value, body) => {
            let value_ty = infer_expr(value, env, port_env, d)?;
            let mut nested = env.clone();
            if nested.insert(name.clone(), value_ty).is_some() {
                return Err(format!("let binding shadows {name}"));
            }
            check_expr(body, expected, &nested, port_env, d)?;
            expected.clone()
        }
        Expr::Match(scrutinee, cases) => {
            let scrutinee_ty = infer_expr(scrutinee, env, port_env, d)?;
            let expected_cases: Vec<(String, Option<Ty>)> = match &scrutinee_ty {
                Ty::Option(inner) => vec![("None".into(), None), ("Some".into(), Some((**inner).clone()))],
                Ty::Result(ok, err) => vec![("Ok".into(), Some((**ok).clone())), ("Err".into(), Some((**err).clone()))],
                _ => return Err("match currently requires option or result; named decisions use total if expressions".into()),
            };
            let got: BTreeSet<_> = cases.iter().map(|(tag, _, _)| tag.clone()).collect();
            let required: BTreeSet<_> = expected_cases.iter().map(|(tag, _)| tag.clone()).collect();
            if got.len() != cases.len() || got != required {
                return Err("match cases must be unique and exhaustive".into());
            }
            for (tag, binder, body) in cases {
                let payload = expected_cases
                    .iter()
                    .find(|(name, _)| name == tag)
                    .unwrap()
                    .1
                    .clone();
                if payload.is_some() != binder.is_some() {
                    return Err(format!("match case {tag} payload binding mismatch"));
                }
                let mut nested = env.clone();
                if let (Some(name), Some(payload)) = (binder, payload) {
                    if nested.insert(name.clone(), payload).is_some() {
                        return Err(format!("match binding shadows {name}"));
                    }
                }
                check_expr(body, expected, &nested, port_env, d)?;
            }
            expected.clone()
        }
        Expr::Call(name, args) => {
            let target = d
                .functions
                .iter()
                .find(|function| function.owner.is_none() && function.name == *name)
                .ok_or_else(|| format!("unknown pure function {name}"))?;
            if target.args.len() != args.len() {
                return Err(format!("function call {name} argument contract mismatch"));
            }
            for (argument, parameter) in args.iter().zip(&target.args) {
                check_expr(argument, &parameter.ty, env, port_env, d)?;
            }
            target.returns.clone()
        }
        Expr::CallMethod(owner, name, args) => {
            let target = d
                .functions
                .iter()
                .find(|function| function.owner.as_ref() == Some(owner) && function.name == *name)
                .ok_or_else(|| format!("unknown pure method {owner}::{name}"))?;
            if target.args.len() != args.len() {
                return Err(format!(
                    "method call {owner}::{name} argument contract mismatch"
                ));
            }
            for (argument, parameter) in args.iter().zip(&target.args) {
                check_expr(argument, &parameter.ty, env, port_env, d)?;
            }
            target.returns.clone()
        }
        Expr::EffectRequest(port_name, method, args) => {
            let port = d
                .ports
                .iter()
                .find(|candidate| candidate.name == *port_name)
                .ok_or_else(|| format!("unknown effect port {port_name}"))?;
            let method = port
                .methods
                .iter()
                .find(|candidate| candidate.name == *method)
                .ok_or_else(|| format!("unknown effect method {port_name}::{method}"))?;
            if method.args.len() != args.len() {
                return Err("effect-port call argument count mismatch".into());
            }
            for (argument, parameter) in args.iter().zip(&method.args) {
                check_expr(argument, &parameter.ty, env, port_env, d)?;
            }
            Ty::EffectRequest(port_name.clone())
        }
        Expr::Empty => {
            if !matches!(
                expected,
                Ty::BoundedSeq(..) | Ty::BoundedSet(..) | Ty::BoundedMap(..)
            ) {
                return Err("empty requires an expected bounded collection type".into());
            }
            expected.clone()
        }
        Expr::SeqPush(collection, value) => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedSeq(item, _) = &collection_ty else {
                return Err("seq-push requires bounded-seq".into());
            };
            check_expr(value, item, env, port_env, d)?;
            Ty::Option(Box::new(collection_ty))
        }
        Expr::SetInsert(collection, value) => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedSet(item, _) = &collection_ty else {
                return Err("set-insert requires bounded-set".into());
            };
            check_expr(value, item, env, port_env, d)?;
            Ty::Option(Box::new(collection_ty))
        }
        Expr::SetRemove(collection, value) => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedSet(item, _) = &collection_ty else {
                return Err("set-remove requires bounded-set".into());
            };
            check_expr(value, item, env, port_env, d)?;
            collection_ty
        }
        Expr::MapInsert(collection, key, value) => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedMap(key_ty, value_ty, _) = &collection_ty else {
                return Err("map-insert requires bounded-map".into());
            };
            check_expr(key, key_ty, env, port_env, d)?;
            check_expr(value, value_ty, env, port_env, d)?;
            Ty::Option(Box::new(collection_ty))
        }
        Expr::MapGet(collection, key) => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedMap(key_ty, value_ty, _) = collection_ty else {
                return Err("map-get requires bounded-map".into());
            };
            check_expr(key, &key_ty, env, port_env, d)?;
            Ty::Option(value_ty)
        }
        Expr::MapRemove(collection, key) => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedMap(key_ty, _, _) = &collection_ty else {
                return Err("map-remove requires bounded-map".into());
            };
            check_expr(key, key_ty, env, port_env, d)?;
            collection_ty
        }
        Expr::Contains(collection, value) => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let item_ty = match collection_ty {
                Ty::BoundedSeq(item, _) | Ty::BoundedSet(item, _) => item,
                Ty::BoundedMap(key, _, _) => key,
                _ => return Err("contains requires bounded collection".into()),
            };
            check_expr(value, &item_ty, env, port_env, d)?;
            Ty::Bool
        }
        Expr::Len(collection) => match infer_expr(collection, env, port_env, d)? {
            Ty::BoundedSeq(..) | Ty::BoundedSet(..) | Ty::BoundedMap(..) => Ty::U64,
            _ => return Err("len requires bounded collection".into()),
        },
        Expr::Fold {
            collection,
            accumulator,
            initial,
            item,
            body,
        } => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let item_ty = match collection_ty {
                Ty::BoundedSeq(item, _) | Ty::BoundedSet(item, _) => *item,
                _ => return Err("fold requires bounded-seq or bounded-set".into()),
            };
            let accumulator_ty = infer_expr(initial, env, port_env, d)?;
            let mut nested = env.clone();
            if nested
                .insert(accumulator.clone(), accumulator_ty.clone())
                .is_some()
                || nested.insert(item.clone(), item_ty).is_some()
            {
                return Err("fold bindings may not shadow existing values".into());
            }
            check_expr(body, &accumulator_ty, &nested, port_env, d)?;
            accumulator_ty
        }
        Expr::Some(x) => {
            let Ty::Option(inner) = expected else {
                return Err("some requires an expected option type".into());
            };
            check_expr(x, inner, env, port_env, d)?;
            expected.clone()
        }
        Expr::None => {
            if !matches!(expected, Ty::Option(_)) {
                return Err("none requires an expected option type".into());
            }
            expected.clone()
        }
        Expr::Ok(x) => {
            let Ty::Result(ok, _) = expected else {
                return Err("ok requires an expected result type".into());
            };
            check_expr(x, ok, env, port_env, d)?;
            expected.clone()
        }
        Expr::Err(x) => {
            let Ty::Result(_, err) = expected else {
                return Err("err requires an expected result type".into());
            };
            check_expr(x, err, env, port_env, d)?;
            expected.clone()
        }
        Expr::ByteChunkMaterializeV4(_) => Ty::ByteChunkMaterializeResultV4,
    };
    if &actual != expected {
        return Err(format!(
            "expression type mismatch: expected {expected:?}, found {actual:?}"
        ));
    }
    Ok(())
}

fn infer_expr(
    e: &Expr,
    env: &BTreeMap<String, Ty>,
    port_env: &BTreeMap<String, String>,
    d: &Domain,
) -> Result<Ty, String> {
    match e {
        Expr::Arg(name) => Ok((env
            .get(name.as_str())
            .ok_or_else(|| format!("unknown argument {name}"))?)
        .clone()),
        Expr::Bool(_) => Ok(Ty::Bool),
        Expr::U64(_) => Ok(Ty::U64),
        Expr::Construct(name, _) | Expr::Variant(name, _, _) | Expr::Newtype(name, _) => {
            Ok(Ty::Named(name.clone()))
        }
        Expr::Constant(name) => d
            .decls
            .iter()
            .find_map(|decl| match decl {
                Decl::Constant(candidate, ty, _) if candidate == name => Some(ty.clone()),
                _ => None,
            })
            .ok_or_else(|| format!("unknown constant {name}")),
        Expr::Pair(left, right) => Ok(Ty::Pair(
            Box::new(infer_expr(left, env, port_env, d)?),
            Box::new(infer_expr(right, env, port_env, d)?),
        )),
        Expr::First(pair) => match infer_expr(pair, env, port_env, d)? {
            Ty::Pair(left, _) => Ok(*left),
            _ => Err("first requires pair".into()),
        },
        Expr::Second(pair) => match infer_expr(pair, env, port_env, d)? {
            Ty::Pair(_, right) => Ok(*right),
            _ => Err("second requires pair".into()),
        },
        Expr::Eq(_, _) | Expr::And(_) | Expr::Or(_) | Expr::Not(_) | Expr::Order(..) => {
            Ok(Ty::Bool)
        }
        Expr::CheckedAdd(_, _) | Expr::CheckedSub(_, _) => Ok(Ty::Option(Box::new(Ty::U64))),
        Expr::Get(base, field) => {
            let Ty::Named(name) = infer_expr(base, env, port_env, d)? else {
                return Err("field access requires record".into());
            };
            d.decls
                .iter()
                .find_map(|decl| match decl {
                    Decl::Record(record, fields) if record == &name => fields
                        .iter()
                        .find(|candidate| candidate.name == *field)
                        .map(|candidate| candidate.ty.clone()),
                    _ => None,
                })
                .ok_or_else(|| format!("unknown field {name}.{field}"))
        }
        Expr::Some(inner) => Ok(Ty::Option(Box::new(infer_expr(inner, env, port_env, d)?))),
        Expr::If(condition, yes, no) => {
            check_expr(condition, &Ty::Bool, env, port_env, d)?;
            let ty = infer_expr(yes, env, port_env, d)?;
            check_expr(no, &ty, env, port_env, d)?;
            Ok(ty)
        }
        Expr::Let(name, value, body) => {
            let value_ty = infer_expr(value, env, port_env, d)?;
            let mut nested = env.clone();
            if nested.insert(name.clone(), value_ty).is_some() {
                return Err(format!("let binding shadows {name}"));
            }
            infer_expr(body, &nested, port_env, d)
        }
        Expr::Match(_, cases) => {
            let first = cases.first().ok_or("match requires cases")?;
            let ty = infer_expr(&first.2, env, port_env, d)?;
            check_expr(e, &ty, env, port_env, d)?;
            Ok(ty)
        }
        Expr::Call(name, args) => {
            let target = d
                .functions
                .iter()
                .find(|function| function.owner.is_none() && function.name == *name)
                .ok_or_else(|| format!("unknown pure function {name}"))?;
            if target.args.len() != args.len() {
                return Err("function call contract mismatch".into());
            }
            for (argument, parameter) in args.iter().zip(&target.args) {
                check_expr(argument, &parameter.ty, env, port_env, d)?;
            }
            Ok(target.returns.clone())
        }
        Expr::CallMethod(owner, name, args) => {
            let target = d
                .functions
                .iter()
                .find(|function| function.owner.as_ref() == Some(owner) && function.name == *name)
                .ok_or_else(|| format!("unknown pure method {owner}::{name}"))?;
            if target.args.len() != args.len() {
                return Err("method call contract mismatch".into());
            }
            for (argument, parameter) in args.iter().zip(&target.args) {
                check_expr(argument, &parameter.ty, env, port_env, d)?;
            }
            Ok(target.returns.clone())
        }
        Expr::EffectRequest(port_name, method_name, args) => {
            let method = d
                .ports
                .iter()
                .find(|port| port.name == *port_name)
                .and_then(|port| {
                    port.methods
                        .iter()
                        .find(|method| method.name == *method_name)
                })
                .ok_or_else(|| format!("unknown effect method {port_name}::{method_name}"))?;
            if method.args.len() != args.len() {
                return Err("effect-port call argument count mismatch".into());
            }
            for (argument, parameter) in args.iter().zip(&method.args) {
                check_expr(argument, &parameter.ty, env, port_env, d)?;
            }
            Ok(Ty::EffectRequest(port_name.clone()))
        }
        Expr::SeqPush(collection, value) => {
            let ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedSeq(item, _) = &ty else {
                return Err("seq-push requires bounded-seq".into());
            };
            check_expr(value, item, env, port_env, d)?;
            Ok(Ty::Option(Box::new(ty)))
        }
        Expr::SetInsert(collection, value) => {
            let ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedSet(item, _) = &ty else {
                return Err("set-insert requires bounded-set".into());
            };
            check_expr(value, item, env, port_env, d)?;
            Ok(Ty::Option(Box::new(ty)))
        }
        Expr::SetRemove(collection, value) => {
            let ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedSet(item, _) = &ty else {
                return Err("set-remove requires bounded-set".into());
            };
            check_expr(value, item, env, port_env, d)?;
            Ok(ty)
        }
        Expr::MapInsert(collection, key, value) => {
            let ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedMap(key_ty, value_ty, _) = &ty else {
                return Err("map-insert requires bounded-map".into());
            };
            check_expr(key, key_ty, env, port_env, d)?;
            check_expr(value, value_ty, env, port_env, d)?;
            Ok(Ty::Option(Box::new(ty)))
        }
        Expr::MapGet(collection, key) => {
            let ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedMap(key_ty, value_ty, _) = ty else {
                return Err("map-get requires bounded-map".into());
            };
            check_expr(key, &key_ty, env, port_env, d)?;
            Ok(Ty::Option(value_ty))
        }
        Expr::MapRemove(collection, key) => {
            let ty = infer_expr(collection, env, port_env, d)?;
            let Ty::BoundedMap(key_ty, _, _) = &ty else {
                return Err("map-remove requires bounded-map".into());
            };
            check_expr(key, key_ty, env, port_env, d)?;
            Ok(ty)
        }
        Expr::Contains(collection, value) => {
            let ty = infer_expr(collection, env, port_env, d)?;
            let item = match &ty {
                Ty::BoundedSeq(item, _) | Ty::BoundedSet(item, _) => item,
                Ty::BoundedMap(key, _, _) => key,
                _ => return Err("contains requires bounded collection".into()),
            };
            check_expr(value, item, env, port_env, d)?;
            Ok(Ty::Bool)
        }
        Expr::Len(collection) => match infer_expr(collection, env, port_env, d)? {
            Ty::BoundedSeq(..) | Ty::BoundedSet(..) | Ty::BoundedMap(..) => Ok(Ty::U64),
            _ => Err("len requires bounded collection".into()),
        },
        Expr::Fold {
            collection,
            accumulator,
            initial,
            item,
            body,
        } => {
            let collection_ty = infer_expr(collection, env, port_env, d)?;
            let item_ty = match collection_ty {
                Ty::BoundedSeq(item, _) | Ty::BoundedSet(item, _) => *item,
                _ => return Err("fold requires bounded-seq or bounded-set".into()),
            };
            let accumulator_ty = infer_expr(initial, env, port_env, d)?;
            let mut nested = env.clone();
            if nested
                .insert(accumulator.clone(), accumulator_ty.clone())
                .is_some()
                || nested.insert(item.clone(), item_ty).is_some()
            {
                return Err("fold bindings may not shadow".into());
            }
            check_expr(body, &accumulator_ty, &nested, port_env, d)?;
            Ok(accumulator_ty)
        }
        Expr::Empty | Expr::None | Expr::Ok(_) | Expr::Err(_) => {
            Err("expression requires an expected result type".into())
        }
        Expr::ByteChunkMaterializeV4(_) => Ok(Ty::ByteChunkMaterializeResultV4),
    }
}

fn rust_ty(t: &Ty) -> String {
    match t {
        Ty::U8 => "u8".into(),
        Ty::U16 => "u16".into(),
        Ty::U32 => "u32".into(),
        Ty::U64 => "u64".into(),
        Ty::Bool => "bool".into(),
        Ty::Unit => "()".into(),
        Ty::Named(n) => n.clone(),
        Ty::Option(t) => format!("Option<{}>", rust_ty(t)),
        Ty::Result(a, b) => format!("Result<{},{}>", rust_ty(a), rust_ty(b)),
        Ty::Array(t, n) => format!("[{};{n}]", rust_ty(t)),
        Ty::BoundedSeq(t, n) => format!("BoundedSeq<{},{}>", rust_ty(t), n),
        Ty::BoundedSet(t, n) => format!("BoundedSet<{},{}>", rust_ty(t), n),
        Ty::BoundedMap(k, v, n) => format!("BoundedMap<{},{},{}>", rust_ty(k), rust_ty(v), n),
        Ty::Pair(left, right) => format!("({},{})", rust_ty(left), rust_ty(right)),
        Ty::EffectRequest(port) => format!("{port}Request"),
        Ty::ByteChunkMaterializeResultV4 => "ByteChunkMaterializeResultV4".into(),
    }
}
fn rust_expr(e: &Expr) -> String {
    match e {
        Expr::Arg(n) => format!("({n}).clone()"),
        Expr::Bool(v) => v.to_string(),
        Expr::U64(v) => format!("{v}u64"),
        Expr::Construct(n, fs) => format!(
            "{n}{{{}}}",
            fs.iter()
                .map(|(n, e)| format!("{n}:{}", rust_expr(e)))
                .collect::<Vec<_>>()
                .join(",")
        ),
        Expr::Get(e, n) => format!("({}).{n}.clone()", rust_expr(e)),
        Expr::Variant(t, v, None) => format!("{t}::{v}"),
        Expr::Variant(t, v, Some(e)) => format!("{t}::{v}({})", rust_expr(e)),
        Expr::Newtype(t, value) => format!("{t}({})", rust_expr(value)),
        Expr::Constant(name) => name.clone(),
        Expr::Pair(left, right) => format!("({},{})", rust_expr(left), rust_expr(right)),
        Expr::First(pair) => format!("({}).0", rust_expr(pair)),
        Expr::Second(pair) => format!("({}).1", rust_expr(pair)),
        Expr::Eq(a, b) => format!("{}=={}", rust_expr(a), rust_expr(b)),
        Expr::And(es) => format!(
            "({})",
            es.iter().map(rust_expr).collect::<Vec<_>>().join("&&")
        ),
        Expr::Or(es) => format!(
            "({})",
            es.iter().map(rust_expr).collect::<Vec<_>>().join("||")
        ),
        Expr::Not(e) => format!("!({})", rust_expr(e)),
        Expr::CheckedAdd(a, b) => format!("({}).checked_add({})", rust_expr(a), rust_expr(b)),
        Expr::CheckedSub(a, b) => format!("({}).checked_sub({})", rust_expr(a), rust_expr(b)),
        Expr::Order(op, a, b) => format!("({}){op}({})", rust_expr(a), rust_expr(b)),
        Expr::If(condition, yes, no) => format!(
            "if {}{{{}}}else{{{}}}",
            rust_expr(condition),
            rust_expr(yes),
            rust_expr(no)
        ),
        Expr::Let(name, value, body) => {
            format!("{{let {name}={};{}}}", rust_expr(value), rust_expr(body))
        }
        Expr::Match(value, cases) => format!(
            "match {}{{{}}}",
            rust_expr(value),
            cases
                .iter()
                .map(|(tag, binder, body)| match binder {
                    Some(name) => format!("{tag}({name})=>{},", rust_expr(body)),
                    None => format!("{tag}=>{},", rust_expr(body)),
                })
                .collect::<String>()
        ),
        Expr::Call(name, args) => format!(
            "{name}({})",
            args.iter().map(rust_expr).collect::<Vec<_>>().join(",")
        ),
        Expr::CallMethod(owner, name, args) => format!(
            "{owner}::{name}({})",
            args.iter().map(rust_expr).collect::<Vec<_>>().join(",")
        ),
        Expr::EffectRequest(port, method, args) => format!(
            "{port}Request::{method}{{{}}}",
            args.iter()
                .enumerate()
                .map(|(index, value)| format!("arg{index}:{}", rust_expr(value)))
                .collect::<Vec<_>>()
                .join(",")
        ),
        Expr::Empty => "Default::default()".into(),
        Expr::SeqPush(collection, value) => {
            format!("({}).pushed({})", rust_expr(collection), rust_expr(value))
        }
        Expr::SetInsert(collection, value) => {
            format!("({}).inserted({})", rust_expr(collection), rust_expr(value))
        }
        Expr::SetRemove(collection, value) => {
            format!("({}).removed(&{})", rust_expr(collection), rust_expr(value))
        }
        Expr::MapInsert(collection, key, value) => format!(
            "({}).inserted({}, {})",
            rust_expr(collection),
            rust_expr(key),
            rust_expr(value)
        ),
        Expr::MapGet(collection, key) => {
            format!("({}).get(&{})", rust_expr(collection), rust_expr(key))
        }
        Expr::MapRemove(collection, key) => {
            format!("({}).removed(&{})", rust_expr(collection), rust_expr(key))
        }
        Expr::Contains(collection, value) => format!(
            "({}).contains(&{})",
            rust_expr(collection),
            rust_expr(value)
        ),
        Expr::Len(collection) => format!("({}).len() as u64", rust_expr(collection)),
        Expr::Fold {
            collection,
            accumulator,
            initial,
            item,
            body,
        } => format!(
            "({}).iter().cloned().fold({},|{accumulator},{item}|{})",
            rust_expr(collection),
            rust_expr(initial),
            rust_expr(body)
        ),
        Expr::Some(e) => format!("Some({})", rust_expr(e)),
        Expr::None => "None".into(),
        Expr::Ok(e) => format!("Ok({})", rust_expr(e)),
        Expr::Err(e) => format!("Err({})", rust_expr(e)),
        Expr::ByteChunkMaterializeV4(ir4) => format!(
            "ByteChunkMaterializeResultV4::from_ir4(&{:?}, {:?})",
            ir4.as_bytes(),
            ir4.node_identity()
        ),
    }
}
fn sum_max(types: impl Iterator<Item = String>) -> String {
    let mut types = types;
    let Some(first) = types.next() else {
        return "0usize".into();
    };
    types.fold(first, |a, b| format!("if {a}>{b}{{{a}}}else{{{b}}}"))
}

pub fn render(d: &Domain, source: &str, ir: &str, smith: &str) -> String {
    let mut o = String::new();
    o.push_str(&format!("// @generated by smith domain-rust-v1; no target text was accepted\npub mod {} {{\n#![forbid(unsafe_code)]\n", d.module));
    o.push_str(&format!("pub const DOMAIN_NAME:&str={:?};pub const DOMAIN_MODULE:&str={:?};pub const SOURCE_SHA256:&str={:?};pub const TYPED_IR_SHA256:&str={:?};pub const SMITH_SHA256:&str={:?};\n",d.name,d.module,source,ir,smith));
    if d.functions
        .iter()
        .any(|function| matches!(function.body, Expr::ByteChunkMaterializeV4(_)))
    {
        o.push_str("#[derive(Clone,Copy,Debug,PartialEq,Eq)]pub enum ByteChunkMaterializeBindingRefusalV4{MissingBinding,SurplusBinding}#[derive(Clone,Debug,PartialEq,Eq)]pub struct ByteChunkMaterializeResultV4{ir4:Vec<u8>,node_identity:[u8;32]}impl ByteChunkMaterializeResultV4{fn from_ir4(ir4:&[u8],node_identity:[u8;32])->Self{Self{ir4:ir4.to_vec(),node_identity}}pub fn ir4(&self)->&[u8]{&self.ir4}pub fn node_identity(&self)->[u8;32]{self.node_identity}pub fn engrave(&self,binding:Option<&[u8]>)->Result<Vec<u8>,ByteChunkMaterializeBindingRefusalV4>{match(self.ir4[14],binding.is_some()){(0,true)=>Err(ByteChunkMaterializeBindingRefusalV4::SurplusBinding),(1,false)=>Err(ByteChunkMaterializeBindingRefusalV4::MissingBinding),_=>Ok(_bcm4_engrave(&self.ir4,binding))}}}\n");
        o.push_str(BCM4_GENERATED_RUNTIME);
    }
    o.push_str("#[derive(Clone,Copy,Debug,PartialEq,Eq)]pub enum CodecError{Truncated,Trailing,InvalidTag}\npub trait DomainCodec:Sized{const MAX_ENCODED_LEN:usize;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>;fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>;fn encode(&self,o:&mut[u8])->Result<usize,CodecError>{let mut a=0;self.encode_into(o,&mut a)?;Ok(a)}fn decode(i:&[u8])->Result<Self,CodecError>{let mut a=0;let v=Self::decode_from(i,&mut a)?;if a!=i.len(){return Err(CodecError::Trailing)}Ok(v)}}\n");
    o.push_str("macro_rules! fixed{($t:ty,$n:expr)=>{impl DomainCodec for $t{const MAX_ENCODED_LEN:usize=$n;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{let e=a.checked_add($n).ok_or(CodecError::Truncated)?;if e>o.len(){return Err(CodecError::Truncated)}o[*a..e].copy_from_slice(&self.to_le_bytes());*a=e;Ok(())}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{let e=a.checked_add($n).ok_or(CodecError::Truncated)?;let s=i.get(*a..e).ok_or(CodecError::Truncated)?;let mut b=[0u8;$n];b.copy_from_slice(s);*a=e;Ok(<$t>::from_le_bytes(b))}}}}fixed!(u8,1);fixed!(u16,2);fixed!(u32,4);fixed!(u64,8);\n");
    o.push_str("impl DomainCodec for bool{const MAX_ENCODED_LEN:usize=1;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{(*self as u8).encode_into(o,a)}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{match u8::decode_from(i,a)?{0=>Ok(false),1=>Ok(true),_=>Err(CodecError::InvalidTag)}}}impl DomainCodec for(){const MAX_ENCODED_LEN:usize=0;fn encode_into(&self,_:&mut[u8],_:&mut usize)->Result<(),CodecError>{Ok(())}fn decode_from(_:&[u8],_:&mut usize)->Result<Self,CodecError>{Ok(())}}\n");
    o.push_str("impl<T:DomainCodec>DomainCodec for Option<T>{const MAX_ENCODED_LEN:usize=1+T::MAX_ENCODED_LEN;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{match self{None=>0u8.encode_into(o,a),Some(v)=>{1u8.encode_into(o,a)?;v.encode_into(o,a)}}}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{match u8::decode_from(i,a)?{0=>Ok(None),1=>Ok(Some(T::decode_from(i,a)?)),_=>Err(CodecError::InvalidTag)}}}impl<T:DomainCodec,E:DomainCodec>DomainCodec for Result<T,E>{const MAX_ENCODED_LEN:usize=1+if T::MAX_ENCODED_LEN>E::MAX_ENCODED_LEN{T::MAX_ENCODED_LEN}else{E::MAX_ENCODED_LEN};fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{match self{Ok(v)=>{0u8.encode_into(o,a)?;v.encode_into(o,a)}Err(e)=>{1u8.encode_into(o,a)?;e.encode_into(o,a)}}}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{match u8::decode_from(i,a)?{0=>Ok(Ok(T::decode_from(i,a)?)),1=>Ok(Err(E::decode_from(i,a)?)),_=>Err(CodecError::InvalidTag)}}}\n");
    o.push_str("impl<A:DomainCodec,B:DomainCodec>DomainCodec for(A,B){const MAX_ENCODED_LEN:usize=A::MAX_ENCODED_LEN+B::MAX_ENCODED_LEN;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{self.0.encode_into(o,a)?;self.1.encode_into(o,a)}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{Ok((A::decode_from(i,a)?,B::decode_from(i,a)?))}}\n");
    o.push_str("impl<const N:usize>DomainCodec for [u8;N]{const MAX_ENCODED_LEN:usize=N;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{let e=a.checked_add(N).ok_or(CodecError::Truncated)?;if e>o.len(){return Err(CodecError::Truncated)}o[*a..e].copy_from_slice(self);*a=e;Ok(())}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{let e=a.checked_add(N).ok_or(CodecError::Truncated)?;let mut b=[0u8;N];b.copy_from_slice(i.get(*a..e).ok_or(CodecError::Truncated)?);*a=e;Ok(b)}}\n");
    o.push_str("#[derive(Clone,Debug,PartialEq,Eq)]pub struct BoundedSeq<T,const N:usize>{items:Vec<T>}impl<T,const N:usize>Default for BoundedSeq<T,N>{fn default()->Self{Self{items:Vec::new()}}}impl<T:Clone,const N:usize>BoundedSeq<T,N>{pub fn pushed(mut self,value:T)->Option<Self>{if self.items.len()>=N{return None}self.items.push(value);Some(self)}pub fn contains(&self,value:&T)->bool where T:PartialEq{self.items.contains(value)}pub fn iter(&self)->core::slice::Iter<'_,T>{self.items.iter()}pub fn len(&self)->usize{self.items.len()}}impl<T:DomainCodec,const N:usize>DomainCodec for BoundedSeq<T,N>{const MAX_ENCODED_LEN:usize=4+N*T::MAX_ENCODED_LEN;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{let n=u32::try_from(self.items.len()).map_err(|_|CodecError::InvalidTag)?;n.encode_into(o,a)?;for value in &self.items{value.encode_into(o,a)?}Ok(())}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{let n=u32::decode_from(i,a)? as usize;if n>N{return Err(CodecError::InvalidTag)}let mut items=Vec::with_capacity(n);for _ in 0..n{items.push(T::decode_from(i,a)?)}Ok(Self{items})}}\n");
    o.push_str("#[derive(Clone,Debug,PartialEq,Eq)]pub struct BoundedSet<T,const N:usize>{items:Vec<T>}impl<T,const N:usize>Default for BoundedSet<T,N>{fn default()->Self{Self{items:Vec::new()}}}impl<T:Clone+PartialEq,const N:usize>BoundedSet<T,N>{pub fn inserted(mut self,value:T)->Option<Self>{if self.items.contains(&value){return Some(self)}if self.items.len()>=N{return None}self.items.push(value);Some(self)}pub fn removed(mut self,value:&T)->Self{self.items.retain(|item|item!=value);self}pub fn contains(&self,value:&T)->bool{self.items.contains(value)}pub fn iter(&self)->core::slice::Iter<'_,T>{self.items.iter()}pub fn len(&self)->usize{self.items.len()}}impl<T:DomainCodec+PartialEq,const N:usize>DomainCodec for BoundedSet<T,N>{const MAX_ENCODED_LEN:usize=4+N*T::MAX_ENCODED_LEN;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{let n=u32::try_from(self.items.len()).map_err(|_|CodecError::InvalidTag)?;n.encode_into(o,a)?;for value in &self.items{value.encode_into(o,a)?}Ok(())}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{let n=u32::decode_from(i,a)? as usize;if n>N{return Err(CodecError::InvalidTag)}let mut items=Vec::with_capacity(n);for _ in 0..n{let value=T::decode_from(i,a)?;if items.contains(&value){return Err(CodecError::InvalidTag)}items.push(value)}Ok(Self{items})}}\n");
    o.push_str("#[derive(Clone,Debug,PartialEq,Eq)]pub struct BoundedMap<K,V,const N:usize>{items:Vec<(K,V)>}impl<K,V,const N:usize>Default for BoundedMap<K,V,N>{fn default()->Self{Self{items:Vec::new()}}}impl<K:Clone+PartialEq,V:Clone,const N:usize>BoundedMap<K,V,N>{pub fn inserted(mut self,key:K,value:V)->Option<Self>{if let Some(entry)=self.items.iter_mut().find(|(candidate,_)|candidate==&key){entry.1=value;return Some(self)}if self.items.len()>=N{return None}self.items.push((key,value));Some(self)}pub fn removed(mut self,key:&K)->Self{self.items.retain(|(candidate,_)|candidate!=key);self}pub fn get(&self,key:&K)->Option<V>{self.items.iter().find(|(candidate,_)|candidate==key).map(|(_,value)|value.clone())}pub fn contains(&self,key:&K)->bool{self.items.iter().any(|(candidate,_)|candidate==key)}pub fn len(&self)->usize{self.items.len()}}impl<K:DomainCodec+PartialEq,V:DomainCodec,const N:usize>DomainCodec for BoundedMap<K,V,N>{const MAX_ENCODED_LEN:usize=4+N*(K::MAX_ENCODED_LEN+V::MAX_ENCODED_LEN);fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{let n=u32::try_from(self.items.len()).map_err(|_|CodecError::InvalidTag)?;n.encode_into(o,a)?;for(key,value)in &self.items{key.encode_into(o,a)?;value.encode_into(o,a)?}Ok(())}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{let n=u32::decode_from(i,a)? as usize;if n>N{return Err(CodecError::InvalidTag)}let mut items=Vec::with_capacity(n);for _ in 0..n{let key=K::decode_from(i,a)?;if items.iter().any(|(candidate,_)|candidate==&key){return Err(CodecError::InvalidTag)}let value=V::decode_from(i,a)?;items.push((key,value))}Ok(Self{items})}}\n");
    for x in &d.decls {
        match x{
        Decl::Newtype(n,t)=>o.push_str(&format!("#[derive(Clone,Debug,PartialEq,Eq)]pub struct {n}(pub {});impl DomainCodec for {n}{{const MAX_ENCODED_LEN:usize=<{} as DomainCodec>::MAX_ENCODED_LEN;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{{self.0.encode_into(o,a)}}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{{Ok(Self(<{} as DomainCodec>::decode_from(i,a)?))}}}}\n",rust_ty(t),rust_ty(t),rust_ty(t))),
        Decl::Fixed(n,w)=>o.push_str(&format!("#[derive(Clone,Debug,PartialEq,Eq)]pub struct {n}(pub[u8;{w}]);impl DomainCodec for {n}{{const MAX_ENCODED_LEN:usize={w};fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{{let e=a.checked_add({w}).ok_or(CodecError::Truncated)?;if e>o.len(){{return Err(CodecError::Truncated)}}o[*a..e].copy_from_slice(&self.0);*a=e;Ok(())}}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{{let e=a.checked_add({w}).ok_or(CodecError::Truncated)?;let mut b=[0u8;{w}];b.copy_from_slice(i.get(*a..e).ok_or(CodecError::Truncated)?);*a=e;Ok(Self(b))}}}}\n")),
        Decl::Record(n,fs)=>{let max=fs.iter().map(|f|format!("<{} as DomainCodec>::MAX_ENCODED_LEN",rust_ty(&f.ty))).collect::<Vec<_>>().join("+");o.push_str(&format!("#[derive(Clone,Debug,PartialEq,Eq)]pub struct {n}{{{}}}impl DomainCodec for {n}{{const MAX_ENCODED_LEN:usize={max};fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{{{}Ok(())}}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{{Ok(Self{{{}}})}}}}\n",fs.iter().map(|f|format!("pub {}:{},",f.name,rust_ty(&f.ty))).collect::<String>(),fs.iter().map(|f|format!("self.{}.encode_into(o,a)?;",f.name)).collect::<String>(),fs.iter().map(|f|format!("{}:<{} as DomainCodec>::decode_from(i,a)?,",f.name,rust_ty(&f.ty))).collect::<String>()));},
        Decl::Enum(n,vs)=>{let max=sum_max(vs.iter().filter_map(|(_,t)|t.as_ref()).map(|t|format!("<{} as DomainCodec>::MAX_ENCODED_LEN",rust_ty(t))));o.push_str(&format!("#[derive(Clone,Debug,PartialEq,Eq)]pub enum {n}{{{}}}impl DomainCodec for {n}{{const MAX_ENCODED_LEN:usize=2+({max});fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{{match self{{{}}}Ok(())}}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{{match u16::decode_from(i,a)?{{{}_=>Err(CodecError::InvalidTag)}}}}}}\n",vs.iter().map(|(v,t)|match t{Some(t)=>format!("{v}({}),",rust_ty(t)),None=>format!("{v},")}).collect::<String>(),vs.iter().enumerate().map(|(i,(v,t))|match t{Some(_)=>format!("Self::{v}(x)=>{{({i}u16).encode_into(o,a)?;x.encode_into(o,a)?}},"),None=>format!("Self::{v}=>({i}u16).encode_into(o,a)?,")}).collect::<String>(),vs.iter().enumerate().map(|(i,(v,t))|match t{Some(t)=>format!("{i}=>Ok(Self::{v}(<{} as DomainCodec>::decode_from(i,a)?)),",rust_ty(t)),None=>format!("{i}=>Ok(Self::{v}),")}).collect::<String>()));},
        Decl::Constant(n,t,ConstValue::U64(v))=>o.push_str(&format!("pub const {n}:{}={v};\n",rust_ty(t))),
        Decl::Constant(n,t,ConstValue::Bytes(v))=>o.push_str(&format!("pub const {n}:{}={:?};\n",rust_ty(t),v)),
    }
    }
    for p in &d.ports {
        o.push_str(&format!(
            "#[derive(Clone,Debug,PartialEq,Eq)]pub enum {}Request{{",
            p.name
        ));
        for m in &p.methods {
            o.push_str(&format!(
                "{}{{{}}},",
                m.name,
                m.args
                    .iter()
                    .enumerate()
                    .map(|(index, arg)| format!("arg{index}:{}", rust_ty(&arg.ty)))
                    .collect::<Vec<_>>()
                    .join(",")
            ));
        }
        o.push_str("}\n")
    }
    for f in d.functions.iter().filter(|f| f.owner.is_none()) {
        o.push_str(&format!(
            "pub fn {}({})->{}{{{}}}\n",
            f.name,
            f.args
                .iter()
                .map(|a| format!("{}:{}", a.name, rust_ty(&a.ty)))
                .collect::<Vec<_>>()
                .join(","),
            rust_ty(&f.returns),
            rust_expr(&f.body)
        ))
    }
    let owners: BTreeSet<_> = d
        .functions
        .iter()
        .filter_map(|f| f.owner.as_ref())
        .collect();
    for owner in owners {
        o.push_str(&format!("impl {owner}{{"));
        for f in d
            .functions
            .iter()
            .filter(|f| f.owner.as_ref() == Some(owner))
        {
            o.push_str(&format!(
                "pub fn {}({})->{}{{{}}}",
                f.name,
                f.args
                    .iter()
                    .map(|a| format!("{}:{}", a.name, rust_ty(&a.ty)))
                    .collect::<Vec<_>>()
                    .join(","),
                rust_ty(&f.returns),
                rust_expr(&f.body)
            ))
        }
        o.push_str("}\n")
    }
    for c in &d.codecs {
        o.push_str(&format!("pub fn {}(value:&{},out:&mut[u8])->Result<usize,CodecError>{{value.encode(out)}}pub fn {}(input:&[u8])->Result<{},CodecError>{{<{} as DomainCodec>::decode(input)}}\n",c.encode,rust_ty(&c.ty),c.decode,rust_ty(&c.ty),rust_ty(&c.ty)))
    }
    o.push_str("}\n");
    o
}

const BCM4_GENERATED_RUNTIME: &str = r#"
fn _bcm4_sha256(input:&[u8])->[u8;32]{
 const K:[u32;64]=[0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2];
 let mut h:[u32;8]=[0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19];let mut m=input.to_vec();let bits=(m.len() as u64).wrapping_mul(8);m.push(0x80);while m.len()%64!=56{m.push(0)}m.extend_from_slice(&bits.to_be_bytes());
 for c in m.chunks_exact(64){let mut w=[0u32;64];for(i,x)in c.chunks_exact(4).enumerate(){w[i]=u32::from_be_bytes(x.try_into().unwrap())}for i in 16..64{let a=w[i-15].rotate_right(7)^w[i-15].rotate_right(18)^(w[i-15]>>3);let b=w[i-2].rotate_right(17)^w[i-2].rotate_right(19)^(w[i-2]>>10);w[i]=w[i-16].wrapping_add(a).wrapping_add(w[i-7]).wrapping_add(b)}let(mut a,mut b,mut c0,mut d,mut e,mut f,mut g,mut z)=(h[0],h[1],h[2],h[3],h[4],h[5],h[6],h[7]);for i in 0..64{let s1=e.rotate_right(6)^e.rotate_right(11)^e.rotate_right(25);let ch=(e&f)^(!e&g);let t1=z.wrapping_add(s1).wrapping_add(ch).wrapping_add(K[i]).wrapping_add(w[i]);let s0=a.rotate_right(2)^a.rotate_right(13)^a.rotate_right(22);let maj=(a&b)^(a&c0)^(b&c0);let t2=s0.wrapping_add(maj);z=g;g=f;f=e;e=d.wrapping_add(t1);d=c0;c0=b;b=a;a=t1.wrapping_add(t2)}for(i,v)in[a,b,c0,d,e,f,g,z].iter().enumerate(){h[i]=h[i].wrapping_add(*v)}}let mut o=[0u8;32];for(i,v)in h.iter().enumerate(){o[i*4..i*4+4].copy_from_slice(&v.to_be_bytes())}o}
fn _bcm4_receipt(request:&[u8],binding:Option<&[u8]>,channel:u8,code:u8,fact0:u64,fact1:u64,output:&[u8])->Vec<u8>{let mut r=Vec::with_capacity(100+output.len());r.extend_from_slice(b"RBCMRC04");r.extend_from_slice(&4u16.to_be_bytes());r.extend_from_slice(&_bcm4_sha256(request));r.extend_from_slice(&binding.map_or([0;32],_bcm4_sha256));r.push(channel);r.push(code);r.extend_from_slice(&fact0.to_be_bytes());r.extend_from_slice(&fact1.to_be_bytes());r.extend_from_slice(&(output.len()as u64).to_be_bytes());r.extend_from_slice(output);r}
fn _bcm4_engrave(ir4:&[u8],binding:Option<&[u8]>)->Vec<u8>{let mut rq=b"RBCMRQ04".to_vec();rq.extend_from_slice(&4u16.to_be_bytes());rq.extend_from_slice(&ir4[14..]);if ir4[14]==0{let n=u32::from_be_bytes(ir4[15..19].try_into().unwrap())as u64;let out=&ir4[19..];if n>4096{return _bcm4_receipt(&rq,binding,3,1,n,4096,&[])}return _bcm4_receipt(&rq,binding,0,0,n,4096,out)}let identity:&[u8]=&ir4[15..47];let resource_length=u64::from_be_bytes(ir4[47..55].try_into().unwrap());let offset=u64::from_be_bytes(ir4[55..63].try_into().unwrap());let n=u64::from_be_bytes(ir4[63..71].try_into().unwrap());let Some(bi)=binding else{return _bcm4_receipt(&rq,None,1,1,n,0,&[])};let version=4u16.to_be_bytes();let fields:[(u64,usize,&[u8]);6]=[(1,0,b"RBCMBI04"),(2,8,&version),(3,10,identity),(4,42,&ir4[47..55]),(5,50,&ir4[55..63]),(6,58,&ir4[63..71])];for(ordinal,start,expected)in fields{for(index,byte)in expected.iter().enumerate(){if bi.get(start+index)!=Some(byte){return _bcm4_receipt(&rq,Some(bi),1,2,ordinal,index as u64,&[])}}}if bi.len()<70{return _bcm4_receipt(&rq,Some(bi),1,2,7,bi.len().saturating_sub(66)as u64,&[])}let encoded=u32::from_be_bytes(bi[66..70].try_into().unwrap())as u64;let observed=&bi[70..];let actual=observed.len()as u64;if encoded!=actual{return _bcm4_receipt(&rq,Some(bi),1,3,encoded,actual,&[])}if actual!=n{return _bcm4_receipt(&rq,Some(bi),1,3,actual,n,&[])}if _bcm4_sha256(observed).as_slice()!=identity{return _bcm4_receipt(&rq,Some(bi),1,4,n,0,&[])}let Some(end)=offset.checked_add(n)else{return _bcm4_receipt(&rq,Some(bi),2,1,offset,n,&[])};if end>resource_length{return _bcm4_receipt(&rq,Some(bi),2,2,end,resource_length,&[])}if n>4096{return _bcm4_receipt(&rq,Some(bi),3,1,n,4096,&[])}_bcm4_receipt(&rq,Some(bi),0,0,n,4096,observed)}
"#;

pub fn compatibility(d: &Domain) -> serde_json::Value {
    serde_json::json!({"version":2,"artifact_kind":"domain","target":"domain-rust","status":"complete","declarations":d.decls.len(),"ports":d.ports.len(),"functions":d.functions.len(),"codecs":d.codecs.len(),"unsupported":[],"boundary":"closed non-Turing domain IR; total conditionals and option/result matches; finite bounded folds and collections; checked arithmetic; typed effect-request data with explicit result resumption; no trait execution, inference, templates, host-language escape, ambient effects, or native AOT"})
}

#[derive(Clone, Debug)]
enum TestExpectation {
    True(Expr),
    Equal(Expr, Expr),
}

#[derive(Clone, Debug)]
pub struct DomainTest {
    pub name: String,
    pub subject_path: String,
    pub subject_sha256: String,
    cases: Vec<(String, TestExpectation)>,
}

pub fn parse_test(v: &Value, subject: &Domain) -> Result<DomainTest, String> {
    let top = list(v)?;
    if form_head(&top)? != "domain-test" || top.len() < 3 {
        return Err("expected domain-test artifact".into());
    }
    let name = ident(&atom(top[1])?)?;
    let mut version = false;
    let mut subject_binding = None;
    let mut cases = Vec::new();
    let mut sections = BTreeSet::new();
    for section in &top[2..] {
        let values = list(section)?;
        let head = form_head(&values)?;
        if !sections.insert(head.clone()) {
            return Err(format!("duplicate domain-test section {head}"));
        }
        match (head.as_str(), values.as_slice()) {
            ("version", [_, value]) if atom(value)? == "1" => version = true,
            ("subject", [_, path, digest]) => {
                let path = atom(path)?;
                let digest = atom(digest)?;
                if path.is_empty()
                    || std::path::Path::new(&path).is_absolute()
                    || path.split('/').any(|part| part == ".." || part.is_empty())
                {
                    return Err(
                        "domain-test subject path must be nonempty, relative, and traversal-free"
                            .into(),
                    );
                }
                let hex = digest.strip_prefix("sha256:").unwrap_or("");
                if hex.len() != 64
                    || !hex
                        .bytes()
                        .all(|byte| byte.is_ascii_hexdigit() && !byte.is_ascii_uppercase())
                {
                    return Err(
                        "domain-test subject digest must be sha256: plus lowercase hex".into(),
                    );
                }
                subject_binding = Some((path, digest));
            }
            ("cases", [_, rest @ ..]) if !rest.is_empty() => {
                for case in rest {
                    let case = list(case)?;
                    if form_head(&case)? != "case" || case.len() != 3 {
                        return Err("domain-test case requires name and expectation".into());
                    }
                    let case_name = ident(&atom(case[1])?)?;
                    let expectation = list(case[2])?;
                    let expectation =
                        match (form_head(&expectation)?.as_str(), expectation.as_slice()) {
                            ("expect-true", [_, value]) => TestExpectation::True(expr(value)?),
                            ("expect-eq", [_, left, right]) => {
                                TestExpectation::Equal(expr(left)?, expr(right)?)
                            }
                            _ => {
                                return Err(
                                    "domain-test expectation must be expect-true or expect-eq"
                                        .into(),
                                )
                            }
                        };
                    cases.push((case_name, expectation));
                }
            }
            _ => return Err(format!("unsupported domain-test section {head}")),
        }
    }
    if !version {
        return Err("domain-test version 1 required".into());
    }
    require_unique(
        cases.iter().map(|(name, _)| name.as_str()),
        "test case",
        &name,
    )?;
    let (subject_path, subject_sha256) = subject_binding.ok_or("domain-test subject required")?;
    let env = BTreeMap::new();
    let ports = BTreeMap::new();
    for (_, expectation) in &cases {
        match expectation {
            TestExpectation::True(value) => check_expr(value, &Ty::Bool, &env, &ports, subject)?,
            TestExpectation::Equal(left, right) => {
                let ty = infer_expr(left, &env, &ports, subject)?;
                check_expr(right, &ty, &env, &ports, subject)?;
            }
        }
    }
    Ok(DomainTest {
        name,
        subject_path,
        subject_sha256,
        cases,
    })
}

pub fn render_test(test: &DomainTest, subject_module: &str) -> String {
    let mut output = format!(
        "#[cfg(test)]mod domain_test_{}{{use super::{}::*;",
        test.name.to_ascii_lowercase(),
        subject_module
    );
    for (name, expectation) in &test.cases {
        output.push_str(&format!("#[test]fn {name}(){{"));
        match expectation {
            TestExpectation::True(value) => {
                output.push_str(&format!("assert!({});", rust_expr(value)))
            }
            TestExpectation::Equal(left, right) => output.push_str(&format!(
                "assert_eq!({},{});",
                rust_expr(left),
                rust_expr(right)
            )),
        }
        output.push_str("}");
    }
    output.push_str("}\n");
    output
}

pub fn module_name(domain: &Domain) -> &str {
    &domain.module
}

#[cfg(test)]
mod bcm4_bridge_tests {
    use super::*;

    fn domain_with(body: &str) -> Domain {
        let source = format!(
            "(domain bridge (version 1) (module bridge) (functions (function entry (args) (returns ByteChunkMaterializeResultV4) (body {body}))))"
        );
        parse_source(&source).expect("validate BCM4 domain fixture")
    }

    fn decode_hex(text: &str) -> Vec<u8> {
        let nibble = |byte: u8| {
            if byte <= b'9' {
                byte - b'0'
            } else {
                byte - b'a' + 10
            }
        };
        text.as_bytes()
            .chunks_exact(2)
            .map(|pair| (nibble(pair[0]) << 4) | nibble(pair[1]))
            .collect()
    }

    #[test]
    fn literal_one_lowers_to_exact_ir4_and_rc4_without_source_reparse() {
        let domain = domain_with("(byte-chunk-materialize-v4 (literal (hex 01)))");
        let ir4 = domain.bcm4_ir4("entry").unwrap();
        assert_eq!(
            ir4.as_bytes(),
            decode_hex("5242434d49523034000442434d34000000000101")
        );
        assert_eq!(
            shared::byte_chunk_materialize_v4::Ir4::decode(ir4.as_bytes()).unwrap(),
            *ir4
        );
        assert_eq!(
            ir4.derive_request(),
            decode_hex("5242434d525130340004000000000101")
        );
        assert_eq!(&domain.bcm4_embedded_ir4("entry").unwrap()[..4], &20u32.to_be_bytes());
        assert_eq!(domain.bcm4_node_identity("entry").unwrap(), ir4.node_identity());
        let result = domain.bcm4_engrave("entry", None).unwrap();
        assert_eq!(
            result.receipt,
            decode_hex("5242434d5243303400043dc9d94e013c24182dbfc7f2372b93dcee08eced9df2c8ce74ba1e340c1593180000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000001000000000000000000101")
        );
    }

    #[test]
    fn literal_4097_is_source_valid_then_runtime_bound_exceeded() {
        let zeros = "00".repeat(4097);
        let domain = domain_with(&format!(
            "(byte-chunk-materialize-v4 (literal (hex {zeros})))"
        ));
        assert_eq!(domain.bcm4_ir4("entry").unwrap().as_bytes().len(), 4116);
        let result = domain.bcm4_engrave("entry", None).unwrap();
        assert_eq!(result.outcome.channel, shared::byte_chunk_materialize_v4::Channel::Refusal);
        assert_eq!(result.outcome.code, 1);
        assert_eq!((result.outcome.fact0, result.outcome.fact1), (4097, 4096));
        assert_eq!(result.receipt.len(), 100);
    }

    #[test]
    fn resource_expression_lowers_in_field_order_and_uses_explicit_binding() {
        let domain = domain_with("(byte-chunk-materialize-v4 (resource-slice (identity (sha256 4bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a)) (resource-length (u64 1)) (offset (u64 0)) (length (u64 1))))");
        assert_eq!(domain.bcm4_ir4("entry").unwrap().as_bytes().len(), 71);
        assert_eq!(&domain.bcm4_embedded_ir4("entry").unwrap()[..4], &71u32.to_be_bytes());
        let binding = decode_hex("5242434d4249303400044bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a0000000000000001000000000000000000000000000000010000000101");
        let result = domain.bcm4_engrave("entry", Some(&binding)).unwrap();
        assert_eq!(result.outcome.channel, shared::byte_chunk_materialize_v4::Channel::Success);
        assert_eq!(result.output, vec![1]);
    }

    #[test]
    fn bridge_refuses_wrong_context_and_noncanonical_forms() {
        let wrong_return = "(domain bridge (version 1) (module bridge) (functions (function entry (args) (returns u64) (body (byte-chunk-materialize-v4 (literal (hex 01)))))))";
        assert!(parse_source(wrong_return)
            .unwrap_err()
            .contains("expression type mismatch"));

        for body in [
            "(byte-chunk-materialize-v4)",
            "(byte-chunk-materialize-v4 (unknown))",
            "(byte-chunk-materialize-v4 (literal (hex FF)))",
            "(byte-chunk-materialize-v4 (literal (hex 000)))",
        ] {
            let source = format!("(domain bridge (version 1) (module bridge) (functions (function entry (args) (returns ByteChunkMaterializeResultV4) (body {body}))))");
            assert!(parse_source(&source).is_err(), "unexpectedly accepted {body}");
        }
    }

    #[test]
    fn generated_target_embeds_ir_not_rune_source() {
        let domain = domain_with("(byte-chunk-materialize-v4 (literal (hex 01)))");
        let generated = render(&domain, "source", "ir", "smith");
        assert!(generated.contains("ByteChunkMaterializeResultV4::from_ir4"));
        assert!(!generated.contains("byte-chunk-materialize-v4"));
        syn::parse_file(&generated).expect("generated BCM4 domain target is valid Rust");
    }
}
