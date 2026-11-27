# Smith Rust affine byte-builder core projection v1

Status: **immutable DEV DESIGN authority; independent review, TEST,
implementation, candidate Rust, admission, release, and production remain held**.

## 1. Authorities and exact scope

This successor binds final builder design
`59db276b649d3b4ad797f8b85f6558c92952a599` (contract
`840dc72f41238d3ec9b6f027f3ef7719b6e68e0792214327a36ed7d6f459e409`, FSM
`4c7873dab8617adfcd0de3d7a280319674fcf0c66fa05d97baad01866c4d99be`, Scry
`491c455633e7b351328e93dfbdea54ab5d129dcb9356cb1593ca18a5cea72fff`) and its
DESIGN GOs `dcc56dfe57def73201f8c4fd2b967aa6ab742437` and
`8569ed44867dc94427a3861c37e42c2c6e92336e`; corrected
BuilderDevSmokeV3 and TEST-charter authority
`55dc96ea10f4f0021ba375fb4fd05065c51f9354` (smoke contract
`7bdcedae0ad9f1c7c820e41d5c189f46dba16135a172330e3ee33c9738b0b673`, smoke
FSM `0255b4f5adae7853100f2b09ab417c366b97ece6a32790776fa62075286dfe98`,
expected bytes
`27c0bb8cfa52f37971000a925a0b16820f22793f5df79f715dc901b7b44957b2`, verifier
`681dc6ade6a8c3c1a81a782a4b300bd251e4b46c9df6961b1f6384a85153621f`,
charter `faa68cc84997e36fc6df4c60e35bcca1e9b0ef665400e5d6bc9e465416b6ad54`,
charter FSM
`0f7c28023dc935ee3ebdacb29e1d95996698549a559f22f42f80ab1bebe20107`),
and Rust target `20f615644034c302566cc584856c405401c5da09` (contract
`314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06`, FSM
`2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275`)
with DESIGN GO `b685aeb41d0a69dab7f6adf26a9d205c026e564b`.

It retains original HOLDs `56adafd1bf6fd90b0011d4bd0a218dc209dcb259`
(`f391097cb6519309935709d798cd49e24cefef6368719a523dc1198fe776531b`) and
`9b8b0d347aac5fc26b73e0820f249a404a3a9e37`
(`8b1d5f73d3e4ab24a0fa2bb92f139145290134b3e9a1c5b184c387ed682c2001`);
held predecessor `1038b09e09fccac22f2a09208f0950fb3f0e9877` (contract
`071774b8ebbbac229823d173cf9229c3f13cae80b0222a08ba9f09c0888e5f21`, FSM
`490e0815dcbe278de9b0d982a0afff834d94507c3cd93c1b38a005b69ffe1789`,
Scry `43788d33578dd1f736ac1f30f220d2a0d8515483560d6d76707f6695a20bb2a3`);
and latest HOLDs `3b14324e46130ac32d96af35490199d10ad9d5d3`
(`bbdd2e5f4316fb51c877afb7f3ac9bc9a988f1b20764b3bd053e6600b3d85ceb`)
and `ff941805d9e4b9aa8728e807cb980b30eb7f556a`
(`f451d6cfa1d173c79930131dd32a89d92cb3f5ec0c45a8ad6ce23c1082bc9b2b`).
It additionally binds formal/security HOLD
`cdf45e4db003daab2d55cf27968d9a4c70370c66`
(`fc381b396e16e9538a4d4e7b9057367c6e3c673ed0d43c92a7a5db6986eb015c`)
and independent HOLD `b15cf52d6254c842eda0512d842f0ed6aac7346f`
(`ce09f348f161b7771c7f52ef5956e7420fb87da00011e0b5cf6de7a9565a041d`).
The typing predecessor is `f9ded69831248e4dca0963e4c9416652d1c5f3bc`
(contract `6abf91f760d5bd8dd9f9e88dc07c27588ddfcb9565ce1ddbfca8f3825a3a31a4`,
FSM `75dbfdf0a71d3353fe42bba309e1418ca632adb8f932f1b72fdef801252c9ff6`,
Scry IR `9a1130583f6adfd51b7f23fe88533e37dd9373a3b6f77112a66f4a1c036d47ee`)
with independent DESIGN GO `0691915385e23b82512b304995fa46022bfb1676`
(`7c724e0798708131b3ba1f0bfa4e01cd5794622f70830a9b9e7a2d0ce0cd2f63`)
and formal/security DESIGN GO `c50fdd988d703304acc05a9d30f9e7b15e59f4a6`
(`44ae1248c66f88cdfc5373eb9aadd3ef80bf6f176c7e45926369d09f7455f983`).
Those reviews do not supply the pre-BBA proof identity defined below.

