# Compiler Profile v3 affine byte builder — formal/security review v2

Verdict: **DESIGN HOLD / D2–D4 CLOSED / CONTROLLING TEST CHARTER IDENTITY STALE**.

## Exact subject

- design successor commit: `904ea897a38010520e815fbdfcfcce6b33d4a672`;
- contract SHA-256:
  `428a546e1c0a72225bf5fb50f2198309c02ddecb7e84dc62c6a8fd8bd00f10e1`;
- FSM SHA-256:
  `75cbc155ea6358c6a65a7c55068a8de66455e8599b8422325c8ed009f56772f6`;
- Scry IR SHA-256:
  `612fe264f35bba22f6d7ee024a6849357d512f1c53eed81e1ee322ae600f306a`;
- prior formal/security design HOLD:
  `0f8f0ad6ffa3a25638dffd963adbe02ee0357916` / SHA-256
  `a128e10d08c14aac72f5d507682b0dc41eb34befa95930c65d92e02a04228a06`.

No implementation, candidate, CompilerRune subject, expectation corpus, or generated
artifact was inspected.

## Fresh substantive review

The successor binds corrected decision v2 and its independent/formal GOs. It preserves
the complete previously sound v3 capability, codec, affine ownership, multi-root
resource, halting, compatibility, threat, restoration, and nonclaim law.

D2 through D4 are materially closed:

- work is `A_r+B_r`, separating charged attempted builder nodes from committed
  operations, atomically charged payload-byte work, committed payload bytes, and
  freeze commits;
- child, bound, work, success, and protected-fault terminals have derivable charged/
  committed relations;
- all deterministic counter increment boundaries and terminal inclusions are exact,
  including attempted-before-child, all-or-zero byte-work, committed-after-logical-
  transition, freeze, and dynamic bound refusal;
- counter overflow is unreachable under conservative admission and is qualification
  HOLD, not a semantic refusal;
- a closed twelve-tag physical-fault schedule covers no-region, partial reservation,
  initialization, post-empty/pre-handoff, live-owner child fault, work charge, payload,
  prefix, successor handoff, generation transfer, freeze, cleanup, and settlement;
- every uncertain mutated region/owner/value is invalidated and quarantined with no
  Rune result, retry, salvage, false zero, visibility, or reuse; and
- evidence-capture failure is independent nonrecursive HOLD and protected records
  contain no payload, tail, generation/region identity, address, path, clock, or
  target data.

The decision-v2 privacy, existing refusal domain, finite creation, and work laws are
faithfully inherited. No hidden reclamation, capacity increase, state-fold, compiler
privilege, or backend leakage was found.

## D5 — design binds a superseded held charter

The subject names charter `6b0e8dbbe86b938777a5294bfe2c89d5859f4ea8` /
SHA-256 `27c9c9ef20701e1b1bae9fa3f9d9b2072bc763bc16cd86e98dbf639872e020c8`,
which remained held on unreachable-overflow classification.
The controlling corrected TEST charter is now:

- commit `3fcc85fbb240095a8a9594348b35943d0c453f71`;
- charter SHA-256
  `1898f60955046fb38d4808910ec44e61aab386a4fc79a9ff8ef5c5e0177ddd57`;
- FSM SHA-256
  `977396f79e23ffd658d5fafe396b98f92eb780a309acd893e56ee4ace8def6fe`;
- formal/security charter GO
  `8613631c246f945d57177ee12556ebcb1c94a5d1` / SHA-256
  `0cebf2193844a78432b742ce7c64e1f6a4072097143767f91a837241b8d41923`.

A narrow immutable design successor must bind the controlling charter and its review
chain. No semantic change is requested.

## Gate

Design GO remains held only on D5. Exact corpus authoring, TEST GO, candidate,
implementation, CompilerRune, C0, BSM2, state-fold, Smith, Engrave, backend, DDC,
admission, release, push, and production remain closed.

