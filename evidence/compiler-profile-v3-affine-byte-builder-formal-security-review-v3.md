# Compiler Profile v3 affine byte builder — formal/security review v3

Verdict: **DESIGN GO / EXPECTATION CORPUS, TEST GO, CANDIDATE, AND IMPLEMENTATION CLOSED**.

## Exact authority

- reviewed design commit: `e15ddd234545b5fa928b733e5cfbdc9c4cdec8c8`;
- contract `req/compiler-profile-v3-affine-byte-builder.md` SHA-256:
  `a808889d9825c832490d8f0f17b0a16b93d3a012cdc27b51f59320bbf6131bea`;
- FSM `fsm/compiler-profile-v3-affine-byte-builder.machine.rune` SHA-256:
  `75cbc155ea6358c6a65a7c55068a8de66455e8599b8422325c8ed009f56772f6`;
- Scry IR SHA-256:
  `612fe264f35bba22f6d7ee024a6849357d512f1c53eed81e1ee322ae600f306a`;
- prior formal/security design HOLD:
  `c49c17b7befb8ac31c6968df7b3ed1b1cf08250a` / SHA-256
  `10b0a91a2c9b11d9525a0126dd44286b4c8f562d7beb509d27d7882f66738792`.

No implementation, candidate, CompilerRune subject, expectation corpus, or generated
artifact was inspected.

## Fresh non-regression verdict

The identity-only successor binds the controlling TEST charter:

- charter commit `3fcc85fbb240095a8a9594348b35943d0c453f71`;
- charter SHA-256
  `1898f60955046fb38d4808910ec44e61aab386a4fc79a9ff8ef5c5e0177ddd57`;
- FSM SHA-256
  `977396f79e23ffd658d5fafe396b98f92eb780a309acd893e56ee4ace8def6fe`;
- formal/security charter GO
  `8613631c246f945d57177ee12556ebcb1c94a5d1` / SHA-256
  `0cebf2193844a78432b742ce7c64e1f6a4072097143767f91a837241b8d41923`.

The superseded charters remain counterevidence. No semantic contract/FSM/Scry byte
changed from the independently reviewed D2–D4 successor.

All design obligations now close coherently:

- unique Fabric-v3/capability/profile/codec and exact v1/v2 isolation/lift;
- one public affine builder type, four operations, closed helper/entry/refusal law;
- one preauthorized owner creation per root, unique move/replacement/freeze, zero-copy
  same-region bounded bytes, private tail, and no alias/escape/reclamation;
- checked aggregate multi-root slots/arena/work across sequences, branch maxima,
  acyclic calls, and bounded folds with constructive finite halting;
- corrected decision-v2 privacy, zero builder semantic trace, closed Compiler Profile
  refusal domain, and unreachable overflow as protected HOLD only;
- exact attempted/committed/work/payload/freeze equations and deterministic counter
  increment/terminal laws;
- complete twelve-phase protected fault/quarantine/no-value/no-reuse matrix with
  nonrecursive evidence failure;
- deterministic counters separated from external nonauthorizing clock MELT; and
- candidate-blind TEST, mutation, STRIDE/LINDDUN/LangSec/lifetime/resource/custody/
  trusting-trust/supply-chain/rollback, instrumentation, and full v1/v2 restoration
  obligations.

No hidden allocation, reclamation, ceiling increase, semantic narrowing, compiler-only
escape, state-fold, backend/target authority, or weakened invariant was found.

## Gate and nonclaims

DESIGN GO permits independent TEST to derive and freeze the exact candidate-blind
models, codecs, vectors, mutants, fault schedules, threat/instrumentation assertions,
and restoration baselines required by the controlling charter. It is not TEST GO and
opens no candidate or implementation.

CompilerRune, C0, BSM2, stage manifest, state-fold, Smith, Engrave, backend, target,
VM, DDC, native compiler, admission, release, push, and production remain excluded.
Formal sponsor evidence remains a later admission prerequisite and is neither inferred
nor waived by DEV design GO.

