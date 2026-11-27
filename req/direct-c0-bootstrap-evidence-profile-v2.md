# DirectC0BootstrapEvidenceProfileV2

Status: **P10 BOOLEAN PROFILE FROZEN / DEV / NONOPENING.** The human sponsor chose
Option 1: close only the shared Boolean evidence authority. Source authorship,
candidate execution, examiner implementation, admission, and platform hardening
remain closed.

## 1. Authority and scope

This profile is the sole owner of the successor byte grammar consumed verbatim by
TEST and later DESIGN. It resolves codec/version ANDONs
`e93482f54ea6502d6c78f7b5591602300b8d8b30` and
`98bc3022aafccf29a435a931384761315037f1f7` by minting only new version-5 magics.
No V2, V3, or draft-V4 magic identifies these bytes.

It binds:

- reproducible DEV baseline commit
  `f3f53d54f4d3786c88744d4ad1b8138797feaa01`, evidence SHA-256
  `e557fb4e0bcd245f2233ce62f5f8fc629a3557dc2a66e222c7aefd1806a8c8d6`;
- independent Oracle review
  `f1fbfefd4c1fc2e7203b6fc1d14d0451d759246f`;
- admitted source baseline commit/tree
  `389954d2b61696fbc1551237abe2e8f84f39f3ba` /
  `10df794113f3a400334e3eca96fa3fc302e5aadf`; and
- TEST V3 public authority 18,805 bytes/SHA-256
  `79f18e64fc65f49cfd17d6d94dab549abacb2c39e47d755d878544a1ea890389`
  and sealed authority 266,286 bytes/SHA-256
  `f2f8ad2142a6effd11005d27cea3900ad4eb6e588d24aee8219cebf4ff01a275`.

The baseline proves an exact 74-row offline closure and four byte-identical Smith
executables. It does not prove complete Cargo-tree reproducibility, hermeticity,
supply-chain independence, admission, or source correctness.

## 2. Canonical primitives and refusal

All integers are unsigned big-endian. `Digest32` is 32 raw bytes. `Bytes` is
`U32(length)||bytes`; `Path` is Bytes containing a nonempty canonical ASCII relative
`/` path with no empty, `.`, `..`, leading/trailing slash, NUL, or backslash.
`Zero32` is 32 zero bytes. Lists carry an exact U32 count. Rows sort by the raw byte
tuple named by their codec.

Every decoder is complete-input. Wrong magic/version, unknown tag, noncanonical
Boolean, overflow, truncation, duplicate, missing/extra/reordered field or row,
invalid path, unsorted list, or trailing byte refuses with zero advancement.

## 3. One tree, Cargo, and build grammar

```text
DCTREE5 = "DCTREE5" || U16(5) || U32(row_count) || TreeRow5*
TreeRow5 = Path || U8(kind) || U32(mode) || U64(size) ||
           Digest32(content) || Bytes(link_target_or_empty)
```

Rows cover every entry beneath the named root and sort by raw Path. Kind is `00`
directory, `01` regular file, or `02` non-following symbolic link. Directory is mode,
zero size, SHA256(empty), empty link target. File binds complete byte size/digest and
empty link target. Symlink mode is exactly `U32BE(0x0000a000)`; size and Bytes length
equal literal target length, digest hashes literal target bytes, and the target is
never resolved, traversed, normalized, or used as authority. Hard link, xattr,
device, socket, or other kind refuses. Tree identity is only SHA256(exact DCTREE5).

```text
ClosureRow5 = U8(source_kind) || Bytes(name) || Bytes(version) ||
              Bytes(source_or_relative_path) || Digest32(identity)

ToolRow5 = U8(role) || Bytes(location) || U32(mode) || U64(size) ||
           Digest32(content) || Bytes(version)

EnvironmentRow5 = Bytes(name) || Bytes(value)

DCCARGO5 = "DCCARGO5" || U16(5) ||
  Bytes(baseline_commit_ascii) || Bytes(baseline_tree_ascii) ||
  Digest32(cargo_lock) || U32(closure_count) || ClosureRow5* ||
  U32(tool_count) || ToolRow5* ||
  Digest32(authority_DCTREE5) || Digest32(toolchain_DCTREE5) ||
  Digest32(cargo_home_DCTREE5) || Digest32(work_DCTREE5) ||
  Bytes(sdk_root) || Bytes(sdk_identity) || Bytes(target_triple) ||
  U32(environment_count) || EnvironmentRow5* ||
  U32(metadata_argv_count) || Bytes(metadata_argv)* ||
  U32(build_argv_count) || Bytes(build_argv)*
```

Closure rows sort by `(name,version,source_or_relative_path)`. Source kind is `00`
workspace path, `01` registry, `02` git. Registry identity is the exact lock checksum;
workspace identity is its complete package DCTREE5; git identity is the exact commit.
The bound DEV closure is exactly 74 rows: 68 registry, six workspace, zero git;
canonical closure SHA-256
`6ade0598d6d468051094736bbc0541c702239a8a011fc7e39f73b8943bb48d3a`.
Metadata package-set SHA-256 is
`afc2dcc871eb81f4e7c6b6bc9ec4f28bd4d9e315a75b45804aca037d032d2425`.

