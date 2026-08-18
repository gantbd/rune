# Project Space Consolidation

This document tracks the consolidation of axon, dendrite, engram, pies, and runes into a unified substrate.

## Consolidation Status

### ✅ Completed Moves

| Source | Destination | Files Moved |
|--------|-------------|-------------|
| `axon/fsm/` | `runes/fsm/` | 13 FSM definitions |
| `axon/sme/` | `runes/sme/` | 72 SME definitions |
| `pies/tool/loom/lib/` | `forge/loom/` | Elixir tooling |
| `pies/src/ocaml/` | `runes/src/ocaml/` | OCaml validator/prover toolchain |
| `pies/src/rust/tool/` | `runes/src/rust/` | Rust CLI tool family |

### ❌ Reverted Moves (Specs Stay in axon/)

The following moves were **reverted** per user specification:
- `axon/spec/` → `runes/spec/` — **REVERTED**: Specs must remain in `axon/spec/` as they are used to spec out the axon app itself
- `dendrite/src/` → `runes/lib/dendrite/` — **REVERTED**: Dendrite code must remain in `dendrite/src/`

### Remaining Work

- Update references to old locations
- Set up deprecation warnings for old paths
- Add migration guides

## Files Moved (Corrected)

### FSMs (13 files)
```
runes/fsm/
├── cia-triad.machine.rune
├── convergence.machine.rune
├── ensemble-generator.machine.rune
├── enumeration.machine.rune
├── gap-analysis.machine.rune
├── mitre-attack.machine.rune
├── pdca.machine.rune
├── sdca.machine.rune
├── stakeholder-cube.machine.rune
├── stakeholder.machine.rune
├── stride.machine.rune
├── swot.machine.rune
└── threat-model.machine.rune
```

### SMEs (72 files)
```
runes/sme/
├── agent-systems.sme.rune
├── agentic.sme.rune
├── convergence.sme.rune
├── delivery.sme.rune
├── design.sme.rune
├── distributed-systems.sme.rune
├── distribution-*.sme.rune (5 variants)
├── domain-driven-design.sme.rune
├── domain-expert.sme.rune
├── engineer.sme.rune
├── engineering*.sme.rune (2 variants)
├── enrollment.sme.rune
├── ensemble.sme.rune
├── enumeration.sme.rune
├── epistemology.sme.rune
├── examples.sme.rune
├── extent.sme.rune
├── folding.sme.rune
├── formal-methods.sme.rune
├── gap-analysis.sme.rune
├── how.sme.rune
├── insight.sme.rune
├── instrumentation.sme.rune
├── intent.sme.rune
├── journalism.sme.rune
├── maintainability.sme.rune
├── observability.sme.rune
├── operations.sme.rune
├── operator.sme.rune
├── orchestration.sme.rune
├── outcomes.sme.rune
├── packaging.sme.rune
├── performance.sme.rune
├── planning.sme.rune
├── prototyping.sme.rune
├── quality+delivery.sme.rune
├── reflection.sme.rune
├── rigorous.sme.rune
├── rosetta-facets.sme.rune
├── rust-engineering.sme.rune
├── science-and-engineering.sme.rune
├── security*.sme.rune (4 variants)
├── software-engineering.sme.rune
├── specifier.sme.rune
├── sre.sme.rune
├── strategy.sme.rune
├── tension-resolution.sme.rune
├── tester.sme.rune
├── testing.sme.rune
├── trust-and-security.sme.rune
└── ui*.sme.rune (8 variants)
```

## Tooling Moves

### Loom (Elixir Tooling)
Moved from `pies/tool/loom/lib/` → `forge/loom/`

### Toolchain
Moved from `pies/src/ocaml/` → `runes/src/ocaml/`

Moved from `pies/src/rust/tool/` → `runes/src/rust/`

## Project Structure (Final)

```
runes/
├── fsm/            # FSM specifications (moved from axon/fsm/)
├── sme/            # Domain SMEs — tools to build agents (moved from axon/sme/)
├── src/
│   ├── ocaml/      # OCaml validator/prover toolchain
│   └── rust/       # Rust tool family workspace
└── README.md

forge/
├── loom/           # Elixir tooling for running runic FSMs (moved from pies/tool/loom/)
└── ...             # Future shared tooling outside the compiler family

axon/
├── fsm/            # Original FSMs now in runes/fsm/
├── sme/            # Original SMEs now in runes/sme/
├── spec/           # High-level FSM specs — STAYS HERE (used to spec axon app)
└── ARCHIVED.md     # Redirects to runes/

dendrite/
├── src/            # Dendrite source — STAYS HERE (separate ACP bridge)
└── ARCHIVED.md     # Redirects to forge/loom/
```

## Next Steps

1. Update documentation references to reflect correct structure
2. Create deprecation warnings for old paths (axon/spec/, dendrite/src/)
3. Add migration guides
4. Set up continuous integration checks