The pre-BBA identity predecessor is
`e5fa8b5dc552128ec507f1635c087ee88e0ca730` (contract
`4e70d422e0a6004e73ad5a049b963984633a1fc67978267e968a7a20b7d703a4`, FSM
`9e371074a623eb10f94d1d6ecf5347781fd1238822115a88546f2b617b87b60c`,
Scry IR `bad90d0e848aa22c3313c89336e35e1bd6fbf6f5cc0b5906b0f7f10e703f1d3e`).
Its independent review `441c4abcc77555f3e149ce5eaee8ed93e4af9030`
(`92d7d5fa0c3fcc2326b78fe09a57d650a6c29a760c3f6e933d798a439c3ed71e`)
and formal/security review `7e66bb2d4a25be767c11ae0c2673cc00dd057c4b`
(`3d2ca2203b3912323467cfa2b9041eeb5a49d66007dc06a13c86aad75226485b`)
are superseded as PASS only by the SmokeV2-row HOLDs
`d7705996849b644d6c737136670f1e65b0c4ac66`
(`d288028e5950261251a5a9f19f25a8148bd7f54de018af9a2a11318af36fc175`)
and `2fea9613f7e5075a2f9b3968de58ba5db80e8ead`
(`e56db0c6ffd079c9443df173c961a4716a4e74612780d63ffdee2c61440f4ab0`).
That predecessor changed only those authority bindings; every projection equation
and semantic law remained unchanged from e5fa.

The corrected-Smoke authority-binding predecessor is
`c91f3b064c355c6935f0698c1afc2baa69bace94` (contract
`28e3970ab300cd201d518db6587250d11fbd889cfff97c9e262730d9757cc4ff`, FSM
`05f9bcf5d4914cd14639ddbde3c4ffb5e676009bc879d7a1503e13487588b7dd`,
Scry IR `74e604583cd52d25b4a4c50d9a8cae3f64ab9e7558bf68ecc360f155ee4cd22f`)
with independent review `3bce04b554e3223a598ba8ad674f5808d784fac7` / review SHA-256
`1959e59846a5abbf892a32989662d8cd08e5f98da29f71f6e27820f7531a4a4f`
and formal/security review `9e87c2b6899587bf26e26faf4c665718d54b527c` / review SHA-256
`2895282a1dc8b0050fd62c1dcc67dc9c5f96268bab4b6de6bd98738f34810bce`.
The independent PASS is superseded by Q9 HOLD
`f0038c4758938f75a88588b7db07cdb57fdb0f70` / review SHA-256
`26e1611f520f2d0e034989a1d75595ae762d399dff298d535f19dd2d3d5a2f67`.
Q9 changes only the exact RAST construction below; the source/BBA identity,
builder semantics, counters, channels, target law, SmokeV3 authority and all other
predecessor laws remain unchanged.

The only positive source forms are empty-freeze, push-freeze,
literal-append-freeze, and literal append whose semantic outcome is
`BoundExceeded`. Protected tags, dynamic resource/input forms, helpers, calls,
folds, branches, aliases, multiple builders, quarantine, and every other form
hard-refuse structurally with zero target bytes/files. Full builder and deferred
production laws are unchanged.

## 2. Codecs and identities

`U16/U32/U64` are unsigned big-endian. `Bytes(x)=U64(|x|)||x`.
`Frame(tag,parts...)=Bytes(ASCII(tag))||parts...`; `Digest32` is 32 raw bytes.
Decoders require complete input and reject trailing bytes.

