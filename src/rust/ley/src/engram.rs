//! Engram-form grammar validation for .machine.rune files (sketch ADR-0310 Stream B
//! + **ADR-0311 ratification extension**).
//!
//! BLUF: parse + validate
//!
//! ```
//! (engram <name>
//!   (in-schema <schema>)              ;; ADR-0311: closed enum cairn | pies
//!   (extract via <kind> <ref-tokens>) ;; ADR-0311: closed enum on <kind>
//!   [(commutes-with <other-engram>)*])
//! ```
//!
//! declarations encountered in `.machine.rune` files referenced by the
//! work-ledger's `(spec …)` entries. Legacy backward-compat: the sketch-0310
//! `(extract-of <module> <function>)` clause is still accepted and parses
//! to `kind = module_fn` with `legacy_form = true` — `bin/ley check`
//! continues to pass on legacy rune files while the substrate migrates.
//!
//! Cite: ADR-0309 §V2 earn-condition; ADR-0311 §Engram-grammar-extension
//! (closed-enum `(in-schema …)` + `(extract via …)`); ADR-0203 +
//! `feedback_bool_rail_no_skip` (refuse-not-skip — unresolved
//! `commutes-with`, unknown `in-schema`, unknown extract `kind` are hard
//! errors, never silent defaults).
//!
//! Scope (this module):
//!   - Syntactic: parse the form per the contract; reject malformed.
//!   - Closed-enum: `(in-schema …)` ∈ {cairn, pies}; HALT-on-unknown.
//!   - Closed-enum: `(extract via <kind> …)` ∈
//!     {module_fn, topic, adr, theorem, disk_file, rune_ref};
//!     HALT-on-unknown-kind.
//!   - Semantic: every `commutes-with` reference must resolve to another
//!     engram declared in the same .machine.rune file (cross-engram
//!     reference resolution, one-file scope).
//!
//! V1 honest-debt (deferred — ADR-0264 earned-only): validating that
//! `<module> <function>` resolves to a real Elixir function is OUT of
//! scope — it requires a scry-cross-language probe (Rust → BEAM module
//! introspection) that does not exist today. The folklore failure mode
//! ("trust the engram's claim that the function exists") is surfaced as
//! `:maybe` per `feedback_bool_rail_no_skip` — caller may layer the V2
//! check when the cross-language probe lands; this V1 declines to
//! pretend.
//!
//! Sibling streams (ADR-0310):
//!   - Stream A — Elixir sexp grammar extension (lib/pies_ui/sexp/).
//!   - Stream C — arch/spec/ade/engram.machine.rune rune declaration.
//! This module is Stream B and touches neither.

use shared::Value;
use std::collections::HashSet;
use std::path::{Path, PathBuf};

/// One parsed engram declaration. The `source` carries a display path for
/// error messages so the caller can name the file the error came from.
///
/// Post-ADR-0311 shape: extract is polymorphic over six closed-enum kinds;
/// `module_fn` carries `(module, function)`, the others carry a single
/// `ref` token. Legacy `(extract-of …)` parses to `kind = ModuleFn` with
/// `legacy_form = true` (the old `module` + `function` fields preserved
/// for backward-compat display).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Engram {
    pub name: String,
    pub in_schema: Schema,
    pub extract: Extract,
    pub commutes_with: Vec<String>,
    /// True when the engram parsed from sketch-0310 legacy syntax
    /// (`(extract-of …)` and/or no `(in-schema …)` clause). Per
    /// ADR-0311 §V1-honest-debt #9 this is an ATTRIBUTE on a grounded
    /// engram, not a new verdict tier.
    pub legacy_form: bool,
    /// Display fields preserved for backward-compat error messages on
    /// `module_fn` extracts (the catalog test + audit tooling reads
    /// these directly).
    pub module: String,
    pub function: String,
}

/// Closed-enum projection-schema per ADR-0311 §Decision §Charter.
/// New schemas earn per-schema ADR cycle — admitting a new variant here
/// requires a substrate-touching commit.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Schema {
    Cairn,
    Pies,
}

