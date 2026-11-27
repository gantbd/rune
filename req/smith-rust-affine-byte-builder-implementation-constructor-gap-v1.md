# Smith Rust affine byte-builder implementation constructor gap v1

Status: **DESIGN request only; no executable implementation Rune, constructor
implementation, host seed, Rust, candidate, or bootstrap execution is authorized**.

## 1. Authority and comparison baseline

This request is subordinate to projection design
`6844891b11f9ac5a927b4e97a333bf8714600b3a` (contract SHA-256
`7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5`,
FSM SHA-256
`8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8`),
DESIGN GOs `b8a2c2ccb2257f338eb53a08fc1a0538fcee30ba` and
`0aecb04ebea6d5f177b0be82d639d2783c724f1f`, bounded DEV expectation
`ec3ea380ba4c254990724d015302a41e8eb65e6b`, DEV TEST GO
`389954d2b61696fbc1551237abe2e8f84f39f3ba`, and SmokeV3/charter
`55dc96ea10f4f0021ba375fb4fd05065c51f9354`.

The admitted implementation-language baseline is the tree at `389954d2`:

- `req/language-surface.md` SHA-256
  `597307cce9b2b62aabb051de7f26861023756d90ad50db256a7c8c1ac0f89150`;
- `req/domain-artifacts.md` SHA-256
  `14c8f2fb8d07af8d1969fa4680df41b679336a76ff698e3a59178d9dd42617c7`;
- Scry source SHA-256
  `ebecc28e003c0c9762a09727f042196bc1f01b49ce0c42eaf96239f234c58b8d`;
- shared Actor IR source SHA-256
  `c217a7e925eb7c6a305c57aa2d211cd5be1506375a0e5a709cdc23610128fe15`;
- `domain-rust` parser/renderer SHA-256
  `62decdc15cc127a1bd9c342b75277102ba2887954e81969b90e57c8b8b4492f3`;
- Actor Rust Engrave SHA-256
  `c8c99ab513730a282e53c47187dc02fd7b859f374824720f735dee1e77cf5805`;
- Smith driver SHA-256
  `18e39b6b81cc997c701f10f5b6e45174d2f9fcfe01cf2fe57dd5a218d6105a0e`.

Dirty worktree extensions and the design-only self-hosting fabric at
`b5cb7b348e88089e054301698b7723b472f0c3ca` are not admitted constructors.
They are counterevidence or future precedent only.

## 2. Existing constructors retained exactly

The future implementation Rune should reuse, not duplicate:

- closed `u8`, `u16`, `u32`, `u64`, `bool`, `unit`, named, option, result,
  fixed-byte, and fixed `[u8;N]` types;
- newtypes, records, enums, constants, exact construction, field access,
  equality, Boolean conjunction/disjunction/negation, checked `u64` addition,
  and option/result construction;
- complete-input record/enum/option/result/fixed-byte codec precedent, while
  retaining that current generated integer codecs are little-endian and are
  not the required BBQ/BBA/RAST big-endian codecs;
- exact source/IR/Smith lineage, kind separation, in-memory target preparation,
  target verification before output, relative-path and duplicate-destination
  refusal, staged output, and content-free terminal observation;
- closed Actor states/signals/preconditions/postconditions/rungs only for the
  constructor-gap lifecycle FSM, never as an implementation substitute.

Current ports are host-supplied Rust traits. They are not effect-request values,
do not provide correlated settlement, and cannot make a domain function perform
or safely resume an effect. Current Actor precondition strings are externally
evaluated prose, not executable algorithms. Neither counts as an alternative.

## 3. Result: current constructors do not suffice

The exact algorithm must completely decode BBQ1, recompute framed identities,
scan canonical fabric-v3, derive BBA1, construct the frozen RAST1 algebra,
render LayoutV1, and return exact BBR1/RTR1/target bytes under bounded
all-or-zero custody. The admitted expression vocabulary cannot branch on a
result, bind an intermediate, call another declared function, iterate a bounded
collection, index or slice variable-length bytes, compare ordered integers,
compute SHA-256, construct RAST1, or represent correlated toolchain settlement.

