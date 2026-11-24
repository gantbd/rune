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
    Eq(Box<Expr>, Box<Expr>),
    And(Vec<Expr>),
    Or(Vec<Expr>),
    Not(Box<Expr>),
    CheckedAdd(Box<Expr>, Box<Expr>),
    Some(Box<Expr>),
    None,
    Ok(Box<Expr>),
    Err(Box<Expr>),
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
        ("eq", [_, a, b]) => Ok(Expr::Eq(Box::new(expr(a)?), Box::new(expr(b)?))),
        ("checked-add", [_, a, b]) => Ok(Expr::CheckedAdd(Box::new(expr(a)?), Box::new(expr(b)?))),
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
                    functions.push(Function {
                        owner,
                        name,
                        args: args[1..]
                            .iter()
                            .map(|v| field(v, "arg"))
                            .collect::<Result<_, _>>()?,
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
        Ty::Option(t) | Ty::Array(t, _) => type_refs(t, names),
        Ty::Result(a, b) => {
            type_refs(a, names)?;
            type_refs(b, names)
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
        type_refs(&f.returns, &names)?;
        validate_expr(&f.body, f, d)?
    }
    for c in &d.codecs {
        type_refs(&c.ty, &names)?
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
    let args: BTreeSet<_> = f.args.iter().map(|a| a.name.as_str()).collect();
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
    fn walk(
        e: &Expr,
        a: &BTreeSet<&str>,
        r: &BTreeMap<&String, &Vec<Field>>,
        en: &BTreeMap<&String, &Vec<(String, Option<Ty>)>>,
    ) -> Result<(), String> {
        match e {
            Expr::Arg(n) if !a.contains(n.as_str()) => Err(format!("unknown argument {n}")),
            Expr::Construct(n, fs) => {
                let expected = r.get(n).ok_or_else(|| format!("unknown record {n}"))?;
                let got: BTreeSet<_> = fs.iter().map(|(n, _)| n).collect();
                if got.len() != fs.len()
                    || got.len() != expected.len()
                    || expected.iter().any(|x| !got.contains(&x.name))
                {
                    return Err(format!("record construction {n} is not exact"));
                }
                for (_, e) in fs {
                    walk(e, a, r, en)?
                }
                Ok(())
            }
            Expr::Variant(n, v, p) => {
                let variants = en.get(n).ok_or_else(|| format!("unknown enum {n}"))?;
                let expected = variants
                    .iter()
                    .find(|(x, _)| x == v)
                    .ok_or_else(|| format!("unknown variant {n}::{v}"))?;
                if expected.1.is_some() != p.is_some() {
                    return Err("variant payload mismatch".into());
                }
                if let Some(x) = p {
                    walk(x, a, r, en)?
                }
                Ok(())
            }
            Expr::Get(x, _) | Expr::Not(x) | Expr::Some(x) | Expr::Ok(x) | Expr::Err(x) => {
                walk(x, a, r, en)
            }
            Expr::Eq(x, y) | Expr::CheckedAdd(x, y) => {
                walk(x, a, r, en)?;
                walk(y, a, r, en)
            }
            Expr::And(xs) | Expr::Or(xs) => {
                for x in xs {
                    walk(x, a, r, en)?
                }
                Ok(())
            }
            _ => Ok(()),
        }
    }
    walk(e, &args, &records, &enums)?;
    let env: BTreeMap<_, _> = f.args.iter().map(|a| (a.name.as_str(), &a.ty)).collect();
    check_expr(e, &f.returns, &env, d)
}

fn check_expr(
    e: &Expr,
    expected: &Ty,
    env: &BTreeMap<&str, &Ty>,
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
        Expr::Arg(name) => (*env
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
                check_expr(value, &field.ty, env, d)?;
            }
            Ty::Named(name.clone())
        }
        Expr::Get(base, field) => {
            let base_ty = infer_expr(base, env, d)?;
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
                (Some(t), Some(e)) => check_expr(e, t, env, d)?,
                (None, None) => {}
                _ => return Err("variant payload mismatch".into()),
            };
            Ty::Named(name.clone())
        }
        Expr::Eq(a, b) => {
            let at = infer_expr(a, env, d)?;
            check_expr(b, &at, env, d)?;
            Ty::Bool
        }
        Expr::And(xs) | Expr::Or(xs) => {
            for x in xs {
                check_expr(x, &Ty::Bool, env, d)?
            }
            Ty::Bool
        }
        Expr::Not(x) => {
            check_expr(x, &Ty::Bool, env, d)?;
            Ty::Bool
        }
        Expr::CheckedAdd(a, b) => {
            check_expr(a, &Ty::U64, env, d)?;
            check_expr(b, &Ty::U64, env, d)?;
            Ty::Option(Box::new(Ty::U64))
        }
        Expr::Some(x) => {
            let Ty::Option(inner) = expected else {
                return Err("some requires an expected option type".into());
            };
            check_expr(x, inner, env, d)?;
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
            check_expr(x, ok, env, d)?;
            expected.clone()
        }
        Expr::Err(x) => {
            let Ty::Result(_, err) = expected else {
                return Err("err requires an expected result type".into());
            };
            check_expr(x, err, env, d)?;
            expected.clone()
        }
    };
    if &actual != expected {
        return Err(format!(
            "expression type mismatch: expected {expected:?}, found {actual:?}"
        ));
    }
    Ok(())
}

