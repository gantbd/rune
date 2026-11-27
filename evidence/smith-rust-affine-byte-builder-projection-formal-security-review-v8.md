# Smith Rust affine byte-builder core projection — formal/security review v8

Verdict: **DESIGN HOLD / SMOKE AUTHORITY DEFECT ONLY**.

## Exact subject and supersession

- projection subject:
  `e5fa8b5dc552128ec507f1635c087ee88e0ca730`;
- contract SHA-256:
  `4e70d422e0a6004e73ad5a049b963984633a1fc67978267e968a7a20b7d703a4`;
- controlling formal/security GO now superseded as a PASS:
  `7e66bb2d4a25be767c11ae0c2673cc00dd057c4b` / SHA-256
  `3d2ca2203b3912323467cfa2b9041eeb5a49d66007dc06a13c86aad75226485b`;
- defective bound smoke authority:
  `3b92e1150cb7911fa3fd4d2bdb4bda5a199fe87a`.

No implementation, Smith candidate, generated Rust, or production corpus was
inspected. The pre-BBA proof chain itself remains acyclic and exact.

## E1 — one frozen smoke row is unrealizable

SmokeV2 `freeze-bytes` expects canonical bytes `02000000aabb` with operations
attempted/committed `4/4`. The projection admits literal append only as the single
sequence `[00 Empty,02 AppendLiteral,03 Freeze]`. Its exact accepted builder law and
projection counters are `3/3`; sequential pushes or a second mutation are outside
this bounded projection and hard-refuse.

Therefore no legal BBA1/RAST1 under the projection can realize the smoke row. Changing
the projection to produce `4/4` would weaken semantic preservation. The defect belongs
to the frozen smoke expectation, not the projection law.

## Gate and successor obligation

A corrected candidate-blind SmokeV3 must retain the exact `aabb` bytes and change only
that row's attempted/committed counters to `3/3`, with a matching charter successor.
A projection successor must bind those exact corrected authorities before a fresh
nonregression review.

DESIGN GO, TEST expectation GO, Smith modification, implementation, candidate,
admission, restoration qualification, release, push, and production remain closed.
No production-scale campaign or semantic expansion is required to clear this HOLD.
