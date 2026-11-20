//! Characterization gate for `req/codegen-semantic-preservation.md`.
//!
//! This deliberately records current behavior without blessing it. A parity
//! implementation must update the expected matrix only when the generated
//! target enforces the obligation through its public transition path.

use shared::ir::{Actor, EffectDecl, Event, Gate, Transition};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Preservation {
    structural_transition: bool,
    guard_enforced: bool,
    invoke_enforced: bool,
    effects_enumerated: bool,
    precondition_enforced: bool,
    postcondition_enforced: bool,
    authority_enforced: bool,
    executable_provenance: bool,
}

fn obligated_actor() -> Actor {
    Actor {
        name: "semantic-baseline".into(),
        states: vec!["ready".into(), "done".into()],
        initial: "ready".into(),
        events: vec![Event {
            name: "advance".into(),
        }],
        compass: None,
        narrative: Vec::new(),
        ambient: None,
        guards: vec!["evidence-current".into()],
        gates: vec![Gate {
            party: "accountable-owner".into(),
            admits: vec!["advance".into()],
        }],
        effect_decls: vec![EffectDecl {
            name: "retain-receipt".into(),
            kind: Some("write".into()),
            domain: Some("journey".into()),
        }],
        source_override: None,
        transitions: vec![Transition {
            from_state: "ready".into(),
            to_state: "done".into(),
            event: "advance".into(),
            guard: Some("evidence-current".into()),
            invoke: Some("child-work-unit".into()),
            effects: vec!["retain-receipt".into()],
            precondition: Some("named human gate is current".into()),
        }],
        permits: vec!["journey".into()],
        criteria: Vec::new(),
        rungs: vec![("ready".into(), "compelled".into())],
        postconditions: vec![("done".into(), vec!["receipt retained".into()])],
        relations: Vec::new(),
        conditions: vec!["evidence-current".into()],
    }
}
fn observed(output: &str) -> Preservation {
    Preservation {
        structural_transition: output.contains("Ready") && output.contains("Done")
            || output.contains("ready") && output.contains("done"),
        guard_enforced: output.contains("holds(\"evidence-current\")"),
        invoke_enforced: output.contains("invoked(\"child-work-unit\")"),
        effects_enumerated: output.contains("effects_of") && output.contains("\"retain-receipt\""),
        // These phrases are unique to the authored obligation fixture. Their
        // appearance changes the baseline, but qualification still has to prove
        // that the public transition path evaluates them rather than publishing
        // inert metadata.
        precondition_enforced: output.contains("named human gate is current"),
        postcondition_enforced: output.contains("receipt retained"),
        // Publishing a gate table is not enforcing it on the transition path.
        authority_enforced: output.contains("accountable-owner")
            && (output.contains("authorized(") || output.contains("authorize(")),
        // A generated-by comment names an actor but binds no source/IR digest.
        executable_provenance: output.contains("sha256:"),
    }
}
#[test]
fn executable_target_semantic_preservation_baseline() {
    let actor = obligated_actor();
    let cases = [
        ("rust", super::codegen_rust::render(&actor)),
        ("erlang", super::codegen_erlang::render(&actor)),
        ("gleam", super::codegen_gleam::render(&actor)),
        ("nif", super::codegen_nif::render(&actor)),
        ("elixir", super::codegen_elixir::render(&actor)),
        ("typescript", super::codegen_typescript::render(&actor)),
    ];

    let structural_only = Preservation {
        structural_transition: true,
        guard_enforced: false,
        invoke_enforced: false,
        effects_enumerated: false,
        precondition_enforced: false,
        postcondition_enforced: false,
        authority_enforced: false,
        executable_provenance: false,
    };
    let gleam_current = Preservation {
        guard_enforced: true,
        invoke_enforced: true,
        effects_enumerated: true,
        ..structural_only
    };

    for (target, output) in cases {
        let expected = if target == "gleam" {
            gleam_current
        } else {
            structural_only
        };
        assert_eq!(
            observed(&output),
            expected,
            "{target} preservation baseline changed; update the requirement matrix only after verifying public-path enforcement"
        );
    }
}
