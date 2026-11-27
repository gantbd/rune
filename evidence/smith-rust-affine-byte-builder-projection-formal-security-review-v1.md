# Smith Rust affine byte-builder projection — formal/security review v1

Verdict: **DESIGN HOLD / TEST, IMPLEMENTATION, AND CANDIDATE CLOSED**.

## Exact subject

- design commit: `d2bba1f0cfb882d054890312abd058df5fc64c89`;
- contract `req/smith-rust-affine-byte-builder-projection-v1.md` SHA-256:
  `ed13ae13e8bf67f8081d3728b77a9d54745c995b00e9a397cb2bf42d60b73915`;
- FSM `fsm/smith-rust-affine-byte-builder-projection-v1.machine.rune` SHA-256:
  `dc4727f773cb53b39956e8d214b8cd39256f62430bed750a43af9114f024a2a2`;
- independently reproduced Scry IR SHA-256:
  `5b942741d6a7c067d37c34683ff41c7d7eedae5fa0777e7a43913375223163f0`.

The review binds the accepted builder design, DEV smoke, Rust target authority, Smith
projection ANDON, and DEV boundary concurrence named by the subject. No Rune, Scry,
Smith, Rust, TEST, candidate, generated artifact, or restoration byte was authored or
modified by this review.

## Positive findings

The proposed scope is appropriately narrow. It preserves one borrowed region, affine
non-Copy/non-Clone ownership, checked bounds, payload-before-prefix ordering,
all-or-zero work charge, sticky exact-full saturation, zero-copy freeze, zero builder
semantic trace, and qualification-only tag-7 behavior. It forbids unsafe, allocation,
callbacks, raw target text, ambient effects, hidden buffers, reclamation, general
mutation, and unsupported Compiler Profile v3 expansion. The stated resource maxima,
finite backward-reference graph, lexicographic projection measure, three-file artifact
boundary, and 25-row Smith restoration obligation are directionally correct.

Five exact gaps prevent those intentions from defining one derivable projection.

## P1 — source-to-BBA1 authority and transport are incomplete

The contract states that Scry first proves a complete `fabric-v3` and may then provide
BBA1, but does not define:

- the exact `fabric_id` preimage/equation;
- how `entry_function_id` is proven present, selected, and bound to the admitted source
  function and invocation marker;
- the exact source-expression-to-node derivation and source-node identity relation;
- the top-level Scry output envelope, framing, channel, command, and provenance that
  distinguish BBA1 from the existing Actor IR; or
- Smith dispatch and hard refusal when a Compiler Profile v3 source is valid but not in
  the smoke slice.

Current Smith's ordinary Rust path accepts `shared::ir::Actor`; the design cannot rely
on an unversioned or inferred replacement. Without these bindings, the same source can
be associated with different entry/BBA bytes, or unsupported v3 input can fall through
the Actor path and emit target bytes. This is source authority, not an implementation
detail.

## P2 — BBA1-to-RAST1 construction is not total

The contract describes semantic effects and says each BBA1 node maps to one closed Rust
AST sequence, but it never enumerates the exact RAST1 nodes, fields, order, identifiers,
type/lifetime applications, statements, expressions, match arms, checked-slice forms,
or whole-module construction. Section 5 is behavioral prose, not an AST equation.

Consequently two generators can satisfy the prose while producing different valid Rust
bytes. The frozen Rust renderer/layout cannot restore determinism before it receives
one exact AST. Candidate-blind TEST cannot derive goldens or distinguish a faithful
lowering from a convenient handwritten one until the complete BBA1-to-RAST1 mapping is
closed.

## P3 — projection refusal bytes and stage order are not total

BBR1 fixes a 28-byte outer shape and atom names, but `detail` is only described as a
zero-based field or subcheck ordinal. There is no closed numeric registry of legal
atom/detail/observed/limit combinations. The exact first-failure order and values are
also missing for AST construction, render, rustfmt normalize/check/capture, typecheck,
restoration, manifest construction, reservation, promotion, and cleanup failures.

The text says parse, render, format, typecheck, restoration, or manifest failure emits
one BBR1, but does not distinguish deterministic projection refusal from unavailable or
failed host qualification infrastructure. Independent encoders can therefore emit
different bytes or translate an external infrastructure failure into a Boolean
projection result. Every legal BBR1 row and impossible combination must be frozen,
with host evidence remaining outside semantic/runtime channels.

## P4 — runtime resource-failure channel is contradictory

The generated public runtime refusal enum is exactly
`BoundExceeded|BackingLengthInvalid|InputLengthInvalid`. Later, the runtime refinement
states that checked u32 arithmetic, u32-to-usize conversion, or checked-slice failure
before mutation is `ResourceBoundExceeded`. That atom exists only in the projection
BBR1 registry, which a generated semantic invocation cannot emit.

The design must prove such failures unreachable under the admitted target/profile or
add one exact runtime outcome already authorized by the builder law. It may not borrow
a projection refusal at runtime, silently map the fault to another enum, panic, or
classify a post-proof contradiction as normal Bool behavior.

## P5 — tag-7 no-reuse quarantine is not enforced or exactly delegated

`BuilderOutcomeV1` may privately contain the quarantined `&mut [u8]`, but the backing is
caller-owned. Dropping the opaque outcome ends the borrow and permits the caller to
reuse the backing. The statement that a qualification harness retains the outcome until
process end is an external custody rule, not enforced by the listed public API, and no
exact harness/custodian authority, lifecycle, terminal evidence, or failure disposition
is bound.

For DEV tag-7 fidelity, either the generated interface must make run-lifetime nonreuse
structural, or an exact candidate-blind qualification harness must own and retain the
backing/outcome and prove no subsequent access. Quarantine count one may be recorded
only after that retention succeeds; drop, panic, evidence failure, or early harness
termination cannot be reported as successful quarantine.

## Gate and nonclaims

DESIGN GO remains held on P1–P5. A content-addressed successor and fresh independent
review are required before projection TEST authority can receive GO. Implementation and
candidate work remain human-gated and closed.

This HOLD does not require production-scale campaigns or widen the DEV smoke. It does
not authorize repairs, handwritten Rust, raw target templates, host callbacks, Rune/
Scry/Smith weakening, general backend work, CompilerRune, C0, BSM2, state-fold, DDC,
admission, release, push, or production. The existing builder design, smoke bytes, Rust
target law, Smith projections, and restoration baselines remain unchanged.