impl Schema {
    fn from_str(s: &str) -> Option<Self> {
        match s {
            "cairn" => Some(Schema::Cairn),
            "pies" => Some(Schema::Pies),
            _ => None,
        }
    }
}

/// Closed-enum extract-kind per ADR-0311 §Decision §Engram-grammar-extension.
/// `ModuleFn` is the sketch-0310 baseline; the other five admit at ratification.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Extract {
    ModuleFn { module: String, function: String },
    Topic(String),
    Adr(String),
    Theorem(String),
    DiskFile(String),
    RuneRef(String),
}

/// The closed set of admissible `(extract via <kind> …)` kinds.
const EXTRACT_KINDS: &[&str] = &[
    "module_fn",
    "topic",
    "adr",
    "theorem",
    "disk_file",
    "rune_ref",
];

/// Errors raised by engram parsing + validation. Each variant carries the
/// originating file path so a single `bin/ley check` run can aggregate
/// errors across many .machine.rune files and the operator sees every
/// mismatch in one pass (refuse-not-skip — ADR-0203).
#[derive(Debug)]
pub enum EngramError {
    /// The `(engram …)` form is malformed (missing name, missing
    /// `(extract …)`, wrong arity, non-symbol atoms where symbols are
    /// required, etc.). Carries the file + a reason.
    MalformedEngram {
        file: PathBuf,
        reason: String,
    },
    /// Two engrams in the same file declare the same name. The grammar's
    /// cross-engram resolution is by name; duplicates make the resolution
    /// non-deterministic, so they are refused (skip-not).
    DuplicateEngramName {
        file: PathBuf,
        name: String,
    },
    /// A `(commutes-with <other>)` references a name not declared as an
    /// engram in the same file. V1 scope is one-file resolution; cross-file
    /// resolution earns when the substrate has a multi-file engram index.
    UnresolvedCommutesWith {
        file: PathBuf,
        from: String,
        target: String,
    },
    /// `(in-schema …)` references a schema not in the closed enum
    /// (cairn | pies). New schemas earn per-schema ADR per ADR-0311
    /// §V2-earn-condition + §V3-earn-condition.
    UnknownSchema {
        file: PathBuf,
        engram: String,
        schema: String,
    },
    /// `(extract via <kind> …)` references a kind not in the closed enum
    /// (module_fn | topic | adr | theorem | disk_file | rune_ref). New
    /// kinds earn per-kind ADR cycle per ADR-0311 §Engram-grammar-extension.
    UnknownExtractKind {
        file: PathBuf,
        engram: String,
        kind: String,
    },
}

impl std::fmt::Display for EngramError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            EngramError::MalformedEngram { file, reason } => write!(
                f,
                "{}: malformed (engram …): {}",
                file.display(),
                reason
            ),
            EngramError::DuplicateEngramName { file, name } => write!(
                f,
                "{}: duplicate (engram {}) — engram names must be unique within a file",
                file.display(),
                name
            ),
            EngramError::UnresolvedCommutesWith { file, from, target } => write!(
                f,
                "{}: (engram {}) (commutes-with {}) references unknown engram in this file",
                file.display(),
                from,
                target
            ),
            EngramError::UnknownSchema { file, engram, schema } => write!(
                f,
                "{}: (engram {}) (in-schema {}) — unknown projection-schema; closed enum is {{cairn, pies}} (ADR-0311)",
                file.display(),
                engram,
                schema
            ),
            EngramError::UnknownExtractKind { file, engram, kind } => write!(
                f,
                "{}: (engram {}) (extract via {} …) — unknown extract-kind; closed enum is {{module_fn, topic, adr, theorem, disk_file, rune_ref}} (ADR-0311)",
                file.display(),
                engram,
                kind
            ),
        }
    }
}

