# Smith Rust affine byte-builder implementation constructor-gap independent review v1

Status: **HOLD exact seven-family minimality, sufficiency, and 28+7 estimate;
CONCUR a material constructor gap exists; direct C0 is conditionally useful for
DEV evidence only and does not establish self-hosting**.

## Immutable subject

This independent formal/security review examined constructor-gap inventory
commit `25f727da9de283e336e9f9d43dfba5745c926e85`:

- `req/smith-rust-affine-byte-builder-implementation-constructor-gap-v1.md`,
  SHA-256
  `2c42305b4fe8d7c12a71e7d5abb64e311f3753ccac5621b78925472ef65d094e`;
- `fsm/smith-rust-affine-byte-builder-implementation-constructor-gap-v1.machine.rune`,
  SHA-256
  `6a0ce53e11098c11e829ad22571f8e2fcb1d2fa23a0d138abbd2dce4738195be`;
- reported Scry IR SHA-256
  `8a1725c4...`, with reported path result 7 states, 11 edges, zero
  missing and zero unreachable states.

The review inspected no constructor implementation, seed, or candidate and
authorizes none.

## What is established

The admitted baseline cannot express the implementation algorithm. It lacks
data-dependent composition, checked ordered arithmetic and conversions,
bounded variable collections and byte cursors, framed SHA-256, construction of
the frozen RAST/Layout algebra, and a semantic representation of correlated
external settlement. Existing Actor strings, host ports, workspace ordering,
and the admitted Actor/domain renderers do not substitute for those meanings.

The proposed families are directionally aligned with the missing obligations:

- C2 checked scalar operations are necessary for exact length, bound, overflow,
  cursor, node, and work decisions.
- C4 canonical bounded bytes/cursor/big-endian codecs are necessary because the
  existing fixed arrays and little-endian domain codec cannot implement the
  frozen BBQ/BBA/RAST protocols.
- C5 a closed framed SHA-256 intrinsic is smaller and safer than admitting a
  general bitwise/crypto language and is necessary to recompute, rather than
  trust, the required identities.
- C6 a closed RAST1/LayoutV1 target capability is necessary; neither Actor Rust
  nor domain Rust has the required codomain.
- Some bounded collection/fold capability and some exact effect-settlement
  protocol are necessary unless the implementation boundary is deliberately
  narrowed to pure projection and an already admitted external FSM owns every
  tool/custody step.

The exclusions against recursion, unbounded storage, raw target text,
templates, callbacks, dynamic dispatch, ambient effects, generic backends,
retry, reclamation, and compiler-only escapes are correct and binding.

## Why exact minimality and sufficiency remain HOLD

### G0. C5 contradicts the frozen frame law

The inventory defines `frame_sha256` as SHA-256 over
`U64be(length)||bytes` for the tag **and every typed field**. Projection
authority `6844891b` freezes `Bytes(x)=U64(|x|)||x` and
`Frame(tag,parts...)=Bytes(ASCII(tag))||parts...`: only the tag is
length-framed, while each typed part contributes its already canonical raw
bytes. The proposed primitive would derive different Fabric, proof, subject,
BBA, RAST, and artifact identities. This is a semantic contradiction, not an
implementation detail.

### G1. C1 contains an unproven convenience

`let`, data-dependent branching, and exhaustive closed-sum elimination are
necessary. The request does not prove that a separately authored acyclic
`call` constructor is necessary rather than a source-normalization/inlining
step or one closed monolithic implementation function. Acyclic call is
reasonable for composability, but reasonableness is not minimality. Either
remove it from the claimed minimum or provide an exact bounded implementation
witness showing inlining cannot satisfy source, depth, work, or identity bounds.

The conceptual types `let : A * (A -> B) -> B` and fold body
`(S,A -> S)` also denote function values while closures and dynamic dispatch
are rejected. They must instead be syntax-bound or statically named bodies.
Selected-arm-only evaluation, work, and first-refusal order for `if` and
`match` must be exact; otherwise two total evaluators can disagree.

