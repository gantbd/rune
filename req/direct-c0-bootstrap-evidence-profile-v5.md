# DirectC0BootstrapEvidenceProfileV5

Status: **P10 SEQUENCING SUCCESSOR FROZEN / DEV / NONOPENING.** This profile
separates preimplementation schema authority from post-authorship byte identity.
It does not issue schema TEST evidence, author implementation, or permit
candidate/main execution.

## 1. Authority and nonreinterpretation

This successor binds profile V4 commit
`b14660723686d1ff832f5ca50a00b44d937d6d54`, requirement SHA-256
`d0e74d6d569bdacd4595da52d080859992b9ebc76120157a3ecbc6ca6f6cdeae`,
and FSM SHA-256 `6390376e551b135dd86e03eab66de9fa6c0a8a96b477d3c2aff7d46794fef39b`.

No V5, V6, or V7 byte grammar is reinterpreted. V8 is a new authority domain.
The V7 candidate-blind prequalification-run law, four finite phases, mutation
transport/receipt, main 285-pair success order, A/B-before-reveal, six subjects,
266 denials, stage1, acyclic DCPT/DCP/DCC settlement, verdict-inert archive,
three absorbing verdicts, bounds, quarantine, and no retry remain invariant.

Integers are unsigned big-endian. `Bytes(x) = U64(length(x)) || x`.
`Digest32(x)` is SHA-256 of exact complete bytes. Complete-input decoding refuses
wrong magic/version/tag/count/order/digest, duplicate, omission, truncation,
overflow, trailing byte, or unavailable required byte with zero advancement.

## 2. Preimplementation role/schema authority

The preimplementation authority describes required roles and laws, never future
implementation identities:

```text
RoleRow8 = U8(kind) || U32(ordinal) || Bytes(role_name) ||
  U8(binding_class) || U8(cardinality)

RoleRows8 = U32(7) || Bytes(RoleRow8[0]) || ... || Bytes(RoleRow8[6])

DCSCH8 = "DCSCH8" || U16(8) || Digest32(profile_v5) ||
  Digest32(codec_law) || Digest32(test_law) || Digest32(mutation_law) ||
  Digest32(RoleRows8) ||
  Digest32(SHA256(all preceding DCSCH8 bytes))
```

The seven rows are exact, cardinality one, and ordered: `00 implementation-source`,
`01 executable`, `02 invocation`, `03 verifier`, `04 adapter`, `05 fixture`, `06
owner`. Ordinal equals row position. Binding class is `00 immutable-byte-artifact`
for every row: invocation is itself an exact serialized argv/environment artifact.
No row contains an implementation path, size, digest, placeholder, symbolic digest,
wildcard, candidate byte, or implementation-selected default.

```text
DCST8 = "DCST8" || U16(8) || U8(result) || Digest32(DCSCH8) ||
  Digest32(TEST_source) || Digest32(TEST_fsm) || Digest32(TEST_path_proof) ||
  Digest32(independent_review) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCST8 bytes))
```

DCST8 result is `00 schema-TEST-GO`, `01 contradiction`, or `02 unavailable`.
Result 00 proves only that the seven-role schema, codec/profile laws, finite TEST
plan, and mutation law are exact and internally total. It proves no implementation
exists and permits no execution.

The sponsor's existing Option 1 decision authorizes a deterministic, nonexecuting
examiner-authorship permission after exact DCST8 result 00:

```text
DCAU8 = "DCAU8" || U16(8) || U8(scope=00) || Digest32(DCSCH8) ||
  Digest32(DCST8) || Digest32(option1_decision_evidence) ||
  Digest32(SHA256(all preceding DCAU8 bytes))
```

Scope 00 is exactly `nonexecuting-examiner-implementation-authorship`. DCAU8 is a
mechanical consequence of schema TEST GO plus the frozen Option 1 decision evidence;
it introduces no new human gate. It permits authorship only; it does not permit
execution, binding after execution, candidate access, or bootstrap seed authorship.
The later human Mu gate for bootstrap seed source remains outside this profile.

## 3. Post-authorship binding authority

Every authored role becomes one immutable byte artifact before any execution:

```text
DCB8 = "DCB8" || U16(8) || U8(kind) || U32(ordinal) ||
  Digest32(DCSCH8) || Digest32(DCAU8) || Bytes(canonical_locator) ||
  U64(byte_length) || Digest32(artifact_bytes) || U32(mode) ||
  Digest32(SHA256(all preceding DCB8 bytes))

BindingSet8 = U32(7) || Bytes(DCB8[0]) || ... || Bytes(DCB8[6])

DCID8 = "DCID8" || U16(8) || U8(result) || U8(kind) || U32(ordinal) ||
  Digest32(BindingSet8) || Digest32(DCB8) || U64(observed_length_or_zero) ||
  Digest32(observed_bytes_or_Zero32) ||
  Digest32(SHA256(all preceding DCID8 bytes))

IdentityDecisions8 = U32(7) || Bytes(DCID8[0]) || ... || Bytes(DCID8[6])
```

Locator bytes are canonical, nonempty, unique, and contained in the frozen
authorship workspace. Length is exact; digest hashes exact complete content. No
symlink following, ambient lookup, locator alias, duplicate role, duplicate locator,
placeholder, symbolic identity, mutable file, or post-execution replacement is
legal. BindingSet8 is legal only with all seven rows once in schema order.