The minimal closed gap is the following seven constructor families. A family is
one jointly versioned Scry syntax, closed typed IR, Invoke meaning, Engrave
support declaration, and independent TEST obligation. Partial admission is
unsupported.

## 4. Minimal missing constructor families

### C1. Total expression composition

Conceptual signatures:

```text
let : A * (A -> B) -> B
if : Bool * A * A -> A
match : ClosedSum<A...> * ExhaustiveArms<A...,B> -> B
call : Fn<A...,B> * A... -> B
```

`match` is exhaustive with no default arm. `call` may target only declared pure
functions in a statically acyclic call graph. Evaluation depth is bounded by an
explicit profile value `D`; every call consumes one remaining depth unit, so
`0 <= depth <= D` and recursion, mutual recursion, callbacks, dynamic dispatch,
closures, exceptions, and ambient lookup remain unrepresentable.

Reuse: existing records, enums, results, construction, and field access remain
the values composed by these forms. Unavoidable: first-failure ordering,
supported-form classification, semantic overflow, exact BBR selection, and
node-specific RAST construction all require data-dependent branching and named
intermediate results. Duplicating every path as a separate generated target is
not an equivalent implementation and would make identity and refusal precedence
noncanonical.

### C2. Checked scalar order and conversion

Conceptual signatures:

```text
checked_sub, checked_mul : U64 * U64 -> Option<U64>
lt, le, gt, ge : U64 * U64 -> Bool
u64_to_u32 : U64 -> Option<U32>
u64_to_index<N> : U64 -> Option<Index<N>>
```

Existing `checked_add` and equality are reused. Every failed arithmetic or
conversion returns the authority-selected typed refusal before later work.
Arithmetic work is one unit per primitive; no host-width cast is admitted.

Unavoidable: request lengths, mode/fault composite validation, cursor bounds,
node counts, capacity checks, overflow classification, work charging, and RAST
indices need order and checked conversion. General signed arithmetic, floating
point, arbitrary precision, implicit coercion, unchecked cast, pointer
arithmetic, and target-sized integers are rejected.

### C3. Statically bounded sequence, stack, arena, and fold

Conceptual signatures:

```text
BoundedSeq<A,N>
empty<N> : BoundedSeq<A,N>
push<N> : BoundedSeq<A,N> * A -> Result<BoundedSeq<A,N>,BoundExceeded>
len<N> : BoundedSeq<A,N> -> U64
get<N> : BoundedSeq<A,N> * Index<N> -> A
fold<N> : BoundedSeq<A,N> * S * (S,A -> S) -> S
```

One value may serve as a scan stack or index-addressed acyclic arena; no second
collection kind is introduced. Capacity `N` is part of the type and source.
`fold` visits authored order exactly once. Its measure is remaining items and
its work equation is
`Wout = Win + sum(i=0..len-1, 1 + Wbody(i))`; `len <= N`. Fold bodies use only
C1/C2 and cannot recurse, break, retry, mutate ambient state, or allocate beyond
their declared bounded result.

Reuse: fixed `[u8;N]` remains for exact fixed bytes. Unavoidable: fabric scanning
requires a bounded stack/state sequence; BBA needs up to three ordered nodes;
RAST needs up to 65,535 ordered nodes and finite statement/argument lists.
General list, set, map, iterator, lazy stream, graph, GC, unbounded vector, and
parallel fold are rejected.

### C4. Bounded bytes, cursor, and exact big-endian codec operations

`Bytes<N>` is exactly `BoundedSeq<u8,N>` from C3, not a second buffer model.
The additional operations are:

```text
cursor<N> : Bytes<N> -> Cursor<N>
remaining<N> : Cursor<N> -> U64
take<N> : Cursor<N> * U64 -> Result<(ByteSpan<N>,Cursor<N>),CodecRefusal>
append_span<N> : Bytes<N> * ByteSpan<M> -> Result<Bytes<N>,BoundExceeded>
decode_u8/u16be/u32be/u64be : Cursor<N> -> Result<(U*,Cursor<N>),CodecRefusal>
encode_u16be/u32be/u64be : U* -> FixedBytes<2|4|8>
```

