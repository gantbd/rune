# DirectC0TargetOwnerDevV2 join successor

Status: **immutable DESIGN successor for independent review; no source authorship,
source inspection, execution, TEST run, candidate, artifact use, or promotion is
authorized**.

## 1. Bounded delta and authority

This successor changes only the four joins identified by independent review
`73b21d55eeda4b587324e57ecec49e0e0dc9e941` and the applicable T1/T2 findings
in independent review `74f4b79dd4e5c6100406cf372b65c60cbc427d97`, evidence SHA-256
`409bbd5912780535850d842dc6ef1f6d5f12b335a2ee8cf93fe2b96412157c5f`.
It incorporates without change:

- DirectC0TargetOwnerDevV1 DESIGN commit
  `3c8704e9d35109370f4f6366bd0ba67496cb3248`, contract
  `c05de8e1ce842b0a92c5b81a0686f4c5fe16ac6f5989ae23979fd5c8227aaeed`,
  FSM `f62499ffc8728237952980c87b933eff8807075be7857271e41fc768300d8233`;
- pre-run v2 `40b69dff02a0e97c84c457441f6e366e6bef6843`;
- S1-S6 counterevidence `d6e6569937fea9a54a2554be7f3004ed939128bb`
  and `521d7df5d24e35ef6bbb43da3dbe2082c3ce07d0`;
- target-owner decision `0ed1a998470af0eb7b9eb5cb07eaf1e429bd4a44`;
- projection law `6844891b11f9ac5a927b4e97a333bf8714600b3a`;
- Rust target law `20f615644034c302566cc584856c405401c5da09`;
- candidate-blind TEST charter `8b4c6c62e9bda53386e982e50d15b60d8e127868`.
- candidate-blind TEST V2 authority commit
  `d98e8c7c5ef167b193d3e3f64d2cae46dae68e10`, charter
  `ecce0735ba019eae9dc739283be2a919b0ff5f3a6a78bdb5dd89f07f6985c102`,
  normative FSM `1a0a3bf27115d4e94e81a9c214533c4516fc5dfb87d929197ef65354655c07cd`,
  and non-normative GO-spine proof
  `71e166fafd59cb79c4a8d105d2cfe64eb00188ba24aa0c4c939bbe170f2fff57`.

All V1 replay, BBA1, RAST1, LayoutV1, rustfmt, rustc, identity, RTR1,
resource/halting, all-or-zero, two-run, quarantine, residual-TCB, and nonclaim
laws remain exact. V2 neither repairs nor extends Rune, Scry, Smith, or the target.

## 2. Exact primitives

All integers are unsigned big-endian. `U8`, `U16`, `U32`, and `U64` are fixed
width. `Digest32` is exactly 32 raw bytes. `Bytes(b)=U64(|b|)||b`.
`Text(s)=U16(|s|)||s`, where `s` is nonempty canonical ASCII. `Path` is Text
whose bytes use `/`, are relative, and have no empty, `.` or `..` component.
`Rows(xs)=U32(|xs|)||concat(xs)`. Every decoder consumes the complete input and
refuses unknown tag/version, duplicate or reordered field, noncanonical integer,
text, hex, or path, overflow, truncation, and trailing byte. No tag range is an
admission rule.

## 3. H1 — Mu-admitted bootstrap attachment

The outer projector program is not derived from Rune, Smith, BBA1, RAST1, or the
inner `src/lib.rs`. It is one one-time Mu-admitted bootstrap seed attachment. This
is the named C0 trust boundary, not a Boolean derivation claim.

After independent source authorship and static review, but before syntax check,
build, or execution, custody freezes exactly one regular file:

```text
generator/DirectC0TargetOwnerDevV1.rb
```

Custody first creates and verifies the exact inherited noncircular `DC0G1` over these
same source bytes. Its exact complete bytes, byte length not greater than 262144,
SHA-256, filename, this V2 contract/FSM identity, source-review identity, accountable
sponsor receipt, inherited `DC0G1`, and exact `DC0S2` identity are then joined as:

