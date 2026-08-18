//! Typed AST mirroring the sexp IR emitted by the OCaml scry
//! FSM validator. The contract is the sexp shape, not this module — but
//! every consumer that walks a `.rune` IR (smith codegen, ley
//! cross-references, future forge checks) reads it through here.
//!
//! Per ADR-0042 / ADR-0043 / ADR-0044, the IR follows the clause-bag
//! pattern: `(actor name (states ...) (initial S) (events ...)
//! (transitions ...))` with each transition itself a clause-bag
//! `(transition (from S) (to S') (on E))`. Optional `when` / `do`
//! clauses are admitted by the grammar; v1 readers parse and ignore
//! them.

use lexpr::Value;
use std::fmt;

#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct Actor {
    pub name: String,
    pub states: Vec<String>,
    pub initial: String,
    pub events: Vec<Event>,
    /// The intrinsic compass (ADR-0151): this FSM's own intent/values/outcomes.
    pub compass: Option<Compass>,
    /// The narrative residual (ADR-0150): (key, phrases) in source order.
    pub narrative: Vec<(String, Vec<String>)>,
    /// The declared ambient Reader slot name (ADR-0151), if any.
    pub ambient: Option<String>,
    /// Declared condition guards (ADR-0149).
    pub guards: Vec<String>,
    /// Declared authority channels (ADR-0149).
    pub gates: Vec<Gate>,
    /// Declared typed effects (ADR-0160): `(effects (effect N (kind K) (domain D)) …)`.
    /// Carried so the rune round-trips and the embedded `@rune:source` recompiles.
    pub effect_decls: Vec<EffectDecl>,
    /// The authoritative source to embed in the lens (`@rune:source`), overriding
    /// `to_rune` — set when this Actor is a *lowering* of a richer form (a node,
    /// ADR-0186/0188), so the lens carries the **complete** original (its full
    /// per-node rosetta), not the lossy FSM-core projection. None ⇒ use `to_rune`.
    pub source_override: Option<String>,
    pub transitions: Vec<Transition>,
    /// The effect-lattice bound (ADR-0191 §2a): the verb/domain grants this region
    /// permits. Carried so the lens round-trips and projections can render the
    /// capability bound — smith no longer drops `(permits …)`.
    pub permits: Vec<String>,
    /// The gate-criteria policy algebra in proven DNF (ADR-0202): per gate, the
    /// clauses (each a tier + literals) scry discharged. smith consumes it; it does
    /// not silently ignore the proof.
    pub criteria: Vec<GateCriteria>,
    /// The per-state rung (ADR-0185/0186): (state, "compelled"|"choose"), computed
    /// by scry from the out-edge gate disjointness.
    pub rungs: Vec<(String, String)>,
    /// Per-state postconditions: (state, outcomes) — a state's own declared
    /// `(outcomes ...)` field, i.e. its postcondition, sibling to how
    /// `transitions` already carries each edge's precondition. Closes the
    /// asymmetry that let a state's outcome silently contradict its own
    /// incoming edge's precondition (found in axon.machine.rune's first
    /// adversarial review pass, undetectable from the IR until this field
    /// existed — only recoverable before this by parsing the full
    /// rune-source echo).
    pub postconditions: Vec<(String, Vec<String>)>,
    /// The declared relations (ADR-0202 §6): name + walked ref-kinds + bound.
    pub relations: Vec<RelationDecl>,
    /// The declared world-state conditions (ADR-0202 §3): the predicate names a
    /// gate's criteria read from the world Env (e.g. clear-of-people). Names only;
    /// runtime resolution is the consumer's, like a guard name.
    pub conditions: Vec<String>,
}

/// A declared relation (ADR-0202 §6): a relation predicate resolves by bounded
/// reachability over the typed-ref graph; `walks` names the ref-kinds, `bound` is
/// well-founded (static depth) or recursive (runtime visited-set).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RelationDecl {
    pub name: String,
    pub walks: Vec<String>,
    pub bound: String,
}

/// A gate's criteria in proven DNF (ADR-0202): a disjunction of clauses.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GateCriteria {
    pub gate: String,
    pub clauses: Vec<CritClause>,
}

/// One DNF clause: a conjunction of literals at a rung `tier`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CritClause {
    pub tier: String,
    pub literals: Vec<CritLit>,
}

/// One criterion literal: a predicate (possibly negated) over node/object args.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CritLit {
    pub negated: bool,
    pub pred: String,
    pub args: Vec<String>,
}

/// A typed effect declaration (ADR-0160): a named effect a transition may
/// `(do …)`, classified by `kind` (read/write/io/control) and `domain`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct EffectDecl {
    pub name: String,
    pub kind: Option<String>,
    pub domain: Option<String>,
}

/// The intrinsic compass carried alongside the FSM (ADR-0151). Codegen
/// projects it into target comments (the lens `get`, ADR-0150); it has no
/// effect on the transition function.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Compass {
    pub intent: String,
    pub values: Vec<String>,
    pub outcomes: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Event {
    pub name: String,
}

/// A role-typed authority channel (ADR-0149): `party` may emit `admits`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Gate {
    pub party: String,
    pub admits: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Transition {
    pub from_state: String,
    pub to_state: String,
    pub event: String,
    /// `(when G)` — the condition guard, if any (ADR-0149).
    pub guard: Option<String>,
    /// `(invoke F)` — the composed sub-FSM, if any (ADR-0149).
    pub invoke: Option<String>,
    /// `(do E)*` — typed effects performed (ADR-0160), referencing `(effects …)`.
    pub effects: Vec<String>,
    /// `(precondition ...)` — Hoare-1969 precondition on the edge (ADR-0282
    /// §V2: free-form phrase; ADR-0287 §V3: typed predicate expression).
    /// scry has emitted this on every transition since §V2 landed; smith's
    /// IR parser never grew a matching arm until now, so no precondition-
    /// bearing rune (i.e. axon's own flow-dimension corpus, which carries a
    /// precondition on every edge by design) could be codegenned to any
    /// target. V2's free-form phrase parses as a string directly; V3's
    /// typed-expression form is captured as its printed sexp text rather
    /// than semantically interpreted — that interpretation is Path-agent's
    /// job (a separate consumer of the same scry IR), not smith's.
    pub precondition: Option<String>,
}