/// Best-effort symbol-or-name extractor — mirrors the IR module's
/// `as_symbol` shape. lexpr exposes both symbol and name forms; engram
/// atoms admit either.
fn sym(v: &Value) -> Option<String> {
    v.as_symbol().or_else(|| v.as_name()).map(|s| s.to_string())
}

/// Recursively walk a sexp value, collecting any nested `(engram …)` forms.
/// The engram form may live at the top level of a .machine.rune file or
/// nested inside a `(state …)` / `(rosetta …)` / other clause; the walker
/// is structurally agnostic so future placement does not require
/// re-plumbing.
pub fn find_engram_forms(value: &Value) -> Vec<&Value> {
    let mut out = Vec::new();
    walk(value, &mut out);
    out
}

fn walk<'a>(v: &'a Value, out: &mut Vec<&'a Value>) {
    let Some(mut it) = v.list_iter() else {
        return;
    };
    // Peek the head; if it's `engram`, record this form. Then recurse into
    // every child (whether or not this is an engram form — engrams may be
    // nested under other engrams in future, and the walker should not
    // assume otherwise).
    let head = it.clone().next().and_then(sym);
    if head.as_deref() == Some("engram") {
        out.push(v);
    }
    // Reset and walk children regardless.
    if let Some(children) = v.list_iter() {
        for child in children {
            walk(child, out);
        }
    }
    // Suppress unused-mut warning when no engram is found.
    let _ = it.next();
}