`take(k)` succeeds only when `pos+k <= len`, yields `pos' = pos+k`, and for
`k>0` strictly decreases remaining bytes. Complete-input success requires
`pos=len`; truncation, trailing bytes, unknown tag, noncanonical length, and
overflow are distinct closed refusals. All encoded integers are fixed-width
big-endian. Bytes are immutable values with a declared capacity; caller-owned
storage or an exact bounded arena is an Engrave implementation choice that may
not alter semantics or expose partial output.

Reuse: fixed bytes, results, and existing complete-input codec discipline.
Unavoidable: BBQ1, BBR1, BBA1, RAST1, framed identities, literal bytes, and
manifests are byte protocols with variable bounded lengths. The current fixed
arrays and little-endian domain codec cannot decode or construct them. General
text I/O, Unicode normalization, paths, streams, files, format strings, raw
target text, and templates are rejected. Exact ASCII identifiers and decimal
access ordinals must be constructed through bounded bytes plus C1-C3, not a
general string facility.

### C5. Exact framed SHA-256 identity

Conceptual signature:

```text
sha256 : Bytes<N> -> Digest32
frame_sha256 : FixedAsciiTag<T> * BoundedSeq<Bytes<_>,P> -> Digest32
```

`frame_sha256` is exactly SHA-256 over `U64be(length)||bytes` for the tag and
each already typed field; it adds no part count, wrapper, normalization, or
implicit field. SHA work is charged as
`ceil((preimage_bytes + 9) / 64)` compression blocks and preimage construction
is charged once through C4. Input and preimage remain within the caller's
declared byte bound and `MaxProjectionWork`.

Reuse: `Digest32` is a fixed-byte newtype and equality is existing. Unavoidable:
FabricId, ScryProofIdentityV1, BuilderSourceSubjectId, BBA/RAST identities, and
artifact identity must be recomputed rather than trusted. Implementing SHA-256
from general bitwise/rotation primitives would add a larger and more dangerous
numeric surface; hash agility, keyed hashes, signatures, randomness, and generic
crypto are rejected.

### C6. Frozen RAST1 data algebra and LayoutV1 Engrave port

The exact admitted data constructors are the projection authority's frozen
`V, LL, FL, VL, PL, AL, NAL, B, T, NT, LT, AT, RT, F, E, P, Let, Lit, Local,
Field, Ret, CW, Prefix, UIndex, QPath, NArg, NCtor`, plus only the already
specified crate-attribute, applied-named-type, slice-type, function, and
expression-statement envelope nodes. Each is a closed variant over C3 node IDs
and C4 atoms. No raw Rust or arbitrary node tag exists.

Conceptual signatures:

```text
rast_node : RastTagV1 * RastAtomV1 * BoundedSeq<RastNodeId,MaxRastNodes>
            -> Result<RastNodeId,RTR1>
rast_finish : RastArena<MaxRastNodes> * BoundedSeq<RastNodeId,6>
              -> Result<RAST1,RTR1>
engrave_layout_v1 : RAST1 -> Result<Bytes<MaxRustSourceBytes>,RTR1>
```

For every node, `nodes' = nodes+1 <= 65535`; depth is
`1+max(child_depth) <= 256`; roots are exactly six; all child IDs precede their
parent or otherwise satisfy the inherited canonical arena order. RAST bytes,
nodes, depth, layout work, and emitted source bytes are charged exactly once.
Engrave accepts only canonical RAST1, returns canonical LayoutV1 bytes, and
performs no effect or promotion.

Reuse: the frozen RAST schemas and LayoutV1 law from the projection authority,
not the current Actor Rust renderer. Unavoidable: current Engrave knows Actor
controllers and domain artifacts only; the public self-projection probe emitted
no builder declarations or `invoke_builder_v1`. A generic backend API, raw AST
escape, `syn`/quote callback, template, macro, helper injection, arbitrary Rust
item, other language target, or renderer inference is rejected.

### C7. Correlated owner-effect request and resumption

Pure Invoke constructs data; it never runs a formatter, compiler, filesystem,
clock, process, or promotion effect. The sole effect boundary is:

```text
EffectRequest<Op,Args,OperationId>
EffectReceipt<Op,OperationId,Result | Refused | OutcomeUnknown>
resume : ProjectionState * EffectReceipt -> Result<ProjectionState,BBE1|RTR1>
```