#[derive(Debug)]
pub enum IrError {
    NotAList,
    BadHead(String),
    MissingSection(&'static str),
    Malformed(&'static str),
    /// A top-level IR section smith does not recognize. The scry→smith IR schema
    /// is CLOSED — smith never silently ignores a section (no nap-time for the
    /// guard shack): an unknown section is a hard error, so scry and smith stay in
    /// lockstep and nothing rides the rail unread.
    UnknownSection(String),
}

impl fmt::Display for IrError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            IrError::NotAList => write!(f, "expected sexp list at top level"),
            IrError::BadHead(h) => write!(f, "expected (actor ...), got ({} ...)", h),
            IrError::MissingSection(s) => write!(f, "missing section: {}", s),
            IrError::Malformed(s) => write!(f, "malformed: {}", s),
            IrError::UnknownSection(s) => write!(
                f,
                "unknown IR section '{}' — the scry→smith schema is closed; smith refuses to ignore it (add a handler or fix scry's emission)",
                s
            ),
        }
    }
}

impl std::error::Error for IrError {}

fn as_symbol(v: &Value) -> Option<&str> {
    v.as_symbol().or_else(|| v.as_name())
}

/// A phrase value (ADR-0150/0151 context): bare identifier or quoted string.
fn as_phrase(v: &Value) -> Option<String> {
    as_symbol(v)
        .map(|s| s.to_string())
        .or_else(|| v.as_str().map(|s| s.to_string()))
}

/// Extract a `(compass (intent S) (values S+) (outcomes S+))` form. Shared by
/// `parse_actor` and the lens `put` (ADR-0150/0151).
fn compass_from_value(v: &Value) -> Result<Compass, IrError> {
    let mut it = v.list_iter().ok_or(IrError::Malformed("compass not a list"))?;
    it.next(); // skip head
    let (mut intent, mut values, mut outcomes) = (None, Vec::new(), Vec::new());
    for clause in it {
        let mut c = clause
            .list_iter()
            .ok_or(IrError::Malformed("compass clause not a list"))?;
        let k = c
            .next()
            .and_then(as_symbol)
            .ok_or(IrError::Malformed("compass clause head"))?;
        let ph: Vec<String> = c
            .map(|x| as_phrase(x).ok_or(IrError::Malformed("compass phrase not an atom/string")))
            .collect::<Result<_, _>>()?;
        match k {
            "intent" => intent = ph.into_iter().next(),
            "values" => values = ph,
            "outcomes" => outcomes = ph,
            other => return Err(IrError::UnknownSection(format!("compass.{other}"))),
        }
    }
    Ok(Compass {
        intent: intent.ok_or(IrError::Malformed("compass missing (intent S)"))?,
        values,
        outcomes,
    })
}

/// Extract a `(narrative (key S+) ...)` form into (key, phrases) pairs.
fn narrative_from_value(v: &Value) -> Result<Vec<(String, Vec<String>)>, IrError> {
    let mut it = v.list_iter().ok_or(IrError::Malformed("narrative not a list"))?;
    it.next(); // skip head
    let mut out = Vec::new();
    for clause in it {
        let mut c = clause
            .list_iter()
            .ok_or(IrError::Malformed("narrative clause not a list"))?;
        let k = c
            .next()
            .and_then(as_symbol)
            .ok_or(IrError::Malformed("narrative clause head"))?
            .to_string();
        let ph: Vec<String> = c
            .map(|x| as_phrase(x).ok_or(IrError::Malformed("narrative phrase not an atom/string")))
            .collect::<Result<_, _>>()?;
        out.push((k, ph));
    }
    Ok(out)
}