```text
DC0G2 = "DC0G2" || U16(2) || U64(source_length) ||
        Digest32(source_sha256) || Text("DirectC0TargetOwnerDevV1.rb") ||
        Digest32(v2_contract_sha256) || Digest32(v2_fsm_sha256) ||
        Digest32(source_review_sha256) || Digest32(mu_receipt_sha256) ||
        Digest32(dc0g1_sha256) || Digest32(dc0s2_sha256)
```

The attachment cannot read itself, derive its own identity, change after review,
or consume a replacement receipt. Custody checks the complete source against
`DC0G2` immediately before A and B; mismatch is pre-execution semantic HOLD and
spends no slot. Only one exact attachment identity can be admitted. Review or Mu
acceptance cannot waive a later Boolean mismatch.

The attachment wholly owns the exact outer source construction. Its independently
reviewed source must contain one total deterministic derivation of:

```text
direct-c0-builder-dev-v1.lineage.json
src/rust/smith/src/builder_projection.rs
src/rust/smith/src/main.rs
direct-c0-builder-dev-v1.payload.sha256   (DC0P1, excluding itself)
```

`builder_projection.rs` contains the bounded projector implementation whose
observable law is V1. `main.rs` is derived from the exact clean-baseline bytes by
one closed ordered integration plan embedded in the frozen attachment. Each plan
row binds byte offset, exact removed-byte length/digest, exact inserted bytes, and
resulting complete-file length/digest. Rows are nonoverlapping and applied in
strict ascending original offset; the complete baseline is consumed once. Missing,
duplicate, reordered, overlapping, stale, or surplus row refuses. The module bytes,
plan rows, and final `main.rs` bytes are therefore fixed by the one reviewed source
attachment, not invented during execution.

The attachment must also execute its owned inner projection law for every `DC0S2`
subject. Outer source bytes and inner target bytes remain distinct identity planes,
joined only by the joint custody law below. No claim says the outer source is a
Rune/Smith projection or that inner `src/lib.rs` is the outer module.

## 4. H2 — subject input and joint custody

Each run receives exactly four argv values and no environment-derived input:

```text
/usr/bin/ruby --disable-gems --
  generator/DirectC0TargetOwnerDevV1.rb
  input custody/DC0G1 custody/DC0G2
  input/req/direct-c0-target-owner-dev-v2-dc0s2.json run-a

/usr/bin/ruby --disable-gems --
  generator/DirectC0TargetOwnerDevV1.rb
  input custody/DC0G1 custody/DC0G2
  input/req/direct-c0-target-owner-dev-v2-dc0s2.json run-b
```

The physical command is one argv sequence; line breaks above are explanatory.
`argv[0]` and Ruby bytes/profile remain those frozen by pre-run v2. `run-a` and
`run-b` select separate single-use custody slots but never enter output identity.
The environment is cleared except the exact pre-run DEV values. No PATH lookup,
current-directory discovery, clock, randomness, network, stdin, or ambient file
is admitted.

The input root contains only the exact eight `DC0I1` paths plus the exact TEST V2
authority and its six materialized subject pairs:

```text
req/direct-c0-target-owner-dev-v2-dc0s2.json
subjects/00-empty-builder/fabric-v3.bin
subjects/00-empty-builder/scry-proof-id.bin
subjects/01-one-byte-append/fabric-v3.bin
subjects/01-one-byte-append/scry-proof-id.bin
subjects/02-bounded-slice-append/fabric-v3.bin
subjects/02-bounded-slice-append/scry-proof-id.bin
subjects/03-exact-full/fabric-v3.bin
subjects/03-exact-full/scry-proof-id.bin
subjects/04-overflow-refusal/fabric-v3.bin
subjects/04-overflow-refusal/scry-proof-id.bin
subjects/05-freeze-bytes/fabric-v3.bin
subjects/05-freeze-bytes/scry-proof-id.bin
```