```text
FabricId=SHA256(Frame("rune-compiler-profile-v3-canonical-fabric-v1",
  Bytes(exact complete canonical fabric-v3)))
ScrySuccessObligationsV1=
  U16(8)||U16(0)||U16(1)||U16(2)||U16(3)||U16(4)||U16(5)||U16(6)||U16(7)
ScryAuthorityV1=SHA256(Frame("rune-compiler-profile-v3-scry-authority-v1",
  Digest32(CompilerProfileV3Id),Digest32(BuilderFsmId),U16(3),U16(1),
  ScrySuccessObligationsV1))
ScryProofIdentityV1=SHA256(Frame(
  "rune-smith-builder-pre-bba-scry-proof-v1",
  Digest32(ScryAuthorityV1),U16(1),U8(00),Digest32(FabricId),
  U32(EntryFunctionId),Bytes(exact complete canonical fabric-v3),
  ScrySuccessObligationsV1))
BuilderSourceSubjectId=SHA256(Frame("rune-smith-builder-source-subject-v2",
  Digest32(FabricId),U32(EntryFunctionId),Digest32(builder-contract-SHA256),
  U8(00),Digest32(ScryProofIdentityV1)))
ProjectionContractId=SHA256(exact contract bytes)
ProjectionFsmId=SHA256(exact governing FSM bytes)
BuilderProjectionDesignId=SHA256(Frame(
  "rune-smith-rust-affine-byte-builder-core-projection-design-v2",
  Digest32(builder-contract-SHA256),Digest32(Rust-target-contract-SHA256),
  Digest32(ProjectionContractId),Digest32(ProjectionFsmId)))
```

Paths, addresses, diagnostics, clocks, locale, environment, and candidate values
are identity noninputs.

`ScryAuthorityV1` is a design authority, not a build or executable identity.
Its profile version is 3 and proof-identity version is 1. Obligation tags are,
in exact numeric order: `0` complete-input/canonical fabric, `1` profile lineage,
`2` capability manifest, `3` entry membership/multiplicity/role/result, `4` closed
type proof, `5` affine ownership, `6` resource/halting, and `7` output/refusal roles.
The existing successful Scry law emits the accepted canonical fabric form without
semantic normalization; therefore its exact pre-BBA typed result bytes in this
identity are the exact complete canonical fabric-v3 bytes already hashed by
`FabricId`. No BBA, subject ID, Smith value, target value, implementation
authorization, candidate, or post-authorization `ScryProofV2Id` is an operand.

## 3. Canonical request and unsupported scan

```text
BBQ1="BBQ1"||U16(1)||U64(total_after_length)||
  Digest32(RustTargetLawDesignId)||mode:u8||fault_tag:u8||
  EntryFunctionId:U32||Bytes(exact canonical fabric-v3)||
  proof_kind:u8||Digest32(ScryProofIdentityV1)
```

Legal mode tuples are `(00,ff)` ordinary projection and `(01,t)` protected-fault
qualification for `t=0..15`. The selector is qualification-only, not a Rune value,
fabric field, semantic input, or artifact identity. Every `(01,t)` returns BBR1
`UnsupportedFaultTag`; tag 7 has detail 7. No BBA/RAST is constructed and zero
target bytes/files are emitted.

The proof disposition is exact and separation-of-duties preserving:

```text
ScryAccepted = proof_kind 00 || Digest32(ScryProofIdentityV1)
ScryRefused  = exact inherited Scry refusal bytes || no BBQ1 || Smith not invoked
```

Only `ScryAccepted` forms BBQ1. No negative-proof sentinel exists. Stale or
duplicate owner use, unconsumed owner, use after move, and double freeze are owned
and refused by upstream Scry before BBQ construction. Projection qualification may
assert the inherited Scry refusal and `SmithInvocations=0`; Smith has no reachable
`AffineUseInvalid` BBR1 row.

