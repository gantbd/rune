//! Actor Execution Profile v1 shared classifier and wire primitives.
//!
//! This module is consumed by both Engrave compatibility admission and the
//! qualified Rust transcript runner.  The independent Invoke implementation
//! consumes the same classifier file, not a copied target-specific field list.

use crate::ir::Actor;
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, BTreeSet};

pub const PROFILE_VERSION: u8 = 1;
pub const MAX_PROFILE_BYTES: usize = 2 * 1024 * 1024;
pub const CLASSIFIER_PREIMAGE: &[u8] =
    include_bytes!("../../../../profile/actor-execution-profile-v1.classifier");
pub const CLASSIFIER_SHA256_HEX: &str =
    "593194dc804fb547718b90ff1910a75d651df17b282c1e764a42ac67a893798f";

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ClassifierContract {
    pub semantic: Vec<String>,
    pub nonsemantic: Vec<String>,
    pub refused: Vec<String>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Classification {
    Complete { classifier_identity: [u8; 32] },
    Refused { unsupported: Vec<&'static str> },
}

pub fn sha256(bytes: &[u8]) -> [u8; 32] {
    Sha256::digest(bytes).into()
}

pub fn classifier_identity() -> [u8; 32] {
    let digest = sha256(CLASSIFIER_PREIMAGE);
    debug_assert_eq!(hex(&digest), CLASSIFIER_SHA256_HEX);
    digest
}

pub fn contract() -> Result<ClassifierContract, &'static str> {
    let text = std::str::from_utf8(CLASSIFIER_PREIMAGE).map_err(|_| "classifier-utf8")?;
    if !text.ends_with('\n') || text.contains('\r') {
        return Err("classifier-canonical-bytes");
    }
    let mut lines = text.lines();
    if lines.next() != Some("actor-execution-profile-classifier-v1") {
        return Err("classifier-version");
    }
    let parse = |line: Option<&str>, head: &str| -> Result<Vec<String>, &'static str> {
        let line = line.ok_or("classifier-missing-line")?;
        let body = line.strip_prefix(head).ok_or("classifier-line-head")?;
        if body.is_empty() {
            return Err("classifier-empty-list");
        }
        let fields: Vec<String> = body.split(',').map(str::to_owned).collect();
        if fields.iter().any(|field| field.is_empty()) {
            return Err("classifier-empty-field");
        }
        let unique: BTreeSet<&str> = fields.iter().map(String::as_str).collect();
        if unique.len() != fields.len() {
            return Err("classifier-duplicate-field");
        }
        Ok(fields)
    };
    let semantic = parse(lines.next(), "semantic=")?;
    let nonsemantic = parse(lines.next(), "nonsemantic=")?;
    let refused = parse(lines.next(), "refused=")?;
    if lines.next().is_some() {
        return Err("classifier-surplus-line");
    }
    let all: BTreeSet<&str> = semantic
        .iter()
        .chain(&nonsemantic)
        .chain(&refused)
        .map(String::as_str)
        .collect();
    if all.len() != semantic.len() + nonsemantic.len() + refused.len() {
        return Err("classifier-cross-list-duplicate");
    }
    if hex(&classifier_identity()) != CLASSIFIER_SHA256_HEX {
        return Err("classifier-identity");
    }
    Ok(ClassifierContract {
        semantic,
        nonsemantic,
        refused,
    })
}

