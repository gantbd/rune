//! Mermaid codegen — a `stateDiagram-v2` projection of a rune (ADR-0183).
//! `[*] --> initial`, then one `from --> to : event [guard]` edge per
//! transition. The rosetta rides in `%%` comments (the lens), and the
//! authoritative rune is embedded in a `%%`-prefixed `@rune:source` block so
//! the diagram round-trips (ADR-0150/0183 §5).

use shared::ir::Actor;
use std::fmt::Write as _;

pub fn render(actor: &Actor) -> String {
    let mut out = String::new();
    writeln!(
        out,
        "%% Projected by smith from {}.rune — presentation (ADR-0183). Source below is authoritative.",
        actor.name
    )
    .unwrap();
    if let Some(c) = &actor.compass {
        writeln!(out, "%% intent: {}", c.intent).unwrap();
    }
    writeln!(out, "stateDiagram-v2").unwrap();
    writeln!(out, "    [*] --> {}", actor.initial).unwrap();
    for t in &actor.transitions {
        let label = match &t.guard {
            Some(g) => format!("{} [{}]", t.event, g),
            None => t.event.clone(),
        };
        writeln!(out, "    {} --> {} : {}", t.from_state, t.to_state, label).unwrap();
    }
    writeln!(out).unwrap();
    out.push_str(&actor.rune_source_block("%% "));
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use shared::ir::Transition;

    fn door() -> Actor {
        Actor {
            name: "door".to_string(),
            states: vec!["closed".into(), "open".into()],
            initial: "closed".into(),
            events: vec![
                shared::ir::Event {
                    name: "open".into(),
                },
                shared::ir::Event {
                    name: "close".into(),
                },
            ],
            compass: None,
            narrative: Vec::new(),
            ambient: None,
            guards: Vec::new(),
            gates: Vec::new(),
            effect_decls: Vec::new(),
            source_override: None,
            permits: Vec::new(),
            criteria: Vec::new(),
            rungs: Vec::new(),
            relations: Vec::new(),
            postconditions: Vec::new(),
            conditions: Vec::new(),
            transitions: vec![
                Transition {
                    from_state: "closed".into(),
                    to_state: "open".into(),
                    event: "open".into(),
                    guard: None,
                    invoke: None,
                    effects: Vec::new(),
                    precondition: None,
                },
                Transition {
                    from_state: "open".into(),
                    to_state: "closed".into(),
                    event: "close".into(),
                    guard: None,
                    invoke: None,
                    effects: Vec::new(),
                    precondition: None,
                },
            ],
        }
    }

    #[test]
    fn emits_state_diagram() {
        let s = render(&door());
        assert!(s.contains("stateDiagram-v2"));
        assert!(s.contains("    [*] --> closed"));
        assert!(s.contains("    closed --> open : open"));
    }

    #[test]
    fn round_trips_through_embedded_source() {
        let d = door();
        assert_eq!(shared::ir::reparse_source(&render(&d)).unwrap(), d);
    }
}