Ordinary first-failure order is complete BBQ length, magic, version, declared
length, Rust-target identity, mode tuple, fabric framing and `FabricId`, entry
membership/multiplicity, bound-only role, `(bounded-bytes N)` result, successful
Scry authority/profile/proof versions, exact obligation bytes, recomputed
`ScryProofIdentityV1`, canonical source-order feature scan, successful affine proof,
static bounds, BBA derivation,
trailing bytes. Later checks are unattempted. Smith independently replays resolution,
type and affine proof; it never trusts an assertion.

Dynamic capacity/input/offset/conversion/slice is `UnsupportedDynamicResource`.
Helper, call, fold, branch, alias, second builder, alternate operation, or other form
is `UnsupportedBuilderForm`. Each emits BBR1 and zero BBA/RAST/target bytes.

## 4. Total source to BBA1

```text
EmptyFreeze(N)=(builder-freeze (builder-empty<N>))
PushFreeze(N,V)=(builder-freeze (builder-push (builder-empty<N>) (u8 V)))
AppendLiteralFreeze(N,K,B)=(builder-freeze
  (builder-append (builder-empty<N>) (bounded-bytes-literal<K> B)))
AppendOverflow(N,K,B)=(builder-freeze
  (builder-append (builder-empty<N>) (bounded-bytes-literal<K> B))) where |B|>N
```

`N,K=1..4`, `V=0..255`, `|B|<=K`. Postorder nodes are:

```text
00 Empty           U32(N)
01 PushU8          U32(child)||u8(V)
02 AppendLiteral  U32(child)||U32(K)||Bytes(B) when |B|<=N
03 Freeze          U32(child)
04 AppendOverflow U32(child)||U32(K)||Bytes(B) when |B|>N

BBA1="BBA1"||U16(3)||U64(total_after_length)||Digest32(FabricId)||
  EntryFunctionId||Digest32(BuilderSourceSubjectId)||U32(node_count)||
  Node*||U32(root)
Node=u8(tag)||Bytes(atom)
```

Only `[00,03]`, `[00,01,03]`, `[00,02,03]`, and `[00,04,03]` are legal. In the
last sequence tag 03 is authored and preserves the entry result type
`(bounded-bytes N)`, but tag 04 is the terminal runtime event and tag 03 is
unreached. Tag 04 is supported semantic `BoundExceeded`, never BBR1. Scry derives BBA atomically and
then recomputes fabric, subject, entry, ordinals, types, bounds, atoms, sequence and
root; Smith repeats every check.

## 5. Exact RAST-representable Rust shape

For an admitted BBA let `M=4+N`; let `L=0`, `1`, or `|B|` for successful empty,
push, or append. Exact public declarations are:

```text
pub enum BuilderCountersV1 {
  Values {
    regions_reserved:u64, reserved_bytes:u64,
    operations_attempted:u64, operations_committed:u64,
    payload_byte_work_charged:u64, payload_bytes_committed:u64,
    freezes_committed:u64, bound_refusals:u64,
    collection_saturated:bool, semantic_trace_events:u64
  }
}
pub enum BuilderRefusalV1 { BoundExceeded { observed:u64, limit:u64 } }
pub enum BuilderOutcomeV1<'s> {
  Frozen { bytes:&'s [u8], counters:BuilderCountersV1 },
  Refused { counters:BuilderCountersV1, refusal:BuilderRefusalV1 }
}
pub fn invoke_builder_v1<'s>(backing:&'s mut [u8;M])->BuilderOutcomeV1<'s>
```

There is no other type, function, method, trait, conversion, accessor, callback,
or drop behavior. The one-variant counters enum is the exact existing RAST
named-variant construction shape; it adds no semantic alternative.

Exact array length makes backing capacity structural. Every checked-write index is
a constant proven `<M`; inherited checked-write `None` is unreachable by Rust array
semantics without optimizer reliance. Successful freeze returns only a shared
`&backing[..4+L]` with lifetime `'s`. Rust reborrows the unique mutable array as a
shared prefix slice: while the outcome/shared slice is live the caller cannot use the
original mutable borrow; after that shared borrow ends, caller ownership resumes.
No mutable reference, unused `[4+L,M)` tail, second buffer, clone, allocation,
unsafe code, hidden mutation, or alias is exposed.

