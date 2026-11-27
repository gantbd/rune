# Smith Rust affine byte-builder projection DEV expectation — formal/security review v2

Verdict: **BOUNDED DEV TEST GO / CANDIDATE AND ADMISSION REMAIN CLOSED**.

## Exact subject

- reviewed final packet commit:
  `ec3ea380ba4c254990724d015302a41e8eb65e6b`;
- authority document SHA-256:
  `40727940c75ab410e96a54a76cb1523b4f4e5317b7c4feb058b5dd9e06cd3203`;
- expected packet SHA-256:
  `2a0d03995a4d9fb0af13517602209af4a387663208a6b7a524651b5d1a021f3c`;
- oracle SHA-256:
  `73b92b9977bca9d72a24263df86a63f649e4e31cb621a22e8fe18c93e63bc526`;
- FSM SHA-256:
  `40871bb64d6a07a020b1c2fa5efdb1f20a9edd29714bcdc0007767b5016303e6`;
- independently reproduced Scry IR SHA-256:
  `45f14ffd2ead6219e3024789c8bf406c782a1201d093b1911a2858269525bb6e`;
- controlling formal/security HOLD:
  `634df40f887313a43b890cf063535bf4a22ce2dc` / SHA-256
  `135202184900ac10d19ac2e24558084acb83c57c0794050676b44b72b15993fd`.

The immutable packet oracle reproduces its expected packet exactly. A separately
implemented verifier rederived the critical identity and chain bytes without importing
the packet oracle's identity helper. No Smith implementation or candidate was
inspected.

## Identity and six-chain reproduction

The corrected oracle implements the projection contract's exact algebra:
`Bytes(ASCII(tag))` followed by already-typed raw parts, with no part count or extra
part wrappers. The independently derived empty-builder proof is exactly:

```text
178b2dbee5b8d8bfd453ee1e3a9980b910a62159cce54040104231f444681380
```

For all six supported rows the independent verifier recomputed and matched complete
canonical fabric hashes, pre-BBA Scry proof identities, source subjects, BBQ1 framing,
BBA1 framing/nodes/root, RAST1 hashes, and canonical Rust hashes. Literal source bounds
are exact: bounded-slice/exact-full/overflow use `K=4`; freeze-bytes uses `K=2`.
BBA tag sequences are `[00,03]`, `[00,01,03]`, `[00,02,03]`, or overflow
`[00,04,03]` as required.

Every sealed Rust output independently passes the frozen rustfmt check-only fixed point
and the admitted rustc 1.95.0 aarch64-apple-darwin compilation flags. Expected
shared-prefix bytes, exact counters, saturation, semantic overflow, and typed-u64 index
lowering remain consistent with the accepted design.

## Target law, refusals, and mutants

The packet mechanically parses exactly 34 admitted primitive refinement rows and
rederives the frozen reconciliation and Rust target-law identity from the immutable
runtime TEST authority and target contract. The reported 34-row manifest and target
law match the independently checked row inventory.

Exact refusal boundaries reproduce:

- protected tag 7 is BBR1 `UnsupportedFaultTag`, detail 7, zero target bytes;
- dynamic capacity at node 0 is BBR1 `UnsupportedDynamicResource`, detail 0;
- helper at node 0 is BBR1 `UnsupportedBuilderForm`, detail 0; and
- use-after-move and double-freeze remain upstream `AffineUseInvalid` with zero Smith
  invocations and zero target bytes.

Four targeted mutants are killed: a BBQ proof-bit flip, BBA root-bit flip, and RAST
typed-local-name mutation differ from exact authoritative bytes/hashes; replacing the
typed index local with an unsuffixed literal is independently rejected by the admitted
compiler with E0689.

The FSM has three states, two edges, one terminal, no missing or unreachable path;
Scry and repository diff checks pass.

## Gate and nonclaims

The exact subject receives **BOUNDED DEV TEST GO** for the projection walking skeleton.
This verdict does not authorize Smith modification, implementation, candidate
inspection, artifact admission, baseline update, release, push, or production. Current
targeted Smith regression remains required before candidate evaluation. The separate
25-row byte-identical Smith restoration campaign remains mandatory for later admission
but is intentionally not a prerequisite to this DEV TEST verdict.
