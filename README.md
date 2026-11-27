# Rune — the deterministic language and toolchain

Rune is the standalone, non-Turing language and deterministic toolchain. This
repository owns the grammar, typed IR, validation and proof boundary, bounded
reference interpretation, artifact projection, and their qualification
evidence.

Reusable agent knowledge written in Rune is a different product. Subject-matter
groundings, method machines, stakeholder machines, and Dendrite's active corpus
live in the sibling [`runes/`](../runes/) repository. Dendrite consumes Rune's
tools and the Runes corpus independently; Rune does not load or depend on that
corpus.

## Structure

```text
rune/
├── bin/            # canonical and compatibility command entrypoints
├── fsm/            # Rune's own compiler/tool/qualification machines
├── req/            # language, toolchain, and qualification requirements
├── src/ocaml/      # Scry, Invoke, proof tools, and language utilities
├── src/rust/       # Engrave/Smith, Forge, Ley, and shared support
└── artifacts/      # qualified language/toolchain artifacts
```

The nine durable compiler/tool machines are the domain artifact and test pair,
domain semantic artifact and test pair, native Smith admission, Rune authoring,
Rune loader, Smith, and toolchain hardening. Qualification-specific finite-input
machines remain alongside them because they bind the current Boolean rail.

## Canonical interface

```text
rune scry …       # validate and examine an exact Rune
rune invoke …     # execute the admitted bounded reference semantics
rune engrave …    # produce a target artifact
```

Bare `rune` and `rune --help` return the same standard help response. Direct
`scry`, `invoke`, `engrave`, and `smith` entrypoints remain compatibility
and historical provenance surfaces.

`rune invoke` currently supports only the qualified finite-input-v1 semantic
slice. It is total, bounded, explicit-input-only, and effect-free; it is not a
claim of general Rune interpretation.

## Language authority

The executable grammar is implemented by
[`src/ocaml/scry.ml`](src/ocaml/scry.ml). The entry guide is
[`req/language-surface.md`](req/language-surface.md). Historical Pies grammar
and the Runes knowledge corpus are prior art and consumers, not authorities for
Rune acceptance.

Typed [`flow` runes](req/flow-graphs.md) are a domain-neutral graph dialect.
`flow_export` produces Mermaid, PlantUML, RDF/Turtle, and SHACL presentations;
none becomes a second source of truth.

Closed domain artifacts and their CODE/TEST materials are described in
[`req/domain-artifacts.md`](req/domain-artifacts.md). Engrave routes through the
unchanged Smith implementation, so historical Smith names and provenance fields
remain stable.

## Build and qualification

```sh
make build
make self-assess
```

`make self-assess` exercises only Rune-owned language and toolchain fixtures. It
does not scan `../runes`, start Dendrite, or judge the adequacy of agent knowledge.
The exact claims and limits are recorded in
[`req/self-assessment.md`](req/self-assessment.md).
The corpus custody boundary and removed corpus-test residuals are recorded in
[`req/runes-corpus-separation.md`](req/runes-corpus-separation.md).

## History

Rune was distilled from language and tooling work in Pies and the earlier Axon
workspace. [`CONSOLIDATION.md`](CONSOLIDATION.md) is retained as historical
provenance; its former combined `runes/` layout is not the current ownership
boundary.