Invocation writes zero LE32 during Empty. Successful push/append writes payload once
in ascending order and commits final LE32 last. Returned bytes are exactly
`u32le(L)||payload`. Final observations are:

```text
EmptyFreeze:           (1,4+N,2,2,0,0,1,0,false,0)
PushFreeze:            (1,4+N,3,3,1,1,1,0,N==1,0)
AppendLiteralFreeze d: (1,4+N,3,3,d,d,1,0,d==N,0)
AppendOverflow d:      (1,4+N,2,1,0,0,0,1,false,0)
                       BoundExceeded{observed=d,limit=N}
```

The first eight fields are the canonical counters in canonical order; saturation
and zero semantic trace follow separately. Overflow retains exact semantic Hb.

## 6. Total BBA1 to inherited RAST1

Only RAST1/LayoutV1/toolchain/manifest/promotion from `20f61564` are used. No
renderer, helper, raw text, template, inferred node, or primitive is added.

Let `R(tag,atom,children)=u8(tag)||Bytes(atom)||U64(|children|)||concat(children)`.
Let `V`, `LL`, `FL`, `VL`, `PL`, `AL`, `NAL`, `B`, `T`, `NT`, `LT`, `AT`, `RT`, `F`,
`E`, `P`, `Let`, `Lit`, `Local`, `Field`, `Ret`, `CW`, `Prefix`, `UIndex`, `QPath`,
`NArg`, `NCtor` denote exactly the inherited visibility, lifetime-list,
field-list, variant-list, parameter-list, argument-list, named-argument-list,
block, scalar-type, named-type, lifetime, array-type, reference-type, field, enum, pattern, let,
literal, local, field-expression, return, checked-write, prefix-slice,
u64-to-index, qualified-path, named-argument and named-constructor tags with their
frozen schemas. They are abbreviations for `R`, never new nodes or helpers.

```text
T(n)=R(10,n,[]), where n is exactly bool/u8/u16/u32/u64/i64
NT(n)=R(14,n,[]), where n is an exact admitted named type
CountersType=NT(BuilderCountersV1)
RefusalType=NT(BuilderRefusalV1)
OutcomeType=applied-named-type(BuilderOutcomeV1,[LT(s)])
BackingType=RT(mutable,LT(s),AT(T(u8),Lit(M)))
SharedBytesType=RT(shared,LT(s),slice-type(T(u8)))

Counters(r,b,oa,oc,w,p,f,br,sat)=
  NCtor(QPath(BuilderCountersV1,Values),NAL(
    NArg(regions_reserved,Lit(r)),NArg(reserved_bytes,Lit(b)),
    NArg(operations_attempted,Lit(oa)),NArg(operations_committed,Lit(oc)),
    NArg(payload_byte_work_charged,Lit(w)),NArg(payload_bytes_committed,Lit(p)),
    NArg(freezes_committed,Lit(f)),NArg(bound_refusals,Lit(br)),
    NArg(collection_saturated,Lit(sat)),NArg(semantic_trace_events,Lit(0))))

Frozen(bytes,counters)=NCtor(QPath(BuilderOutcomeV1,Frozen),NAL(
  NArg(bytes,bytes),NArg(counters,counters)))
Refused(counters,refusal)=NCtor(QPath(BuilderOutcomeV1,Refused),NAL(
  NArg(counters,counters),NArg(refusal,refusal)))
Bound(d,N)=NCtor(QPath(BuilderRefusalV1,BoundExceeded),NAL(
  NArg(observed,Lit(d)),NArg(limit,Lit(N))))
AccessName(write,q)=builder_index_||decimal(q)
AccessName(prefix,q)=builder_prefix_||decimal(q)
LetU64(kind,q,x)=Let(AccessName(kind,q),T(u64),Lit(x))
TypedIndex(kind,q)=UIndex(Local(AccessName(kind,q)))
WriteUse(q,i,v)=LetU64(write,q,i),
                expression-statement(CW(Local(backing),TypedIndex(write,q),Lit(v)))
PrefixUse(q,P,counters)=LetU64(prefix,q,P),
  Ret(Frozen(Prefix(Local(backing),TypedIndex(prefix,q)),counters))
```

