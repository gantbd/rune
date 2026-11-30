# Rune language surface

Rune owns its language definition and executable validator. The accepted
syntax and structural rules are implemented in [`scry.ml`](../src/ocaml/scry.ml)
and exercised by its local fixtures and tests. No Pies checkout is required to
author, build, or validate a Rune file. An older actor-form EBNF in Pies is
superseded and is **not** the grammar for this corpus.

Each file contains one S-expression with a literal head. The current top-level
heads recognized by `scry` are `machine`, `state`, `gate`, `realm`, `world`,
`config`, `workspace`, `forge`, `grounding`, `lattice`, `fold`, `flow`,
`domain`, and `domain-test`. A typed
filename such as `name.machine.rune` must agree with its top-level head; a
bare `name.rune` is accepted. `scry` enforces the exact clauses and nested
shapes for each head, including complete Rosetta fields, references, FSM
structure, effect bounds, and reachable states where applicable.

The compiler, tool, and qualification machines in [`../fsm/`](../fsm/)
illustrate the current machine form. The canonical parent lifecycle is
[`rune-parent-lifecycle-v6`](../fsm/rune-parent-lifecycle-v6.machine.rune); child
machines such as [`rune-weave-lifecycle-v1`](../fsm/rune-weave-lifecycle-v1.machine.rune)
own individual phases.
Advisory activity machines such as TDD or STRIDE now live in the sibling
`runes/` repository; see [`runes-corpus-separation.md`](runes-corpus-separation.md). [`flow-graphs.md`](flow-graphs.md) specifies the domain-neutral
flow graph and its Mermaid, PlantUML, and RDF projections.
[`folding.md`](folding.md) specifies `(context TAG …)` and the
`(fold … (rule TAG role …))` table; [`sme-surfaces.md`](sme-surfaces.md)
specifies layered grounding surfaces. Validate a file with:

```sh
bin/rune scry fsm/rune-parent-lifecycle-v6.machine.rune  # writes fsm/rune-parent-lifecycle-v6.machine.rune.ir
bin/rune scry SOURCE.rune -o /path/to/out.rune.ir        # explicit output (must end in .rune.ir)
bin/scry fsm/rune-parent-lifecycle-v6.machine.rune >/dev/null  # compatibility: validate only
```

`rune scry` is the canonical entrypoint. It is file-to-file: the source must end
in `.rune`, and it writes canonical `.rune.ir` (beside the source by default; `-`
is not accepted as a path). `bin/scry` remains as a compatibility command that
validates and writes to stdout. `rune weave`, `rune invoke`, and `rune engrave`
consume Scry's canonical IR and are described in the root
[`README.md`](../README.md).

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
