# Smith Rust affine byte-builder core projection — formal/security review v7

Verdict: **DESIGN GO / DEV AND ADMISSION GATES REMAIN SEPARATE**.

## Exact subject

- reviewed successor:
  `e5fa8b5dc552128ec507f1635c087ee88e0ca730`;
- contract SHA-256:
  `4e70d422e0a6004e73ad5a049b963984633a1fc67978267e968a7a20b7d703a4`;
- FSM SHA-256:
  `9e371074a623eb10f94d1d6ecf5347781fd1238822115a88546f2b617b87b60c`;
- independently reproduced Scry IR SHA-256:
  `bad90d0e848aa22c3313c89336e35e1bd6fbf6f5cc0b5906b0f7f10e703f1d3e`;
- immediate parent and controlling DESIGN GO:
  `c50fdd988d703304acc05a9d30f9e7b15e59f4a6` / SHA-256
  `44ae1248c66f88cdfc5373eb9aadd3ef80bf6f176c7e45926369d09f7455f983`.

The subject is a direct child of the controlling GO. Contract/FSM identities
reproduce, Scry reproduces the reported IR, and `git diff --check` is clean. No
implementation, Smith candidate, generated Rust, or postauthorization proof was
inspected.

## Pre-BBA proof identity

The successor freezes a total, pre-BBA identity chain:

```text
ScrySuccessObligationsV1 = count 8 followed by exact U16 tags 0..7
ScryAuthorityV1 = H(profile identity, builder FSM identity, profile version 3,
                     proof version 1, exact obligation bytes)
ScryProofIdentityV1 = H(ScryAuthorityV1, proof version 1, success tag 00,
                        FabricId, EntryFunctionId, complete canonical fabric-v3,
                        exact obligation bytes)
```

All operands exist before BBA derivation and are independently recomputable. The
closed obligation registry covers canonical input/fabric, profile lineage,
capability manifest, entry membership/multiplicity/role/result, type proof, affine
ownership, resource/halting, and output/refusal roles. Versions, count, order, tags,
success disposition, complete fabric bytes, and entry are exact.

No BBA bytes or ID, `BuilderSourceSubjectId`, Smith result, Rust target value,
implementation authorization, candidate value, executable/build identity, or
postauthorization `ScryProofV2Id` enters the proof identity. The subject ID binds the
already-derived V1 proof afterward, so there is no fixed point or reverse authority.
Affine-invalid sources retain upstream Scry refusal and never form BBQ1.

The request first-failure law validates fabric and entry before the Scry authority,
profile/proof versions, obligation bytes, and recomputed proof digest. Exact mismatch
rows remain deterministic BBR1 authority failures; no postauthorization proof can be
substituted or reused.

## Gate separation and non-regression

The 25-row restoration inventory, expectations, execution, custody, and receipts
remain independently TEST-owned and mandatory for later admission. Their absence is
BBE1/HOLD for admission, never a Bool refusal or baseline rewrite. They are not a
prerequisite to a separately authorized nonadmitting DEV candidate opening or DEV
evaluation.

This clarification opens nothing by itself. All prior type, semantic-overflow,
shared-prefix ownership, exact RAST, counter, refusal-channel, hard-refusal, bounds,
halting, and no-weakening closures remain unchanged.

The exact successor receives **DESIGN GO**. TEST expectation GO, Smith modification,
implementation authorization, candidate inspection, artifact admission, restoration
qualification, release, push, and production remain closed. No handwritten Rust,
Rune/Scry/Smith weakening, backend, CompilerRune, C0, BSM2, state-fold, DDC, or
semantic expansion is authorized.
