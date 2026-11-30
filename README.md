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
rune scry …       # validate exact Rune source; write canonical .rune.ir
rune weave …      # create or reuse canonical .rune.ir; emit .rune.obj (explicit --profile and --entry)
rune invoke …     # execute the admitted bounded reference semantics
rune engrave …    # produce a target artifact
rune oracle       # print the operational Rune oracle
```

The lifecycle is Scry → Weave → Invoke / Engrave, with canonical `.rune.ir` as
the single branch point:

```text
x.rune ─scry─► x.rune.ir ─weave─► x.rune.obj ─engrave─► native Rune executable
                    │              (default, bytecode)    (Held)
                    └─weave --target <lang> --out-dir D─► projected source ─► that
                                                          language's native toolchain
                                                          (Deferred)
```

The exit is chosen once, and only at `.rune.ir`: `rune engrave` is the
native-binary exit (from source or IR it composes Scry and Weave first, and its
final phase consumes only a self-bound `.rune.obj`), while a language target is
selected at Weave with `--target` and never at Engrave.

Its canonical parent machine is
[`fsm/rune-parent-lifecycle-v6.machine.rune`](fsm/rune-parent-lifecycle-v6.machine.rune)
(v1–v5 are immutable predecessors); it delegates to child machines such as
[`rune-weave-lifecycle-v1`](fsm/rune-weave-lifecycle-v1.machine.rune), which owns
the neutral object and strict phase semantics. The laws are served by
`rune oracle` (Oracle Core v7,
[`fsm/rune-oracle-core-v7.grounding.rune`](fsm/rune-oracle-core-v7.grounding.rune)).
Law L02 separates direction from capability; only L14 states what is available.

Bare `rune` and `rune --help` return the same standard help response. Direct
`scry`, `invoke`, `engrave`, and `smith` entrypoints remain compatibility
and historical provenance surfaces.

`rune weave` and source/IR `rune engrave` require an explicit `--profile` and
`--entry`; neither is ever inferred.

Status uses the closed vocabulary Implemented, Held, and Deferred (Oracle L14):

| Capability | Status |
| --- | --- |
| Scry: `.rune` → `.rune.ir` file custody | Implemented |
| Weave neutral route, BCM4: `.rune.ir` → `.rune.obj` | Implemented |
| BCM4 ObjectInvoke (plus finite-input-v1 and Actor Profile v1) | Implemented |
| Engrave: `.rune.obj` → native executable | Held |
| Weave language projection (`--target`, output directory) | Deferred |
| General object Invoke, VM, backend breadth, release, self-hosting | Deferred |

`rune weave` and source/IR `rune engrave` require an explicit `--profile` and
`--entry`; a target is never inferred, and absent `--target` Weave emits the
neutral `.rune.obj`. While Engrave is Held it refuses with
`MissingObjectEngraveImplementation` and emits no final artifact. Parent
lifecycle v5 designs one target cell (`aarch64-apple-darwin-bcm4-literal-v1`),
but at the branch head a targeted run exits 2 with no artifact and
`src/ocaml/test/run_bcm4_literal_native_v1_tests.sh` fails, so it stays Held
until it reproduces. Language toolchains are outside Rune's proof and, in DEV,
unpinned (L13). Smith projections remain non-canonical until admitted as Weave
targets.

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
