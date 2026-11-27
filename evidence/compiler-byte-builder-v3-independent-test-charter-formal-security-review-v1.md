# Compiler byte-builder v3 TEST charter — formal/security review v1

Verdict: **CHARTER HOLD / CANDIDATE AND DESIGN-DEPENDENT CORPUS REMAIN CLOSED**.

## Exact subject and independence

- charter commit: `5d9b590c6c855dab53bf9484a98769b19a3fb2fd`;
- charter `req/compiler-byte-builder-v3-independent-test-charter.md` SHA-256:
  `758c19e00e128239afa04ee110b28a2254b383eed8ebe1f2b023dd05a0b365b7`;
- FSM `fsm/compiler-byte-builder-v3-independent-test.machine.rune` SHA-256:
  `d40b6539bacf676e3bd7d93b273341d1f096dd7d3ea2b153a1e9d02eb7a137aa`;
- Scry IR SHA-256:
  `e201a1e2104438f72f010923e122a4a8253db852a76b40d97a4fa43420e6bb54`.

Independence is materially sound: TEST owns this charter/FSM; runtime design is
separate; formal/security IV&V did not author either; no implementation was inspected;
and design-dependent codecs, bytes, refusals, traces, corpus, and TEST GO remain held.
DEV authoring makes no sponsor receipt or admission claim.

The charter is strong on candidate blindness, affine misuse, exact boundaries and
collisions, codec/zero-copy evidence, faults, mutation, threats/privacy, restoration,
and the separation of qualification faults from Rune outcomes. The following four
contradictions or omissions must close before it can bind a design.

## T1 — generation visibility contradicts the frozen decision

Decision authority `592bb4f331c79567a521ac93206dc69c2dae79d4` requires fixed-width
semantic trace events to record a region-generation digest. The charter instead makes
generation internal/unobservable and requires a mutant that exposes, compares,
hashes, or traces generation to be killed.

TEST cannot silently repair decision authority. The authorities must choose one exact
law before design/corpus freeze:

- recommended security boundary: remove generation from semantic trace in a reviewed
  decision successor and retain generation/freshness only in protected, external,
  nonauthorizing qualification evidence; or
- retain the digest and freeze its deterministic derivation, codec, privacy law,
  replay meaning, and exact expectations in both charter and design.

An internal nondeterministic token cannot enter canonical semantic trace bytes.

## T2 — the halting statement forbids the required owner creation

The abstract action `E(N)` and `builder-empty<N>()` necessarily create the one affine
owner from pre-reserved capacity. Section 8 nevertheless requires that no operation
creates an owner. That makes the first legal trace fail its own halting obligation.

The proof must distinguish one statically authorized owner creation from forbidden
additional creation. Its measure needs a pre-owner phase or remaining-creation
component and must prove that `E` consumes that authority exactly once; every later
operation preserves or consumes the same owner and creates no second owner.

## T3 — distinct builder multiplicity and aggregate resources are unclosed

The public source surface does not yet say whether one invocation may contain more
than one distinct lawful `builder-empty` occurrence. The charter models one `E`, one
region, and `A_builder(N)=4+N`, while its boundary matrix mentions profile maximum
builder concurrency. Duplicate-owner/alias mutants cover copies of one owner, not two
independent lawful owners.

The design and charter must either:

- freeze exactly one builder construction per invocation and reject a second before
  reservation; or
- freeze a static builder-count/concurrency maximum, checked aggregate bytes/slots/
  work/trace equations, reservation and collision order, and zero/one/max/max+1
  distinct-owner cases.

No dynamic or ambient allocation is admissible under either choice.

## T4 — rate and latency cannot be deterministic semantic projections

Section 12 says all observations are bounded deterministic projections of Bool
outcomes, then requires RED rates and operation/reservation/qualification/freeze/
settlement latencies. Rate and elapsed latency depend on clock, scheduler, host load,
and observation window; they cannot be deterministic functions of the Rune outcome.

The charter must type two disjoint planes:

- deterministic bounded semantic counters/traces derived only from Bool execution;
  and
- external MELT/RED/USE/golden-signal rate and latency telemetry that may vary, is
  noncanonical, nonauthorizing, nonsemantic, and never affects result, refusal,
  capacity, retry, or control.

TEST should assert telemetry presence/schema/bounds and semantic noninterference, not
exact deterministic rate or latency bytes.

## Gate and nonclaims

A fresh immutable charter/FSM must bind the chosen T1 authority and close T2–T4.
Design may continue independently in DEV but cannot receive final formal/security GO
or seed exact TEST expectations against this contradictory charter. No candidate,
implementation, CompilerRune, C0, BSM2, Smith, backend, state-fold, admission, release,
or production authority opens from this review.

