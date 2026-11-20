# Rune toolchain hardening roadmap

Status: **presentation and backlog projection of the canonical
[`fsm/toolchain-hardening.machine.rune`](../fsm/toolchain-hardening.machine.rune);
not on the current Smith-admission critical path**.

## Doctrine: FSM first

Every material toolchain change begins with the smallest honest Rune machine
that states its invariants, trust boundary, refusal states, evidence, owner and
human gates. Scry must validate the exact machine before implementation begins.
Tests, instrumentation, threat models, build provenance and code project from
that admitted machine; they may strengthen its target-specific safety but may
not delete, reinterpret or bypass its law.

Discovery remains legitimate. New evidence may return the machine for
accountable revision, but implementation convenience may not silently revise
it. Each completed tranche records lessons that should be monadically folded
into the governing machine and this roadmap without weakening or diverting the
current intent.

The `.machine.rune` source is authoritative. This document may summarize and
sequence work, but it cannot add, delete or reinterpret a machine obligation.

## Current posture

The bounded native transition candidate is materially hardened for an
experiment: semantic parity, zero-output refusal, exact lineage, same-host
reproducibility, trust-policy validity, revocation, durable publication and a
local transparency chain are qualified. This does not make the whole toolchain
hermetic, self-hosted or production-hardened.

The current trusted computing base still includes Git and its object database,
OCaml/Dune plus `parsexp` and `sexplib0`, Rust/Cargo and cached dependencies,
the Apple compiler/linker/SDK/ABI/loader, `/usr/bin/ssh-keygen`, the host kernel
and CPU, and several shell/subprocess boundaries. The local transparency head
is not publicly witnessed, and the independently derived verifier is in the
same repository rather than organizationally independent.

Self-hosting is a sovereignty mechanism, not proof of trust. A Rune-hosted
compiler should retain the OCaml and Rust implementations as diverse oracles
until diverse double-compilation and exact semantic qualification establish
correspondence. Rune should gain only total, bounded structural operations and
explicit owner effects needed for compilation; unrestricted recursion or
ambient I/O must not be introduced merely for convenience.

## Planned work graph

1. **`rune-fsm-first-doctrine` — P10.** Make FSM-first execution and
   learning-fold behavior executable across the toolchain. Acceptance requires
   a Scry-valid governing machine, explicit Gray/reframe transitions, named
   evidence owners and a separate human release gate.
2. **`rune-toolchain-tcb-threat-model` — P9, depends on 1.** Inventory the
   complete transitive TCB and SBOM; map assets, authority, data flows and
   STRIDE/LangSec/supply-chain/compiler-trust threats; name every retained
   dependency and nonclaim.
3. **`rune-adversarial-language-binary-harness` — P9, depends on 2.** Build a
   persistent mutation, property, differential, metamorphic, fuzz, resource,
   sanitizer/Miri and fault-injection program for Rune source, Scry IR, Smith
   projections, native objects, bundles, continuation records and telemetry.
   Every attack records route, protected effect and reproducible disposition.
4. **`rune-reference-interpreter` — P9, depends on 2.** Implement a total,
   fuel- and resource-bounded interpreter over exact Scry typed IR. It owns no
   ambient effect and serves as the differential semantic oracle for Smith
   targets: interpreted and compiled state, signal, obligation and refusal
   outcomes must agree over the qualified corpus.
5. **`rune-hermetic-diverse-reproducibility` — P8, depends on 2.** Move from
   same-host reproducibility toward enumerated/hermetic inputs, isolated
   ephemeral builders, cache-poisoning resistance, independent cross-host
   rebuilds and signed builder-controlled provenance.
6. **`rune-self-hosted-bootstrap-ddc` — P8, depends on 3, 4 and 5.** Define the
   minimal audited Stage 0; implement a total Rune-hosted compiler slice;
   perform self-regeneration and diverse double-compilation; compare exact
   outputs and refuse any unexplained divergence.
7. **`rune-independent-transparency-ivv` — P7, depends on 5.** Add an
   externally witnessed transparency checkpoint, protected key management,
   independent rebuild/verification and organizational IV&V without allowing
   those controls to impersonate the accountable human rollout decision.

Production admission remains a distinct sponsor decision after the relevant
machine, adversarial evidence, residual risks, rollback and operational owner
are reviewable.

## Attack coverage contract

The hardening campaign should cover, at minimum:

- parser ambiguity, malformed and deeply nested input, Unicode confusion,
  duplicate fields, oversized input and resource exhaustion;
- obligation deletion, regrouping, refusal laundering, invoked-child and
  effect-settlement corruption, and cross-target semantic divergence;
- malicious or replaced compilers, linkers, dependencies and caches;
- path traversal, symlink/TOCTOU swaps, partial writes, overwrite, rollback,
  replay and concurrent publication;
- key theft, expiry, revocation, policy substitution, namespace confusion and
  downgrade;
- malformed objects, state explosion, interruption, crash recovery and hostile
  owner responses; and
- forged, suppressed, controlling or content-leaking events, logs, metrics and
  traces.

“Every attack” is operationalized as coverage, not rhetoric: each applicable
case binds an asset, actor, entry point, claimed authority, crossing, control,
attempt, independently observed protected effect, result and durable finding.

## Captured dogfood learning

Pantheon's Chronos search-to-create interaction can absorb an immediately
following `n` into the search query before the return transition visibly
settles. The unsubmitted six-task draft was discarded at revision 85 and no
owner mutation occurred. This is useful behavior-facade evidence: modal exit
should acknowledge settled routing before accepting a command meant for the
parent surface. It is not part of the current Smith-admission critical path.