The comma in `WriteUse` and `PrefixUse` denotes two consecutive block statements,
not a RAST tuple or helper. Each access-use ordinal `q` is zero-based in emitted
statement order within the selected body. Decimal names have no leading zero. The
only parameter/local namespace is `backing` followed by these exact generated names;
all are pairwise distinct, are not Rust keywords, do not use the inherited
`__rune_` injected-name prefix, and cannot be influenced by fabric/source names.
Any collision or alternate spelling is a noncanonical RAST and refuses before target
bytes through inherited RTR1; Smith exposes no derived target bytes. Each `LetU64`
immediately precedes its sole consuming checked-write or prefix return, so every
`to_be_bytes` method receiver is a typed `u64` local. Direct
`UIndex(Lit(x))`, literal suffixes, casts, raw text, templates, and inferred receiver
types are forbidden.

The complete envelope and roots are exactly:

```text
RAST1="RAST1"||U32(1)||U64(6)||
  crate-attribute(no_std)||crate-attribute(forbid_unsafe_code)||
  E(BuilderCountersV1,V(public),LL(),VL(Values(FL(exact ten V(private) fields))))||
  E(BuilderRefusalV1,V(public),LL(),VL(BoundExceeded(FL(observed,limit))))||
  E(BuilderOutcomeV1,V(public),LL(LT(s)),VL(
    Frozen(FL(V(private) bytes:SharedBytesType,V(private) counters:CountersType)),
    Refused(FL(V(private) counters:CountersType,V(private) refusal:RefusalType))))||
  function(invoke_builder_v1,V(public),LL(LT(s)),
    PL(backing:BackingType),OutcomeType,ExactBody)
```

`ExactBody` is one of:

```text
EmptyFreeze:
 B(WriteUse(0,0,0),WriteUse(1,1,0),WriteUse(2,2,0),WriteUse(3,3,0),
   PrefixUse(4,4,Counters(1,4+N,2,2,0,0,1,0,false)))

PushFreeze(V):
 B(WriteUse(0,0,0),WriteUse(1,1,0),WriteUse(2,2,0),WriteUse(3,3,0),
   WriteUse(4,4,V),WriteUse(5,0,1),WriteUse(6,1,0),WriteUse(7,2,0),
   WriteUse(8,3,0),
   PrefixUse(9,5,Counters(1,4+N,3,3,1,1,1,0,N==1)))

AppendLiteralFreeze(BYTES), d=|BYTES|:
 B(WriteUse(0,0,0),WriteUse(1,1,0),WriteUse(2,2,0),WriteUse(3,3,0),
   WriteUse(4+i,4+i,BYTES[i]) for i=0..d-1 in ascending source order,
   WriteUse(4+d+j,j,(d>>(8*j))&255) for j=0..3 in ascending order,
   PrefixUse(8+d,4+d,Counters(1,4+N,3,3,d,d,1,0,d==N)))

AppendOverflow(BYTES), d=|BYTES|, with authored outer Freeze unreached:
 B(WriteUse(0,0,0),WriteUse(1,1,0),WriteUse(2,2,0),WriteUse(3,3,0),
   Ret(Refused(Counters(1,4+N,2,1,0,0,0,1,false),Bound(d,N))))
```

Every `for` above is design-time finite node concatenation, never a RAST/Rust loop.
Every Boolean/counter argument includes the final zero trace literal fixed above.
All field/variant/named-argument order is declaration order. Node ordinals are
preorder over the frozen root and expanded two-statement `WriteUse`/`PrefixUse`
order; all checked-write injected ordinals are recomputed after the inserted lets,
and no predecessor ordinal is retained. These equations determine one complete
RAST1; any other type, lifetime, name, node, byte, order, root, or body is a target
mismatch.

