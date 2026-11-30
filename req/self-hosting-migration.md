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
| 3 | Domain artifacts (`domain-rust`, `domain-test-rust`, about 2.4k lines) | Weave `rust` target over `domain` and `domain-test` IR | **Done** (OCaml translation: `rust-domain-v1` for types, ports, functions, codecs, bounded collections, `fold`, byte-chunk intrinsics; and `rust-domain-test-v1` for `domain-test` with digest-verified subject). Next: re-home generic acceptance and hostile `reject-*` fixtures; consumer-owned corpora stay in their own repositories and are never vendored here |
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

## Temporary allowances (must be removed)

Lint allowances exist only while the emitters are built out; none may become permanent.

| Allowance | Where | Why it exists | Removal condition |
| --- | --- | --- | --- |
| `#![allow(unused_parens, unused_variables)]` | emitted by `rust-domain-v1` | Expressions are fully parenthesized and unused arguments are emitted as written | Precedence-aware rendering and a policy for unused arguments, then assert `rustc -D warnings` clean with no module-level allowances |

The tests carry no `allow(dead_code)`: harnesses link each generated module as a library crate.

## Lifted code to replace

`src/ocaml/frontdoor/rust_domain_bcm4_runtime.ml` carries Smith's BCM4 result type and
receipt/engrave runtime as verbatim Rust text (dense, one statement per line) so the
byte-chunk intrinsic matches the previously qualified behavior byte for byte. Replace it
with a readable native emitter, or with a runtime that Rune owns and tests directly,
once the BCM4 receipt format is specified independently of that text.