pub fn parse_actor(value: &Value) -> Result<Actor, IrError> {
    let mut iter = value.list_iter().ok_or(IrError::NotAList)?;

    let head = iter.next().ok_or(IrError::Malformed("empty form"))?;
    let head_sym = as_symbol(head).ok_or(IrError::Malformed("head symbol"))?;
    if head_sym != "actor" {
        return Err(IrError::BadHead(head_sym.to_string()));
    }

    let name = iter
        .next()
        .and_then(as_symbol)
        .ok_or(IrError::Malformed("actor name"))?
        .to_string();

    let mut states: Option<Vec<String>> = None;
    let mut initial: Option<String> = None;
    let mut events: Option<Vec<Event>> = None;
    let mut compass: Option<Compass> = None;
    let mut narrative: Vec<(String, Vec<String>)> = Vec::new();
    let mut ambient: Option<String> = None;
    let mut guards: Vec<String> = Vec::new();
    let mut gates: Vec<Gate> = Vec::new();
    let mut effect_decls: Vec<EffectDecl> = Vec::new();
    let mut source_override: Option<String> = None;
    let mut transitions: Option<Vec<Transition>> = None;
    let mut permits: Vec<String> = Vec::new();
    let mut criteria: Vec<GateCriteria> = Vec::new();
    let mut rungs: Vec<(String, String)> = Vec::new();
    let mut postconditions: Vec<(String, Vec<String>)> = Vec::new();
    let mut relations: Vec<RelationDecl> = Vec::new();
    let mut conditions: Vec<String> = Vec::new();

    for section in iter {
        let mut s_iter = section
            .list_iter()
            .ok_or(IrError::Malformed("section not a list"))?;
        let key = s_iter
            .next()
            .and_then(as_symbol)
            .ok_or(IrError::Malformed("section key"))?;
        match key {
            "states" => {
                let mut v = Vec::new();
                for sx in s_iter {
                    let s = as_symbol(sx).ok_or(IrError::Malformed("state name"))?;
                    v.push(s.to_string());
                }
                states = Some(v);
            }
            "initial" => {
                let s = s_iter
                    .next()
                    .and_then(as_symbol)
                    .ok_or(IrError::Malformed("initial state"))?
                    .to_string();
                initial = Some(s);
            }
            "events" => {
                let mut v = Vec::new();
                for ex in s_iter {
                    v.push(parse_event(ex)?);
                }
                events = Some(v);
            }
            "compass" => compass = Some(compass_from_value(section)?),
            "narrative" => narrative = narrative_from_value(section)?,
            "ambient" => {
                ambient = s_iter.next().and_then(as_phrase);
            }
            "guards" => {
                for clause in s_iter {
                    let mut c_iter = clause
                        .list_iter()
                        .ok_or(IrError::Malformed("guard clause not a list"))?;
                    if c_iter.next().and_then(as_symbol) != Some("guard") {
                        return Err(IrError::Malformed("guards: expected (guard NAME)"));
                    }
                    let name = c_iter
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("guard missing NAME"))?;
                    guards.push(name.to_string());
                }
            }
            "gates" => {
                for clause in s_iter {
                    let mut c_iter = clause
                        .list_iter()
                        .ok_or(IrError::Malformed("gate clause not a list"))?;
                    if c_iter.next().and_then(as_symbol) != Some("gate") {
                        return Err(IrError::Malformed("gates: expected (gate PARTY (admits E+))"));
                    }
                    let party = c_iter
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("gate party"))?
                        .to_string();
                    let mut admits = Vec::new();
                    for sub in c_iter {
                        let mut a_iter = sub
                            .list_iter()
                            .ok_or(IrError::Malformed("gate admits not a list"))?;
                        if a_iter.next().and_then(as_symbol) != Some("admits") {
                            return Err(IrError::Malformed("gate: expected (admits E+)"));
                        }
                        for e in a_iter {
                            admits.push(
                                as_symbol(e)
                                    .ok_or(IrError::Malformed("gate admits event not a symbol"))?
                                    .to_string(),
                            );
                        }
                    }
                    gates.push(Gate { party, admits });
                }
            }
            "effects" => {
                for clause in s_iter {
                    let mut c = clause
                        .list_iter()
                        .ok_or(IrError::Malformed("effect clause not a list"))?;
                    if c.next().and_then(as_symbol) != Some("effect") {
                        return Err(IrError::Malformed("effects: expected (effect NAME (verb D))"));
                    }
                    let name = c
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("effect missing NAME"))?
                        .to_string();
                    // the closed verb set (ADR-0185/0191): reads/writes/creates/destroys.
                    let (mut kind, mut domain) = (None, None);
                    for sub in c {
                        let mut sc = sub
                            .list_iter()
                            .ok_or(IrError::Malformed("effect verb not a list"))?;
                        let verb = sc
                            .next()
                            .and_then(as_symbol)
                            .ok_or(IrError::Malformed("effect verb head"))?;
                        let k = match verb {
                            "reads" => "read",
                            "writes" => "write",
                            "creates" => "create",
                            "destroys" => "destroy",
                            other => {
                                return Err(IrError::UnknownSection(format!("effect verb '{other}'")))
                            }
                        };
                        kind = Some(k.to_string());
                        domain = Some(
                            sc.next()
                                .and_then(as_symbol)
                                .ok_or(IrError::Malformed("effect verb missing domain"))?
                                .to_string(),
                        );
                    }
                    effect_decls.push(EffectDecl { name, kind, domain });
                }
            }
            "rune-source" => {
                // a lowering carries its complete original here as a nested sexp
                // (ADR-0186/0188); serialize it for the lens, which emits it
                // verbatim so the full rosetta travels.
                source_override = s_iter.next().map(|v| v.to_string());
            }
            "transitions" => {
                let mut v = Vec::new();
                for tx in s_iter {
                    v.push(parse_transition(tx)?);
                }
                transitions = Some(v);
            }
            // the effect lattice (ADR-0191 §2a): bare kinds (wildcard) + (domain kind+).
            "permits" => {
                for item in s_iter {
                    if let Some(sym) = as_symbol(item) {
                        permits.push(sym.to_string());
                    } else if let Some(mut ci) = item.list_iter() {
                        let d = ci
                            .next()
                            .and_then(as_symbol)
                            .ok_or(IrError::Malformed("permits (domain kind+) missing domain"))?
                            .to_string();
                        let ks: Vec<String> = ci
                            .map(|x| {
                                as_symbol(x)
                                    .map(String::from)
                                    .ok_or(IrError::Malformed("permits kind not a symbol"))
                            })
                            .collect::<Result<_, _>>()?;
                        permits.push(format!("{}: {}", d, ks.join(" ")));
                    } else {
                        return Err(IrError::Malformed(
                            "permits: expected a kind atom or (domain kind+) clause",
                        ));
                    }
                }
            }
            // per-state rung (ADR-0185/0186): (rung STATE compelled|choose).
            "rungs" => {
                for clause in s_iter {
                    let mut ci = clause
                        .list_iter()
                        .ok_or(IrError::Malformed("rung clause not a list"))?;
                    if ci.next().and_then(as_symbol) != Some("rung") {
                        return Err(IrError::Malformed("rungs: expected (rung STATE TIER)"));
                    }
                    let st = ci
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("rung state"))?
                        .to_string();
                    let tier = ci
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("rung tier"))?
                        .to_string();
                    rungs.push((st, tier));
                }
            }
            // per-state postconditions: (postcondition (state N) (text ...)).
            "postconditions" => {
                for clause in s_iter {
                    let mut ci = clause
                        .list_iter()
                        .ok_or(IrError::Malformed("postcondition clause not a list"))?;
                    if ci.next().and_then(as_symbol) != Some("postcondition") {
                        return Err(IrError::Malformed(
                            "postconditions: expected (postcondition (state N) (text ...))",
                        ));
                    }
                    let state_form = ci
                        .next()
                        .ok_or(IrError::Malformed("postcondition missing (state N)"))?;
                    let mut st_iter = state_form
                        .list_iter()
                        .ok_or(IrError::Malformed("postcondition (state N) not a list"))?;
                    if st_iter.next().and_then(as_symbol) != Some("state") {
                        return Err(IrError::Malformed("postcondition expected (state N)"));
                    }
                    let st = st_iter
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("postcondition state name"))?
                        .to_string();
                    let text_form = ci
                        .next()
                        .ok_or(IrError::Malformed("postcondition missing outcome text"))?;
                    let texts: Vec<String> = text_form
                        .list_iter()
                        .ok_or(IrError::Malformed("postcondition outcome text not a list"))?
                        .filter_map(|v| as_phrase(&v))
                        .collect();
                    postconditions.push((st, texts));
                }
            }
            // declared relations (ADR-0202 §6): (relation N (walks …) (bound …)).
            "relations" => {
                for clause in s_iter {
                    let mut ci = clause
                        .list_iter()
                        .ok_or(IrError::Malformed("relation clause not a list"))?;
                    if ci.next().and_then(as_symbol) != Some("relation") {
                        return Err(IrError::Malformed(
                            "relations: expected (relation NAME (walks …) (bound …))",
                        ));
                    }
                    let name = ci
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("relation name"))?
                        .to_string();
                    let (mut walks, mut bound) = (Vec::new(), None);
                    for sub in ci {
                        let mut sc = sub
                            .list_iter()
                            .ok_or(IrError::Malformed("relation clause not a list"))?;
                        match sc.next().and_then(as_symbol) {
                            Some("walks") => {
                                walks = sc
                                    .map(|x| {
                                        as_symbol(x)
                                            .map(String::from)
                                            .ok_or(IrError::Malformed("relation walks label not a symbol"))
                                    })
                                    .collect::<Result<_, _>>()?
                            }
                            Some("bound") => {
                                bound = Some(
                                    sc.next()
                                        .and_then(as_symbol)
                                        .ok_or(IrError::Malformed("relation (bound …) missing marker"))?
                                        .to_string(),
                                )
                            }
                            other => {
                                return Err(IrError::UnknownSection(format!(
                                    "relation clause '{}'",
                                    other.unwrap_or("?")
                                )))
                            }
                        }
                    }
                    let bound = bound.ok_or(IrError::Malformed("relation missing (bound …)"))?;
                    relations.push(RelationDecl { name, walks, bound });
                }
            }
            // declared world-state conditions (ADR-0202 §3): (condition NAME)*.
            "conditions" => {
                for clause in s_iter {
                    let mut ci = clause
                        .list_iter()
                        .ok_or(IrError::Malformed("condition clause not a list"))?;
                    if ci.next().and_then(as_symbol) != Some("condition") {
                        return Err(IrError::Malformed("conditions: expected (condition NAME)"));
                    }
                    let name = ci
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("condition name"))?
                        .to_string();
                    conditions.push(name);
                }
            }
            // the proven gate-criteria DNF (ADR-0202): (gate N (clause (tier T) lit…)…).
            "criteria" => {
                for gate_clause in s_iter {
                    let mut gc = gate_clause
                        .list_iter()
                        .ok_or(IrError::Malformed("criteria gate not a list"))?;
                    if gc.next().and_then(as_symbol) != Some("gate") {
                        return Err(IrError::Malformed("criteria: expected (gate NAME clause…)"));
                    }
                    let gate = gc
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("criteria gate name"))?
                        .to_string();
                    let mut clauses = Vec::new();
                    for cl in gc {
                        let mut cc = cl
                            .list_iter()
                            .ok_or(IrError::Malformed("criteria clause not a list"))?;
                        if cc.next().and_then(as_symbol) != Some("clause") {
                            return Err(IrError::Malformed("criteria: expected (clause (tier T) lit…)"));
                        }
                        let mut tier = None;
                        let mut literals = Vec::new();
                        for item in cc {
                            let mut ii = item
                                .list_iter()
                                .ok_or(IrError::Malformed("criteria clause item not a list"))?;
                            match ii.next().and_then(as_symbol) {
                                Some("tier") => {
                                    tier = Some(
                                        ii.next()
                                            .and_then(as_symbol)
                                            .ok_or(IrError::Malformed("clause (tier …) missing rung"))?
                                            .to_string(),
                                    )
                                }
                                Some("pred") => {
                                    let pred = ii
                                        .next()
                                        .and_then(as_symbol)
                                        .ok_or(IrError::Malformed("criteria pred missing name"))?
                                        .to_string();
                                    let args = ii
                                        .map(|x| {
                                            as_symbol(x)
                                                .map(String::from)
                                                .ok_or(IrError::Malformed("criteria pred arg not a symbol"))
                                        })
                                        .collect::<Result<_, _>>()?;
                                    literals.push(CritLit { negated: false, pred, args });
                                }
                                Some("not") => {
                                    let inner = ii
                                        .next()
                                        .ok_or(IrError::Malformed("criteria (not …) missing literal"))?;
                                    let mut pi = inner
                                        .list_iter()
                                        .ok_or(IrError::Malformed("criteria (not …) literal not a list"))?;
                                    if pi.next().and_then(as_symbol) != Some("pred") {
                                        return Err(IrError::Malformed("criteria (not …): expected (pred …)"));
                                    }
                                    let pred = pi
                                        .next()
                                        .and_then(as_symbol)
                                        .ok_or(IrError::Malformed("criteria pred missing name"))?
                                        .to_string();
                                    let args = pi
                                        .map(|x| {
                                            as_symbol(x)
                                                .map(String::from)
                                                .ok_or(IrError::Malformed("criteria pred arg not a symbol"))
                                        })
                                        .collect::<Result<_, _>>()?;
                                    literals.push(CritLit { negated: true, pred, args });
                                }
                                other => {
                                    return Err(IrError::UnknownSection(format!(
                                        "criteria clause item '{}'",
                                        other.unwrap_or("?")
                                    )))
                                }
                            }
                        }
                        let tier = tier.ok_or(IrError::Malformed("criteria clause missing (tier …)"))?;
                        clauses.push(CritClause { tier, literals });
                    }
                    criteria.push(GateCriteria { gate, clauses });
                }
            }
            // the schema is CLOSED — an unknown section is a hard error, never a nap.
            other => return Err(IrError::UnknownSection(other.to_string())),
        }
    }

    Ok(Actor {
        name,
        states: states.ok_or(IrError::MissingSection("states"))?,
        initial: initial.ok_or(IrError::MissingSection("initial"))?,
        events: events.ok_or(IrError::MissingSection("events"))?,
        compass,
        narrative,
        ambient,
        guards,
        gates,
        effect_decls,
        source_override,
        transitions: transitions.ok_or(IrError::MissingSection("transitions"))?,
        permits,
        criteria,
        rungs,
        postconditions,
        relations,
        conditions,
    })
}

