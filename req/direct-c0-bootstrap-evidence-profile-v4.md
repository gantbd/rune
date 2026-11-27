# DirectC0BootstrapEvidenceProfileV4

Status: **P10 BOOLEAN PROFILE SUCCESSOR FROZEN / DEV / NONOPENING.** This closes
only V6 identity reachability and qualification recursion/totality. It authorizes
no examiner implementation, candidate/source, tool, platform, admission, or phase
transition.

## 1. Authority, inheritance, and version boundary

This successor binds profile V3 commit
`6613f79b20781b8da71eb9813e6996245b61f760`, requirement SHA-256
`cca6bd59f70deedb3d91b6c89393f21a49d9ddadb292e16e41ef1db9c2bc3e75`,
FSM SHA-256 `7b1d3649bd3af12a78b7db84d74ffbdb89e9168006322dcea5606e543b003120`;
TEST V6 commit `e15ba06a1260b67df99a4822197627d3c20df8ec`; Oracle HOLD
`4c90929c`; and custody HOLD `2afc5bab`.

V5 domain codecs and the V6 successful ordering, acyclic settlement, postterminal
archive, candidate blindness, A/B-before-reveal, six subjects, 266 operations,
62/194 sparse tags, Cargo/build/stage1 custody, bounds, first difference, three
absorbing verdicts, quarantine, and no retry remain law. No V5 or V6 byte is
reinterpreted. V7 mints all affected identity, qualification, transcript,
settlement, and archive bytes.

All integers are unsigned big-endian. `Bytes(x)` is `U64(length(x)) || x`.
`Digest32(x)` is SHA-256 of exact complete bytes. Complete-input decoding rejects
wrong magic/version/tag/count/order/digest, duplicate, omission, truncation,
overflow, trailing byte, or unavailable required byte with zero advancement.

## 2. Identity authority precedes every profile event

TEST freezes one exact finite `IdentityAuthority7` before execution:

```text
IdentityAuthority7 = U32(count) ||
  [U8(kind) || U32(ordinal) || Digest32(expected_identity)] * count

DCQI7 = "DCQI7" || U16(7) || U8(result) || U8(kind) || U32(ordinal) ||
  Digest32(identity_authority) || Digest32(expected_identity) ||
  Digest32(observed_or_Zero32) ||
  Digest32(SHA256(all preceding DCQI7 bytes))

IdentityDecisions7 = U32(authority_count) || U32(decision_count) ||
  Bytes(DCQI7[0]) || ... || Bytes(DCQI7[decision_count-1])
```

Kinds are TEST-owned finite roles; every row has a unique `(kind, ordinal)` and is
ordered exactly as authority bytes. Results are `00 present-and-equal`, `01
present-but-contradictory`, `02 unavailable`. Result 00 requires observed equals
expected; result 01 requires both digests and unequal bytes; result 02 requires
observed Zero32. Decisions follow authority row order. The first non-00 row
terminates with `decision_count` equal to its one-based row position; success has
`decision_count == authority_count` and every result 00. `identity-frozen` is
reachable only on that complete success form. No profile frame/event exists before
that state.

Contradiction and absence use exact two-pair terminal transcripts. Sequence 0 is
port/event `0a identity-decision`, carrying the first non-00 DCQI7. Sequence 1 is
port/event `09 terminal-emitted`, carrying DCC7. Result 01 yields HOLD at stage
`00 authority`; result 02 yields INFRA-HOLD at stage `00 authority`. Subject is
`ffffffff`, row is DCQI7 ordinal, profile is the expected profile identity,
identity decisions are the exact prefix including the terminal row,
all public/DCA5/DCP7/owner/stage1 fields are Zero32, first-expected/actual copy
DCQI7. There is no profile, qualification, public, A/B, sealed, subject, denial,
stage1, owner, archive, or retry byte on this branch.

## 3. Finite acyclic prequalification-run domain

The qualification runner is candidate-blind and has its own byte domain. It cannot
emit or consume DCQ7, DCXP7/DCX7, public/A/B, sealed, candidate, subject, denial,
stage1, DCP7, DCC7, or DCO7 bytes.

