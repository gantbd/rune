# CompilerRune bootstrap sponsor receipt proposal — independent review v2

Verdict: **PROPOSAL HOLD / NO SPONSOR APPROVAL INFERRED OR ADMITTED**.

## Exact subject and reproduction

- proposal commit: `5d27c22b7e5b2285a0dda0104f0fe8d130ff1e13`;
- proposal path: `req/compiler-rune-bootstrap-sponsor-receipt-proposal-v2.md`;
- proposal SHA-256:
  `7863117c186e15231eec03cc9f4d506925a640e133d369eeae36783075aad689`;
- scope-law preimage: exactly 949 ASCII bytes, SHA-256
  `32c3195caca4f29cd06cde6958c19b0281dba37ac1a05c6f2c2a17a4f97a9d5b`;
- canonical payload: exactly 278 bytes, SHA-256
  `f5c686032069bdc88508e489f5c9ed5aae11a4014af9f188d0ebe37c839ca0cb`;
- proposed approval phrase: exactly 228 ASCII bytes, SHA-256
  `68308e90055bcf89af3d98eeaa269fb08ba1e3d15d5d879455ba95dea45e2e45`;
- proposed receipt ID:
  `708ba4addb5a1d4af587f14d04049ef080a96643c6a835c11f28ba2dafaf732c`.

The scope-law, payload, phrase, framed identity equation, and all lengths/digests
independently reproduce exactly. Every bound commit/tree exists and the Actor admitted
commit resolves to the encoded Actor tree.

This is only a preflight of DRAFT/NONAUTHORITY proposal bytes. It is not a human Mu
receipt, Actor ratification, authorization, or evidence that approval occurred.

## Prior-scope closure

The content-addressed scope law closes the v1 TEST-code contradiction. Positive bit 1
explicitly permits only its enumerated candidate-blind independent TEST models,
fixtures, oracles, mutants, resource schedules, and fault schedules to be executable
code changes. Product/evaluator implementation, candidate source, generated product
code, every nonenumerated code change, state-fold, CompilerRune/C0, Scry/Invoke/
Engrave implementation, Smith/backend/target work, VM/DDC/native/supply-chain
admission, release/production, v1/v2 mutation, hidden authority, transfer, and BSM2
remain excluded. The Actor commit/tree ratification remains exact and tranche-local.

## R2 — exclusion bit range contradicts its mask and registry

The canonical mask is `U32(0x00001fff)`, whose set bits are 0 through 12. The
content-addressed scope law defines `exclude.0` through `exclude.12`, and the prose
enumerates thirteen exclusions. The prose nevertheless says "exclusion bits 0 through
11 are all set." That statement omits the BSM2 exclusion bit even though the bytes set
it. A successor must state bits 0 through 12 are set. New proposal identities are
required because the human-readable exact scope is part of what the sponsor is asked
to understand.

## R3 — incompatible payload layouts share receipt version 1

Proposal v1 defined canonical `CBMR || U16(1)` as exactly 246 bytes and expressly
allowed no extension. Proposal v2 inserts a 32-byte `scope-law SHA-256` field after
the version and changes the payload to 278 bytes, yet it still encodes
`CBMR || U16(1)`. It also retains identity domain
`compiler-rune-bootstrap-mu-receipt-v1` and asks the sponsor to approve "receipt v1."

The same magic/version therefore denotes two incompatible field offsets and lengths.
A decoder cannot select one canonical layout from the header. The different payload
digest prevents identity collision but does not repair codec ambiguity.

Because v1 froze no extension point, the corrected layout must be a real receipt v2:

- `CBMR || U16(2)`;
- a version-2 identity domain;
- an approval phrase naming receipt v2; and
- freshly derived payload, phrase, and receipt identities.

Alternatively, the scope law would have to be removed and the exact v1 246-byte
layout restored, which would reintroduce the scope problem and is not recommended.

## Gate

The proposal must not be presented for human approval until R2 and R3 close in one
new immutable proposal and independent review. No design, TEST, Actor ratification,
implementation, BSM2, or other authority exists from these bytes or this review.

