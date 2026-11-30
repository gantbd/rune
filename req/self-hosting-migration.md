# Smith retirement and self-hosting migration

Smith is retired to [`archive/`](../archive/README.md). Language projection becomes a
native Weave output taken from canonical `.rune.ir`; Engrave stays the native-binary
exit. No lifecycle route may call Smith. The goal is a toolchain that Rune can build
with Rune.

## Order

| # | Capability (was Smith) | Native replacement | Notes |
| --- | --- | --- | --- |
| 1 | Language projection plumbing | `rune weave --target rust --out-dir D X.rune.ir`: native emitter, receipt binding source, IR, and target identities (Oracle L13) | **Done** (`rust-machine-v1`, `make test-projection`); machine IR only, enums plus a total `step` |
| 2 | Richer FSM to Rust (what `codegen rust` added: signals, rungs, obligations, refusals; about 1.6k lines) | Extend the Weave `rust` target over `machine` IR | Re-home semantic-parity fixtures from `archive/rust/smith/test/` |
| 3 | Domain artifacts (`domain-rust`, `domain-test-rust`, about 2.4k lines) | Weave `rust` target over `domain` and `domain-test` IR | Re-home the Aegis fixtures and hostile `reject-*` fixtures; restores the CODE/TEST qualification |
| 4 | Other language targets (Erlang, Gleam, Elixir, TypeScript, NIF, Go) | One Weave target each, on demand | Not all need to survive |
| 5 | Presentation projections and roundtrip | Decide per format; `flow_export` already covers flow graphs | Candidates to drop |
| 6 | Actor Profile native equivalence | Re-establish against the native Rust target | Restores the asserted equivalence |
| 7 | `fmt`, LSP | Separate decision | Not on the lifecycle path |

Each step lands with its own `make` target in `self-assess`, an Oracle L14 status change
from Deferred to Implemented, and a v6 FSM edge, in that order of evidence.

## Self-hosting gate

Self-hosting is Deferred in Oracle L14. It needs steps 1 to 3 (a native Rust projection
of Rune's own machine and domain artifacts) before Rune's tools can be generated from
Rune sources.
