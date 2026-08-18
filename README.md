# `runes` — The Substrate DSL

The unified home for the substrate DSL, SMEs (Subject Matter Experts), and supporting tooling.

## Structure

```
runes/
├── fsm/            # FSM specifications (moved from axon/fsm/)
├── sme/            # Domain SMEs — tools to build agents (moved from axon/sme/)
├── src/
│   ├── ocaml/      # OCaml validator/prover toolchain (`scry` and siblings)
│   └── rust/       # Rust tool family workspace (`smith`, `forge`, `ley`, ...)
└── README.md       # This file

# Spec files remain in axon/spec/
# Dendrite code remains in dendrite/src/
# Loom tooling moved to forge/ at root
```

## Contents

### FSMs (`fsm/`)
Executable finite state machines in the `.machine.rune` format.

### SMEs (`sme/`)
Subject Matter Experts that provide domain knowledge and guidance for agent operations.

### OCaml toolchain (`src/ocaml/`)
The OCaml validator/prover workspace centered on `scry`, plus related proof tooling and tests.

### Rust tools (`src/rust/`)
The Rust tool family workspace: `smith`, `forge`, `ley`, shared support crates, and terminal helpers.
## Grammar

The DSL syntax is defined in `lang/rune/README.md` in the pies repository.

## Status

- DSL syntax: stable (sexp-based, per ADRs 0042/0043/0044)
- FSM validator: `scry` (OCaml)
- Codegen: `smith` to Rust/Erlang/Gleam/NIF targets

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
