# DirectC0BuilderDevV1 source/custody independent review v1

Status: **CUSTODY/SOURCE HOLD; no Ruby execution, A/B attempt, comparator run,
candidate, or promotion authorized**.

## Immutable subject

This static review examined unexecuted source tranche commit
`a70f0597ec5b5c91c13a412765034251279d75dc`:

- generator `dev/direct-c0-builder-dev-v1/DirectC0BuilderDevV1.rb`, 21,978
  bytes, SHA-256
  `0d4f967ae63ab099a4c0e13df8869cb06d83dcfd3e7a8bcc7737eae69dad6bc7`;
- comparator `dev/direct-c0-builder-dev-v1/DirectC0PayloadComparatorV1.rb`,
  7,925 bytes, SHA-256
  `280e6c558647019444f35ba409217b8aeb05af239b846e925108faf18e2f6276`;
- custody request SHA-256
  `51a51fe1cefcf8da39d1146fa78572d542e2c017cc0f2448e721d5f7e413072c`;
- custody FSM SHA-256
  `107d8c8a99ea03de7749c32b4ee7522bef0517ecadec76a915013b0c36eae83e`.

The files were read as inert bytes. Ruby was not invoked or syntax-checked;
no output root, Rust, TEST input, or attempt state was created or consumed.

## Custody facts that close

- Reported complete source sizes and SHA-256 values reproduce.
- The frozen `DC0G1` hex decodes to exactly 72 bytes and independently
  reproduces SHA-256
  `dc361b1b785d1f8beaf1a65fd3225554adb7025ac4c2e0dbd1cd0cde50538430`.
  Its embedded size, digest, version, and filename match the frozen generator.
- Generator inputs are the exact eight v2 paths, sizes, and digests; TEST files
  are not source dependencies.
- The generator uses the custody-supplied `DC0G1` rather than reading its own
  source. Lineage construction is therefore noncircular.
- Output paths are the exact three manifest-listed payloads plus `DC0P1`, under
  the exact four directory paths. Writes are create-only and total payload size
  is checked before output-root creation.
- A, B, and comparator commands retain the v2 order. A/B single-use accounting,
  current mutant count zero, separate comparator child budget, quarantine, and
  zero promotion remain external custody gates.
- A separate sponsor receipt and execution GO are explicit prerequisites; this
  authorship commit does not open either slot.

These closures do not overcome the following exact source/custody defects.

## S1. The generator does not replay the canonical fabric law

`parse_form` searches the complete fabric as text for a return marker and one
supported expression substring. It does not parse the complete canonical
fabric, bind the selected expression to `EntryFunctionId`, verify entry
membership/multiplicity/role/result, reject a second builder, or require that
all surrounding syntax is canonical and consumed.

The supplied proof identity is a public hash equation; it is not evidence that
Scry ran. A caller can recompute it for malformed bytes containing one accepted
substring. The generator then accepts those bytes even though the frozen law
requires Smith to independently replay resolution, type, affine, feature, and
complete-input checks. Appended unrelated text or a second supported builder is
an immediate static counterexample.

The unsupported scan is also category-ordered (`helper`, `call`, `alias`,
`fold`, `branch`) rather than canonical source ordered. If two unsupported
features appear in the opposite source order, the emitted BBR does not follow
the frozen first-failure law.

This is a Boolean semantic-boundary failure, not missing production depth.

## S2. Literal append accepts an impossible typed source

Append parsing checks only `K in 1..4`, even hex length, and payload length at
most four. It never checks the frozen requirement `|B| <= K`.

For example, an authored `K=1` literal containing two bytes can reach successful
append when `N>=2`, or semantic `BoundExceeded` when `N=1`. The authority instead
requires a structural/static refusal before BBA construction because the
literal does not inhabit `bounded-bytes<1>`. This changes both channel and
first-failure semantics.

## S3. `DC0C1` discards available manifest identities on failure

The comparator correctly computes `am` and `bm` before complete-byte and
lineage comparisons. Its `Mismatch` rescue nevertheless returns empty `am` and
`bm` for every mismatch. Consequently a byte or lineage mismatch emits 32 zero
bytes for both A/B manifest-digest fields even though both exact `DC0P1` values
were available.

Pre-run v2 permits the zero digest only when the digest is unavailable. The
receipt must retain each manifest digest once captured and zero only the
specific unavailable value. Otherwise counterevidence loses the identities of
the compared payloads and two compliant comparators can produce different
receipts for the same failure boundary.

## Verdict and recovery

**HOLD.** Do not issue a sponsor execution receipt and do not run A, B, or the
comparator. A source successor must:

1. replace substring recognition with a total complete-input replay of the
   exact bounded fabric/entry/type/affine/feature law and frozen first-failure
   order;
2. enforce `|B|<=K` before semantic append/overflow classification; and
3. preserve already available A/B manifest digests in every `DC0C1` failure
   receipt.

Any correction changes source identity and `DC0G1`, so all source/custody
identities require a fresh immutable successor and independent review. No prior
source PASS may be reused.

## Nonclaims

This review authorizes no repair, Ruby execution, syntax/build test, generated
Rust, A/B slot transition, comparator execution, TEST/mutant access, candidate,
repository overlay, promotion, implementation Rune, Smith self-projection,
restoration, admission, release, production, or push.
