# Code-generation semantic compatibility decision

Status: **approved and qualified at the current refusal boundary**.

## Decision

Should Smith immediately refuse an executable target when the authored Rune
contains a semantic obligation that target does not enforce?

Decision: **yes—fail closed at compile/codegen/build before writing
an executable artifact, while preserving current qualified Gleam behavior and
all presentation-target round trips.**

The alternative is to continue emitting a structurally valid but semantically
weaker executable while parity work proceeds. That alternative contradicts the
closed Boolean rail: a successful compile would continue to look stronger than
the artifact actually is.

## Exact current impact

The repository currently contains:

- 29 authored FSM files;
- 7 machines carrying 96 transition preconditions;
- no `workspace.smith` executable order book;
- no checked-in generated Erlang, Gleam, Elixir or TypeScript runtime artifact;
- Forge delegation to `smith build`, which is dormant until an order book is
  supplied; and
- compiler tests plus ad-hoc public `smith compile`/`codegen` calls as the
  observable executable-target consumers.

The canonical J1 machine is now complete for Rust's qualified self-hosting
slice. The read-only compatibility report names:

```text
preserved: structural-transition, invalid-pair-refusal,
           executable-source-ir-provenance,
           emitted-signal-directionality,
           compelled-edge-causality,
           content-free-runtime-observation,
           target-verification-before-emission,
           transition-precondition-evaluation,
           destination-postcondition-evaluation,
           rung-enforcement
unsupported: none for this actor
```

The same report is available without generating code:

```sh
smith compatibility fsm/task-agent-journey.machine.rune \
  --target rust --scry bin/scry
```

It emits versioned JSON, reports presentation targets as the wrong authority
class, and deliberately exits successfully for an incomplete report because it
is inspectable decision evidence; compile, codegen and build consume the same
analyzer as an enforcing gate.

## Approved fail-closed boundary

The accountable human sponsor approved this boundary on 2026-11-19:

1. `smith compile` evaluates the exact typed IR against the selected executable
   target before rendering.
2. Raw executable `smith codegen` refuses because typed IR alone carries no
   independently verifiable Scry/source provenance. Presentation codegen
   remains available. A future signed provenance bundle may reopen the
   executable path without weakening it.
3. `smith build` checks every order's semantic compatibility, renders and
   target-verifies the full set in memory, and stages every candidate beside
   its destination before the first rename. Semantic, verification and staging
   refusals leave no visible or staged candidate bytes. Cross-file crash
   atomicity and rollback after a commit-time filesystem race remain separate
   unqualified capabilities and must not be inferred from this gate.
4. Unsupported output refuses with target, actor, transition or machine scope,
   and the exact unsupported semantic names used by `smith compatibility`.
5. Presentation targets remain governed by their existing lossless-source and
   round-trip contract rather than executable-transition enforcement.
6. Existing Gleam guard/invoke/effect enumeration remains intact. Unsupported
   pre/postcondition, authority, settlement, rung and provenance semantics still
   refuse; Gleam is not reduced to the structural targets.
7. Removing an obligation to obtain output is not an allowed migration. The
   source machine remains authoritative; parity implementation closes refusals
   target by target.

## Migration and rollback

The Rust parity slice is an incompatible generated public-API migration:
caller-selected `step(state, event)` is replaced by evidence-driven `advance`,
the authored signal is returned as output, and each call requires a bounded
observer. Observer panics are contained after result computation and do not
select or rewrite the result. Because there is no checked-in
executable order book or runtime artifact, repository-local blast radius is
limited, but unknown external users may exist. Adoption and production rollout
therefore remain separately human-gated.

Migration guidance is therefore:

- run `smith compatibility` first and retain its JSON with the build evidence;
- pin the previous compiler only as an explicitly unqualified legacy escape
  hatch, never as a green parity result;
- move a target forward by implementing and qualifying the missing semantics,
  not by suppressing the gate; and
- roll back the compiler gate only through another explicit human decision that
  names why weaker executable emission is temporarily acceptable.

Final production use of the J1 supervisor remains a separate named-human
go/no-go even after every compiler target passes.

## Evidence and nonclaims

- `req/codegen-semantic-preservation.md` defines the holofractal preservation
  law.
- `req/codegen-semantic-baseline.md` records the current cross-target matrix.
- commit `5c1f9ec` preserves the historical public-entry structural compile
  characterization from before the gate;
- `src/rust/smith/test/run_executable_target_refusal.sh` qualifies current
  target-specific emission/refusal, raw typed-IR refusal, semantic build
  refusal before partial output and continued presentation projection;
- `src/rust/smith/test/run_rust_semantic_parity.sh` qualifies the Rust
  self-hosting slice, target verification, command RED/USE/golden-signal
  evidence and content-free generated-runtime observation; and
- `smith compatibility` plus the Smith unit suite exercise the shared analyzer.

This approval authorizes the compiler gate and the qualified Rust slice. It
does not prove external-consumer absence, qualify guards, invocation, effects
or authority, establish cross-target parity, or approve production rollout.
Production remains a separate named-human go/no-go.