`DC0S2` is not re-encoded into another subject codec. Its exact 151344 JSON bytes,
SHA-256, insertion-order entry identities, six subject ordinals, fabric/proof hex,
paths, sizes, digests, expectation pointers, expected channels, target identities,
profiles, tools, admitted tags, refused tags, and 266 ordered denial entries are
consumed verbatim. Each lowercase hex field materializes to the exact named file;
decoded size and SHA-256 must match before semantic use. Unknown, missing, duplicate,
reordered, normalized, or surplus JSON field or row refuses. The six positive subject
rows traverse A, B, postgeneration TEST, and stage 1 in order. The 266 denial rows are
executed once in order only by independent postgeneration TEST after sealed A/B.

For subject ordinals zero through five, `OOOO` is respectively the exact four-digit
ASCII decimal `0000`, `0001`, `0002`, `0003`, `0004`, or `0005`. The private inner
plane contains exactly:

```text
inner/OOOO/result.dcr2
inner/OOOO/target/Cargo.toml       only for target success
inner/OOOO/target/rustfmt.toml     only for target success
inner/OOOO/target/src/lib.rs       only for target success
inner/OOOO/target/manifest.dct2    only for target success
```

The result is:

```text
DCR2 = "DCR2" || U16(2) || U32(ordinal) || U8(channel) ||
       Digest32(dc0s2_sha256) || Digest32(dc0s2_entry_id) ||
       Digest32(fabric_sha256) || Digest32(proof_sha256) ||
       Bytes(terminal_bytes) ||
       Digest32(inner_manifest_sha256_or_zero) ||
       Digest32(builder_artifact_id_or_zero)
```

Channels are exactly `00 target-success`, `01 Scry-refused`, `02 BBR1-refused`,
and `03 RTR1-refused`. Target success has empty terminal bytes and nonzero manifest
and artifact identities. Refusal has exact canonical refusal bytes and two zero
identities. No other tuple is legal. Infrastructure inability never becomes DCR2.

`DCT2` is `"DCT2"||U16(2)||U32(3)` followed by the three bytewise path-sorted
rows `Path||U32(mode)||U64(size)||Digest32`; paths are exactly `Cargo.toml`,
`rustfmt.toml`, `src/lib.rs`, modes are exactly `00008180` (regular 0600), and
the digest covers complete file bytes.

The complete outer and inner planes are joined by:

```text
DC0J2 = "DC0J2" || U16(2) || Digest32(dc0i1_sha256) ||
        Digest32(dc0g1_sha256) || Digest32(dc0g2_sha256) ||
        Digest32(dc0s2_sha256) ||
        Digest32(dc0p1_sha256) || U32(6) ||
        Rows(all outer and inner regular files except DC0J2)

JointRow = Path || U32(mode) || U64(size) || Digest32(SHA256(file_bytes))
JointIdentityV2 = SHA256(complete DC0J2 bytes)
```

Rows are raw-path-byte sorted. DC0J2 includes the four outer files, every DCR2,
and exactly the success-dependent DCT2/target files. Directories are the unique
0700 prefixes; files are 0600, link count one, no xattrs. No other entry exists.

All byte/slot/trace/process/capture/outer/inner/receipt owners are reserved
all-or-zero before the first semantic step. One atomic custody transition exposes
the complete DC0J2 tree or zero files. A late subject, outer, manifest, receipt,
comparison, or cleanup failure exposes zero files and permanently quarantines all
owners. Every available digest remains in failure evidence.

A/B comparison emits:

```text
DC0C2 = "DC0C2" || U16(2) || U8(verdict) || U8(stage) ||
        U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
        Digest32(dc0s2_sha256) || Digest32(a_dc0j2_or_zero) ||
        Digest32(b_dc0j2_or_zero) || Digest32(dc0c1_or_zero) ||
        Digest32(first_expected_or_zero) ||
        Digest32(first_actual_or_zero)
```

Verdicts are exactly `00 GO-quarantined`, `01 HOLD-quarantined`, and
`02 INFRA-HOLD`. Stages are exactly `00 authority`, `01 attachment`, `02 subject`,
`03 outer`, `04 inner`, `05 joint-custody`, `06 comparison`, `07 cleanup`,
`08 stage1-build`, `09 stage1-invoke`, `0a stage1-compare`, and `0b evidence-seal`.
GO uses stage `0b` and both ordinals `ffffffff`; HOLD names the first exact mismatch;
INFRA-HOLD names the first unavailable observation and carries no fabricated actual.
No other tag or tuple is legal. All three verdicts are terminal and quarantined.
There is no retry, recovery edge, repair, replacement, third run, or HOLD-to-GO path.
The inherited comparator emits exact total `DC0C1` over the outer A/B plane first;
DC0C2 then frames its digest with both joint trees and never translates or replaces
its reason, ordinal, or available-digest law.