/// Parse a single `(engram NAME …)` form. Returns a structurally-validated
/// Engram or an error naming what went wrong. The grammar is CLOSED —
/// any clause other than `in-schema`, `extract-of`, `extract`, or
/// `commutes-with` is a hard error (skip-not per
/// `feedback_bool_rail_no_skip`). Closed-enum on `in-schema` schema +
/// `extract via <kind>` (ADR-0311); unknown schema → `UnknownSchema`,
/// unknown kind → `UnknownExtractKind`.
pub fn parse_engram(file: &Path, v: &Value) -> Result<Engram, EngramError> {
    let mal = |reason: String| EngramError::MalformedEngram {
        file: file.to_path_buf(),
        reason,
    };
    let mut it = v
        .list_iter()
        .ok_or_else(|| mal("engram form is not a list".into()))?;
    let head = it
        .next()
        .and_then(sym)
        .ok_or_else(|| mal("engram form missing head symbol".into()))?;
    if head != "engram" {
        return Err(mal(format!(
            "expected (engram …), got ({} …)",
            head
        )));
    }
    let name = it
        .next()
        .and_then(sym)
        .ok_or_else(|| mal("engram missing <name> symbol".into()))?;

    let mut schema_seen: Option<Schema> = None;
    let mut schema_str_seen: Option<String> = None;
    let mut extract: Option<Extract> = None;
    let mut legacy_form = false;
    let mut commutes_with: Vec<String> = Vec::new();

    for clause in it {
        let mut ci = clause.list_iter().ok_or_else(|| {
            mal(format!(
                "(engram {}): clause is not a list",
                name
            ))
        })?;
        let key = ci.next().and_then(sym).ok_or_else(|| {
            mal(format!(
                "(engram {}): clause missing head symbol",
                name
            ))
        })?;
        match key.as_str() {
            "in-schema" => {
                if schema_seen.is_some() || schema_str_seen.is_some() {
                    return Err(mal(format!(
                        "(engram {}): duplicate (in-schema …) clause",
                        name
                    )));
                }
                let s = ci.next().and_then(sym).ok_or_else(|| {
                    mal(format!(
                        "(engram {}): (in-schema …) missing <schema> atom",
                        name
                    ))
                })?;
                if ci.next().is_some() {
                    return Err(mal(format!(
                        "(engram {}): (in-schema …) takes exactly one arg",
                        name
                    )));
                }
                match Schema::from_str(&s) {
                    Some(sch) => schema_seen = Some(sch),
                    None => {
                        // Record the raw string; defer the typed error until
                        // we exit the clause loop so a duplicate-schema
                        // catch (above) wins on duplicate-then-unknown.
                        schema_str_seen = Some(s);
                    }
                }
            }
            "extract-of" => {
                // Sketch-0310 legacy form. Parses to module_fn kind +
                // legacy_form = true per ADR-0311 §V1-honest-debt #9.
                if extract.is_some() {
                    return Err(mal(format!(
                        "(engram {}): duplicate extract clause (modern + legacy mixed?)",
                        name
                    )));
                }
                let m = ci.next().and_then(sym).ok_or_else(|| {
                    mal(format!(
                        "(engram {}): (extract-of …) missing <module>",
                        name
                    ))
                })?;
                let fun = ci.next().and_then(sym).ok_or_else(|| {
                    mal(format!(
                        "(engram {}): (extract-of {} …) missing <function>",
                        name, m
                    ))
                })?;
                if ci.next().is_some() {
                    return Err(mal(format!(
                        "(engram {}): (extract-of …) takes exactly two args (<module> <function>)",
                        name
                    )));
                }
                extract = Some(Extract::ModuleFn {
                    module: m,
                    function: fun,
                });
                legacy_form = true;
            }
            "extract" => {
                // Modern form: (extract via <kind> <ref-tokens>).
                if extract.is_some() {
                    return Err(mal(format!(
                        "(engram {}): duplicate extract clause",
                        name
                    )));
                }
                let via = ci.next().and_then(sym).ok_or_else(|| {
                    mal(format!(
                        "(engram {}): (extract …) missing 'via' keyword",
                        name
                    ))
                })?;
                if via != "via" {
                    return Err(mal(format!(
                        "(engram {}): expected (extract via <kind> …); got (extract {} …)",
                        name, via
                    )));
                }
                let kind = ci.next().and_then(sym).ok_or_else(|| {
                    mal(format!(
                        "(engram {}): (extract via …) missing <kind>",
                        name
                    ))
                })?;
                if !EXTRACT_KINDS.contains(&kind.as_str()) {
                    return Err(EngramError::UnknownExtractKind {
                        file: file.to_path_buf(),
                        engram: name.clone(),
                        kind,
                    });
                }
                match kind.as_str() {
                    "module_fn" => {
                        let m = ci.next().and_then(sym).ok_or_else(|| {
                            mal(format!(
                                "(engram {}): (extract via module_fn …) missing <module>",
                                name
                            ))
                        })?;
                        let fun = ci.next().and_then(sym).ok_or_else(|| {
                            mal(format!(
                                "(engram {}): (extract via module_fn {} …) missing <function>",
                                name, m
                            ))
                        })?;
                        if ci.next().is_some() {
                            return Err(mal(format!(
                                "(engram {}): (extract via module_fn …) takes exactly two ref tokens (<module> <function>)",
                                name
                            )));
                        }
                        extract = Some(Extract::ModuleFn {
                            module: m,
                            function: fun,
                        });
                    }
                    single_ref_kind => {
                        let r = ci.next().and_then(sym).ok_or_else(|| {
                            mal(format!(
                                "(engram {}): (extract via {} …) missing <ref> atom",
                                name, single_ref_kind
                            ))
                        })?;
                        if ci.next().is_some() {
                            return Err(mal(format!(
                                "(engram {}): (extract via {} …) takes exactly one ref atom",
                                name, single_ref_kind
                            )));
                        }
                        extract = Some(match single_ref_kind {
                            "topic" => Extract::Topic(r),
                            "adr" => Extract::Adr(r),
                            "theorem" => Extract::Theorem(r),
                            "disk_file" => Extract::DiskFile(r),
                            "rune_ref" => Extract::RuneRef(r),
                            // Already verified by EXTRACT_KINDS above; this
                            // arm is unreachable. Keep the match exhaustive
                            // rather than silently defaulting (skip-not).
                            other => unreachable!("EXTRACT_KINDS contains {} but match dropped it", other),
                        });
                    }
                }
            }
            "commutes-with" => {
                let other = ci.next().and_then(sym).ok_or_else(|| {
                    mal(format!(
                        "(engram {}): (commutes-with …) missing target engram name",
                        name
                    ))
                })?;
                if ci.next().is_some() {
                    return Err(mal(format!(
                        "(engram {}): (commutes-with …) takes exactly one arg",
                        name
                    )));
                }
                commutes_with.push(other);
            }
            other => {
                return Err(mal(format!(
                    "(engram {}): unknown clause '({} …)' — engram grammar is closed (in-schema / extract / extract-of / commutes-with only)",
                    name, other
                )));
            }
        }
    }

    // Resolve schema: if an unknown atom was parsed, raise UnknownSchema
    // now (after the clause loop so duplicate-schema catches win). If no
    // (in-schema …) was named at all, default to Cairn + legacy_form
    // per ADR-0311 §V1-honest-debt #9.
    let in_schema = match (schema_seen, schema_str_seen) {
        (Some(s), _) => s,
        (None, Some(bad)) => {
            return Err(EngramError::UnknownSchema {
                file: file.to_path_buf(),
                engram: name,
                schema: bad,
            });
        }
        (None, None) => {
            legacy_form = true;
            Schema::Cairn
        }
    };

    let extract = extract.ok_or_else(|| {
        mal(format!(
            "(engram {}): missing required extract clause — supply (extract via <kind> …) or legacy (extract-of <module> <function>)",
            name
        ))
    })?;

    // Preserve module/function display fields when the extract is module_fn
    // — the catalog test + audit tooling reads them directly for the
    // pre-ADR-0311 audit surface.
    let (module, function) = match &extract {
        Extract::ModuleFn { module, function } => (module.clone(), function.clone()),
        _ => (String::new(), String::new()),
    };

    Ok(Engram {
        name,
        in_schema,
        extract,
        commutes_with,
        legacy_form,
        module,
        function,
    })
}

