# Compiler Profile v3 affine byte builder — formal/security review v5

Verdict: **DESIGN HOLD / E1–E3 CLOSED / GENERIC AFFINE-TRANSFER FAULT BOUNDARY MISSING**.

## Exact subject

- design successor commit: `2565b32ff3745ff64ef85a890f0ffa52d076badd`;
- contract SHA-256:
  `62a1fa4fbfa7f6df1e6807ad5a94ab08f8ccefe06c7f7b0f501294f4d79772f9`;
- FSM SHA-256:
  `a49184445cee7dd034fc9159e7eb3bcc3d18fa7d2c37f4828e50c035bff8fe10`;
- Scry IR SHA-256:
  `23c84a62731da1457d561506f8a126490ec9adbe50407a6a6065cc0da7f46a46`;
- prior formal/security fault HOLD:
  `5c153e4688eab915676f901713e9265e6c0e08c4` / SHA-256
  `ab4fa6519d2ba17eaf749efe40150d7a9987236cf9690db17277d2798d4cb809`.

No implementation, candidate, expectation corpus, or generated artifact was inspected.

## E1–E3 closure

The successor closes the prior counter/fault and saturation findings:

- `H0`, `Ha`, `Hc`, `He`, `Hw`, `Hp`, `Hf`, and `Hb` totalize ordinary node charge,
  child deltas, empty commit, all-or-zero payload-work charge, payload/prefix commit,
  freeze commit, and dynamic bound refusal;
- byte-work precheck and the complete atomic charge have distinct tags/snapshots; no
  partial `0 < charged < delta` state exists;
- freeze pre-retype and post-logical-commit/pre-handoff have distinct tags; `C_r/F_r`
  are respectively unchanged or incremented, and no pending value becomes visible;
- every uncertain physical region is invalidated and quarantined with no Rune result,
  retry, salvage, reuse, false zero, or recursive evidence repair;
- collection saturation is sticky OR over inherited and builder sources, sets only on
  successful commit to exact `L=N`, survives freeze/already-full refusal, and does not
  set on partial overshoot that commits no full state; and
- the design binds both durable counterexample chains without reusing superseded PASS.

No regression was found in codec, affine ownership, aggregate resource/halting,
privacy, zero semantic trace, MELT separation, v1/v2 restoration, threats, or scope.

## E4 — generic affine transfer/generation validation has no fault disposition

The design states that a builder-typed slot reference, let/branch/fold result, and
builder-only call result transfer the same region index with a fresh owner generation.
The controlling TEST charter requires generation-validation and helper-transfer fault
qualification.

The fourteen-tag schedule covers push/append post-payload successor handoff with
`Hp`, but it has no row for a nonmutating affine validation/transfer whose lawful
current snapshot may be neither `Hp` nor a payload operation. Tag 4 is explicitly a
push/append post-child boundary, and tags 9–10 are explicitly post-`Hp` owner handoff.
Independent TEST therefore cannot derive the disposition of a fault in a slot, let,
branch, fold, or builder-only helper transfer.

A successor must choose one exact law:

- prove these transfers are abstract, infallible, and have no physical/fault-injection
  boundary in the candidate interface; or
- add one or more closed qualification phases that accept the current lawful `H`,
  invalidate every old/pending generation, preserve exactly one-owner/no-value
  semantics, quarantine the region, expose no partial value, fabricate no semantic
  counter, and permit no retry, salvage, or reuse.

This is protected qualification/custody law only and must not introduce a Rune refusal
or semantic trace.

## Gate

Design and corpus GO remain held on E4. A fresh immutable successor and independent
review are required. TEST GO, candidate, implementation, CompilerRune, C0, BSM2,
state-fold, Smith/backend, DDC, admission, release, and production remain closed.

