# Closed domain artifacts

Status: **Scry validation is current. The Smith-based `domain-rust` rail is retired to
`archive/`; its native Weave replacement (`rune weave --target rust`, `rust-domain-v1`)
implements slices 1a and 1b: types, constants, ports as request enums, bounded
sequences, sets and maps, functions and methods over the expression vocabulary
including `fold`, and canonical codecs, qualified by `make test-projection`. The
byte-chunk intrinsic belongs to the neutral route (BCM4 Weave, Invoke, Engrave) and
the Rust projection refuses it.
The `domain-test` projection (`rust-domain-test-v1`) locates the bound subject beside the
test, refuses a stale digest, and emits one Rust file holding the subject and its
cases, qualified by the same suite. The broader generic acceptance corpus is not yet
re-qualified. Component runtime admission remains separate**.

## Boundary

A `*.domain.rune` is a distinct executable artifact kind for bounded component
data and pure domain operations. It is not an FSM, presentation, template, Rust
fragment, service runtime, adapter implementation, or authority grant. Scry
accepts one closed versioned form and emits the same validated value as typed
IR. Smith accepts that IR only for the `domain-rust` material and binds the
canonical source, exact typed IR, and running Smith binary into the generated
module.

The admitted version-one algebra contains:

- `newtype`, `fixed-bytes`, `record`, `enum`, and bounded constants;
- primitive `u8`, `u16`, `u32`, `u64`, `bool`, `unit`, named, option, result,
  and bounded-array type expressions;
- typed effect-request data whose external performance remains outside the rail, followed by explicit result or `OutcomeUnknown` resumption;
- total, nonrecursive pure functions and associated methods over a closed
  expression vocabulary;
- canonical codecs with explicit public encode/decode names; and
- `workspace.smith` materialization of multiple independently validated domain
  runes through exact relative destinations.

The expression vocabulary is construction, field access, closed enum variants,
equality, Boolean conjunction/disjunction/negation, checked addition, option,
and result construction. Unknown expressions refuse. There are no loops,
recursion, dynamic dispatch, reflection, macro input, raw target text,
templates, unsafe code, build scripts, allocation without an authored bound,
or ambient filesystem, process, clock, randomness, network, credential, or
authority access.

## Canonical codec law

Integers use fixed-width little-endian bytes. Booleans use exactly `0` or `1`.
Records concatenate fields in authored order. Enums use an authored-order
zero-based `u16` discriminant followed by the selected payload. Options and
results use closed one-byte tags. Fixed bytes have exact length. Decoding must
consume the complete input and distinguishes `Truncated`, `Trailing`, and
`InvalidTag`. Generated encoders receive a caller-owned bounded slice and never
allocate an output buffer.

Independent fixtures, rather than the generated encoder, state exact expected
request and reply bytes. Truncated, trailing, and invalid-tag mutants are
exercised through the public generated functions.

## Kind and effect separation

An order containing `domain-rust` may contain no TEST, presentation, or FSM
material; an order containing `domain-test-rust` may contain no CODE,
presentation, or FSM material.
The complete order book is validated and all candidates are privately rendered
and compiled before the first destination staging effect. Existing duplicate,
normal-relative-path, staging, and complete-set commit checks remain in force.
Raw typed IR is not an executable provenance source; public compilation begins
from the authoritative Rune file and exact Scry result.

Ports lower only to closed request-data enums. A generated domain function
cannot invoke a trait, select an adapter, obtain a credential, read ambient
time, retry, or perform I/O. Component hosts perform concrete effects outside
the rail and return an explicit typed result or `OutcomeUnknown` to a later,
operation-correlated deterministic resumption transition.

## Instrumentation acceptance

The existing Smith observation boundary is mandatory for qualification of a
domain projection. One terminal content-free record binds operation and target,
source/IR/Smith lineage, RED request/error/duration, USE candidate bytes/count,
output count/resource errors/saturation, and golden-signal traffic/error/latency/
saturation. Telemetry is nonauthoritative and cannot select compilation or
convert a refusal into success.

The focused generic acceptance fixture proves one successful exact-lineage
record with candidate and output count one. Refusal fixtures prove zero stdout;
they do not claim that a log proves absence of filesystem or owner effects.

## Threat and privacy assurance

| Model | Threat | Required evidence |
| --- | --- | --- |
| STRIDE/Spoofing | Another artifact kind or stale compiler impersonates domain authority. | Typed filename/head match, domain-only material, exact source/IR/compiler lineage. |
| STRIDE/Tampering | A field, tag, method, codec, destination, or lineage byte changes silently. | Closed parsing, duplicate/ref checks, independent bytes, target compilation, duplicate destination refusal. |
| STRIDE/Repudiation | Partial output or unsupported semantics is called complete. | Typed refusal, zero stdout, complete-set validation and staging before commit, terminal RED error. |
| STRIDE/Information disclosure | Source, values, credentials, or paths leak through metrics. | Existing bounded content-free Smith observation schema; no business values or source text. |
| STRIDE/Denial of service | Unbounded types, recursion, loops, allocation, or output growth. | Closed non-Turing grammar, numeric bounds, finite declarations, caller-owned codec buffers. |
| STRIDE/Elevation | Generated code performs effects or accepts an uncorrelated result. | Request data only, operation-correlated explicit resumption, no effect traits or implementation synthesis, unsafe forbidden, no host escape. |
| LINDDUN/Linkability and Identifiability | Compiler telemetry turns domain identifiers into metric dimensions. | No declaration, value, path, or identity labels; only bounded lineage in event evidence. |
| LINDDUN/Non-repudiation | Immutable lineage is misrepresented as human or owner admission. | Explicit nonclaim: compiler lineage proves bytes, not design truth, authority, acceptance, or rollout. |
| LINDDUN/Detectability and Disclosure | Output or diagnostic presence reveals protected domain content. | Content-free observations and closed error categories; component owners separately classify generated public API exposure. |
| LINDDUN/Unawareness and Non-compliance | A component consumes generated code without reviewing purpose, retention, or policy. | Separate component TEST/CODE Runes, privacy review, human gate, and runtime admission remain mandatory. |

## External acceptance corpora

Rune qualifies the domain rail with generic fixtures that it owns. A consuming
component's own acceptance corpus, manifest, and business semantics belong in that
component's repository and are exercised there with Rune's tools; they are never
vendored here. Generic fixtures cover the shapes such corpora need (protocol
algebra, wire codecs, owner functions and associated methods, and a typed
effect-request boundary), and generic compiler expressiveness is the only claim.
Passing them does **not** prove any component's business semantics, authorize a
write to any component, qualify a component runtime, settle an owner effect, or
authorize deployment.

Native AOT remains outside this capability and retains its separate experiment
and human-admission gates.
