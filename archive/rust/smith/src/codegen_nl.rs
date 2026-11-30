//! Natural-language codegen — a Montague-lawful projection of a rune (ADR-0183
//! §3). Montague's thesis: natural language is compositional, each structural
//! element mapping to a fixed sentential form. So this is *controlled* English,
//! not free prose: one deterministic sentence per state set, event set, and
//! transition — a lawful projection that carries the same semantics as the Rust
//! one, reversible in principle because the grammar is fixed. The authoritative
//! rune is appended in a `@rune:source` block, so the prose round-trips
//! verifiably today (ADR-0150/0183 §5) while the controlled grammar matures.

use shared::ir::Actor;
use std::collections::BTreeSet;
use std::fmt::Write as _;

/// Join phrases with commas and a closing "and" (Oxford) — the lawful list form.
fn and_list(items: &[String]) -> String {
    match items {
        [] => String::new(),
        [a] => a.clone(),
        [a, b] => format!("{a} and {b}"),
        _ => {
            let (last, rest) = items.split_last().unwrap();
            format!("{}, and {}", rest.join(", "), last)
        }
    }
}

fn capitalize(s: &str) -> String {
    let mut c = s.chars();
    match c.next() {
        Some(f) => f.to_uppercase().collect::<String>() + c.as_str(),
        None => String::new(),
    }
}

pub fn render(actor: &Actor) -> String {
    let mut out = String::new();
    writeln!(
        out,
        "The {} machine — a natural-language projection (Montague-lawful, ADR-0183).\n",
        actor.name
    )
    .unwrap();

    // The compass, as sentences (ADR-0151).
    if let Some(c) = &actor.compass {
        writeln!(out, "Its intent is to {}.", c.intent).unwrap();
        if !c.values.is_empty() {
            writeln!(out, "It is guided by the values {}.", and_list(&c.values)).unwrap();
        }
        if !c.outcomes.is_empty() {
            writeln!(out, "Its desired outcomes are: {}.", and_list(&c.outcomes)).unwrap();
        }
        writeln!(out).unwrap();
    }

    // The narrative residual, as sentences (ADR-0150) — the rest of the rosetta.
    if !actor.narrative.is_empty() {
        for (k, phrases) in &actor.narrative {
            writeln!(out, "{}: {}.", capitalize(k), phrases.join(", ")).unwrap();
        }
        writeln!(out).unwrap();
    }

    // The machine's shape.
    writeln!(out, "The machine begins in the {} state.", actor.initial).unwrap();
    writeln!(
        out,
        "It has {} states: {}.",
        actor.states.len(),
        and_list(&actor.states)
    )
    .unwrap();
    let events: Vec<String> = {
        let set: BTreeSet<&str> = actor.transitions.iter().map(|t| t.event.as_str()).collect();
        set.into_iter().map(String::from).collect()
    };
    writeln!(
        out,
        "It responds to {} events: {}.\n",
        events.len(),
        and_list(&events)
    )
    .unwrap();

    // One lawful sentence per transition.
    for t in &actor.transitions {
        match &t.guard {
            Some(g) => writeln!(
                out,
                "From the {} state, on {}, it moves to the {} state, provided {} holds.",
                t.from_state, t.event, t.to_state, g
            )
            .unwrap(),
            None => writeln!(
                out,
                "From the {} state, on {}, it moves to the {} state.",
                t.from_state, t.event, t.to_state
            )
            .unwrap(),
        }
    }

    // The authoritative source, for the verifiable round-trip (ADR-0183 §5).
    writeln!(
        out,
        "\n---\nSource (authoritative — the rune this prose projects):"
    )
    .unwrap();
    out.push_str(&actor.rune_source_block(""));
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use shared::ir::Transition;

    fn warden() -> Actor {
        Actor {
            name: "warden".to_string(),
            states: vec!["watching".into(), "alarmed".into(), "sealing".into()],
            initial: "watching".into(),
            events: vec![
                shared::ir::Event {
                    name: "alarm".into(),
                },
                shared::ir::Event {
                    name: "seal".into(),
                },
            ],
            compass: Some(shared::ir::Compass {
                intent: "contain a breach".into(),
                values: vec!["safety".into(), "reversibility".into()],
                outcomes: vec!["the door is shut".into()],
            }),
            narrative: vec![("who".into(), vec!["the warden".into()])],
            ambient: None,
            guards: vec!["clear-of-people".into()],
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
                    from_state: "watching".into(),
                    to_state: "alarmed".into(),
                    event: "alarm".into(),
                    guard: None,
                    invoke: None,
                    effects: Vec::new(),
                    precondition: None,
                },
                Transition {
                    from_state: "alarmed".into(),
                    to_state: "sealing".into(),
                    event: "seal".into(),
                    guard: Some("clear-of-people".into()),
                    invoke: None,
                    effects: Vec::new(),
                    precondition: None,
                },
            ],
        }
    }

    #[test]
    fn emits_lawful_sentences() {
        let s = render(&warden());
        assert!(s.contains("Its intent is to contain a breach."));
        assert!(s.contains("It is guided by the values safety and reversibility."));
        assert!(s.contains("The machine begins in the watching state."));
        assert!(s.contains("From the watching state, on alarm, it moves to the alarmed state."));
        assert!(s.contains(
            "From the alarmed state, on seal, it moves to the sealing state, provided clear-of-people holds."
        ));
    }

    #[test]
    fn round_trips_through_embedded_source() {
        let w = warden();
        assert_eq!(shared::ir::reparse_source(&render(&w)).unwrap(), w);
    }
}
