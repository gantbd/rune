# `runes` — The Substrate DSL

The unified home for the substrate DSL, SMEs (Subject Matter Experts), and supporting tooling.

## Structure

```
runes/
├── fsm/            # FSM specifications (moved from axon/fsm/)
├── sme/            # Domain SMEs — tools to build agents (moved from axon/sme/)
├── req/            # Requirements docs (reqs -> specs -> machines -> tests -> code)
├── src/
│   ├── ocaml/      # OCaml toolchain (`rune scry`, `rune invoke`, and proof siblings)
│   └── rust/       # Rust tool family behind `rune engrave` (`smith`, `forge`, `ley`, ...)
└── README.md       # This file

# Spec files remain in axon/spec/
# The rune MCP server lives in dendrite/ — see "Rune vs. its consumers" below
# Loom tooling moved to forge/ at root
```

## Rune vs. its consumers

Rune is three layered things, kept distinct: **the language** (the
`.rune` DSL itself), **rune's own tooling** operating on that language
(`rune scry`, `rune invoke`, `rune engrave`, with direct compatibility
entrypoints `scry`/`invoke`/`engrave`/`smith`,
`lattice_check`, `ref_resolve`, `rune_loader`), and
**rune's own ecosystem** built on top of both. This repo holds only the
first two — the ecosystem-layer product (the rune MCP server, a
standalone service exposing rune's tooling as a queryable, long-lived
process) lives in its own project, `dendrite/`, not here. It was
prototyped directly in this repo (`src/elixir/`) before that repurposing;
it has since moved out in full, on the same reasoning this section
itself states — even rune's own ecosystem-layer product shouldn't live
bundled inside the language+tooling repo, any more than it should live
bundled inside a consumer's.

`axon`, `dendrite`, `engram`, and `pies` are separate, standalone
projects, each with its own distribution and release lifecycle. They are
*consumers* of rune — loading `.rune` specs, or (axon, engram, pies)
connecting to dendrite's MCP server to query an already-loaded corpus —
never a host for rune's infrastructure. Rune's ecosystem is never
bundled into, or made a build-time/distribution-time part of, any one
consumer's own release. A future "leader" instance of a consumer project
loads dendrite's MCP server the same way any other consumer would, over
the network, as an external dependency — never by containing it. Axon
specifically is confirmed **not** itself an MCP server — it is a
consumer, same as every other project here, not a second home for this
infrastructure.

Stated explicitly because this boundary erodes gradually, one
individually-reasonable-looking decision at a time, if it isn't — the
documented, real precedent for exactly this failure mode in this
workspace is `axon/arch/PRINCIPLES.md`'s own "core holds only the
headless runtime" principle, citing `engram/apps/engram/mix.exs`'s
`earmark` dependency as a manifest leak that eroded a boundary the same
way. That citation is about a boundary *within* one project (core vs.
UI); this one is about the boundary *between* rune and every project
that consumes it — same failure mode, one grain up.

## Contents

### FSMs (`fsm/`)
Executable finite state machines in the `.machine.rune` format.
The shared development activities include TDD, instrumented TDD, BDD,
instrumented BDD, and user-acceptance-driven development (UADD). BDD
discovers an observable behavior through concrete examples; its instrumented
variant also verifies consequential execution pathways. UADD requires the
named user to act as the adversary and then explicitly accept the delivered
version. Every frame has a separate adversarial STRIDE gate for any code
boundary, not just HTTP. Attack routes and supporting instrumentation are
checked as security surfaces; findings blocking the current ask are repaired,
while adjacent discoveries are durably tracked. Network, identity, and data
flows receive complementary architecture grounding. The SME division and
method selection are in
`req/development-method-grounding.md`.

### SMEs (`sme/`)
Subject Matter Experts that provide domain knowledge and guidance for agent operations.
The invocable [`theory` domain](req/theory-grounding.md) helps ground or
challenge ambient SME entries without conflating theoretical warrants with
source search or general rigor review.

### OCaml toolchain (`src/ocaml/`)
The OCaml validator/interpreter/prover workspace. `rune scry` crosses the exact
Scry validation boundary and returns its validation outcome. `rune invoke`
executes the total, bounded finite-input-v1 reference interpreter. This is not
a claim of general Rune interpretation. Direct `scry` and `invoke` commands
remain compatibility surfaces; Scry remains a historical provenance identity.

### Rust tools (`src/rust/`)
The Rust tool family workspace behind canonical `rune engrave`: direct
compatibility entrypoints `engrave` and `smith`, plus `forge`, `ley`, shared
support crates, and terminal helpers. Engrave routes to the unchanged Smith
implementation; historical Smith names and provenance fields remain stable.
## Grammar

Rune's executable grammar and validation rules live here in
[`src/ocaml/scry.ml`](src/ocaml/scry.ml). The local
[`req/language-surface.md`](req/language-surface.md) is the entry-point guide
to its current dialects and typed filename rule. The old grammar under Pies
describes a superseded actor form and is historical material, not a prerequisite
or authority for using Rune.

`make self-assess` runs Rune-owned corpus checks without Pies or Dendrite.
Its exact scope and the semantic questions it cannot decide are in
[`req/self-assessment.md`](req/self-assessment.md).

Typed [`flow` runes](req/flow-graphs.md) provide a domain-neutral graph with
validated endpoints and boundaries. `bin/flow_export` projects that one model
to Mermaid, PlantUML, or RDF/Turtle and emits companion SHACL Core shapes for
the RDF graph; these outputs are not separate sources of truth.

## Status

- DSL syntax: S-expression based; current accepted forms are enforced locally by `scry`
- Canonical front door: `rune scry`, `rune invoke`, and `rune engrave`
- Scry validation returns the test/validation outcome; Invoke is not a test command
- Invoke interpretation is currently limited to the admitted finite-input-v1 slice
- Direct compatibility entrypoints: `scry`, `invoke`, `engrave`, and `smith`
- Artifact projection through `rune engrave`, with unchanged `smith` retained as the
  compatibility entrypoint, to Rust/Erlang/Gleam/NIF targets plus the separately typed
  closed `domain-rust` CODE and material-bound `domain-test-rust` TEST
  materials described in
  [`req/domain-artifacts.md`](req/domain-artifacts.md)

## Vision

A unified, model-agnostic agent system grounded in formal methods and operational rigor.

## Consolidation History

This repository was created by consolidating:
- [axon/fsm/](https://github.com/gantbd/pies/axon/fsm/) — 13 FSMs
- [axon/sme/](https://github.com/gantbd/pies/axon/sme/) — 72 SMEs
- [forge/loom/](https://github.com/gantbd/pies/forge/loom/) — Elixir tooling (moved from pies/tool/loom/)
- `pies/src/ocaml/` — OCaml validator/prover toolchain
- `pies/src/rust/tool/` — Rust CLI tool family

**Note:** Spec files remain in `axon/spec/` (they are used to spec out the axon app itself).
Dendrite code remains in `dendrite/src/` (it is a separate component).

See [CONSOLIDATION.md](./CONSOLIDATION.md) for detailed move history.
