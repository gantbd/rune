//! Semantic compatibility analysis for executable Smith targets.
//!
//! The same report drives both read-only decision evidence and the fail-closed
//! emission gate. Keeping one analyzer prevents diagnostics and enforcement
//! from drifting into different definitions of compatibility.

use shared::actor_profile::{self, Classification};
use shared::ir::Actor;

#[derive(Debug, PartialEq, Eq)]
pub struct Report {
    pub preserved: Vec<&'static str>,
    pub unsupported: Vec<&'static str>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TargetSupport {
    Rust,
    Gleam,
    Structural,
}

pub fn analyze(actor: &Actor, target: TargetSupport) -> Report {
    let mut preserved = vec!["structural-transition", "invalid-pair-refusal"];
    let mut unsupported = Vec::new();

    if target == TargetSupport::Rust {
        preserved.extend([
            "executable-source-ir-provenance",
            "emitted-signal-directionality",
            "compelled-edge-causality",
            "content-free-runtime-observation",
            "target-verification-before-emission",
        ]);
    } else {
        unsupported.extend([
            "executable-source-ir-provenance",
            "emitted-signal-directionality",
            "compelled-edge-causality",
            "content-free-runtime-observation",
            "target-verification-before-emission",
        ]);
    }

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

    if target == TargetSupport::Rust {
        if let Classification::Refused {
            unsupported: fields,
        } = actor_profile::classify(actor)
        {
            unsupported.extend(fields);
        }
    }

    if has_guard && target != TargetSupport::Rust {
        if target == TargetSupport::Gleam {
            preserved.push("guard-evaluation");
        } else {
            unsupported.push("guard-evaluation");
        }
    }
    if has_invoke {
        if matches!(target, TargetSupport::Rust | TargetSupport::Gleam) {
            preserved.push("invoked-machine-evaluation");
        } else {
            unsupported.push("invoked-machine-evaluation");
        }
    }
    if has_effect && target != TargetSupport::Rust {
        if target == TargetSupport::Gleam {
            preserved.push("effect-enumeration");
        }
        unsupported.push("effect-owner-settlement");
    }
    if has_precondition {
        if target == TargetSupport::Rust {
            preserved.push("transition-precondition-evaluation");
        } else {
            unsupported.push("transition-precondition-evaluation");
        }
    }
    if !actor.postconditions.is_empty() {
        if target == TargetSupport::Rust {
            preserved.push("destination-postcondition-evaluation");
        } else {
            unsupported.push("destination-postcondition-evaluation");
        }
    }
    if target != TargetSupport::Rust && (!actor.gates.is_empty() || !actor.criteria.is_empty()) {
        unsupported.push("transition-authority-enforcement");
    }
    if target != TargetSupport::Rust && !actor.permits.is_empty() {
        unsupported.push("effect-permit-enforcement");
    }
    if target != TargetSupport::Rust && !actor.conditions.is_empty() {
        unsupported.push("world-condition-evaluation");
    }
    if !actor.rungs.is_empty() {
        if target == TargetSupport::Rust {
            preserved.push("rung-enforcement");
        } else {
            unsupported.push("rung-enforcement");
        }
    }

    Report {
        preserved,
        unsupported,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use shared::actor_profile::Classification;
    use shared::ir::{EffectDecl, Event, Gate, GateCriteria, RelationDecl, Transition};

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
        let report = analyze(&actor(), TargetSupport::Gleam);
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
        let report = analyze(&actor(), TargetSupport::Structural);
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

    #[test]
    fn executable_targets_disclose_signal_direction_and_edge_compulsion() {
        let report = analyze(&actor(), TargetSupport::Structural);
        assert!(
            report
                .unsupported
                .contains(&"emitted-signal-directionality"),
            "an executable target must not accept a Rune's emitted signal as caller authority"
        );
        assert!(
            report.unsupported.contains(&"compelled-edge-causality"),
            "an executable target must derive eligible edges from evidence before applying the rung law"
        );
    }

    #[test]
    fn rust_preserves_the_self_hosting_slice_without_overclaiming_other_semantics() {
        let report = analyze(&actor(), TargetSupport::Rust);
        for obligation in [
            "executable-source-ir-provenance",
            "emitted-signal-directionality",
            "compelled-edge-causality",
            "content-free-runtime-observation",
            "target-verification-before-emission",
            "transition-precondition-evaluation",
            "destination-postcondition-evaluation",
            "rung-enforcement",
        ] {
            assert!(report.preserved.contains(&obligation), "{obligation}");
            assert!(!report.unsupported.contains(&obligation), "{obligation}");
        }
        for obligation in ["transitions.guard", "transitions.effects"] {
            assert!(report.unsupported.contains(&obligation), "{obligation}");
        }
        assert!(report.preserved.contains(&"invoked-machine-evaluation"));
        assert!(!report.unsupported.contains(&"invoked-machine-evaluation"));
    }

    #[test]
    fn actor_profile_refuses_every_excluded_field_individually() {
        fn admitted() -> Actor {
            let mut actor = actor();
            actor.transitions[0].guard = None;
            actor.transitions[0].effects.clear();
            actor
        }
        fn assert_only(actor: Actor, field: &'static str) {
            assert_eq!(
                shared::actor_profile::classify(&actor),
                Classification::Refused {
                    unsupported: vec![field]
                },
                "classifier must refuse exactly {field}"
            );
        }

        let mut value = admitted();
        value.transitions[0].guard = Some("guard".into());
        assert_only(value, "transitions.guard");
        let mut value = admitted();
        value.guards.push("guard".into());
        assert_only(value, "guards");
        let mut value = admitted();
        value.transitions[0].effects.push("effect".into());
        assert_only(value, "transitions.effects");
        let mut value = admitted();
        value.effect_decls.push(EffectDecl {
            name: "effect".into(),
            kind: None,
            domain: None,
        });
        assert_only(value, "effect_decls");
        let mut value = admitted();
        value.permits.push("permit".into());
        assert_only(value, "permits");
        let mut value = admitted();
        value.gates.push(Gate {
            party: "party".into(),
            admits: vec!["advance".into()],
        });
        assert_only(value, "gates");
        let mut value = admitted();
        value.criteria.push(GateCriteria {
            gate: "gate".into(),
            clauses: Vec::new(),
        });
        assert_only(value, "criteria");
        let mut value = admitted();
        value.conditions.push("condition".into());
        assert_only(value, "conditions");
        let mut value = admitted();
        value.relations.push(RelationDecl {
            name: "relation".into(),
            walks: Vec::new(),
            bound: "finite".into(),
        });
        assert_only(value, "relations");
        let mut value = admitted();
        value.ambient = Some("world".into());
        assert_only(value, "ambient");
    }

    #[test]
    fn actor_ir_parser_refuses_unknown_fields_before_classification() {
        let value = shared::parse(
            "(actor unknown (states ready) (initial ready) (events) (transitions) (mystery x))",
        )
        .expect("well-formed S-expression");
        assert!(matches!(
            shared::ir::parse_actor(&value),
            Err(shared::ir::IrError::UnknownSection(field)) if field == "mystery"
        ));
    }
}