Let `A` be the exact static index/slice-bound use count: Empty `5`, Push `10`,
successful Append `9+d`, and Overflow `4`; hence `A<=13`. Exact body statement
counts are respectively `10`, `20`, `18+2d`, and `9`. Relative to the Q9-held
predecessor, each use replaces one literal child with one local child and adds
exactly one let node plus its scalar-type and literal children: the exact RAST-node
delta is `3*A`, at most `39`. The exact net encoded RAST-byte delta is
`sum(q=0..A-1, |LetU64(kind(q),q,value(q))|+
|Local(AccessName(kind(q),q))|-|Lit(value(q))|)` under `R`; there is no implicit
node or byte. Those nodes and bytes are charged once to RAST-node, RAST-byte, layout,
Rust-source-byte and projection-work accounting. Their let subtree has depth two
below its body statement, `A` is finite before construction, and the unchanged
`MaxRastNodes`, `MaxRastDepth`, `MaxRustSourceBytes`, and `MaxProjectionWork` checks
must all pass before target emission.

Canonical LayoutV1, target refusal registry, provisional capture, rustfmt normalize,
zero-change check, verification capture, compilation, atomic promotion and sorted
three-file manifest are inherited unchanged.

```text
BuilderRustArtifactId=SHA256(Frame("rune-smith-builder-rust-core-artifact-v2",
 Digest32(BuilderProjectionDesignId),Digest32(BuilderSourceSubjectId),
 Digest32(SHA256(BBQ1)),Digest32(SHA256(BBA1)),Digest32(SHA256(RAST1)),
 Bytes(exact complete sorted output manifest bytes)))
```

## 7. Failure channels

BBR1 is deterministic pre-target source/projection refusal. Inherited RTR1 is the
sole deterministic post-RAST target/toolchain refusal. BBE1 is external
qualification evidence only, never Bool/runtime/artifact identity. Every failure
exposes zero promoted target bytes/files.

```text
BBR1="BBR1"||U16(3)||atom:u8||detail:u8||node:U32||
 observed:U64||limit:U64||phase:U32
```

Atoms/phases are `00 RequestInvalid/0`, `01 AuthorityMismatch/1`,
`02 EntryInvalid/2`, `03 UnsupportedBuilderForm/3`,
`04 UnsupportedFaultTag/2`, `05 UnsupportedDynamicResource/3`, and
`06 StaticProjectionBound/4`. `node=ffffffff` means no source node. There is no
BBR affine atom and no BBR restoration atom.

The complete request, authority, and entry tuple table is:

| atom/detail | exact failure | node | observed | limit |
| --- | --- | --- | --- | --- |
| 00/00 | input shorter than the fixed 93-byte zero-fabric envelope | ffffffff | actual input bytes | 93 |
| 00/01 | magic mismatch | ffffffff | first differing byte ordinal | 4 |
| 00/02 | version mismatch | ffffffff | decoded version | 1 |
| 00/03 | declared remaining length mismatch | ffffffff | declared remaining bytes | actual remaining bytes |
| 00/04 | illegal mode/fault tuple | ffffffff | `(mode<<8)|fault` | 010f |
| 00/05 | trailing input | ffffffff | trailing byte count | 0 |
| 00/06 | proof kind is not successful-proof kind 00 | ffffffff | decoded proof kind | 0 |
| 01/00 | RustTargetLawDesignId mismatch | ffffffff | first differing digest-byte ordinal | 32 |
| 01/01 | canonical fabric profile lineage differs from the CompilerProfileV3Id bound by ScryAuthorityV1 | ffffffff | first differing digest-byte ordinal | 32 |
| 01/02 | supplied proof identity differs from recomputed ScryProofIdentityV1 | ffffffff | first differing digest-byte ordinal | 32 |
| 01/03 | recomputed BuilderSourceSubjectId differs while validating derived BBA | ffffffff | first differing digest-byte ordinal | 32 |
| 02/00 | entry ordinal absent | ffffffff | 0 | 1 |
| 02/01 | entry ordinal multiplicity not one | ffffffff | actual match count | 1 |
| 02/02 | invocation role not bound-only | ffffffff | role code ordinary=0, bound-only=1, builder-only=2 | 1 |
| 02/03 | direct result outer value tag not bounded-bytes | ffffffff | canonical value-tag ordinal | 18 |