```text
DCQM7 = "DCQM7" || U16(7) || U32(ordinal) || Digest32(registry) ||
  Digest32(row_identity) || Digest32(pristine_subject) ||
  Bytes(operation_program) || U8(expected_semantic_verdict) ||
  U8(expected_archive_status) ||
  Digest32(SHA256(all preceding DCQM7 bytes))

DCQS7 = "DCQS7" || U16(7) || U8(kind) || Digest32(profile) ||
  Digest32(identity_decision_set) || Digest32(fixture_registry) ||
  Digest32(pristine_fixture_DCTREE5) || Digest32(DCQM7_or_Zero32) ||
  Digest32(SHA256(all preceding DCQS7 bytes))

DCQRXP7 = "DCQRXP7" || U16(7) || U8(phase) || Digest32(DCQS7) ||
  Digest32(payload) || Digest32(previous_frame_or_Zero32)

DCQRX7 = "DCQRX7" || U16(7) || U8(phase) || Digest32(frame) ||
  Digest32(output_or_Zero32) || Digest32(previous_event_or_Zero32) ||
  Digest32(SHA256(all preceding DCQRX7 bytes))

DCQMR7 = "DCQMR7" || U16(7) || Digest32(DCQM7) ||
  Digest32(derived_DCQS7) || U8(actual_semantic_verdict) ||
  U8(actual_archive_status) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCQMR7 bytes))

DCQRT7 = "DCQRT7" || U16(7) || U8(run_verdict) || Digest32(DCQS7) ||
  Digest32(DCQMR7_or_Zero32) || U8(semantic_verdict) ||
  U8(archive_status) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCQRT7 bytes))

DCQR7 = "DCQR7" || U16(7) || U8(outcome) || Digest32(DCQS7) ||
  Digest32(transcript) || Digest32(terminal_event) || Digest32(DCQRT7) ||
  Digest32(DCQMR7_or_Zero32) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCQR7 bytes))
```

`DCQS7.kind` is `00 positive` or `01 mutant`. Positive has Zero32 mutation;
mutant binds exactly one DCQM7. TEST owns the finite registry rows and exact
`operation_program` grammar/bytes; the profile owns their transport and receipt.
No qualified DCQ7 is legal until TEST freezes every row's exact injection point,
operation bytes, expected semantic verdict, expected archive status, and row
identity. This preserves Oracle H3 rather than inventing mutations here.

Every run has exactly four contiguous frame/event pairs, phases `00 subject-bound`,
`01 complete-input-decoded`, `02 rule-evaluated`, `03 terminal`. Each pair binds
its immediate predecessor; phase 0 predecessors are Zero32. Transcript bytes are
`U32(4) || Bytes(frame0) || Bytes(event0) ... Bytes(frame3) || Bytes(event3)`.
Phase 0 payload is DCQS7. Phase 1 payload is that exact decoded DCQS7 identity.
Phase 2 payload is DCQMR7 for a mutant and DCQS7 for a positive. Phase 3 payload
and output are DCQRT7; phase 3 is last. DCQRT7 run verdict and DCQR7 outcome are
`00 expected`, `01 contradiction`, or `02 unavailable`. A positive receipt has no
mutation receipt and outcome 00. A mutant receipt binds DCQMR7 and outcome 00 only
when actual semantic verdict/archive status exactly match DCQM7. These finite
receipts exist before DCQ7 and contain no DCQ7 identity.

```text
MutantReceipts7 = U32(count) || Bytes(DCQR7[0]) || ... ||
  Bytes(DCQR7[count-1])

DCQ7 = "DCQ7" || U16(7) || U8(result) || Digest32(profile) ||
  Digest32(identity_decision_set) || Digest32(implementation_source) ||
  Digest32(executable) || Digest32(invocation) || Digest32(verifier) ||
  Digest32(adapter) || Digest32(fixture_registry) || U16(positive_count=2) ||
  Digest32(positive_receipt_a) || Digest32(positive_receipt_b) ||
  Digest32(restoration_receipt) ||
  U32(mutant_count) || Digest32(mutant_registry) ||
  Digest32(MutantReceipts7) ||
  Digest32(SHA256(all preceding DCQ7 bytes))
```

DCQ7 result is exactly `00 qualified`; every other tag is illegal.
Qualified requires two fresh runs of the identical positive DCQS7 yielding
byte-identical DCQR7 receipts, every TEST-owned mutant once in authority order,
all outcome receipts expected, and a final pristine positive restoration receipt
identical to the first two. All three receipt identities are bound in DCQ7. DCQ7
hashes only already-existing receipts and cannot be recursive.

Available qualification contradiction terminates with a separate receipt rather
than an incomplete or self-referential DCQ7:

```text
DCQH7 = "DCQH7" || U16(7) || U8(kind) || U8(phase) || U32(ordinal) ||
  Digest32(expected_identity) || Digest32(actual_identity) ||
  Digest32(prior_receipt_or_Zero32) ||
  Digest32(SHA256(all preceding DCQH7 bytes))
```

Its kinds/phases/ordinals are the DCQU7 table below. After sequence-0 profile,
sequence 1 is port/event `0c qualification-contradiction` carrying DCQH7 and
sequence 2 is settle/terminal DCC7 HOLD at stage `10 qualification`, copying its
ordinal and first expected/actual. DCQ7 and later execution bytes are absent.

## 4. Post-identity qualification unavailability

```text
DCQU7 = "DCQU7" || U16(7) || U8(kind) || U8(phase) || U32(ordinal) ||
  Digest32(expected_identity) || Digest32(observed_or_Zero32) ||
  Digest32(prior_receipt_or_Zero32) ||
  Digest32(SHA256(all preceding DCQU7 bytes))
```

