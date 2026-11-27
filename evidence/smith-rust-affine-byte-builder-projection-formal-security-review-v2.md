# Smith Rust affine byte-builder core projection — formal/security review v2

Verdict: **DESIGN HOLD / SUBSET DECISION ACCEPTED / CORE PROJECTION CONTRADICTORY**.

## Exact subject

- reviewed successor: `1038b09e09fccac22f2a09208f0950fb3f0e9877`;
- contract SHA-256:
  `071774b8ebbbac229823d173cf9229c3f13cae80b0222a08ba9f09c0888e5f21`;
- FSM SHA-256:
  `490e0815dcbe278de9b0d982a0afff834d94507c3cd93c1b38a005b69ffe1789`;
- Scry IR SHA-256:
  `43788d33578dd1f736ac1f30f220d2a0d8515483560d6d76707f6695a20bb2a3`;
- prior formal/security HOLD:
  `9b8b0d347aac5fc26b73e0820f249a404a3a9e37` / SHA-256
  `8b1d5f73d3e4ab24a0fa2bb92f139145290134b3e9a1c5b184c387ed682c2001`.

The review accepts the MD decision to make projection v1 a strict core subset. Fault
tag 7, dynamic resource forms, helpers/folds, and broader builder semantics may hard-
refuse with zero target bytes while the complete builder law remains unchanged. This
is not semantic weakening if the supported subset is represented faithfully and no
full-smoke or admission claim is made.

No Rune, Scry, Smith, Rust, TEST, candidate, generated artifact, or restoration byte
was authored, modified, or inspected as candidate material.

## Q1 — controlling overflow smoke changed channels and meaning

`BuilderDevSmokeV2` preserves `overflow-refusal` as semantic `BoundExceeded` with the
exact runtime counters. The successor instead converts `OverflowLiteral` to BBR1
`StaticBoundExceeded`, emits zero Rust, and declares runtime `BoundExceeded`
unreachable.

A projection subset may refuse unsupported forms, but it cannot claim to implement a
controlling positive/refusal smoke row while moving that row from runtime builder
semantics to preprojection refusal. Either overflow remains a supported semantic row
with its exact counter outcome, or it must be removed from the controlling executable
subset by a new candidate-blind smoke authority. The current two authorities cannot
both be true.

## Q2 — freeze copies, pads, and loses canonical bytes

The generated outcome is specified as `Frozen{bytes:[u8;4]}`. Freeze copies the logical
payload from backing into that fixed array and pads the remaining array tail with zero.
This creates a second result buffer, rather than retyping/borrowing the original region,
and the returned array omits the canonical little-endian u32 length prefix required by
the smoke bytes.

This violates the accepted builder law's zero-copy same-region freeze, no-second-buffer
invariant, tail opacity, and exact bounded-byte encoding. Narrow DEV scope does not
permit weakening those invariants.

## Q3 — public counters are not the builder's exact first eight

The accepted deterministic vector is, in order:
`regions_reserved,reserved_bytes,operations_attempted,operations_committed,
payload_byte_work_charged,payload_bytes_committed,freezes_committed,bound_refusals`,
followed separately by collection saturation and zero semantic trace.

The successor instead declares `attempted_nodes,successful_ops,attempted_bytes,
committed_bytes,work,freeze_ops,refusals,semantic_trace_events`, then saturation. These
names and positions change both meaning and order; region/byte reservations disappear,
and semantic trace occupies a counter slot. References to exact `H_empty`, `H_payload`,
and `H_freeze` cannot repair an incompatible public schema.

## Q4 — arbitrary slice backing makes claimed static safety false

`invoke_builder_v1(backing:&mut [u8])` accepts a runtime slice of any length. Source and
BBA proof can establish `N` and indices, but cannot prove the caller supplied at least
`4+N` bytes. The successor removes backing-length/runtime-resource refusal and says
checked-write failure is statically unreachable, while each write still uses a checked
slice operation whose false path is unspecified.

The API must make exact backing capacity structural or define an authorized runtime
outcome with no partial write. It may not erase a reachable dynamic condition, ignore a
failed checked write, panic, or treat target proof as proof of caller memory length.

## Q5 — RAST construction remains partial and ill-typed

The successor improves source/BBA identity but still does not define one complete RAST1:

- the full RAST1 envelope/root list is not constructed;
- required slice, reference, lifetime, array, applied-type, match/arm, Option handling,
  borrow, checked-write result, and complete function-body nodes are not enumerated;
- `BuilderUnitV1` is referenced but never declared;
- `u32_low_byte_v1` is called but never declared or included in crate-root order; and
- the bodies are prose summaries rather than exact typed AST equations.

The frozen renderer cannot make underdetermined or undeclared AST content canonical.
Candidate-blind Rust bytes remain underivable.

## Q6 — unsupported tag-7 source has no authoritative refusal path

BBA1 v2 removes the fault-tag field and its admitted source grammar contains only four
static expression sequences. The successor nevertheless says tag 7 maps to BBR1
`UnsupportedBuilderForm`. It does not define how a tag-7 qualification request is
encoded, bound to a source subject, transported from Scry to Smith, or distinguished
from malformed/unsupported source before BBA exists.

The zero-byte refusal is the correct DEV disposition, but its exact input and first
failure owner must be frozen. Scry refusal, Smith BBR1, and external qualification
evidence are different channels and cannot be selected by inference.

## Residual exactness

The prior BBR1/BBE1 concern is only partially closed. `detail` remains a generic failed
ordinal rather than a closed atom/detail registry, and BBE1 legal tuples do not freeze
the exact observed/limit values or impossible stage/reason combinations. These must be
total before candidate-blind TEST can derive exact bytes, but they need not broaden the
core projection.

## Gate and nonclaims

DESIGN GO and TEST GO remain held. A focused successor may preserve the MD subset,
hard-refuse tag 7 and other unsupported forms, and close Q1–Q6 without reintroducing
dynamic inputs, quarantine, or production-scale campaigns. Fresh independent review is
required before any implementation/candidate gate.

This HOLD authorizes no repair, handwritten Rust, template, raw target text, host
callback, Rune/Scry/Smith weakening, general backend, CompilerRune, C0, BSM2,
state-fold, DDC, admission, release, push, or production. Full builder semantics and
deferred qualification remain durable backlog rather than deleted law.
