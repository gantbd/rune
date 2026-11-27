# DirectC0BootstrapEvidenceProfileV3

Status: **P10 BOOLEAN PROFILE SUCCESSOR FROZEN / DEV / NONOPENING.** This closes
only the runtime-examiner temporal/hash cycle and qualification totality. It
authorizes no examiner implementation, candidate/source, tool, platform, admission,
or phase transition.

## 1. Immutable authority and inheritance

This successor binds and preserves:

- shared profile V2 commit
  `2d4e3406be08b107f71323a512045da85fdb3471`, requirement SHA-256
  `d74d537462caba4416db1579857ec2e8944a3009d68ae94521afeac8e3799d63`,
  FSM SHA-256
  `7904bb0ee0521a6c5d14a02c74af2dc4e995f4d32855eeea6c4be93676a41dc7`;
- independent examiner TEST subject
  `8f251a10102c0a2029d0231479a9b7e3de725837`;
- custody X1 HOLD `13c54f0c0a028495575cd04bdb05a5f415fcc76c`,
  evidence SHA-256
  `53526b727d97a143acb6197caa3bd42224f0f37078e0342d4ffa1a7d88fef404`;
- Oracle HOLD `075a50937f9041bffb5ae39026f89b9fcc9c94eb`, evidence SHA-256
  `4fbbe916d31061e956c205dec78a525a3205f86a68d2be68c34c3880a2039320`;
- V2 public/sealed split, six public subjects, 266 sealed byte operations,
  62-admitted/194-refused sparse tags, DCTREE5, DCCARGO5, DCBUILD5, DCK5,
  DCR5, DCT5, DCJ5, DCA5, DCE5, DCS5, Cargo/stage1 custody, first-difference
  order, three verdicts, quarantine, and nonclaims exactly.

No V5 magic or byte grammar is reinterpreted. The ambiguous V5 examiner settlement
is not consumed as terminal authority. Only the new version-6 magics below own the
successor examiner transcript, terminal verdict, and archive.

All primitives (`U8/U16/U32/U64`, `Digest32`, `Bytes`, `Zero32`) and complete-input
refusal are exactly V2. Counts and sequence numbers are canonical unsigned
big-endian. Every wrong magic/version/tag/count/order/digest, duplicate, omission,
truncation, overflow, or trailing byte refuses with zero advancement.

## 2. Mandatory examiner qualification

```text
DCQ6 = "DCQ6" || U16(6) || U8(result) ||
  Digest32(profile) || Digest32(implementation_source) ||
  Digest32(executable) || Digest32(invocation) || Digest32(verifier) ||
  Digest32(adapter) || Digest32(fixture_registry) ||
  U16(positive_run_count) || Digest32(positive_run_a) ||
  Digest32(positive_run_b) || U32(mutant_count) ||
  Digest32(mutant_registry) || Digest32(mutant_outcomes) ||
  Digest32(SHA256(all preceding DCQ6 bytes))

DCQI6 = "DCQI6" || U16(6) || U8(missing_kind) || U32(ordinal) ||
  Digest32(expected_identity) || Digest32(observed_or_Zero32) ||
  U8(disposition) || Digest32(SHA256(all preceding DCQI6 bytes))
```

DCQ6 result is `00 qualified`, `01 contradiction`, `02 unavailable`. Qualified
requires exactly two positive runs, byte-identical positive transcript identities,
and every exact finite mutant killed once in frozen registry order. It uses only
synthetic fixtures and cannot inspect candidate/public A/B results. Contradiction is
HOLD; unavailable is INFRA-HOLD. Only result 00 permits public qualification.
DCQ6 result 00 is illegal until independent TEST freezes the exact finite mutant
registry, its order, and the exact expected outcome for every entry. The V5
examiner subject's open-ended “at minimum” perturbation list remains Oracle HOLD
`075a5093`; this successor does not silently close or reinterpret that authority.

DCQI6 missing kinds are `00 implementation-source`, `01 executable`,
`02 invocation`, `03 verifier`, `04 adapter`, `05 fixture`, `06 owner`.
Disposition is exactly `02 INFRA-HOLD`; observed identity is Zero32 when unavailable.
DCQI6 is carried by the qualification-INFRA port and terminates before self-test or
public/A/B advancement. Contradictory available bytes use DCQ6 result 01, not DCQI6.

## 3. Successor port/event transcript

```text
DCXP6 = "DCXP6" || U16(6) || U64(sequence) || U8(port) ||
  Digest32(profile) || Digest32(capability_or_Zero32) || Digest32(payload) ||
  Digest32(previous_port_or_Zero32)

DCX6 = "DCX6" || U16(6) || U64(sequence) || U8(event) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(port_receipt) || Digest32(output_receipt_or_Zero32) ||
  Digest32(previous_event_or_Zero32) ||
  Digest32(SHA256(all preceding DCX6 bytes))
```

Each DCXP6 identity is SHA256(exact complete bytes). Sequence is contiguous from
zero; every frame and event binds its immediate predecessor, with Zero32 only at
sequence zero. Port tags in success order are:

```text
00 profile                 01 qualification
02 public-authority        03 A/B-equality
04 sealed-capability       05 subject-result
06 denial-program          07 stage1-result
08 preterminal-owner       09 settle
0a qualification-INFRA
```

Port `0a` is legal only as the terminal identity-missing branch before qualification;
it carries DCQI6, never a sealed capability, and has no success continuation.

Event tags in success order are:

```text
00 profile-verified        01 self-test-qualified
02 public-verified         03 A/B-equal
04 sealed-released         05 subject-examined
06 denial-examined         07 stage1-compared
08 preterminal-sealed      09 terminal-emitted
0a qualification-INFRA
```