### G2. C3/C4 storage and ownership do not close the prior quadratic risk

`BoundedSeq.push` returns a new sequence, while RAST may contain 65,535 nodes.
The request does not define whether this is whole-value copying, affine
ownership transfer, or one pre-reserved arena update, nor does it charge peak
live bytes, copies, generations, and failure cleanup. C4 similarly introduces
`ByteSpan<N>` without an exact source-owner/lifetime/aliasing law. Calling bytes
immutable and leaving caller storage or an arena to Engrave makes an
implementation choice capable of changing resource and custody semantics.

`Index<N>` proves only that an index is below capacity, not below the current
sequence length. Therefore `get(...,Index<N>)->A` can address an unoccupied
slot. It needs an occupied-index witness or a closed refusal with exact order
and work. `ByteSpan<N>` must also say whether it borrows or owns bytes and how
cursor advancement, append, aliasing, and owner death affect its validity.

This is material precedent: bounded syntax does not prevent quadratic copying,
hidden allocation, stale views, or partial mutation. Exact affine owner,
capacity, generation, view validity, peak-live, and all-or-zero failure laws
must precede a nonweakening GO.

### G3. The family boundaries are not uniquely minimal

C4 defines `Bytes<N>` as C3 `BoundedSeq<u8,N>` but introduces its own cursor and
span algebra. `u64_to_index<N>` in C2 depends on C3's index type. C6 combines a
data algebra with a target Engrave capability. C7 is a runtime/custody protocol,
not merely an expression constructor. These may be sound package boundaries,
but the number seven is an architectural grouping choice rather than a proved
semantic invariant.

In particular, C7's generic `EffectRequest<Op,...>` surface is broader than the
one projection needs. The inventory must compare it against a closed
projection-specific sum and an explicit finite request/receipt Actor FSM. If
existing Actor supervision plus newly frozen typed receipt signals can own the
seven exact stages, the generic family is removable or must be narrowed. If it
cannot, the missing correlation and once-only proof must be shown exactly.

### G4. C5/C3 type and bound joins are incomplete

`frame_sha256` uses `BoundedSeq<Bytes<_>,P>`, but the heterogeneous field-bound
encoding denoted by `_` is not an admitted exact type. The implementation must
fix the part schema, preimage capacity, construction order, ownership, and peak
storage for every identity. Likewise, exact ASCII identifier and decimal
ordinal production is asserted to be expressible through C1-C4 but is not
demonstrated by a closed typed derivation. In particular, no checked
division/modulo, decimal primitive, or exact bounded digit table is admitted;
decimal ordinals are therefore not currently constructible.

### G5. No implementation witness proves sufficiency

The request asserts that C1-C7 are sufficient, but freezes no candidate-blind
typed implementation skeleton that uses only those families and resolves every
BBQ/BBA/RAST/refusal/effect obligation. Such a skeleton need not be executable
code, but its complete type/effect/resource derivation is required to prove
that no eighth constructor or hidden host escape is needed. Until then the set
is a defensible hypothesis, not a closed minimum.

The joined lexicographic measure also lacks a phase ordinal. Entering BBA,
RAST, layout, or effect processing can initialize a later “remaining”
component, so the tuple is not proved decreasing across phase boundaries. C6
likewise permits child IDs to precede parents “or otherwise satisfy” an unnamed
order. One finite phase order, phase-local measure, canonical arena order, and
exact transition/refusal law are required.

## Estimate assessment

The stated `seven families x four semantic bindings + seven TEST families =
28+7` is a useful inventory count, not an effort estimate.

It treats unlike work as equal: C2 arithmetic, C5 SHA, C6 a complete target
algebra/renderer, and C7 custody settlement have materially different proof,
implementation, and qualification costs. It also omits or conflates grammar and
canonical source codecs, parser changes, typed IR codecs, type/effect/resource
checking, runtime ownership, renderer integration, negative and metamorphic
tests, cross-family integration, bootstrap/fixed-point evidence, restoration,
and custody. Conversely, shared changes may close multiple families once.