The closed operation order is provisional capture, rustfmt normalize,
zero-change check, verification capture, rustc verification, manifest seal, and
atomic promotion. Each request consumes the preceding state and exact operation
identity once; mismatched, duplicate, reordered, missing, or unknown receipts
refuse. `OutcomeUnknown` fences without retry. At most three output files are
promoted, and zero are visible before the single promotion receipt. Cleanup and
restoration remain external TEST custody and cannot be represented as success.

Reuse: current Smith's in-memory preparation, target verification, staging,
duplicate-destination refusal, and content-free observation may implement the
owner side only after exact compatibility qualification. Existing port traits
are not reused as semantic authority. Unavoidable: rustfmt, rustc, capture, and
promotion are external effects, while the canonical implementation must retain
their exact order and uncertainty without ambient calls. Generic shell/process,
filesystem API, path construction, network, environment, clock, retry, repair,
transaction framework, or arbitrary effect dispatch is rejected.

## 5. Joined boundedness and halting law

The unchanged capability bounds are:

```text
MaxFabricBytes=1048576 MaxBbqBytes=1049000 MaxBbaBytes=512 MaxBbaNodes=3
MaxN=4 MaxLiteralBytes=4 MaxRastNodes=65535 MaxRastDepth=256
MaxRustSourceBytes=262144 MaxOutputFiles=3 MaxProjectionWork=4194304
```

Every constructor carries its bound in its type or exact profile. All
arithmetic and capacity checks precede construction. The joined measure is the
projection authority's lexicographic tuple over remaining request bytes,
remaining fabric bytes/source nodes, remaining bounded-fold items, remaining
BBA nodes, remaining RAST nodes, remaining layout work, remaining output work,
and remaining closed effect steps. C1 calls decrease static call depth; C3 folds
decrease remaining items; C4 decoding decreases remaining bytes; C6 construction
decreases remaining authorized nodes/layout work; C7 consumes one acyclic effect
step. Refusal is terminal. There is no recursion, runtime loop outside bounded
fold, retry, repair, reclamation, callback, concurrency, or telemetry control.

Projection work is the checked sum of request/fabric scan work, framed hash
preimage and SHA block work, BBA bytes/nodes, RAST bytes/nodes, layout work, and
Rust source bytes. Each contribution is charged once and the sum must be at most
`4194304` before any target emission or effect request.

## 6. Explicitly rejected conveniences and scope

This request does not ask for a general compiler IR, general S-expression AST,
general parser combinators, arbitrary recursion, mutable variables, unbounded
collections, GC, dynamic terms, closures, callbacks, exceptions, traits,
reflection, macros, raw target text, templates, arbitrary Rust AST, generic
backend, native/WASM/Go targets, host-width integers, allocator access, shell,
filesystem, network, environment, clock, random, retry, repair, generalized
transactions, CompilerRune, generalized C0, BSM2, state-fold, or DDC.

A dedicated `decode_fabric_v3` semantic primitive is also rejected: C1-C5 must
express the closed bounded scanner so the canonical implementation Rune, rather
than an opaque host builtin, owns feature classification and refusal precedence.
A dedicated `derive_bba1` primitive is rejected for the same reason. C6 is the
only target-specific constructor family because RAST1/LayoutV1 is already the
frozen target boundary and cannot be reconstructed from Actor or domain
constructors.

## 7. Estimate and critical path

The minimum is **seven constructor families** across four semantic bindings
(Scry syntax/validation, closed IR, Invoke meaning, Engrave support) plus one
independent TEST family each: 28 production bindings and seven independent
constructor-test families before integration. This is a high-effort language
tranche, not a local Smith edit.

Critical path:

```text
C1 + C2 -> C3 -> C4 -> C5 -> canonical fabric scan and BBQ/BBA implementation
                         C3 + C4 -> C6 -> RAST/Layout bytes
C1 + exact result algebra -----------------> C7 -> toolchain/promotion plan
all seven admitted -> separately authorized implementation Rune design
```

C1-C5 and C6 may be designed in parallel only after their shared bounds and
refusal algebra are frozen. C7 can reuse the resulting exact identities but may
not open effects before pure projection is qualified. No constructor work,
bootstrap seed, or implementation may begin from this request alone.
