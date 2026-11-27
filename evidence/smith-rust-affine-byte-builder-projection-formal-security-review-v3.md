# Smith Rust affine byte-builder core projection — formal/security review v3

Verdict: **DESIGN HOLD / SHARED-PREFIX REFRAME SOUND / FOUR NARROW GAPS**.

## Exact subject

- reviewed design commit: `d7d83173621477b7ea1af2902a0214cd7f83fda2`;
- contract SHA-256:
  `5c28e4b453b6e63e3c9f28fadedc9fd43679cbe763ce7d6f4059b9e6fe70256a`;
- FSM SHA-256:
  `bbfb23e1b4d16450c0546199c470dbc29c7f04a98adca04c10d51a1b2a7a3c18`;
- Scry IR SHA-256:
  `f6adfa4fce61b2c0825a23c2099ff7c80a50b75c4d3f4fca8244492e67f42b9f`;
- controlling formal/security counterevidence:
  `ff941805d9e4b9aa8728e807cb980b30eb7f556a` / SHA-256
  `f451d6cfa1d173c79930131dd32a89d92cb3f5ec0c45a8ad6ce23c1082bc9b2b`.

No Rune, Scry, Smith, Rust, TEST, candidate, generated artifact, or restoration byte
was authored, modified, or inspected as candidate material.

## Material closures

The independently authored successor materially closes the prior six-gap family:

- BBQ1 binds target law, mode, entry, complete fabric, and exact Scry proof identity;
- source-to-BBA forms, sequences, identities, traversal, and duplicate replay are
  explicit;
- protected fault modes hard-refuse before BBA/RAST with zero target bytes;
- the public function takes structural `&'s mut [u8;M]` backing and returns only a
  shared `&'s [u8]` over exact canonical prefix `0..4+L`;
- Rust borrowing prevents mutation while any returned shared alias remains, the slice
  cannot outlive backing, no tail/mutable alias is exposed, and normal settlement
  legitimately returns caller ownership after the last shared borrow ends;
- the exact first eight builder counters, saturation, and zero trace are restored;
- complete RAST roots and operation-specific bodies are enumerated using inherited
  target nodes, with no raw Rust, unsafe, allocator, template, or new renderer;
- runtime backing/index capacity is structural, eliminating the invented resource
  refusal; and
- BBR1 deterministic refusal and BBE1 external evidence channels are separated, with
  the complete 25-row Smith restoration obligation preserved.

The MD subset remains honest: tag 7 and unsupported/dynamic forms produce zero target
bytes and no quarantine lowering, without changing the upstream builder law or
claiming full BuilderDevSmokeV1 completion.

## R1 — overflow source has the wrong declared result type

Ordinary request validation requires the selected bound-only function to return
`(bounded-bytes N)`. The admitted `AppendOverflow` source is defined as a bare
`builder-append`, whose static result is `(byte-builder N)`, because it omits the outer
`builder-freeze` present in successful append forms.

Static typing cannot assume the append will refuse and waive the function's declared
return type. Under the contract's own first-failure order this source must fail entry
result validation before BBA derivation, so the promised runtime `BoundExceeded` row is
unreachable. The typed source/BBA sequence must preserve the outer freeze while still
making the append overflow the terminal runtime event.

## R2 — global static proof excludes the supported overflow row

Section 8 requires, before RAST, proof that every `Lnext<=N`; failure emits BBR1
`StaticProjectionBound`. Section 4–6 simultaneously admit `AppendOverflow` exactly when
`|B|>N` and generate a runtime `BuilderOutcomeV1::Refused` with semantic `BoundExceeded`
and `Hb`.

The static proof must distinguish write-safety/resource bounds from the intentional
semantic capacity-refusal row. It must prove no payload write occurs and that all
constructed refusal/counter values are bounded, while not reclassifying the designed
runtime `Lnext>N` outcome as projection refusal.

## R3 — BBR1 remains incomplete and restoration-owned twice

The outer BBR1 shape and most registries are improved, but exact bytes remain
underdetermined:

- `AuthorityMismatch` has no closed detail registry for Rust-target identity,
  FabricId, Scry proof identity, and subject binding;
- entry membership/multiplicity/role/result failures lack exact observed/limit rules
  and node/sentinel disposition;
- nonnumeric mismatch rules do not cover missing, duplicate, or semantic authority
  cases; and
- atom 07 `RestorationUnavailable` is retained even though section 8 states missing
  restoration custody is BBE1/HOLD and never BBR1.

Each legal atom/detail/node/observed/limit/phase tuple and every impossible combination
must have one owner. Host/restoration custody cannot be both deterministic projection
refusal and external qualification failure.

## R4 — affine-negative sources cannot carry a successful proof identity

BBQ1 and `BuilderSourceSubjectId` require an exact successful Scry proof identity.
Stale/duplicate owner, double-freeze, and unconsumed-owner sources are statically
affine-invalid and therefore have no successful proof identity. The design nonetheless
claims Smith emits BBR1 `AffineUseInvalid` for those sources.

The boundary must choose one exact lawful path: Scry owns the affine refusal before a
BBQ/BBA request exists, or a separately versioned negative-proof/request envelope binds
the failed proof and permits Smith to reproduce it. A valid positive proof identity
cannot be invented for an invalid source, and a sentinel cannot be inferred.

## Gate and nonclaims

DESIGN GO and TEST GO remain held only on R1–R4. A focused successor may retain the
shared-prefix design, static core subset, zero-byte unsupported refusals, inherited
RAST/toolchain, and restoration scope. No production-scale campaign or tag-7 lowering
is required for this closure. Fresh independent review is required before code.

This HOLD authorizes no repair, handwritten Rust, raw target text, template, callback,
Rune/Scry/Smith weakening, general backend, CompilerRune, C0, BSM2, state-fold, DDC,
admission, release, push, or production. The complete builder law and deferred
qualification remain unchanged.