Kinds are `00 positive-subject`, `01 positive-transcript`, `02 positive-receipt`,
`03 mutant-registry`, `04 mutation-port`, `05 mutant-subject`, `06
mutant-transcript`, `07 mutant-receipt`, `08 qualification-owner`. Phase is the
exact prequalification phase `00..03`, or `ff` when unavailable before a run.
Ordinal is positive run or mutant authority ordinal. Available contradictory bytes
use DCQH7 and HOLD; absence uses DCQU7 and INFRA-HOLD. Positive ordinals are `0`
for A, `1` for B, and `2` for restoration; mutant ordinals are TEST authority rows.

After exact identities and sequence-0 profile verification, unavailability has
exactly three DCXP7/DCX7 pairs: sequence 0 profile; sequence 1 port/event `0b
qualification-unavailable` carrying DCQU7; sequence 2 settle/terminal carrying
DCC7. DCC7 verdict is INFRA-HOLD, stage `10 qualification`, subject `ffffffff`,
row DCQU7 ordinal, exact profile and identity set, all public/DCA5/DCP7/owner/stage1
fields Zero32, first-expected/actual copied from DCQU7. No DCQ7 or later execution
byte exists. The terminal is absorbing. DCQI7 is illegal on this branch.

## 5. V7 main examiner and acyclic settlement

```text
DCXP7 = "DCXP7" || U16(7) || U64(sequence) || U8(port) ||
  Digest32(profile) || Digest32(identity_decision_set) ||
  Digest32(capability_or_Zero32) || Digest32(payload) ||
  Digest32(previous_port_or_Zero32)

DCX7 = "DCX7" || U16(7) || U64(sequence) || U8(event) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(port_receipt) || Digest32(output_receipt_or_Zero32) ||
  Digest32(previous_event_or_Zero32) ||
  Digest32(SHA256(all preceding DCX7 bytes))
```

Success preserves the V6 285-pair order exactly: profile 0, qualified DCQ7 1,
public 2, A/B 3, sealed 4, subjects 5..10, denials 11..276, stage1 277..282,
owner 283, settle 284. Port/event tags `00..09` retain V6 meanings; `0a` is
identity-decision and `0b` qualification-unavailable only on their terminal
branches; `0c` is qualification-contradiction. Capability, predecessor,
candidate-blind, reveal, and ordering laws are
unchanged.

```text
DCPT7 = "DCPT7" || U16(7) || U64(0) || U64(282) || U32(283) || U32(283) ||
  Digest32(PortPrefix7) || Digest32(EventPrefix7) ||
  Digest32(subject_tree) || Digest32(denial_tree) || Digest32(stage1_tree) ||
  Digest32(SHA256(all preceding DCPT7 bytes))

DCP7 = "DCP7" || U16(7) || Digest32(profile) ||
  Digest32(identity_decision_set) || Digest32(public_manifest) ||
  Digest32(DCPT7) || Digest32(preterminal_owner_DCTREE5) || U32(owner_rows) ||
  Digest32(SHA256(all preceding DCP7 bytes))

DCC7 = "DCC7" || U16(7) || U8(verdict) || U8(stage) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) || Digest32(profile) ||
  Digest32(identity_decision_set) || Digest32(public_manifest_or_Zero32) ||
  Digest32(DCA5_or_Zero32) || Digest32(DCP7_or_Zero32) ||
  Digest32(owner_event_DCX7_or_Zero32) || Digest32(stage1_tree_or_Zero32) ||
  Digest32(first_expected_or_Zero32) || Digest32(first_actual_or_Zero32)

DCO7 = "DCO7" || U16(7) || U8(archive_status) || Digest32(profile) ||
  Digest32(DCC7) || Digest32(final_DCX7) ||
  Digest32(ArchiveTree7_or_Zero32) || U32(archive_rows_or_zero) ||
  Digest32(first_expected_or_Zero32) || Digest32(first_actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCO7 bytes))
```

PortPrefix7/EventPrefix7 are exact count-prefixed complete sequences 0..282.
The preterminal tree contains those prefixes, DCPT7, and subject/denial/stage1
evidence, while excluding DCP7, sequence 283, DCC7, sequence 284, ArchiveTree7,
and DCO7. DCP7 follows the sealed tree at 283. DCC7 hashes prior bytes only and
settles at 284. Verdicts remain GO/HOLD/INFRA. V5 stages `00..0f` remain exact;
V7 alone adds `10 qualification`. ArchiveTree7 contains the preterminal tree,
DCP7, all 285 main frames/events, and DCC7; excludes DCO7/sidecar. DCO7 is
postterminal and verdict-inert. No fixed point, placeholder, post-seal mutation,
retry, or semantic archive edge is legal.

## 6. Nonopening law

This profile authorizes no examiner or qualification-runner implementation/source/
executable, candidate/provisional source, tool/compiler/platform change, execution,
artifact use, trust attachment, admission, restoration, promotion, release,
production, push, or self-hosting transition. TEST still owns and must freeze the
exact finite identity and mutation authorities. Independent review remains required.