Tool roles occur once in order: cargo, rustc, rustc-driver, rustfmt, linker, tags
`00..04`. Locations for tags `00..03` are canonical relative authority paths under
the Path text law; linker location is one canonical absolute ASCII DEV-TCB path and
is not discovered or normalized. Environment rows sort by raw name and are unique.
Metadata/build argv are
literal argv values, never shell text. No network, PATH lookup, default Cargo home,
host discovery, optional row, or post-run mutation is authority.

```text
DCBUILD5 = "DCBUILD5" || U16(5) || U32(row_count) || BuildRow5*
BuildRow5 = Path || U8(kind) || U32(mode) || U8(identity_rule) ||
            U64(max_size) || Digest32(fixed_digest_or_Zero32)
```

Rows sort by Path and completely allowlist the observed build root. Identity rule is
`00 fixed`, `01 observed-and-sealed`, or `02 absent-before-success-then-observed`.
Kind is `00 directory` or `01 regular file`; symlink and every other kind refuse.
Fixed requires nonzero digest; the other rules require Zero32 in authority and one
exact observed digest in evidence. No glob, regex, prefix, optional row, unlisted
output, normalization, or exclusion is legal.

## 4. One successor receipt family

```text
DCK5 = "DCK5" || U16(5) || U32(subject) || Digest32(public_entry) ||
  U64(regions_reserved) || U64(reserved_bytes) ||
  U64(operations_attempted) || U64(operations_committed) ||
  U64(payload_byte_work_charged) || U64(payload_bytes_committed) ||
  U64(freezes_committed) || U64(bound_refusals) ||
  U64(collection_saturated) || U64(semantic_trace_events) ||
  Digest32(SHA256(all preceding DCK5 bytes))

DCR5 = "DCR5" || U16(5) || U32(subject) || U8(channel) ||
  Digest32(public_manifest) || Digest32(public_entry) || Digest32(fabric) ||
  Digest32(proof) || Bytes(terminal) || Digest32(DCK5) ||
  Digest32(DCT5_or_Zero32) || Digest32(result_DCTREE5_or_Zero32) ||
  Digest32(artifact_or_Zero32)

DCT5 = "DCT5" || U16(5) || U32(subject) || Digest32(public_entry) ||
  U32(target_row_count) || Digest32(target_DCTREE5) || Digest32(DCK5) ||
  Digest32(builder_artifact_or_Zero32)

DCJ5 = "DCJ5" || U16(5) || Digest32(profile) || Digest32(public_manifest) ||
  U32(subject_count) || Digest32(complete_joint_DCTREE5)

DCA5 = "DCA5" || U16(5) || U8(result) || U8(stage) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(public_manifest) || Digest32(a_DCJ5_or_Zero32) ||
  Digest32(b_DCJ5_or_Zero32) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32)

DCE5 = "DCE5" || U16(5) || U8(result) || U8(stage) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(expected_or_Zero32) || Digest32(actual_or_Zero32) ||
  Digest32(expected_DCK5_or_Zero32) || Digest32(actual_DCK5_or_Zero32)

DCS5 = "DCS5" || U16(5) || U32(subject) || U8(compare_scope) ||
  Digest32(stage1_executable) || Digest32(public_manifest) ||
  Digest32(public_entry) || Digest32(stage0_DCK5) || Digest32(stage1_DCK5) ||
  Digest32(stage0_DCTREE5) || Digest32(stage1_DCTREE5) ||
  Digest32(stage0_artifact) || Digest32(stage1_artifact) || U8(compare) ||
  U32(first_row_or_ffffffff) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32)

DCC5 = "DCC5" || U16(5) || U8(verdict) || U8(stage) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(profile) || Digest32(public_manifest) ||
  Digest32(DCA5_or_Zero32) || Digest32(examiner_tree_or_Zero32) ||
  Digest32(stage1_tree_or_Zero32) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32)
```

DCR5 channels are `00 target-success`, `01 Scry-refused`, `02 BBR1-refused`,
`03 RTR1-refused`. `collection_saturated` is U64 zero or one. DCA5 results are
`00 equal`, `01 different`, `02 unavailable`; only immutable equal is nonterminal
and releases only the single-use sealed-examiner capability. DCE5/DCS5 compare is
`00 equal`, `01 different`. DCS5 scope is `00 complete-tree` or `01 DEV-final-
artifact`; scope 01 still binds both complete tree hashes and never claims their
equality. DCC5 verdict is `00 GO-quarantined`, `01 HOLD-quarantined`, or
`02 INFRA-HOLD`; each is absorbing and has no outgoing transition.

The shared stage table is exact: `00 authority`, `01 profile`, `02 public-subject`,
`03 outer`, `04 inner`, `05 counters`, `06 joint-custody`, `07 A/B-compare`,
`08 A/B-cleanup`, `09 sealed-release`, `0a postgeneration`, `0b stage1-build`,
`0c stage1-invoke`, `0d stage1-compare`, `0e evidence-seal`, `0f final-cleanup`.
Equal DCA5 uses stage `08`; GO DCC5 uses stage `0f`; both ordinals are `ffffffff`.
First difference orders by stage, subject, raw Path row, field, then byte. No other
stage or precedence is legal.