fn infer_expr(e: &Expr, env: &BTreeMap<&str, &Ty>, d: &Domain) -> Result<Ty, String> {
    match e {
        Expr::Arg(name) => Ok((*env
            .get(name.as_str())
            .ok_or_else(|| format!("unknown argument {name}"))?)
        .clone()),
        Expr::Bool(_) => Ok(Ty::Bool),
        Expr::U64(_) => Ok(Ty::U64),
        Expr::Construct(name, _) | Expr::Variant(name, _, _) => Ok(Ty::Named(name.clone())),
        Expr::Eq(_, _) | Expr::And(_) | Expr::Or(_) | Expr::Not(_) => Ok(Ty::Bool),
        Expr::CheckedAdd(_, _) => Ok(Ty::Option(Box::new(Ty::U64))),
        Expr::Get(base, field) => {
            let Ty::Named(name) = infer_expr(base, env, d)? else {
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
        Expr::Some(inner) => Ok(Ty::Option(Box::new(infer_expr(inner, env, d)?))),
        Expr::None | Expr::Ok(_) | Expr::Err(_) => {
            Err("expression requires an expected result type".into())
        }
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
    }
}
fn rust_expr(e: &Expr) -> String {
    match e {
        Expr::Arg(n) => n.clone(),
        Expr::Bool(v) => v.to_string(),
        Expr::U64(v) => format!("{v}u64"),
        Expr::Construct(n, fs) => format!(
            "{n}{{{}}}",
            fs.iter()
                .map(|(n, e)| format!("{n}:{}", rust_expr(e)))
                .collect::<Vec<_>>()
                .join(",")
        ),
        Expr::Get(e, n) => format!("({}).{n}", rust_expr(e)),
        Expr::Variant(t, v, None) => format!("{t}::{v}"),
        Expr::Variant(t, v, Some(e)) => format!("{t}::{v}({})", rust_expr(e)),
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
        Expr::Some(e) => format!("Some({})", rust_expr(e)),
        Expr::None => "None".into(),
        Expr::Ok(e) => format!("Ok({})", rust_expr(e)),
        Expr::Err(e) => format!("Err({})", rust_expr(e)),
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
    o.push_str("#[derive(Clone,Copy,Debug,PartialEq,Eq)]pub enum CodecError{Truncated,Trailing,InvalidTag}\npub trait DomainCodec:Sized{const MAX_ENCODED_LEN:usize;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>;fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>;fn encode(&self,o:&mut[u8])->Result<usize,CodecError>{let mut a=0;self.encode_into(o,&mut a)?;Ok(a)}fn decode(i:&[u8])->Result<Self,CodecError>{let mut a=0;let v=Self::decode_from(i,&mut a)?;if a!=i.len(){return Err(CodecError::Trailing)}Ok(v)}}\n");
    o.push_str("macro_rules! fixed{($t:ty,$n:expr)=>{impl DomainCodec for $t{const MAX_ENCODED_LEN:usize=$n;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{let e=a.checked_add($n).ok_or(CodecError::Truncated)?;if e>o.len(){return Err(CodecError::Truncated)}o[*a..e].copy_from_slice(&self.to_le_bytes());*a=e;Ok(())}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{let e=a.checked_add($n).ok_or(CodecError::Truncated)?;let s=i.get(*a..e).ok_or(CodecError::Truncated)?;let mut b=[0u8;$n];b.copy_from_slice(s);*a=e;Ok(<$t>::from_le_bytes(b))}}}}fixed!(u8,1);fixed!(u16,2);fixed!(u32,4);fixed!(u64,8);\n");
    o.push_str("impl DomainCodec for bool{const MAX_ENCODED_LEN:usize=1;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{(*self as u8).encode_into(o,a)}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{match u8::decode_from(i,a)?{0=>Ok(false),1=>Ok(true),_=>Err(CodecError::InvalidTag)}}}impl DomainCodec for(){const MAX_ENCODED_LEN:usize=0;fn encode_into(&self,_:&mut[u8],_:&mut usize)->Result<(),CodecError>{Ok(())}fn decode_from(_:&[u8],_:&mut usize)->Result<Self,CodecError>{Ok(())}}\n");
    o.push_str("impl<T:DomainCodec>DomainCodec for Option<T>{const MAX_ENCODED_LEN:usize=1+T::MAX_ENCODED_LEN;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{match self{None=>0u8.encode_into(o,a),Some(v)=>{1u8.encode_into(o,a)?;v.encode_into(o,a)}}}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{match u8::decode_from(i,a)?{0=>Ok(None),1=>Ok(Some(T::decode_from(i,a)?)),_=>Err(CodecError::InvalidTag)}}}impl<T:DomainCodec,E:DomainCodec>DomainCodec for Result<T,E>{const MAX_ENCODED_LEN:usize=1+if T::MAX_ENCODED_LEN>E::MAX_ENCODED_LEN{T::MAX_ENCODED_LEN}else{E::MAX_ENCODED_LEN};fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{match self{Ok(v)=>{0u8.encode_into(o,a)?;v.encode_into(o,a)}Err(e)=>{1u8.encode_into(o,a)?;e.encode_into(o,a)}}}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{match u8::decode_from(i,a)?{0=>Ok(Ok(T::decode_from(i,a)?)),1=>Ok(Err(E::decode_from(i,a)?)),_=>Err(CodecError::InvalidTag)}}}\n");
    o.push_str("impl<const N:usize>DomainCodec for [u8;N]{const MAX_ENCODED_LEN:usize=N;fn encode_into(&self,o:&mut[u8],a:&mut usize)->Result<(),CodecError>{let e=a.checked_add(N).ok_or(CodecError::Truncated)?;if e>o.len(){return Err(CodecError::Truncated)}o[*a..e].copy_from_slice(self);*a=e;Ok(())}fn decode_from(i:&[u8],a:&mut usize)->Result<Self,CodecError>{let e=a.checked_add(N).ok_or(CodecError::Truncated)?;let mut b=[0u8;N];b.copy_from_slice(i.get(*a..e).ok_or(CodecError::Truncated)?);*a=e;Ok(b)}}\n");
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
        o.push_str(&format!("pub trait {}{{", p.name));
        for m in &p.methods {
            o.push_str(&format!(
                "fn {}(&mut self,{})->{};",
                m.name,
                m.args
                    .iter()
                    .map(|a| format!("{}:{}", a.name, rust_ty(&a.ty)))
                    .collect::<Vec<_>>()
                    .join(","),
                rust_ty(&m.returns)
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

pub fn compatibility(d: &Domain) -> serde_json::Value {
    serde_json::json!({"version":1,"artifact_kind":"domain","target":"domain-rust","status":"complete","declarations":d.decls.len(),"ports":d.ports.len(),"functions":d.functions.len(),"codecs":d.codecs.len(),"unsupported":[],"boundary":"closed non-Turing domain IR; no inference, templates, host-language escape, ambient effects, or native AOT"})
}
