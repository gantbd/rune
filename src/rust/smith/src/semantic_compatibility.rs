//! Semantic compatibility analysis for executable Smith targets.
//!
//! The same report drives both read-only decision evidence and the fail-closed
//! emission gate. Keeping one analyzer prevents diagnostics and enforcement
//! from drifting into different definitions of compatibility.

use shared::ir::Actor;

#[derive(Debug, PartialEq, Eq)]
pub struct Report {
    pub preserved: Vec<&'static str>,
    pub unsupported: Vec<&'static str>,
}

pub fn analyze(actor: &Actor, gleam: bool) -> Report {
    let mut preserved = vec!["structural-transition", "invalid-pair-refusal"];
    let mut unsupported = vec!["executable-source-ir-provenance"];

    let has_guard = actor
        .transitions
        .iter()
        .any(|transition| transition.guard.is_some());
    let has_invoke = actor
        .transitions
        .iter()
        .any(|transition| transition.invoke.is_some());
    let has_effect = actor
        .transitions
        .iter()
        .any(|transition| !transition.effects.is_empty());
    let has_precondition = actor
        .transitions
        .iter()
        .any(|transition| transition.precondition.is_some());

    if has_guard {
        if gleam {
            preserved.push("guard-evaluation");
        } else {
            unsupported.push("guard-evaluation");
        }
    }
    if has_invoke {
        if gleam {
            preserved.push("invoked-machine-evaluation");
        } else {
            unsupported.push("invoked-machine-evaluation");
        }
    }
    if has_effect {
        if gleam {
            preserved.push("effect-enumeration");
        }
        unsupported.push("effect-owner-settlement");
    }
    if has_precondition {
        unsupported.push("transition-precondition-evaluation");
    }
    if !actor.postconditions.is_empty() {
        unsupported.push("destination-postcondition-evaluation");
    }
    if !actor.gates.is_empty() || !actor.criteria.is_empty() {
        unsupported.push("transition-authority-enforcement");
    }
    if !actor.permits.is_empty() {
        unsupported.push("effect-permit-enforcement");
    }
    if !actor.conditions.is_empty() {
        unsupported.push("world-condition-evaluation");
    }
    if !actor.rungs.is_empty() {
        unsupported.push("rung-enforcement");
    }

    Report {
        preserved,
        unsupported,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use shared::ir::{Event, Transition};

    fn actor() -> Actor {
        Actor {
            name: "compatibility".into(),
            states: vec!["ready".into(), "done".into()],
            initial: "ready".into(),
            events: vec![Event {
                name: "advance".into(),
            }],
            transitions: vec![Transition {
                from_state: "ready".into(),
                to_state: "done".into(),
                event: "advance".into(),
                guard: Some("current".into()),
                invoke: Some("child".into()),
                effects: vec!["retain".into()],
                precondition: Some("approved".into()),
            }],
            postconditions: vec![("done".into(), vec!["retained".into()])],
            rungs: vec![("ready".into(), "compelled".into())],
            ..Actor::default()
        }
    }

    #[test]
    fn gleam_preserves_existing_strength_without_overclaiming_settlement() {
        let report = analyze(&actor(), true);
        assert!(report.preserved.contains(&"guard-evaluation"));
        assert!(report.preserved.contains(&"invoked-machine-evaluation"));
        assert!(report.preserved.contains(&"effect-enumeration"));
        assert!(report.unsupported.contains(&"effect-owner-settlement"));
        assert!(report
            .unsupported
            .contains(&"transition-precondition-evaluation"));
        assert!(report
            .unsupported
            .contains(&"destination-postcondition-evaluation"));
        assert!(report
            .unsupported
            .contains(&"executable-source-ir-provenance"));
    }

    #[test]
    fn structural_targets_disclose_every_richer_obligation() {
        let report = analyze(&actor(), false);
        assert_eq!(
            report.preserved,
            ["structural-transition", "invalid-pair-refusal"]
        );
        for obligation in [
            "guard-evaluation",
            "invoked-machine-evaluation",
            "effect-owner-settlement",
            "transition-precondition-evaluation",
            "destination-postcondition-evaluation",
            "rung-enforcement",
            "executable-source-ir-provenance",
        ] {
            assert!(report.unsupported.contains(&obligation), "{obligation}");
        }
    }
}
