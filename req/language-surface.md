# Rune language surface

Rune owns its language definition and executable validator. The accepted
syntax and structural rules are implemented in [`scry.ml`](../src/ocaml/scry.ml)
and exercised by its local fixtures and tests. No Pies checkout is required to
author, build, or validate a Rune file. An older actor-form EBNF in Pies is
superseded and is **not** the grammar for this corpus.

Each file contains one S-expression with a literal head. The current top-level
heads recognized by `scry` are `machine`, `state`, `gate`, `realm`, `world`,
`config`, `workspace`, `forge`, `grounding`, `lattice`, `fold`, `flow`, and
`domain`, and `domain-test`. A typed
filename such as `name.machine.rune` must agree with its top-level head; a
bare `name.rune` is accepted. `scry` enforces the exact clauses and nested
shapes for each head, including complete Rosetta fields, references, FSM
structure, effect bounds, and reachable states where applicable.

The shared activity machines in [`../fsm/`](../fsm/) illustrate the current
machine form. [`flow-graphs.md`](flow-graphs.md) specifies the domain-neutral
flow graph and its Mermaid, PlantUML, and RDF projections.
[`folding.md`](folding.md) specifies `(context TAG …)` and the
`(fold … (rule TAG role …))` table; [`sme-surfaces.md`](sme-surfaces.md)
specifies layered grounding surfaces. Validate a file with:

```sh
bin/scry fsm/instrumented-tdd.machine.rune >/dev/null
```

`scry` is deliberately a single-file structural validator. Cross-file
context/role integrity is checked by `bin/corpus_check` and the standalone
`fold_check`; selected graph gates are checked by `bin/machine_path_check`;
namespace-qualified references are handled by `ref_resolve`
and `rune_loader`. See [`self-assessment.md`](self-assessment.md) for the
Rune-only corpus check.

`domain` CODE and material-bound `domain-test` TEST are separate closed
non-Turing executable artifact kinds. Their exact version-one schema, codec,
effect-request-data, explicit-result-resumption, total-decision, bounded-fold, material-separation,
instrumentation, and assurance boundary is specified in
[`domain-artifacts.md`](domain-artifacts.md).

There is not yet a complete, separately maintained EBNF projection of every
current dialect. That documentation gap must not be filled by treating the
superseded Pies EBNF as current; `scry` and its tests are the executable
authority until a generated or reconciled grammar is provided here.