/// Re-serialize a phrase as it appears in a rune: bare if a plain
/// identifier, double-quoted (with escapes) otherwise.
fn quote_phrase(s: &str) -> String {
    let bare = !s.is_empty()
        && s.chars().next().is_some_and(|c| c.is_ascii_alphabetic())
        && s.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_');
    if bare {
        s.to_string()
    } else {
        format!("\"{}\"", s.replace('\\', "\\\\").replace('"', "\\\""))
    }
}

/// Render a `(head phrase...)` clause with re-quoted phrases.
fn render_clause(head: &str, phrases: &[String]) -> String {
    let mut out = format!("({head}");
    for p in phrases {
        out.push(' ');
        out.push_str(&quote_phrase(p));
    }
    out.push(')');
    out
}

impl Actor {
    /// Project the carried context frame (compass / narrative / ambient) as a
    /// marked, structured comment region — the lens `get` (ADR-0150). Each
    /// emitted line is `<prefix> <sexp-fragment>`, so a future `put` strips the
    /// prefix and reparses the blocks (the residual is homoiconic-in-comments,
    /// keyed to the actor's DNF address). Returns the empty string when the
    /// actor carries no context — so a plain FSM's output is byte-for-byte
    /// unchanged.
    pub fn context_comment(&self, prefix: &str) -> String {
        if self.compass.is_none() && self.narrative.is_empty() && self.ambient.is_none() {
            return String::new();
        }
        let mut out = String::new();
        let mut line = |s: String| {
            out.push_str(prefix);
            out.push(' ');
            out.push_str(&s);
            out.push('\n');
        };
        line("@rune:context — carried by smith (ADR-0150 lens). Residual, not behaviour.".into());
        if let Some(c) = &self.compass {
            line(format!(
                "(compass {} {} {})",
                render_clause("intent", std::slice::from_ref(&c.intent)),
                render_clause("values", &c.values),
                render_clause("outcomes", &c.outcomes),
            ));
        }
        if !self.narrative.is_empty() {
            let body: Vec<String> = self
                .narrative
                .iter()
                .map(|(k, ps)| render_clause(k, ps))
                .collect();
            line(format!("(narrative {})", body.join(" ")));
        }
        if let Some(a) = &self.ambient {
            line(format!("(ambient {a})"));
        }
        line("@rune:end".into());
        out.push('\n'); // blank line before the generated code
        out
    }