/// Classify an Actor before transcript parsing or target rendering.
///
/// The checks intentionally follow the exact `refused=` order in the shared
/// contract.  The final rung check is structural totality for an admitted
/// semantic field, not a target-specific default.
pub fn classify(actor: &Actor) -> Classification {
    if contract().is_err() {
        return Classification::Refused {
            unsupported: vec!["profile-classifier"],
        };
    }
    let mut unsupported = Vec::new();
    if actor.transitions.iter().any(|transition| transition.guard.is_some()) {
        unsupported.push("transitions.guard");
    }
    if !actor.guards.is_empty() {
        unsupported.push("guards");
    }
    if actor
        .transitions
        .iter()
        .any(|transition| !transition.effects.is_empty())
    {
        unsupported.push("transitions.effects");
    }
    if !actor.effect_decls.is_empty() {
        unsupported.push("effect_decls");
    }
    if !actor.permits.is_empty() {
        unsupported.push("permits");
    }
    if !actor.gates.is_empty() {
        unsupported.push("gates");
    }
    if !actor.criteria.is_empty() {
        unsupported.push("criteria");
    }
    if !actor.conditions.is_empty() {
        unsupported.push("conditions");
    }
    if !actor.relations.is_empty() {
        unsupported.push("relations");
    }
    if actor.ambient.is_some() {
        unsupported.push("ambient");
    }

    let mut rung_counts: BTreeMap<&str, usize> = BTreeMap::new();
    let state_set: BTreeSet<&str> = actor.states.iter().map(String::as_str).collect();
    let mut rung_invalid = false;
    for (state, rung) in &actor.rungs {
        if !state_set.contains(state.as_str()) || !matches!(rung.as_str(), "compelled" | "choose") {
            rung_invalid = true;
        }
        let count = rung_counts.entry(state.as_str()).or_default();
        *count = count.saturating_add(1);
        if *count != 1 {
            rung_invalid = true;
        }
    }
    for state in &actor.states {
        let outgoing = actor
            .transitions
            .iter()
            .any(|transition| transition.from_state == *state);
        let count = rung_counts.get(state.as_str()).copied().unwrap_or(0);
        if (outgoing && count != 1) || (!outgoing && count != 0) {
            rung_invalid = true;
        }
    }
    if rung_invalid {
        unsupported.push("rung-totality");
    }

    if unsupported.is_empty() {
        Classification::Complete {
            classifier_identity: classifier_identity(),
        }
    } else {
        Classification::Refused { unsupported }
    }
}

pub fn hex(bytes: &[u8]) -> String {
    const DIGITS: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for byte in bytes {
        out.push(DIGITS[(byte >> 4) as usize] as char);
        out.push(DIGITS[(byte & 0x0f) as usize] as char);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ir::{Event, Transition};

    fn actor() -> Actor {
        Actor {
            name: "profile".into(),
            states: vec!["ready".into(), "done".into()],
            initial: "ready".into(),
            events: vec![Event { name: "advance".into() }],
            transitions: vec![Transition {
                from_state: "ready".into(),
                to_state: "done".into(),
                event: "advance".into(),
                guard: None,
                invoke: None,
                effects: Vec::new(),
                precondition: None,
            }],
            rungs: vec![("ready".into(), "compelled".into())],
            ..Actor::default()
        }
    }

    #[test]
    fn shared_classifier_identity_is_exact() {
        assert_eq!(hex(&classifier_identity()), CLASSIFIER_SHA256_HEX);
        assert_eq!(contract().unwrap().refused.last().map(String::as_str), Some("unknown"));
    }

    #[test]
    fn complete_actor_requires_explicit_total_rungs() {
        assert!(matches!(classify(&actor()), Classification::Complete { .. }));
        let mut missing = actor();
        missing.rungs.clear();
        assert_eq!(
            classify(&missing),
            Classification::Refused { unsupported: vec!["rung-totality"] }
        );
    }

    #[test]
    fn unsupported_fields_follow_classifier_order() {
        let mut unsupported = actor();
        unsupported.transitions[0].guard = Some("g".into());
        unsupported.guards.push("g".into());
        unsupported.relations.push(crate::ir::RelationDecl {
            name: "r".into(), walks: vec!["ref".into()], bound: "finite".into(),
        });
        unsupported.ambient = Some("world".into());
        assert_eq!(
            classify(&unsupported),
            Classification::Refused {
                unsupported: vec!["transitions.guard", "guards", "relations", "ambient"]
            }
        );
    }
}