## 5. H3 — exact stage-1 Smith lifecycle

Stage 1 begins only after `DC0C2` has sealed A/B GO for the exact `DC0S2`.
Custody materializes baseline commit
`389954d2b61696fbc1551237abe2e8f84f39f3ba`, tree
`10df794113f3a400334e3eca96fa3fc302e5aadf`, and full-tree-list digest
`8825b2612f0ca794b3f0d7de9309957845785897b8763266bef56332c21b084a`
into a fresh empty `stage1/work` root. It verifies every path, mode, and byte.

Exactly two outer payload files overlay the baseline:

```text
src/rust/smith/src/builder_projection.rs   create only
src/rust/smith/src/main.rs                 replace exact baseline file
```

The lineage and DC0P1 are evidence inputs and are never overlaid. No other path,
mode, or byte may differ. Custody records the complete post-overlay tree before
build.

The admitted Cargo executable is the content-addressed 31,232,696-byte executable
with SHA-256 `c512bff73c86143b557463f021d0c3d5b0490d97d65040ba59ea2b3427784758`;
Rustc and the loader/sysroot closure are exactly those in the Rust target authority.
From the stage1 custody root, with environment cleared then set only to the frozen
toolchain and target-law values, the one build argv is:

```text
toolchain/cargo build --frozen --offline --release --target aarch64-apple-darwin
  --manifest-path stage1/work/src/rust/Cargo.toml
  --package smith --bin smith --target-dir stage1/build
```

The physical argv has no line break. Cargo registry/cache inputs are an exact
read-only closure frozen before source authorship; missing material is INFRA-HOLD,
never network access or semantic refusal. Only one build attempt exists. Nonzero
status, excess output/resource, missing/extra build artifact, or cleanup failure is
HOLD when contradictory evidence exists and otherwise INFRA-HOLD.

The sole executable is
`stage1/build/aarch64-apple-darwin/release/smith`. Custody streams its complete
bytes once and computes:

```text
Stage1SmithExecutableIdV2 = SHA256(Frame(
  "direct-c0-stage1-smith-executable-v2",
  Digest32(baseline_tree), Digest32(dc0p1_sha256),
  Digest32(post_overlay_tree_sha256), Digest32(cargo_sha256),
  Digest32(rustc_sha256), Digest32(executable_sha256), U64(executable_size)))
```

For every one of the six DC0S2 subject rows in order, exactly one fresh output root
is created and one argv is invoked. `NN-NAME` is exactly the materialized path
component listed in H4; `OOOO` is its exact four-digit ordinal defined above:

```text
stage1/build/aarch64-apple-darwin/release/smith builder-projection-dev-v2
  --fabric stage1/subjects/NN-NAME/fabric-v3.bin
  --proof stage1/subjects/NN-NAME/scry-proof-id.bin
  --subject-authority stage1/authority/direct-c0-target-owner-dev-v2-dc0s2.json
  --subject-ordinal NN
  --output stage1/results/OOOO
  --receipt stage1/receipts/OOOO.dcs1
```

The physical argv has no line break. Stdin is closed. Stdout and stderr must be
empty on semantic success/refusal; capacity overflow is HOLD. `DCS1` is:

```text
DCS1 = "DCS1" || U16(2) || U32(ordinal) ||
       Digest32(stage1_executable_id) || Digest32(dc0s2_sha256) ||
       Digest32(dc0s2_entry_id) || Digest32(fabric_sha256) ||
       Digest32(proof_sha256) || Digest32(stage1_result_tree_sha256) ||
       Digest32(stage0_result_tree_sha256) || U8(compare_result) ||
       U32(first_row_or_ffffffff) ||
       Digest32(first_expected_or_zero) || Digest32(first_actual_or_zero)
```