/// Validate every engram form found in a single .machine.rune file's
/// parsed top-level forms. Resolves `commutes-with` references against the
/// set of engram names declared in the SAME file (V1 one-file scope).
/// Errors are aggregated — the function returns the full set so a single
/// pass surfaces every mismatch (refuse-not-skip).
pub fn validate_file(file: &Path, forms: &[Value]) -> Vec<EngramError> {
    let mut engrams: Vec<Engram> = Vec::new();
    let mut errs: Vec<EngramError> = Vec::new();

    // Phase 1: parse every engram form found (recursive walk).
    for form in forms {
        for ev in find_engram_forms(form) {
            match parse_engram(file, ev) {
                Ok(e) => engrams.push(e),
                Err(e) => errs.push(e),
            }
        }
    }

    // Phase 2: detect duplicate names (the resolution is by name; dupes
    // make commutes-with non-deterministic).
    let mut seen: HashSet<&str> = HashSet::new();
    for e in &engrams {
        if !seen.insert(e.name.as_str()) {
            errs.push(EngramError::DuplicateEngramName {
                file: file.to_path_buf(),
                name: e.name.clone(),
            });
        }
    }

    // Phase 3: resolve commutes-with references against the declared set.
    let declared: HashSet<&str> = engrams.iter().map(|e| e.name.as_str()).collect();
    for e in &engrams {
        for target in &e.commutes_with {
            if !declared.contains(target.as_str()) {
                errs.push(EngramError::UnresolvedCommutesWith {
                    file: file.to_path_buf(),
                    from: e.name.clone(),
                    target: target.clone(),
                });
            }
        }
    }

    errs
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse_forms(src: &str) -> Vec<Value> {
        shared::parse_all(src).unwrap()
    }

    #[test]
    fn empty_file_is_clean() {
        // A .machine.rune file with no (engram …) form raises nothing.
        // This is the regression-guard for the existing arch.ley + spec
        // surface: validation must NOT fire on (machine …) forms with no
        // engram declarations (the substrate-floor today).
        let forms = parse_forms("(machine plan (epistemic-tier maybe))");
        let errs = validate_file(Path::new("plan.machine.rune"), &forms);
        assert!(
            errs.is_empty(),
            "no engrams → no errors, got: {:?}",
            errs
        );
    }

    #[test]
    fn parses_minimal_engram() {
        // (engram NAME (extract-of M F)) is the minimal admissible LEGACY
        // form (pre-ADR-0311). Still validates per backward-compat.
        let forms = parse_forms("(engram pi-substance (extract-of PiesGame.Substance epsilon))");
        let errs = validate_file(Path::new("pi.machine.rune"), &forms);
        assert!(errs.is_empty(), "minimal engram should validate: {:?}", errs);
    }

    #[test]
    fn parses_modern_engram_with_in_schema_and_extract_via() {
        // Post-ADR-0311 modern shape.
        let forms = parse_forms(
            "(engram alpha (in-schema cairn) (extract via module_fn M F))"
        );
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(errs.is_empty(), "modern engram should validate: {:?}", errs);
    }

    #[test]
    fn parses_pies_schema() {
        let forms = parse_forms(
            "(engram a (in-schema pies) (extract via module_fn M F))"
        );
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(errs.is_empty(), "(in-schema pies) should validate: {:?}", errs);
    }

    #[test]
    fn parses_all_six_extract_kinds() {
        for kind in &["module_fn", "topic", "adr", "theorem", "disk_file", "rune_ref"] {
            let src = if *kind == "module_fn" {
                format!(
                    "(engram a (in-schema cairn) (extract via {} M F))",
                    kind
                )
            } else {
                format!(
                    "(engram a (in-schema cairn) (extract via {} some_ref))",
                    kind
                )
            };
            let forms = parse_forms(&src);
            let errs = validate_file(Path::new("x.machine.rune"), &forms);
            assert!(
                errs.is_empty(),
                "kind={} should validate: {:?}",
                kind,
                errs
            );
        }
    }

    #[test]
    fn rejects_unknown_schema_halts_per_adr_0311() {
        // ADR-0311 closed-enum: (in-schema …) ∈ {cairn, pies}; anything
        // else is UnknownSchema (HALT-on-unknown per ADR-0203).
        let src = "(engram a (in-schema unknown_schema) (extract via module_fn M F))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::UnknownSchema { schema, .. } if schema == "unknown_schema"
            )),
            "expected UnknownSchema(unknown_schema), got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_unknown_extract_kind_halts_per_adr_0311() {
        // ADR-0311 closed-enum: (extract via <kind> …) ∈ the closed 6-set.
        let src = "(engram a (in-schema cairn) (extract via vibes_kind X))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::UnknownExtractKind { kind, .. } if kind == "vibes_kind"
            )),
            "expected UnknownExtractKind(vibes_kind), got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_extract_missing_via_keyword() {
        // (extract module_fn M F) without the 'via' keyword is malformed —
        // the modern grammar is (extract via <kind> …) literally.
        let src = "(engram a (in-schema cairn) (extract module_fn M F))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("via")
            )),
            "expected MalformedEngram naming 'via', got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_duplicate_in_schema() {
        // Two (in-schema …) clauses make the schema ambiguous; refused.
        let src = "(engram a (in-schema cairn) (in-schema pies) (extract via module_fn M F))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("duplicate (in-schema")
            )),
            "expected MalformedEngram naming duplicate (in-schema …), got: {:?}",
            errs
        );
    }

    #[test]
    fn modern_extract_module_fn_requires_two_ref_tokens() {
        // (extract via module_fn M) without function is malformed.
        let src = "(engram a (in-schema cairn) (extract via module_fn M))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("<function>")
            )),
            "expected MalformedEngram naming missing <function>, got: {:?}",
            errs
        );
    }

    #[test]
    fn single_ref_extract_kinds_require_exactly_one_ref() {
        // (extract via topic A B) — extra ref token refused.
        let src = "(engram a (in-schema cairn) (extract via topic A B))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("exactly one ref")
            )),
            "expected MalformedEngram naming arity, got: {:?}",
            errs
        );
    }

    #[test]
    fn legacy_extract_of_still_parses_as_module_fn_for_backward_compat() {
        // Sketch-0310 legacy form continues to validate post-ADR-0311
        // (backward-compat per §V1-honest-debt #9).
        let src = "(engram a (extract-of PiesGame.Substance epsilon))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.is_empty(),
            "legacy form should still validate: {:?}",
            errs
        );
    }

    #[test]
    fn parses_engram_with_commutes_with_resolving_in_file() {
        // Cross-engram commutes-with within one file: both targets resolve.
        let src = "\
            (engram alpha (extract-of M F1) (commutes-with beta))\n\
            (engram beta (extract-of M F2))\n\
        ";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(errs.is_empty(), "commutes-with target resolved: {:?}", errs);
    }

    #[test]
    fn rejects_unresolved_commutes_with() {
        // alpha names beta but beta is not declared in this file → error.
        // Skip-not per ADR-0203 — never default to "probably-defined-elsewhere".
        let src = "(engram alpha (extract-of M F1) (commutes-with beta))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::UnresolvedCommutesWith { target, .. } if target == "beta"
            )),
            "expected UnresolvedCommutesWith(beta), got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_duplicate_names() {
        // Two engrams sharing a name make commutes-with non-deterministic.
        let src = "\
            (engram alpha (extract-of M F1))\n\
            (engram alpha (extract-of M F2))\n\
        ";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::DuplicateEngramName { name, .. } if name == "alpha"
            )),
            "expected DuplicateEngramName(alpha), got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_missing_extract_of() {
        // The (extract-of …) clause is required by the contract.
        let src = "(engram alpha (commutes-with beta))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("extract-of")
            )),
            "expected MalformedEngram naming extract-of, got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_missing_name() {
        // (engram) with no name atom.
        let src = "(engram)";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("<name>")
            )),
            "expected MalformedEngram naming missing <name>, got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_extract_of_with_wrong_arity() {
        // (extract-of M) — missing function.
        let src = "(engram alpha (extract-of M))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("<function>")
            )),
            "expected MalformedEngram naming missing <function>, got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_extract_of_with_extra_args() {
        // (extract-of M F G) — too many args.
        let src = "(engram alpha (extract-of M F G))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("exactly two args")
            )),
            "expected MalformedEngram naming arity, got: {:?}",
            errs
        );
    }

    #[test]
    fn rejects_unknown_clause() {
        // The engram grammar is closed; an unknown clause is a hard error.
        let src = "(engram alpha (extract-of M F) (foo bar))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.iter().any(|e| matches!(
                e,
                EngramError::MalformedEngram { reason, .. } if reason.contains("unknown clause")
            )),
            "expected MalformedEngram naming unknown clause, got: {:?}",
            errs
        );
    }

    #[test]
    fn finds_engram_nested_inside_other_form() {
        // Engrams may be declared inside a (machine …) wrapper or another
        // top-level form; the walker is structural.
        let src = "(machine x (epistemic-tier maybe) \
                     (engram alpha (extract-of M F)))";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        assert!(
            errs.is_empty(),
            "engram nested inside (machine …) should validate: {:?}",
            errs
        );
    }

    #[test]
    fn aggregates_errors_across_engrams() {
        // Multiple bad engrams → multiple errors in one pass (skip-not
        // aggregation — operator sees every mismatch at once).
        let src = "\
            (engram alpha (extract-of M F1) (commutes-with ghost1))\n\
            (engram beta (extract-of M F2) (commutes-with ghost2))\n\
        ";
        let forms = parse_forms(src);
        let errs = validate_file(Path::new("x.machine.rune"), &forms);
        let unresolved = errs
            .iter()
            .filter(|e| matches!(e, EngramError::UnresolvedCommutesWith { .. }))
            .count();
        assert_eq!(unresolved, 2, "both unresolved refs surfaced: {:?}", errs);
    }
}