Equal digests do not fail; digest mismatch ordinals are exactly `0..31`. The
93-byte minimum includes `proof_kind` and a zero-length fabric `Bytes` field;
canonical fabric legality is a later check. Request detail 00/04 admits only
composites `00ff` and `0100..010f`; limit `010f` is a diagnostic ceiling, not an
interval admission rule.

The remaining complete rows are: builder detail `0..6` for helper-call, alias,
fold, branch, multiple builder, alternate operation, and other, with exact source
node, observed=detail, limit=6; fault detail exact tag `0..15`, node ffffffff,
observed=tag, limit=15; dynamic detail `0..4` for capacity, input, offset,
conversion, and slice, with exact source node, observed=detail, limit=4; bound
detail `0..9` for N, K, literal bytes, BBQ bytes, BBA bytes, BBA nodes, RAST nodes,
RAST depth, source bytes, and work, with exact numeric observed and inclusive
configured limit. Bound node is the exact source ordinal only for N/K/literal and
ffffffff otherwise. No other atom/detail/node/observed/limit/phase tuple is legal.
First failure wins.

```text
BBE1="BBE1"||U16(2)||stage:u8||reason:u8||ordinal:U32||
 observed:U64||limit:U64||Digest32(BuilderSourceSubjectId)
```

Stages: `00 store acquisition`, `01 process`, `02 capture I/O`, `03 cleanup`,
`04 restoration custody`, `05 self-check infrastructure`. Reasons:
`00 unavailable`, `01 loss`, `02 timeout`, `03 capacity`, `04 custody-mismatch`.
Legal pairs are `00/{00,03}`, `01/{00,01,02,03}`, `02/{00,01,03}`,
`03/{01,04}`, `04/{00,04}`, `05/{00,01,02,03}`. Ordinal is zero-based attempted
resource/process/capture/row/check. Capacity and timeout carry exact observed/limit;
other reasons carry zero/zero. Impossible tuples fail decode. First stage wins.

## 8. Bounds, halting, restoration and nonclaims

```text
MaxFabricBytes=1048576 MaxBbqBytes=1049000 MaxBbaBytes=512 MaxBbaNodes=3
MaxN=4 MaxLiteralBytes=4 MaxRastNodes=65535 MaxRastDepth=256
MaxRustSourceBytes=262144 MaxOutputFiles=3 MaxProjectionWork=4194304
```

All arithmetic is checked before RAST. Successful append tags 01 and 02 prove
`Lnext<=N`, every payload index `<M`, and prefix `4+Lnext<=M`. Overflow tag 04
instead proves exact checked `Lnext>N`, proves only Empty indices `0..3<M`,
constructs no payload/final-prefix/freeze action, charges no payload-byte work, and
emits exact Hb and `BoundExceeded`. The authored tag-03 freeze remains unreachable.
This intentional overshoot is not StaticProjectionBound; that BBR atom covers only
profile, envelope, AST, and work ceilings. Inherited qualification storage reserves
all-or-zero. The lexicographic measure over remaining request bytes, source nodes,
BBA nodes, RAST nodes, layout work, output work and restoration rows strictly
decreases. There is no recursion, runtime loop, retry, repair or reclamation.

This design requires nonregression of the existing Smith restoration surface
referenced by `req/smith-affine-runtime-projection-reconciliation-v1.md`, but does
not own its row inventory, expected bytes, acquisition, execution, or evidence.
Independent TEST exclusively owns and seals restoration rows and receipts for the
later admission gate. This design does not open a DEV candidate; if a separate
future TEST GO and implementation authorization open one, the 25-row restoration
campaign is not a prerequisite to that DEV opening or evaluation. Missing
restoration authority, custody, or execution prevents admission and is BBE1/HOLD,
never BBR1, baseline update, or permission.

This authorizes no Smith/Rune/Scry/Rust implementation, TEST, candidate, generated
artifact, helper, refactor, backend, CompilerRune, C0, BSM2, state-fold, DDC,
expanded campaign, admission, release, push or production. If inherited RAST cannot
express these exact enums, shared reborrow, prefix slice, constructors or checked
writes, one ANDON replaces authority and emits zero target bytes.
