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
├── src/rust/       # shared: native evaluator bootstrap and bounded codecs
└── archive/        # retired components (Smith, Forge, Ley, Term, Author); see archive/README.md
```

The nine durable compiler/tool machines are the domain artifact and test pair,
domain semantic artifact and test pair, native Smith admission, Rune authoring,
Rune loader, Smith, and toolchain hardening (the Smith machines are historical;
Smith itself is retired to `archive/`). Qualification-specific finite-input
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
                    │              (default, bytecode)    (literal cell Implemented)
                    └─weave --target rust --out-dir D─► Rust module + receipt
                       (Implemented for machine and domain IR; other languages Deferred)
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

Bare `rune` and `rune --help` return the same standard help response. The direct
`invoke` entrypoint remains a compatibility surface. `bin/scry`, Smith, and the
direct `engrave` entrypoint are retired; `scry.exe` is a private kernel behind `rune scry`.

Status uses the closed vocabulary Implemented, Held, and Deferred (Oracle L14):

| Capability | Status |
| --- | --- |
| Scry: `.rune` → `.rune.ir` file custody | Implemented |
| Weave neutral route, BCM4: `.rune.ir` → `.rune.obj` | Implemented |
| Weave `--target rust` over machine IR: Rust module + receipt (`rust-machine-v1`) | Implemented |
| Weave `--target rust` over domain IR, slices 1a-1b: types, constants, ports, functions, methods, bounded collections, fold, codecs (`rust-domain-v1`) | Implemented |
| Weave `--target rust` over `domain-test` IR: digest-verified subject plus its cases as Rust tests (`rust-domain-test-v1`) | Implemented |
| Invoke: finite-input-v1, Actor Profile v1, BCM4 over a `.rune.obj` | Implemented |
| Engrave: LiteralStatic BCM4 `.rune.obj` → arm64 executable (`--target aarch64-apple-darwin-bcm4-literal-v1`) | Implemented |
| Weave `machine-kernel-v1` and `domain-native-v1`; Invoke of the former; Engrave of each to a signed arm64 executable | Implemented |
| Scry data forms: typed components, `(next …)`, `(on-value …)`, `(atom …)`, input symbol (`make test-data-forms`, `make test-scry-limits`) | Implemented |
| Weave `--profile machine-data-v1` (bounded data machines, atoms resolved against the lowering catalogue, self-describing object with a sealed certificate) | Implemented |
| Invoke of a `machine-data-v1` object, by the profile in the object's own header (`rune invoke OBJ --state N --instance HEX …`) | Implemented |
| Engrave of a `machine-data-v1` object without atoms, to `aarch64-apple-darwin-machine-data-v1`, equal to Invoke on every request tested | Implemented |
| Engrave of a `machine-data-v1` object with an atom | Held: no aarch64 lowering has a receipt yet |
| Engrave: every other target or object, and untargeted Engrave | Held |
| Weave other language targets | Deferred |
| General Invoke, VM, backend breadth, release | Deferred |
| Self-hosting: Rune-written compiler components regenerating the toolchain | Deferred (see [`req/self-hosting-path-v1.md`](req/self-hosting-path-v1.md)) |

`rune weave` without `--target` requires an explicit `--profile` and `--entry` and
emits the neutral `.rune.obj`. With `--target rust` the target names its own closed
profile and Weave needs `--out-dir` instead; it writes `<machine>.rs` and
`<machine>.projection.receipt` (binding target, exact IR, and output hashes) and
compiles under `rustc -D warnings`. `rune engrave` requires an exact `--target`;
nothing is ever inferred.

Engrave is Implemented for the cells in the table above. The BCM4 cell, `--target aarch64-apple-darwin-bcm4-literal-v1` on a
LiteralStatic BCM4 object, which emits an exact 33025-byte arm64 Mach-O with
evidence (`make test-lifecycle`). Everywhere else Engrave is Held: untargeted Engrave
refuses `MissingObjectEngraveImplementation` after the intermediates settle, and a
ResourceDynamic object or another target refuses by the frozen child order, all with
no final artifact. In DEV the Rust H4 evaluator's family pin was recomputed from the
OCaml-instantiated object and awaits its author's confirmation. Language toolchains
are outside Rune's proof and, in DEV, unpinned (L13). Smith is retired; further
language targets will be native Weave outputs
([`req/self-hosting-migration.md`](req/self-hosting-migration.md)).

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
[`req/domain-artifacts.md`](req/domain-artifacts.md). Their Smith-based
CODE/TEST projection is retired to `archive/` and pending a native Weave
replacement; Scry still validates the `domain` and `domain-test` forms.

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