`compare_result` is exactly `00 equal` or `01 different`. Complete equality covers
result DCR2 bytes, terminal BBR1/RTR1/Scry bytes, every target path/mode/size/byte,
DCT2, target manifest identity, `BuilderRustArtifactId`, deterministic counters,
and the complete subject result tree. A digest-only, selected-file, source-only, or
normalized comparison is illegal. First difference is raw-path-byte then field/byte
order. After all subjects, the complete stage-1 results tree, receipt set, executable,
build outputs, overlay tree, A/B trees, and evidence are permanently quarantined.

## 6. H4 — exact subject authority

The candidate-blind subject authority is exactly:

- commit `d98e8c7c5ef167b193d3e3f64d2cae46dae68e10`;
- path `req/direct-c0-target-owner-dev-v2-dc0s2.json`;
- 151344 exact bytes;
- SHA-256 `8dc12e60bf9768a6723e7ad84e6f5de963fe9b92b7f3f827c85f0dbba2992e8d`;
- format string `DC0S2`, version 2;
- exactly six ordered positive subjects: `empty-builder`, `one-byte-append`,
  `bounded-slice-append`, `exact-full`, `overflow-refusal`, `freeze-bytes`;
- exactly 266 ordered, individually content-addressed denial/mutation rows;
- verifier profile `7d91bdcb2ba9397655d6ac61319cd4ff1bc639ce7716b6c77ed76b816a93f930`;
- comparison-adapter profile
  `deff28b918ae95a70d5f8103238f650400a798fffa7a8fd9412bf896c4643285`.

These bytes are incorporated verbatim and are not rewritten into the explanatory
binary primitives used for V2 custody receipts. Each `entry_id` is recomputed exactly
as the authority specifies from UTF-8 `JSON.generate(row without entry_id)` with the
stored insertion-order keys. All six subject rows traverse seed A, seed B,
postgeneration expectation TEST, and stage 1 in the stored order. Every one of the
266 registry rows is observed once in stored order by postgeneration TEST. A subject
or denial failure stops later rows. No favorable subset, alternate manifest,
reordering, batching difference, wildcard, range, “at minimum,” future addition, or
candidate-selected case is legal. Changing one byte requires a new TEST and DESIGN
successor before source authorship.

## 7. T2 — exact sparse RAST tags

The only admitted RAST node tags are exactly:

```text
00 01 02 03 04 05 06 07 08 09 0a 0b 0c 0d 0e 0f
10 11 12 13 14 15 16 17 18 19 1a
20 21 22 23 24 25 26 27 28
30 31 32 33 34 35 36 37 38 39 3a 3b 3c 3d 3e 3f
40 41 42 43 44 45 46 47 48 49
```

Tags `1b 1c 1d 1e 1f 29 2a 2b 2c 2d 2e 2f` and every other U8 value are
unassigned and refuse at the first tag byte. No range, alias, normalization, or
reserved-tag acceptance exists. TEST V2 must carry one exact denial row for every
unassigned or otherwise unknown tag it claims to observe; T1 executable TEST and
mutant identities remain TEST V2 work, not a DESIGN claim here.

## 8. Terminal semantics and nonclaims

GO-quarantined means every DC0S2 subject passed exact A/B and stage-1 complete-tree
equality and all evidence is sealed in permanent quarantine. HOLD-quarantined means
one exact semantic, identity, custody, or comparison mismatch exists. INFRA-HOLD
means an admitted observation was unavailable without a contradictory actual value.
All three are absorbing terminal verdicts for that run. No human, successor, or
recovered infrastructure can mutate the verdict; a later attempt requires a new
source/design identity and new separately authorized slots.

This successor authorizes no source/code, source inspection, syntax check, execution,
A/B, stage-1 build, tool invocation, TEST, candidate, artifact use, platform
hardening, Rune/Scry/Smith change, target/projection-law change, restoration,
admission, promotion, release, production, push, callable-owner, self-hosting,
fixed-point, DDC, or correctness claim. The bootstrap attachment is explicitly Mu,
its downstream deterministic checks are Boolean, and missing observation remains
neither.