    /// Embed the *complete, authoritative* rune as a fenced comment region — the
    /// lens taken to completion (ADR-0150/0183). Where `context_comment` carries
    /// only the editable residual (for code targets, which already encode the FSM
    /// faithfully), this carries the whole rune, so a **lossy presentation**
    /// (markdown / diagram / natural language) round-trips: the body is a
    /// projection, but `@rune:source` is semantically authoritative.
    ///
    /// `prefix` is the target's line-comment lead (`"%% "`, `"' "`, `"# "`), or
    /// `""` for a raw block (e.g. inside a markdown fence). `extract_source`
    /// reads it back regardless of which prefix was used.
    pub fn rune_source_block(&self, prefix: &str) -> String {
        let mut out = String::new();
        let mut line = |s: &str| {
            out.push_str(prefix);
            out.push_str(s);
            out.push('\n');
        };
        line("@rune:source — the authoritative rune this projects; presentation above is lossy (format only), this is not (ADR-0150/0183).");
        // a lowering (e.g. node → actor) carries its complete original in
        // source_override so the full rosetta travels (ADR-0186/0188); else the
        // actor's own to_rune.
        let src = self.source_override.clone().unwrap_or_else(|| self.to_rune());
        for l in src.lines() {
            line(l);
        }
        line("@rune:end-source");
        out
    }
}

/// Strip a leading line-comment lead from a source line, if present. The
/// `@rune:source` block re-emits the rune behind whatever comment syntax the
/// target uses; rune lines themselves never begin with these leads (they begin
/// with `(`, `)`, or whitespace), so stripping is unambiguous.
fn strip_comment_lead(s: &str) -> &str {
    for p in ["%%", "//", "'", "#", ";;", ";"] {
        if let Some(rest) = s.strip_prefix(p) {
            return rest;
        }
    }
    s
}

/// Recover the rune text from a target's `@rune:source … @rune:end-source`
/// region (ADR-0150/0183), the inverse of `rune_source_block`. Tolerates any
/// comment lead and skips markdown code fences. `None` if no block is present.
pub fn extract_source(target: &str) -> Option<String> {
    let mut in_block = false;
    let mut lines: Vec<String> = Vec::new();
    for line in target.lines() {
        // order matters: "@rune:end-source" does not contain "@rune:source".
        if line.contains("@rune:source") {
            in_block = true;
            continue;
        }
        if line.contains("@rune:end-source") {
            break;
        }
        if !in_block {
            continue;
        }
        let t = line.trim_start();
        if t.starts_with("```") {
            continue; // markdown fence delimiters bracket the raw block
        }
        lines.push(strip_comment_lead(t).to_string());
    }
    if lines.is_empty() {
        None
    } else {
        Some(lines.join("\n"))
    }
}

/// Reconstruct the Actor from a target's embedded `@rune:source` block — the
/// round-trip (ADR-0183 §5): `reparse_source(render(a)) == a` for any
/// presentation target that carries the block. Semantic equality, not textual;
/// presentation is the only permitted loss.
pub fn reparse_source(target: &str) -> Result<Actor, IrError> {
    let txt = extract_source(target).ok_or(IrError::MissingSection("@rune:source"))?;
    let v = lexpr::from_str(&txt).map_err(|_| IrError::Malformed("embedded rune source"))?;
    parse_actor(&v)
}

/// The domain language read off an object's FSM (ADR-0153): events are
/// **verbs**, guards are **conditions**, gates are **authority**, states are
/// **goals**, and the transition graph is the **plan space**. This is the lens
/// (ADR-0150) run backwards — reading language *out* of the rune.
///
/// Perception is the **mu** layer (ADR-0060): `Actor::affordances` returns the
/// full surface; `AffordanceSurface::perceived` filters it to the verbs an
/// agent can see. A verb outside the perceived set is *mu* — absent from the
/// surface, not present-and-false (that would be a guard, the *maybe* layer).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AffordanceSurface {
    /// Events — what may be attempted.
    pub verbs: Vec<String>,
    /// States — the goals an intent (a target state) can name.
    pub goals: Vec<String>,
    /// Guards — the conditions gating success (the *maybe* layer).
    pub conditions: Vec<String>,
    /// Gates — `(party, verbs-it-may-emit)` (authority).
    pub authority: Vec<(String, Vec<String>)>,
}

impl AffordanceSurface {
    /// Filter to a perceived verb set — the mu layer (ADR-0060). Verbs the
    /// agent cannot see drop out entirely (mu), as does authority over them.
    /// Conditions remain: they apply only once a perceived verb is attempted.
    pub fn perceived<S: AsRef<str>>(&self, visible: &[S]) -> AffordanceSurface {
        let vis: std::collections::HashSet<&str> = visible.iter().map(|s| s.as_ref()).collect();
        AffordanceSurface {
            verbs: self.verbs.iter().filter(|v| vis.contains(v.as_str())).cloned().collect(),
            goals: self.goals.clone(),
            conditions: self.conditions.clone(),
            authority: self
                .authority
                .iter()
                .map(|(p, vs)| {
                    (p.clone(), vs.iter().filter(|v| vis.contains(v.as_str())).cloned().collect())
                })
                .filter(|(_, vs): &(String, Vec<String>)| !vs.is_empty())
                .collect(),
        }
    }
}