The exact claim should therefore be reframed as **at least seven proposed
qualification surfaces with at least 35 owner/test work packets before
integration**, not 35 comparable implementation units and not a schedule.

## Direct DEV-only C0 alternative

A direct C0 generator derived from the frozen RAST and bounded DEV expectation
authority can be useful, but it changes the claim.

### Claim forfeited

It does not provide:

- an executable canonical Smith implementation Rune;
- Rune -> Scry -> Smith semantic lineage for the implementation;
- proof that the complete implementation is expressible in the admitted Rune
  language;
- stage-1 self-reprojection from that canonical Rune;
- a compiler fixed point or self-hosting claim; or
- any restoration, admission, release, or production authority.

If it is derived only from six expectation rows, it proves only those rows and
may specialize to them. It cannot be described as the general builder
projection unless an independent, complete bounded input-domain law and hard
refusal complement are frozen before the generator is authored.

### Evidence and trust required

Before a direct DEV C0 may run, freeze:

1. its exact nonauthorizing DEV objective and bounded input domain;
2. complete generator source, language, compiler/runtime, transitive
   dependencies, platform, environment, command, read/write/effect allowlists,
   resource bounds, channels, and identities;
3. the exact RAST/Layout and expectation authorities, independently derived
   from design and never from candidate output; only their identities may be
   bound for lineage—the generator must have no read path to golden bytes,
   oracle code, expected manifests, or held-out cases;
4. a total mapping for every admitted DEV input plus zero-byte hard refusal for
   everything else, preventing fixture-only dispatch or hidden raw Rust;
5. one bounded execution/attempt, no network, clock, randomness, ambient
   search, repair, retry, or post-generation patch;
6. exact output bytes, rustfmt fixed point, rustc result, SmokeV3/DEV rows,
   targeted mutants, MELT/RED/USE counters, and complete custody evidence;
7. quarantine and capability revocation for C0 and all provisional outputs; and
8. a nonpromotion law: the artifact is DEV evidence/counterevidence only and
   cannot satisfy canonical implementation, restoration, or admission gates.

### Critical-path effect

This route advances the walking skeleton by testing the frozen Rust shape,
shared-prefix behavior, counters/refusals, renderer/toolchain compatibility,
and bounded DEV end-to-end invocation. It can expose whether the downstream
projection and test assumptions are viable before the language tranche is
paid.

It does **not** close the self-hosting dependency. The constructor/implementation
Rune path remains necessary, and the DEV C0 artifact must later be replaced by
an artifact projected from canonical executable source. Final admission is not
weakened only if that replacement and every restoration/admission gate remain
mandatory and no C0 evidence is silently promoted or reused as semantic
authority.

## Verdict and recommendation

**HOLD** the inventory's exact claims that seven families are necessary and
sufficient and that 28+7 is a delivery estimate. Preserve it as a strong design
hypothesis. A successor should:

- remove or prove C1 `call` necessity;
- restore the exact frozen Frame law;
- make `if`/`match`/fold bodies first-order and exact;
- close affine storage/span/resource law for C3/C4;
- close occupied indexing and decimal construction;
- narrow or prove C7 against an explicit finite Actor receipt alternative;
- make framed-hash field types exact;
- freeze a phase-total halting measure and one RAST arena order;
- supply a complete typed/effect/resource implementation witness; and
- report qualification surfaces separately from effort.

For sponsor choice, conditionally recommend the direct C0 route **only as a
DEV feasibility experiment** if rapid walking-skeleton evidence is worth the
known rework. It advances downstream evidence but not self-hosting. It must not
be presented as the earlier one-generation canonical-Rune bootstrap, because
the defining canonical source and fixed-point claim are precisely what it
forgoes.

## Nonclaims

This review authorizes no constructor, Rune/Scry/Invoke/Engrave/Smith change,
seed, generator, implementation Rune, Rust, candidate, expectation repair,
restoration, admission, release, production, push, backend, VM, CompilerRune,
BSM2, or DDC.
