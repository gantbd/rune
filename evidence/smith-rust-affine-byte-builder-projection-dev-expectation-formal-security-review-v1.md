# Smith Rust affine byte-builder projection DEV expectation — formal/security review v1

Verdict: **DEV TEST HOLD / IDENTITY ALGEBRA MISMATCH**.

## Exact subject

- reviewed final packet commit:
  `adf7ced48ae1281c0bb018bce5af98503c3087e8`;
- authority document SHA-256:
  `90bd405f0203dd2c70e7998a464b9b2ad1178a4de1f274e4d470592384c49a0f`;
- expected packet SHA-256:
  `3047b82e0a912c23868906af4682c3c3eaec905e5b3fb23bae442995afacb616`;
- oracle SHA-256:
  `9ed1264ca67c15069625c7d636012d2e6503a3ac76ebd2039c6874c7b09f8547`;
- FSM SHA-256:
  `40871bb64d6a07a020b1c2fa5efdb1f20a9edd29714bcdc0007767b5016303e6`;
- independently reproduced Scry IR SHA-256:
  `45f14ffd2ead6219e3024789c8bf406c782a1201d093b1911a2858269525bb6e`.

The packet oracle reproduces its own exact expected packet and reports PASS. The
corrected literal bounds are present: freeze-bytes `K=2`; bounded/exact/overflow
literal sources use `K=4`. No Smith implementation or candidate was inspected.

## D1 — packet uses a different Frame algebra than its design authority

The controlling projection design freezes:

```text
Frame(tag,parts...)=Bytes(ASCII(tag))||parts...
```

Every part after the tagged `Bytes` value is already explicitly typed by the identity
equation and is concatenated raw. The packet oracle instead imports registry function
`R.fid`, whose distinct frame is:

```text
Bytes(tag)||U64(part_count)||concat(Bytes(part))
```

That adds a part count and an additional length prefix around every typed part. The
packet and oracle are mutually self-consistent, but they do not implement the accepted
projection identity law.

Independent rederivation of the empty-builder pre-BBA proof using the frozen design
equation yields:

```text
178b2dbee5b8d8bfd453ee1e3a9980b910a62159cce54040104231f444681380
```

The packet instead seals:

```text
27f1d40a491436dbbbb44b8252cab7a6a42a96ade1a02fb6b8db9fc54cde0062
```

The divergent proof then changes `BuilderSourceSubjectId`, BBQ1 proof bytes, BBA1
subject binding, and every downstream exact chain. Exact-byte comparison against those
rows would reject a lawful implementation and could accept one implementing the wrong
identity algebra.

## Gate and narrow successor obligation

The candidate-blind packet/oracle must derive all design-owned identities with the
projection contract's exact raw-typed-part Frame algebra. Registry framing may remain
only where the controlling registry law explicitly owns an identity. All six
proof/subject/BBQ/BBA rows and dependent hashes must be regenerated; RAST/Rust bytes
should remain unchanged where source bounds and semantics are unchanged. The corrected
literal `K` values must remain exact.

After that correction, fresh bounded review must still execute the six chains,
rustfmt/rustc fixed points, 34-row target-law derivation, tag-7 and upstream-affine
channels, and four targeted mutants. No expanded production campaign is required.

DEV TEST GO, Smith modification, implementation, candidate inspection, admission,
release, push, and production remain closed. The 25-row restoration campaign remains
a separate admission gate and is not a condition of this DEV HOLD.