impl Actor {
    /// Read this object's FSM as a domain language (ADR-0153).
    pub fn affordances(&self) -> AffordanceSurface {
        AffordanceSurface {
            verbs: self.events.iter().map(|e| e.name.clone()).collect(),
            goals: self.states.clone(),
            conditions: self.guards.clone(),
            authority: self
                .gates
                .iter()
                .map(|g| (g.party.clone(), g.admits.clone()))
                .collect(),
        }
    }

    /// Resolve an intent — a desired target state — to a verb path from a
    /// current state (ADR-0153: the FSM is a planner; intent = target state).
    /// Structural BFS over the transition graph; guards gate each step at
    /// runtime (the *maybe* layer) and are not consulted here. Returns the
    /// shortest event sequence, or `None` if the goal is unreachable.
    pub fn plan(&self, from: &str, to: &str) -> Option<Vec<String>> {
        use std::collections::{HashMap, VecDeque};
        if from == to {
            return Some(Vec::new());
        }
        let mut adj: HashMap<&str, Vec<(&str, &str)>> = HashMap::new();
        for t in &self.transitions {
            adj.entry(&t.from_state)
                .or_default()
                .push((&t.event, &t.to_state));
        }
        let mut queue: VecDeque<&str> = VecDeque::new();
        let mut prev: HashMap<&str, (&str, &str)> = HashMap::new(); // state -> (via-event, from-state)
        queue.push_back(from);
        let mut seen: std::collections::HashSet<&str> = std::collections::HashSet::new();
        seen.insert(from);
        while let Some(s) = queue.pop_front() {
            if let Some(edges) = adj.get(s) {
                for (ev, dst) in edges {
                    if seen.insert(dst) {
                        prev.insert(dst, (ev, s));
                        if *dst == to {
                            // reconstruct
                            let mut path = Vec::new();
                            let mut cur = to;
                            while let Some((via, src)) = prev.get(cur) {
                                path.push(via.to_string());
                                cur = src;
                            }
                            path.reverse();
                            return Some(path);
                        }
                        queue.push_back(dst);
                    }
                }
            }
        }
        None
    }

    /// Emit this actor back as `.rune` source text (IR → rune). Mirrors scry's
    /// emitter; the round-trip `scry(to_rune(a))` is a fixpoint on `a`. Used by
    /// the lens `put` to materialize a reconstructed rune.
    pub fn to_rune(&self) -> String {
        let mut s = format!("(actor {}\n", self.name);
        s.push_str(&format!("  (states {})\n", self.states.join(" ")));
        s.push_str(&format!("  (initial {})\n", self.initial));
        s.push_str("  (events");
        for e in &self.events {
            s.push_str(&format!(" (event {})", e.name));
        }
        s.push_str(")\n");
        if let Some(c) = &self.compass {
            s.push_str(&format!(
                "  (compass {} {} {})\n",
                render_clause("intent", std::slice::from_ref(&c.intent)),
                render_clause("values", &c.values),
                render_clause("outcomes", &c.outcomes),
            ));
        }
        if !self.narrative.is_empty() {
            let body: Vec<String> = self
                .narrative
                .iter()
                .map(|(k, ps)| render_clause(k, ps))
                .collect();
            s.push_str(&format!("  (narrative {})\n", body.join(" ")));
        }
        if let Some(a) = &self.ambient {
            s.push_str(&format!("  (ambient {a})\n"));
        }
        if !self.guards.is_empty() {
            let g: Vec<String> = self.guards.iter().map(|x| format!("(guard {x})")).collect();
            s.push_str(&format!("  (guards {})\n", g.join(" ")));
        }
        if !self.gates.is_empty() {
            s.push_str("  (gates");
            for g in &self.gates {
                s.push_str(&format!(" (gate {} (admits {}))", g.party, g.admits.join(" ")));
            }
            s.push_str(")\n");
        }
        if !self.effect_decls.is_empty() {
            s.push_str("  (effects");
            for e in &self.effect_decls {
                // (effect NAME (writes D)) | (effect NAME (reads D)) — closed verb (ADR-0185).
                let verb = if e.kind.as_deref() == Some("read") {
                    "reads"
                } else {
                    "writes"
                };
                let domain = e.domain.as_deref().unwrap_or("self");
                s.push_str(&format!(" (effect {} ({verb} {domain}))", e.name));
            }
            s.push_str(")\n");
        }
        s.push_str("  (transitions");
        for t in &self.transitions {
            s.push_str(&format!(
                "\n    (transition (from {}) (to {}) (on {})",
                t.from_state, t.to_state, t.event
            ));
            if let Some(g) = &t.guard {
                s.push_str(&format!(" (when {g})"));
            }
            if let Some(i) = &t.invoke {
                s.push_str(&format!(" (invoke {i})"));
            }
            for e in &t.effects {
                s.push_str(&format!(" (bears {e})"));
            }
            s.push(')');
        }
        s.push_str("))\n");
        s
    }
}

/// Extract the `@rune:context … @rune:end` comment region a `get` emitted,
/// returning the parsed sexp forms (ADR-0150). Tolerates `%%` or `//` prefixes.
fn extract_context_forms(target: &str) -> Vec<Value> {
    let mut forms = Vec::new();
    let mut in_block = false;
    for line in target.lines() {
        let t = line.trim_start();
        let body = match t.strip_prefix("%%").or_else(|| t.strip_prefix("//")) {
            Some(b) => b.trim_start(),
            None => continue,
        };
        if body.starts_with("@rune:context") {
            in_block = true;
        } else if body.starts_with("@rune:end") {
            in_block = false;
        } else if in_block {
            if let Ok(v) = lexpr::from_str(body) {
                forms.push(v);
            }
        }
    }
    forms
}

/// The lens `put` (ADR-0150): given a (possibly edited) target and the source
/// rune it was projected from, re-read the context from the target's comment
/// region and overlay it on the source's FSM. Structure comes from the source;
/// the editable residual comes from the target. Well-behaved — GetPut and
/// PutGet hold (see tests).
pub fn put(target: &str, source: &Actor) -> Result<Actor, IrError> {
    let mut compass = None;
    let mut narrative = Vec::new();
    let mut ambient = None;
    for v in extract_context_forms(target) {
        let head = v.list_iter().and_then(|mut it| it.next()).and_then(as_symbol);
        match head {
            Some("compass") => compass = Some(compass_from_value(&v)?),
            Some("narrative") => narrative = narrative_from_value(&v)?,
            Some("ambient") => {
                ambient = Some(
                    v.list_iter()
                        .and_then(|mut it| {
                            it.next();
                            it.next().and_then(as_phrase)
                        })
                        .ok_or(IrError::Malformed("context (ambient) missing slot name"))?,
                );
            }
            // the editable residual is compass/narrative/ambient only — an unknown
            // context form is a malformed lens, never silently ignored.
            Some(other) => {
                return Err(IrError::UnknownSection(format!("context form '{other}'")))
            }
            None => return Err(IrError::Malformed("context form not a headed list")),
        }
    }
    Ok(Actor {
        compass,
        narrative,
        ambient,
        ..source.clone()
    })
}

