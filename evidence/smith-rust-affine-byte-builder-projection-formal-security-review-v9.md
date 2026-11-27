# Smith Rust affine byte-builder core projection — formal/security review v9

Verdict: **DESIGN GO / CORRECTED DEV AUTHORITY BOUND**.

## Exact subject

- reviewed successor:
  `c91f3b064c355c6935f0698c1afc2baa69bace94`;
- contract SHA-256:
  `28e3970ab300cd201d518db6587250d11fbd889cfff97c9e262730d9757cc4ff`;
- FSM SHA-256:
  `05f9bcf5d4914cd14639ddbde3c4ffb5e676009bc879d7a1503e13487588b7dd`;
- independently reproduced Scry IR SHA-256:
  `74e604583cd52d25b4a4c50d9a8cae3f64ab9e7558bf68ecc360f155ee4cd22f`;
- corrected SmokeV3/charter authority:
  `55dc96ea10f4f0021ba375fb4fd05065c51f9354`;
- controlling formal/security HOLD:
  `2fea9613f7e5075a2f9b3968de58ba5db80e8ead` / SHA-256
  `e56db0c6ffd079c9443df173c961a4716a4e74612780d63ffdee2c61440f4ab0`.

Contract/FSM identities reproduce, Scry reproduces the reported IR, and
`git diff --check` is clean. No Smith implementation, candidate, generated Rust, or
admission evidence was inspected.

## Smoke-authority closure

The successor binds exact SmokeV3 contract, FSM, expected bytes, verifier, TEST
charter, and charter FSM identities. SmokeV3 changes only the defective `freeze-bytes`
row from attempted/committed `4/4` to the lawfully derivable `3/3` for BBA sequence
`[00 Empty,02 AppendLiteral,03 Freeze]`. Canonical bytes remain
`02000000aabb`; payload work/committed bytes remain `2/2`; freeze remains `1`;
saturation remains false; semantic trace remains zero.

Every other DEV row and channel is unchanged: affine-invalid rows are upstream Scry
refusals with zero Smith invocations/target bytes, literal overflow remains semantic
`BoundExceeded` over `[00,04,03]`, and protected tag 7 remains structural BBR1
`UnsupportedFaultTag` with zero target bytes. The superseded 4/4 expectation cannot
re-enter through predecessor or PASS reuse.

## Full non-regression and gates

The successor changes only authority bindings. The pre-BBA proof identity remains
acyclic and excludes BBA, subject, implementation, candidate, target, build, and
postauthorization proof values. Typed RAST, shared-prefix ownership, exact counters,
bounds, halting, refusal/evidence channels, unsupported hard-refusal, and all
no-weakening/nonclaims remain unchanged.

The 25-row restoration campaign remains mandatory for later admission but is not a
prerequisite to a separately authorized nonadmitting DEV candidate opening.

The exact successor receives **DESIGN GO**. DEV expectation TEST GO, Smith
modification, implementation authorization, candidate inspection, restoration
qualification, admission, release, push, and production remain separately closed.
No production campaign, semantic expansion, handwritten Rust, or tool weakening is
authorized by this review.