## 5. Runtime-examiner interface, not implementation

```text
DCXP5 = "DCXP5" || U16(5) || U64(sequence) || U8(port) ||
        Digest32(profile) || Digest32(capability_or_Zero32) ||
        Digest32(payload)

DCX5 = "DCX5" || U16(5) || U64(sequence) || U8(event) ||
       U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
       Digest32(input_receipt_or_Zero32) ||
       Digest32(output_receipt_or_Zero32) ||
       Digest32(previous_event_or_Zero32) ||
       Digest32(SHA256(all preceding DCX5 bytes))
```

Ports are exact tags: `00 profile`, `01 public-authority`, `02 A/B-equality`,
`03 sealed-capability`, `04 subject-result`, `05 denial-program`, `06 stage1-result`,
`07 evidence-owner`, `08 settle`. Port sequence is strictly increasing, capability is
Zero32 except sealed-capability and its later consumers, and a capability is accepted
once only after equal DCA5.

Events are exact tags in order: `00 profile-verified`, `01 public-verified`,
`02 ab-equal`, `03 sealed-released`, `04 subject-examined`, `05 denial-examined`,
`06 stage1-compared`, `07 evidence-sealed`, `08 terminal-emitted`. Repeated subject,
denial, and stage1 events follow authority order; every other tag occurs once. The
first event has Zero32 predecessor; each later event binds the prior exact DCX5.
Terminal-emitted binds DCC5 and is last.
DCXP5 identity is SHA256(exact complete DCXP5 bytes).

The examiner consumes exact profile/public bytes, equal DCA5, the single-use sealed
capability, ordered DCR5/DCT5/DCK5/DCTREE5 evidence, 266 sealed denial programs,
DCCARGO5/DCBUILD5, DCS5, and all-or-zero bounded owners. Contradiction produces HOLD;
unavailable observation produces INFRA-HOLD. MELT, RED/USE, golden signals, logs, and
traces are descriptive only and cannot affect bytes, event order, state, first
refusal, or verdict.

There is no source-write, candidate-choice, repair, retry, replacement, network,
clock, random, shell, compiler, or promotion port. No examiner implementation or
executable identity is authorized or claimed by this profile.

The inherited candidate-blind authority remains exact: six ordered public subjects,
266 ordered sealed byte-operation programs, and sparse U8 tags partitioned into 62
admitted and 194 refused. Seed A and B receive exactly five Ruby ARGV values after
the script: input root, DC0G1, DC0G2, public manifest, and run selector. The sealed
authority, its path, digest, expectations, mutations, denials, verifier values, and
receipts are absent from seed and stage1 namespaces before equal DCA5.

## 6. Bound DEV baseline and honest nonclaim

The frozen DEV baseline binds:

- closure/config SHA-256
  `6ade0598d6d468051094736bbc0541c702239a8a011fc7e39f73b8943bb48d3a`;
- metadata JSON 307,316 bytes/SHA-256
  `888b7f27d676e0dbd261fc7cf28e583621aa4bc5a7f0a5c52b7d781ec885c5a2`;
- 68-row archive manifest SHA-256
  `7ba8d39a2ebd1b418ea5dd3b356924e7c36a0675f62f69bc574b348cba4ff60e`;
- 68-row index manifest SHA-256
  `4b677ab4d0aa72f9a990638e16d227badd862a3ac9e1fc71c9a247c12ac34b95`;
- five-row tool manifest SHA-256
  `48c2133bacfaaf1160d36242e6d14e691a37dfd201b0f7ddaea3834bc2393c78`;
- final Smith mode 0755, 3,971,600 bytes, SHA-256
  `54878df50395225549bdb3008bbe61697e4cf9f693fc1b05ac2ac2c50a396b08`;
  four clean builds and four byte-equal comparisons.

All four complete build trees have 557 rows and 68,132 DCTREE4 bytes but retain four
different identities:

```text
671f5bb966ddbebc848ad623ae4f93966834af0ba00b67f45e59146f64ee78f3
54f106f88b393a6caa991270034903ed2d4269e6312c41f0b914a2c55f9b1c0d
d78c7b298a2d5e0d7183db6078d0da525748384d935c18877bb7a67dc69fbe92
3a3d84c1cecad1b57f4a9feef782d13d568d3114a9c1694f62568a96c3dac9c3
```

They are evidence under predecessor DCTREE4, not re-encoded or claimed as DCTREE5.
The profile binds reproducible final Smith bytes only. It does not normalize, exclude,
or claim equality for Cargo/rustc intermediates. Complete-tree reproducibility and
admission remain HOLD.

## 7. Nonopening law

This Boolean profile is ready for TEST to consume verbatim. It authorizes no source
authorship/reveal/inspection, candidate or seed, examiner implementation, A/B,
mutation execution, stage1, artifact use, trust-root attachment, admission,
restoration, platform hardening, promotion, release, production, push, or
self-hosting claim. Any such transition is a separate human-sponsor Mu gate.