fn parse_event(value: &Value) -> Result<Event, IrError> {
    let mut iter = value
        .list_iter()
        .ok_or(IrError::Malformed("event not a list"))?;
    let head = iter
        .next()
        .and_then(as_symbol)
        .ok_or(IrError::Malformed("event head"))?;
    if head != "event" {
        return Err(IrError::Malformed("event head not 'event'"));
    }
    let name = iter
        .next()
        .and_then(as_symbol)
        .ok_or(IrError::Malformed("event name"))?
        .to_string();
    Ok(Event { name })
}

fn parse_transition(value: &Value) -> Result<Transition, IrError> {
    let mut iter = value
        .list_iter()
        .ok_or(IrError::Malformed("transition not a list"))?;
    let head = iter
        .next()
        .and_then(as_symbol)
        .ok_or(IrError::Malformed("transition head"))?;
    if head != "transition" {
        return Err(IrError::Malformed("transition head not 'transition'"));
    }

    let mut from_state: Option<String> = None;
    let mut to_state: Option<String> = None;
    let mut event: Option<String> = None;
    let mut guard: Option<String> = None;
    let mut invoke: Option<String> = None;
    let mut effects: Vec<String> = Vec::new();
    let mut precondition: Option<String> = None;

    for clause in iter {
        let mut c_iter = clause
            .list_iter()
            .ok_or(IrError::Malformed("transition clause not a list"))?;
        let key = c_iter
            .next()
            .and_then(as_symbol)
            .ok_or(IrError::Malformed("transition clause head"))?;
        match key {
            "from" => {
                let s = c_iter
                    .next()
                    .and_then(as_symbol)
                    .ok_or(IrError::Malformed("transition from arg"))?
                    .to_string();
                from_state = Some(s);
            }
            "to" => {
                let s = c_iter
                    .next()
                    .and_then(as_symbol)
                    .ok_or(IrError::Malformed("transition to arg"))?
                    .to_string();
                to_state = Some(s);
            }
            "on" => {
                let s = c_iter
                    .next()
                    .and_then(as_symbol)
                    .ok_or(IrError::Malformed("transition on arg"))?
                    .to_string();
                event = Some(s);
            }
            "when" => {
                guard = Some(
                    c_iter
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("transition (when) missing guard"))?
                        .to_string(),
                );
            }
            "invoke" => {
                invoke = Some(
                    c_iter
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("transition (invoke) missing fsm"))?
                        .to_string(),
                );
            }
            "bears" => {
                effects.push(
                    c_iter
                        .next()
                        .and_then(as_symbol)
                        .ok_or(IrError::Malformed("transition (bears) missing effect"))?
                        .to_string(),
                );
            }
            "precondition" => {
                let arg = c_iter
                    .next()
                    .ok_or(IrError::Malformed("transition (precondition) missing predicate"))?;
                // V2 (ADR-0282 §V2): a free-form phrase — bare symbol or
                // quoted string. V3 (ADR-0287 §V3): a typed predicate
                // expression, i.e. a list — as_phrase returns None for a
                // list, so this falls back to the value's own printed
                // sexp text rather than rejecting it outright.
                precondition = Some(as_phrase(&arg).unwrap_or_else(|| arg.to_string()));
            }
            other => {
                return Err(IrError::UnknownSection(format!("transition clause '{other}'")))
            }
        }
    }

    Ok(Transition {
        from_state: from_state.ok_or(IrError::Malformed("transition missing (from S)"))?,
        to_state: to_state.ok_or(IrError::Malformed("transition missing (to S')"))?,
        event: event.ok_or(IrError::Malformed("transition missing (on E)"))?,
        guard,
        invoke,
        effects,
        precondition,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_door_ir() {
        let src = "(actor door
                     (states closed open locked)
                     (initial closed)
                     (events
                       (event open)
                       (event close)
                       (event lock)
                       (event unlock))
                     (transitions
                       (transition (from closed) (to open)   (on open))
                       (transition (from open)   (to closed) (on close))
                       (transition (from closed) (to locked) (on lock))
                       (transition (from locked) (to closed) (on unlock))))";
        let v = lexpr::from_str(src).unwrap();
        let actor = parse_actor(&v).unwrap();
        assert_eq!(actor.name, "door");
        assert_eq!(actor.states, vec!["closed", "open", "locked"]);
        assert_eq!(actor.initial, "closed");
        assert_eq!(actor.events.len(), 4);
        assert_eq!(actor.events[0].name, "open");
        assert_eq!(actor.transitions.len(), 4);
        assert_eq!(actor.transitions[0].from_state, "closed");
        assert_eq!(actor.transitions[0].to_state, "open");
        assert_eq!(actor.transitions[0].event, "open");
    }

    const WARDEN: &str = "(actor warden
        (states watching alarmed sealing locked)
        (initial watching)
        (events (event alarm) (event seal) (event ratify) (event clear))
        (compass (intent \"contain a breach\") (values safety reversibility)
          (outcomes \"the door is shut\" \"no one is trapped\"))
        (narrative (who \"the warden\") (what \"a containment door\") (when \"on alarm\")
          (examples \"fire drill\" \"intruder lockdown\"))
        (ambient origin)
        (guards (guard clear-of-people))
        (gates (gate watcher (admits alarm seal clear)) (gate human (admits ratify)))
        (transitions
          (transition (from watching) (to alarmed) (on alarm))
          (transition (from alarmed)  (to sealing) (on seal) (when clear-of-people))
          (transition (from sealing)  (to locked)  (on ratify) (invoke gate))
          (transition (from locked)   (to watching) (on clear))
          (transition (from alarmed)  (to watching) (on clear))))";

    #[test]
    fn reads_governance_and_domain_language() {
        let actor = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        // guards / gates / transition guard+invoke captured (ADR-0149)
        assert_eq!(actor.guards, vec!["clear-of-people"]);
        assert_eq!(actor.gates.len(), 2);
        let seal = actor.transitions.iter().find(|t| t.event == "seal").unwrap();
        assert_eq!(seal.guard.as_deref(), Some("clear-of-people"));
        let ratify = actor.transitions.iter().find(|t| t.event == "ratify").unwrap();
        assert_eq!(ratify.invoke.as_deref(), Some("gate"));

        // the domain language read off the rune (ADR-0153)
        let lang = actor.affordances();
        assert_eq!(lang.verbs, vec!["alarm", "seal", "ratify", "clear"]); // events
        assert_eq!(lang.goals, vec!["watching", "alarmed", "sealing", "locked"]); // states
        assert_eq!(lang.conditions, vec!["clear-of-people"]); // guards
        // ratify is human-only authority (anti-tyranny by type, ADR-0149)
        let human = lang.authority.iter().find(|(p, _)| p == "human").unwrap();
        assert_eq!(human.1, vec!["ratify"]);
    }

    #[test]
    fn plans_intent_to_verb_path() {
        // intent = target state `locked`; the FSM is a planner (ADR-0153)
        let actor = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        assert_eq!(
            actor.plan("watching", "locked"),
            Some(vec!["alarm".into(), "seal".into(), "ratify".into()])
        );
        assert_eq!(actor.plan("watching", "watching"), Some(vec![]));
        // strongly connected via the clear loops — locked back to sealing
        assert_eq!(
            actor.plan("locked", "sealing"),
            Some(vec!["clear".into(), "alarm".into(), "seal".into()])
        );
        assert_eq!(actor.plan("watching", "nowhere"), None); // unreachable goal
    }

    #[test]
    fn perception_is_mu_not_no() {
        // the agent perceives only alarm + clear; seal/ratify are mu (ADR-0060)
        let actor = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        let seen = actor.affordances().perceived(&["alarm", "clear"]);
        assert_eq!(seen.verbs, vec!["alarm", "clear"]); // seal/ratify absent, not false
        // ratify drops out entirely — it is mu (unseen), not a denied gate
        assert!(seen.authority.iter().all(|(_, vs)| !vs.iter().any(|v| v == "ratify")));
        // conditions remain — they apply only once a perceived verb is attempted
        assert_eq!(seen.conditions, vec!["clear-of-people"]);
    }

    // A minimal `get`: the context comment region + a stub body. The lens
    // laws concern the carried context, so a `//`-prefixed region suffices.
    fn get(actor: &Actor) -> String {
        format!("{}// fn transition() {{ ... }}\n", actor.context_comment("//"))
    }

    #[test]
    fn lens_getput() {
        // put(get(r), r) == r — projecting then reconstructing is identity.
        let r = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        let r2 = put(&get(&r), &r).unwrap();
        assert_eq!(r2, r);
    }

    #[test]
    fn lens_putget() {
        // get(put(t, r)) == t — reconstruct from an unchanged target, reproject.
        let r = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        let t = get(&r);
        let t2 = get(&put(&t, &r).unwrap());
        assert_eq!(t2, t);
    }

    #[test]
    fn put_reads_edited_context() {
        // Editing the residual in the target propagates back through put.
        let r = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        let edited = get(&r).replace("on alarm", "on the klaxon");
        let r2 = put(&edited, &r).unwrap();
        let when = r2.narrative.iter().find(|(k, _)| k == "when").unwrap();
        assert_eq!(when.1, vec!["on the klaxon"]);
        // FSM structure is untouched — it came from the source, not the target.
        assert_eq!(r2.transitions, r.transitions);
    }

    #[test]
    fn to_rune_round_trips_through_parse() {
        // to_rune then parse is identity on the actor (the rune emitter is sound).
        let r = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        let r2 = parse_actor(&lexpr::from_str(&r.to_rune()).unwrap()).unwrap();
        assert_eq!(r2, r);
    }

    #[test]
    fn effects_round_trip_in_the_closed_verb_grammar() {
        // (effect N (writes|reads D)) + (bears N) — the ADR-0185 grammar; the
        // name is the symbolic reduction, the verb+domain its meaning.
        let src = "(actor sealer
            (states watching sealing)
            (initial watching)
            (events (event seal))
            (effects (effect seal-actuator (writes door)) (effect look (reads cache)))
            (transitions
              (transition (from watching) (to sealing) (on seal) (bears seal-actuator) (bears look))))";
        let a = parse_actor(&lexpr::from_str(src).unwrap()).unwrap();
        assert_eq!(a.effect_decls.len(), 2);
        assert_eq!(a.effect_decls[0].kind.as_deref(), Some("write"));
        assert_eq!(a.effect_decls[0].domain.as_deref(), Some("door"));
        assert_eq!(a.effect_decls[1].kind.as_deref(), Some("read"));
        assert_eq!(a.transitions[0].effects, vec!["seal-actuator", "look"]);
        // to_rune emits the closed verbs + (bears …), and reparses identically.
        let rune = a.to_rune();
        assert!(rune.contains("(effect seal-actuator (writes door))"));
        assert!(rune.contains("(bears seal-actuator)"));
        assert!(!rune.contains("(do "));
        assert_eq!(parse_actor(&lexpr::from_str(&rune).unwrap()).unwrap(), a);
    }

    #[test]
    fn rune_source_block_round_trips_per_prefix() {
        // A lossy presentation embeds the full rune; reparse_source recovers an
        // equal Actor regardless of the comment lead used (ADR-0183 §5).
        let r = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        for prefix in ["", "%% ", "' ", "# "] {
            let block = r.rune_source_block(prefix);
            let back = reparse_source(&block).unwrap();
            assert_eq!(back, r, "round-trip failed for prefix {prefix:?}");
        }
    }

    #[test]
    fn extract_source_tolerates_markdown_fence() {
        let r = parse_actor(&lexpr::from_str(WARDEN).unwrap()).unwrap();
        // simulate a markdown projection: fenced raw block.
        let doc = format!("# warden\n\n```rune\n{}```\n", r.rune_source_block(""));
        assert_eq!(reparse_source(&doc).unwrap(), r);
    }

    #[test]
    fn rejects_non_actor_head() {
        let v = lexpr::from_str("(monitor door (states ok bad))").unwrap();
        match parse_actor(&v) {
            Err(IrError::BadHead(h)) => assert_eq!(h, "monitor"),
            other => panic!("expected BadHead, got {:?}", other),
        }
    }
}