DCID8 results are `00 observed-equal`, `01 observed-contradiction`, `02
unavailable`. Result 00 requires observed length/digest equal DCB8. Result 01
requires an available unequal observation. Result 02 requires zero length and
Zero32. `identity-bound` requires all seven result 00 before any qualification or
main execution.

## 4. Exact binding failure terminals

```text
DCBF8 = "DCBF8" || U16(8) || U8(disposition) || U8(stage) ||
  U8(kind) || U32(ordinal) || Digest32(DCSCH8) || Digest32(DCAU8) ||
  Digest32(binding_prefix) || Digest32(expected_or_Zero32) ||
  Digest32(actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCBF8 bytes))

DCAP8 = "DCAP8" || U16(8) || U64(sequence) || U8(port) ||
  Digest32(DCSCH8) || Digest32(payload) ||
  Digest32(previous_frame_or_Zero32)

DCAE8 = "DCAE8" || U16(8) || U64(sequence) || U8(event) ||
  Digest32(frame) || Digest32(output_or_Zero32) ||
  Digest32(previous_event_or_Zero32) ||
  Digest32(SHA256(all preceding DCAE8 bytes))

DCAT8 = "DCAT8" || U16(8) || U8(verdict) || U8(stage) ||
  U8(kind) || U32(ordinal) || Digest32(DCSCH8) ||
  Digest32(DCBF8_or_Zero32) || Digest32(last_event) ||
  Digest32(first_expected_or_Zero32) || Digest32(first_actual_or_Zero32)
```

Authority success frames are exact: sequence 0 schema, 1 schema-TEST-GO, 2
implementation-authorship-permitted, 3..9 seven DCB8 rows, 10 BindingSet8,
11..17 seven DCID8 rows,
18 independent review. Each frame/event binds its immediate predecessor; sequence
0 predecessors are Zero32. No implementation artifact is invoked by this plane.

At the first failure, the next frame/event is port/tag `0d binding-HOLD` for an
available duplicate, wrong order/kind/locator/mode/length/digest, or `0e
binding-INFRA` for a missing/unreadable required binding. It carries DCBF8. The
immediately following frame/event is port/tag `0f terminal` carrying DCAT8, then
the authority plane is absorbing. HOLD uses disposition/verdict 01 and copies exact
expected/actual; INFRA uses 02 and actual Zero32. Stage is `00 schema`, `01
schema-test`, `02 authorship`, `03 binding`, `04 identity-observation`, or `05
independent-review`. Kind/ordinal name the first authority row, or `ff/ffffffff`
for a non-row failure. Duplicate never becomes missing; missing never fabricates a
placeholder. Failure order is stage, role order, field order, byte order.

## 5. Independent review and execution gates

```text
DCRV8 = "DCRV8" || U16(8) || U8(result) || Digest32(DCSCH8) ||
  Digest32(DCST8) || Digest32(DCAU8) || Digest32(BindingSet8) ||
  Digest32(IdentityDecisions8) || Digest32(review_authority) ||
  Digest32(first_expected_or_Zero32) || Digest32(first_actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCRV8 bytes))
```

DCRV8 is `00 GO`, `01 HOLD`, or `02 INFRA`. Only GO closes authority sequence 18.
Review proves schema-to-binding conformity and candidate blindness without invoking
an artifact. HOLD/INFRA use the exact DCAP8/DCAE8/DCBF8/DCAT8 terminal law.

After review GO, the V8 qualification runner is the first permitted execution.
Main/candidate execution remains impossible until its finite positive, mutant, and
restoration receipts produce qualified DCQ8. Qualification cannot alter bindings.
Every invocation rehashes BindingSet8 and IdentityDecisions8 first; mismatch HOLDs,
unavailability INFRA-HOLDs, and no invocation occurs.

The V8 qualification/main codecs are normative exact successors: for each V7 codec
`DCQM7, DCQS7, DCQRXP7, DCQRX7, DCQMR7, DCQRT7, DCQR7, DCQ7, DCQH7, DCQU7,
DCXP7, DCX7, DCPT7, DCP7, DCC7, DCO7`, replace only its ASCII magic suffix `7`
with `8`, its `U16(7)` with `U16(8)`, and every
`Digest32(identity_decision_set)` with `Digest32(IdentityDecisions8)`; add
`Digest32(BindingSet8)` immediately after that identity field. No other field,
tag, count, order, stage, exclusion, verdict, or byte changes. This transformation
is the complete V8 equation and produces the correspondingly named codecs.

Main success remains exactly 285 V8 pairs: profile 0, DCQ8 1, public 2, A/B 3,
sealed 4, six subjects 5..10, 266 denials 11..276, six stage1 277..282, DCP8 283,
DCC8 284. DCPT8 covers only 0..282; DCP8 follows its sealed tree; DCC8 hashes only
prior bytes; DCO8 is postterminal and verdict-inert. V5 domain evidence remains
verbatim and is never re-encoded.

## 6. Nonopening law

This design freezes a sequencing law only. It does not issue DCST8, DCAU8, DCB8,
DCRV8, qualification receipts, or implementation authority. No implementation or
candidate source may be inspected/authored/executed from this commit alone. No
tool/compiler/platform change, artifact use, trust attachment, admission,
restoration, promotion, release, production, push, or self-hosting transition is
authorized. Schema TEST GO, mechanically derived nonexecuting authorship permission,
post-authorship binding, independent review GO, and qualification GO are distinct
future gates and cannot be collapsed. Bootstrap seed authorship retains its separate
human-sponsor Mu gate outside this profile.
