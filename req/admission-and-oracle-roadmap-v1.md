# Admission and Oracle roadmap, version 1

This note keeps the standing goal and its state in one place, so that work resumes from it after any break. It is a plan and a status, not a profile; the rules it points to live in the files it names.

## The goal

Rune becomes a self-hosting, engravable native language whose source is `.rune` finite state machines. The OCaml toolchain stays the eternal differential oracle and is never retired. Rune is non-Turing, holofractal and monoidal.

The immediate product is a locked room: an agent whose only tool is Rune, with the Oracle as its teacher. Separation of duties holds (the designer is not the builder, the tester, the operator or the observer), and every step is observable.

## The law

By the time Scry admits a `.rune` to `.rune.ir`, there are no downstream surprises on the language side. Scry's admission is complete, exact and deterministic: the first refusal is exact (L10), nothing is written on refusal, and what Scry admits no later phase refuses for a reason of the language. Caps are parameters of a named profile version, never laws. Growth takes a named need, a bound, a profile version and an oracle that can fail; the list of exceptions only shrinks.

## What the Oracle teaches

An agent learns from three sources that agree because they share one source each: the refusal of Scry (rule, subject, facts, text), the topic `machine-data` (the closed teaching table of every named rule) and the topic `authoring` (how to write a machine that Scry admits). The text of a refusal is a pure function of its rule and integer facts, content-free by design.

## State

- Named refusals: every node-grammar refusal of Scry names its rule and subject (281 rules in the table, slices 8 to 15; see `req/machine-compose-v1.md`).
- Not yet named, only shrinking: the transport and limits refusals, the public atom taxonomy, and the world, config and flow dialects. The Stage0 command line belongs to the bootstrap.
- The law as a whole has no test of its own yet (see the next steps).
- Defence in depth that no source reaches: the composition stage paths of Invoke and Engrave, three unreachable branches of Scry, and `edge-input-unlabelled` (Stage0 only).
- The Oracle has the `authoring` chapter for machines, compositions, gates and effects. Chapters for the other dialects, a worked refusal-to-fix walkthrough and a split of the teaching table by family are not written. The table is about 43 KiB against a topic bound of 64 KiB, and a test warns at 48 KiB.
- The locked room: Scry, Weave, Invoke, Engrave, scribe and augur are verbs. Observation exists per phase; per-step RED, USE and golden signals do not. The agent-facing surface is outside this repository and not audited. The inspector-memory and effects decisions are open.
- Self-hosting: not begun beyond the differential oracles and the native engravings that exist.

## Next steps, in order

1. A testing strategy that pays for itself: a coverage law (every rule has a corpus case or sits on a shrinking exception list), one refusal corpus with a single fast runner, mutation only in clones (a lint forbids in-place restore), three tiers (fast, affected, full on a snapshot with `make -k`), and a property test of the law (one edit to a lawful machine is refused with a rule or admitted, and an admitted machine is never refused by Weave for a reason of the language).
2. Name the remaining Scry refusals: limits and transport, atom taxonomy, world, config and flow.
3. Move the remaining language-side checks of Weave into Scry, and give the first refusal one order across phases; add an advisory verb that reports all violations.
4. Oracle chapters for the other dialects, a worked walkthrough, and the split of the table by family.
5. Per-step RED, USE and golden signals, then the inspector and effects decisions.
6. Self-hosting steps that remove a non-Rune dependency from the room.

## Habits learned

- A full self-assess takes about 90 minutes and stops at the first failure: run it on a snapshot copy, with the remaining targets under `make -k`, and never edit a tree while a suite that mutates it runs.
- A mutant must build; an unused variable is an error, so guard a mutation with `&& false` or `ignore`.
- Re-pin the digest of the teaching table in `oracle_core.ml` and in `run_oracle_topic_v1_tests.sh` whenever the table changes.