Repeated subject, denial, and stage1 frames follow frozen authority order. All other
tags occur once. Success has exactly 285 frames/events: profile, qualification,
public, A/B, sealed release, six subjects, 266 denials, six stage1 comparisons,
preterminal owner, and settle.

The identity-missing branch is a distinct exact three-frame terminal transcript:

```text
sequence 0: port 00 profile, event 00 profile-verified
sequence 1: port 0a qualification-INFRA carrying DCQI6,
            event 0a qualification-INFRA binding that frame and event 00
sequence 2: port 09 settle carrying DCC6 INFRA-HOLD,
            event 09 terminal-emitted binding that frame, DCQI6, and event 0a
```

For that DCC6, verdict is `02`, stage is `01 profile`, subject is `ffffffff`, row is
the exact DCQI6 ordinal, profile is exact, public manifest/DCA5/DCP6/owner
event/stage1 tree are Zero32, first-expected copies DCQI6 expected identity, and
first-actual is Zero32. No DCQ6, public, A/B, sealed, subject, denial, stage1,
prefix, owner, archive, or DCO6 byte is legal on this branch. Its terminal event is
last and its semantic state is absorbing.

## 4. Acyclic preterminal settlement

The preterminal prefix is exactly sequences `0..282`: through all six stage1
observations, before port/event `08 preterminal-owner`.

```text
PortPrefix6  = U32(283) || Bytes(DCXP6[0]) || ... || Bytes(DCXP6[282])
EventPrefix6 = U32(283) || Bytes(DCX6[0])  || ... || Bytes(DCX6[282])

DCPT6 = "DCPT6" || U16(6) || U64(first_sequence=0) ||
  U64(last_sequence=282) || U32(port_count=283) || U32(event_count=283) ||
  Digest32(PortPrefix6) || Digest32(EventPrefix6) ||
  Digest32(subject_evidence_DCTREE5) || Digest32(denial_evidence_DCTREE5) ||
  Digest32(stage1_evidence_DCTREE5) ||
  Digest32(SHA256(all preceding DCPT6 bytes))

DCP6 = "DCP6" || U16(6) || Digest32(profile) || Digest32(public_manifest) ||
  Digest32(DCPT6) || Digest32(preterminal_owner_DCTREE5) ||
  U32(owner_row_count) || Digest32(SHA256(all preceding DCP6 bytes))
```

The immutable preterminal owner tree contains exact subject/denial/stage1 evidence,
PortPrefix6, EventPrefix6, and DCPT6. It excludes DCP6, DCXP6/DCX6 sequence 283,
DCC6, sequence 284, every postterminal archive byte, and DCO6. The tree is sealed
first. DCP6 is then emitted outside that tree and becomes port-08 payload at sequence
283; event 08 binds DCP6. No placeholder, mutation-after-seal, fixed point, or second
meaning of preterminal owner/transcript is legal.

```text
DCC6 = "DCC6" || U16(6) || U8(verdict) || U8(stage) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(profile) || Digest32(public_manifest) ||
  Digest32(DCA5_or_Zero32) || Digest32(DCP6_or_Zero32) ||
  Digest32(owner_event_DCX6_or_Zero32) || Digest32(stage1_tree_or_Zero32) ||
  Digest32(first_expected_or_Zero32) || Digest32(first_actual_or_Zero32)
```

DCC6 verdicts and stages are exactly the V2 DCC5 table: GO-quarantined,
HOLD-quarantined, INFRA-HOLD; GO uses final-cleanup stage and `ffffffff` ordinals.
DCC6 depends only on already-existing bytes. It is emitted as settle-port payload at
sequence 284; terminal event 09 binds DCC6 and event 08, and is last. DCC6 is the
immutable semantic verdict. No later byte can change its fields, identity, state, or
verdict.

## 5. Separate postterminal archival owner

```text
ArchiveTree6 = DCTREE5 over exactly:
  preterminal owner tree; DCP6; all 285 DCXP6 frames; all 285 DCX6 events; DCC6

DCO6 = "DCO6" || U16(6) || U8(archive_status) || Digest32(profile) ||
  Digest32(DCC6) || Digest32(final_DCX6) ||
  Digest32(ArchiveTree6_or_Zero32) || U32(archive_row_count_or_zero) ||
  Digest32(first_expected_or_Zero32) || Digest32(first_actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCO6 bytes))
```

ArchiveTree6 excludes DCO6 and its receipt-owner sidecar. DCO6 is written afterward
to that distinct sidecar; neither is referenced by DCC6. Archive status is `00
archived`, `01 archive-contradiction`, or `02 archive-unavailable`. Archive work is
postterminal and append-only: status 01/02 is custody telemetry and cannot replace,
reopen, downgrade, upgrade, retry, or otherwise affect DCC6 or the examiner terminal
state. The semantic FSM has no outgoing terminal edge for archive work.

## 6. Preserved law and nonclaims

Success still requires exact public profile/manifest and A/B DCJ5 before equal DCA5;
sealed authority is released once only afterward; all six subjects, 266 operations,
tag partition, DCK5 counters, DCR5/DCT5 results, DCCARGO5/DCBUILD5, six DCS5 stage1
comparisons, first-failure order, evidence bounds, permanent quarantine, and no retry
remain exact. The new qualification step precedes every public/A/B observation.

This profile authorizes no examiner implementation/source/executable, candidate or
provisional source, tool/compiler/platform change, candidate/A/B/mutation/stage1
execution, artifact use, trust attachment, admission, restoration, promotion,
release, production, push, or self-hosting transition. Those remain HOLD and require
their own evidence and explicit human-sponsor Mu decision.
