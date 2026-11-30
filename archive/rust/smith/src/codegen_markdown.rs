//! Markdown codegen — a human-readable projection of a rune (ADR-0183): the
//! full rosetta (compass + narrative), the states/events, a transition table,
//! and the authoritative rune embedded in a fenced `@rune:source` block so the
//! doc round-trips (ADR-0150/0183 §5). A presentation target: the only loss is
//! formatting; the embedded source carries the semantics intact.

use shared::ir::Actor;
use std::collections::BTreeSet;
use std::fmt::Write as _;

pub fn render(actor: &Actor) -> String {
    let mut out = String::new();
    writeln!(out, "# {}\n", actor.name).unwrap();
    writeln!(
        out,
        "> _Projected by smith from `{}.rune`. The rune is authoritative; this is a presentation (ADR-0183)._\n",
        actor.name
    )
    .unwrap();

    // The compass (intent/values/outcomes) — ADR-0151.
    if let Some(c) = &actor.compass {
        writeln!(out, "## Compass\n").unwrap();
        writeln!(out, "- **Intent:** {}", c.intent).unwrap();
        if !c.values.is_empty() {
            writeln!(out, "- **Values:** {}", c.values.join("; ")).unwrap();
        }
        if !c.outcomes.is_empty() {
            writeln!(out, "- **Outcomes:** {}", c.outcomes.join("; ")).unwrap();
        }
        writeln!(out).unwrap();
    }

    // The narrative residual (who/what/when/where/why/how/extent/examples) —
    // ADR-0150; the rest of the rosetta.
    if !actor.narrative.is_empty() {
        writeln!(out, "## Rosetta\n").unwrap();
        for (k, phrases) in &actor.narrative {
            writeln!(out, "- **{}:** {}", k, phrases.join("; ")).unwrap();
        }
        writeln!(out).unwrap();
    }

    writeln!(out, "## States\n").unwrap();
    let states = actor
        .states
        .iter()
        .map(|s| {
            if *s == actor.initial {
                format!("`{s}` _(initial)_")
            } else {
                format!("`{s}`")
            }
        })
        .collect::<Vec<_>>()
        .join(", ");
    writeln!(out, "{states}\n").unwrap();

    let events: BTreeSet<&str> = actor.transitions.iter().map(|t| t.event.as_str()).collect();
    writeln!(out, "## Events\n").unwrap();
    writeln!(
        out,
        "{}\n",
        events
            .iter()
            .map(|e| format!("`{e}`"))
            .collect::<Vec<_>>()
            .join(", ")
    )
    .unwrap();

    writeln!(out, "## Transitions\n").unwrap();
    writeln!(out, "| from | event | to | guard |").unwrap();
    writeln!(out, "|------|-------|----|-------|").unwrap();
    for t in &actor.transitions {
        let guard = t.guard.as_deref().unwrap_or("—");
        writeln!(
            out,
            "| `{}` | `{}` | `{}` | {} |",
            t.from_state, t.event, t.to_state, guard
        )
        .unwrap();
    }
    writeln!(out).unwrap();

    // The proven policy (ADR-0202): the effect-lattice permits, the gate-criteria
    // DNF with per-clause rungs, the per-state rung, and the declared relations.
    // smith *consumes* what scry proved — it does not ignore it.
    if !actor.permits.is_empty()
        || !actor.criteria.is_empty()
        || !actor.rungs.is_empty()
        || !actor.relations.is_empty()
    {
        writeln!(out, "## Policy\n").unwrap();
        if !actor.permits.is_empty() {
            writeln!(
                out,
                "- **Permits (effect lattice):** {}",
                actor.permits.join("; ")
            )
            .unwrap();
        }
        for (state, rung) in &actor.rungs {
            writeln!(out, "- **Rung** `{state}`: {rung}").unwrap();
        }
        for r in &actor.relations {
            writeln!(
                out,
                "- **Relation** `{}`: walks {} ({})",
                r.name,
                r.walks.join(", "),
                r.bound
            )
            .unwrap();
        }
        for gc in &actor.criteria {
            let dnf = gc
                .clauses
                .iter()
                .map(|cl| {
                    let lits = cl
                        .literals
                        .iter()
                        .map(|l| {
                            let body = if l.args.is_empty() {
                                l.pred.clone()
                            } else {
                                format!("{} {}", l.pred, l.args.join(" "))
                            };
                            if l.negated {
                                format!("¬({body})")
                            } else {
                                format!("({body})")
                            }
                        })
                        .collect::<Vec<_>>()
                        .join(" ∧ ");
                    format!("[{}] {}", cl.tier, lits)
                })
                .collect::<Vec<_>>()
                .join("  ∨  ");
            writeln!(out, "- **Gate** `{}`: {}", gc.gate, dnf).unwrap();
        }
        writeln!(out).unwrap();
    }

    // The authoritative source, fenced for round-trip (ADR-0183 §5).
    writeln!(out, "## Source\n").unwrap();
    writeln!(out, "```rune").unwrap();
    out.push_str(&actor.rune_source_block(""));
    writeln!(out, "```").unwrap();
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
            compass: Some(shared::ir::Compass {
                intent: "let people through, safely".into(),
                values: vec!["safety".into()],
                outcomes: vec!["passage".into()],
            }),
            narrative: vec![("who".into(), vec!["the gatekeeper".into()])],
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
    fn emits_rosetta_and_table() {
        let s = render(&door());
        assert!(s.contains("# door"));
        assert!(s.contains("- **Intent:** let people through, safely"));
        assert!(s.contains("- **who:** the gatekeeper"));
        assert!(s.contains("| `closed` | `open` | `open` | — |"));
        assert!(s.contains("`closed` _(initial)_"));
    }

    #[test]
    fn round_trips_through_embedded_source() {
        let d = door();
        let back = shared::ir::reparse_source(&render(&d)).unwrap();
        assert_eq!(back, d);
    }
}
