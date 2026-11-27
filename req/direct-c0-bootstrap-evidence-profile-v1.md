# DirectC0BootstrapEvidenceProfileV1

Status: **DESIGN DRAFT / observation-only. This is the sole shared successor codec
authority. Final freeze is prohibited until independent custody returns two isolated
equal baseline observations. This immutable draft authorizes only that observation
and may be superseded only by the final attachment-bound freeze. No candidate source,
overlay, admission, or candidate execution is authorized.**

## Authority and boundary

TEST and later DESIGN V4 consume this profile verbatim; neither may redefine a
magic, version, field, order, width, digest preimage, refusal, or terminal meaning.
It binds admitted baseline commit `389954d2b61696fbc1551237abe2e8f84f39f3ba`,
tree `10df794113f3a400334e3eca96fa3fc302e5aadf`, and full-tree-list SHA-256
`8825b2612f0ca794b3f0d7de9309957845785897b8763266bef56332c21b084a`.
It preserves TEST V3 public/sealed separation and exactly three verdicts:
GO-quarantined, HOLD-quarantined, and INFRA-HOLD. It supersedes conflicting V3
codec prose only after freeze; it is not DESIGN V4.

## Canonical primitives

Integers are unsigned big-endian. `Digest32` is 32 raw bytes. `Bytes` is
`U32(length)||bytes`. `Path` is Bytes containing nonempty canonical ASCII relative
`/` paths: no empty, `.`, `..`, leading/trailing slash, NUL, backslash, or
normalization. `Zero32` is 32 zero bytes. Every decoder is complete-input and
rejects wrong magic/version, unknown tag, noncanonical Boolean, overflow,
truncation, extra/reordered/duplicate field or row, bad path/order, or trailing input
before semantic advancement.

## Tree, Cargo, and build authority

```text
DCTREE4 = "DCTREE4" || U16(4) || U32(row_count) || TreeRow4*
TreeRow4 = Path || U8(kind) || U32(mode) || U64(size) ||
           Digest32(content) || Bytes(link_target_or_empty)
```

Rows are strict raw-path order and cover every entry below the root. Kind is `00`
directory, `01` regular file, or `02` symbolic link. Directories have size zero,
SHA256(empty), and empty link target. Files bind complete bytes and have empty link
target. A symlink has exact mode 120000; size is its literal target byte length,
content is SHA256(literal target bytes), and link target is
`U32BE(target_byte_length)||literal_target_bytes` by the canonical `Bytes` law. The
mode field is exactly `U32BE(0x0000a000)` (Git octal `0120000`, decimal 40960);
host `lstat` permission suffixes such as `0120755` are not semantic input. It is
never resolved, traversed, normalized, or used to admit the target. Hard link, xattr,
device, socket, unknown kind, missing/extra/reordered row, escaping row path, or
trailing byte refuses. Tree identity is only
`SHA256(exact DCTREE4 bytes)`.

The admitted baseline has exactly these 15 symlink rows in raw-path order:

| Path | Target bytes | Length | SHA-256 |
| --- | --- | ---: | --- |
| `bin/corpus_check` | `../src/ocaml/_build/default/corpus_check.exe` | 44 | `f86a0084eb24ee84a0dd0562b20f62d7c02709a5c1c83bcb193119b1930b12e8` |
| `bin/distinguishability_prover` | `../src/ocaml/_build/default/distinguishability_prover.exe` | 57 | `53f4a520208baadcd814657547c9a2bb84a1430e23513e71e709032501c8bb41` |
| `bin/flow_export` | `../src/ocaml/_build/default/flow_export.exe` | 43 | `ea66ce0347779766d118da77bf3b0aa86d0c620fdfd80c660fd1700bb3ee6f0e` |
| `bin/fold_check` | `../src/ocaml/_build/default/fold_check.exe` | 42 | `2e1a5095ca33ca120593d25a0d253afae798370ac9e83b098cb89d3e59f9531b` |
| `bin/forge` | `../src/rust/target/debug/forge` | 30 | `dbf0115da7930e3cb9b39698ece00466a06d70741ee235a0d6ec769dd1e2284f` |
| `bin/lattice_check` | `../src/ocaml/_build/default/lattice_check.exe` | 45 | `b3df30ece1678a7fda1ae3dc0ba0437c529a52c26fcd3c06b79e2bcedbb179ec` |
| `bin/ley` | `../src/rust/target/debug/ley` | 28 | `b0ec552a880c815eba4076d28c44107a2d5a7ef46ca90dc15bad8904b2c5ec50` |
| `bin/machine_path_check` | `../src/ocaml/_build/default/machine_path_check.exe` | 50 | `08269cdaeb838a987f90d2f29c9e12e0112fdcbecec1f14b465bfa91c8a8cfee` |
| `bin/preservation_prover` | `../src/ocaml/_build/default/preservation_prover.exe` | 51 | `5ae5ed8f5705b66724ad218dcaa26f5acf066cd1454c50247162ad40077a7743` |
| `bin/ref_resolve` | `../src/ocaml/_build/default/ref_resolve.exe` | 43 | `b6bc484bf4decb32ada0fab146c6036a1790f877dd1fdb5ef61c21eba99a119a` |
| `bin/rune_loader` | `../src/ocaml/_build/default/rune_loader.exe` | 43 | `d5cc3837b522870f48c9f31163bd076af3fd8b10c9317e63ea0edf44e203823b` |
| `bin/scry` | `../src/ocaml/_build/default/scry.exe` | 36 | `65b4e25e70127674bddad5a208913bc6b18e4a3b26098b7247b4b78abf7a616d` |
| `bin/smith` | `../src/rust/target/debug/smith` | 30 | `dd90724ad38f7cf926dc53993a5a8caf46904b3b54767b97812028b7aa1f4cc0` |
| `bin/t6_prover` | `../src/ocaml/_build/default/t6_prover.exe` | 41 | `0a0a934258e8c22df49ddf903aa279d839b3a3c8ce862b4432cc96325ea54c29` |
| `bin/term` | `../src/rust/target/debug/term` | 29 | `0295c2f1653ced705b37a9d5ac7a116434393627b0f9a9409995893a835b0653` |

```text
DCCARGO4 = "DCCARGO4" || U16(4) ||
  Bytes(baseline_commit_ascii) || Bytes(baseline_tree_ascii) ||
  Digest32(full_tree_list) || U32(tool_count) || ToolRow4* ||
  Digest32(sysroot_manifest) || Digest32(platform_closure) ||
  Path(sdk_root) || Bytes(sdk_identity) ||
  Digest32(registry_DCTREE4) || Digest32(environment_frame) ||
  Digest32(build_argv_frame)
ToolRow4 = U8(role) || Path || U64(size) || Digest32(bytes) || Bytes(version)
```

Roles occur once in exact order: `00 cargo`, `01 rustc`, `02 rustc-driver`, `03
rustfmt`, `04 linker`. Frozen admitted identities are cargo 31,232,696/
`c512bff73c86143b557463f021d0c3d5b0490d97d65040ba59ea2b3427784758`;
rustc 412,504/
`b829b733131d4e1673eeebd1f34d06ae1e9ff4977b051313cf42e2a9e79ecf1c`;
rustc-driver 203,876,200/
`d41766d9ed6e9c7959eeb7678b9a6bb301f70948664cd39a8a0d2d83ad23d54e`;
rustfmt 4,476,008/
`2462eda2ece5926a3b09538850c6c21ffd9100c3bc4573093c9e9b0f60785c6f`.
Within the shared authority root their exact relative paths, modes, sizes, and hashes
are: `toolchain/bin/cargo` 0555/31,232,696/
`c512bff73c86143b557463f021d0c3d5b0490d97d65040ba59ea2b3427784758`;
`toolchain/bin/rustc` 0555/412,504/
`b829b733131d4e1673eeebd1f34d06ae1e9ff4977b051313cf42e2a9e79ecf1c`;
`toolchain/bin/rustfmt` 0555/4,476,008/
`2462eda2ece5926a3b09538850c6c21ffd9100c3bc4573093c9e9b0f60785c6f`; and
`toolchain/lib/librustc_driver-eea6b8737cd03a8e.dylib`
0444/203,876,200/
`d41766d9ed6e9c7959eeb7678b9a6bb301f70948664cd39a8a0d2d83ad23d54e`.
Custody binds top-level linker path/bytes/size/SHA/version and SDK path/identity as
Mu-accepted DEV TCB. Internal linker argv/environment is derived runtime evidence,
not pre-build authority; unprivileged verbose diagnostics may be retained as
nonsemantic telemetry when available. Exact internal link invocation and transitive
SDK/platform qualification remain explicit DEV residual nonclaims.

Environment, build argv, and link argv frames are `U32(count)||Bytes(value)*`.
Environment values alternate name/value, sorted by raw name, with no duplicate or
unlisted name.

```text
DCBUILD4 = "DCBUILD4" || U16(4) || U32(row_count) || BuildRow4*
BuildRow4 = Path || U8(kind) || U32(mode) || U8(identity_rule) ||
            U64(max_size) || Digest32(fixed_digest_or_Zero32)
```

Rows are strict raw-path order, nonempty, finite, and complete for build output.
Rules are `00 fixed`, `01 observed-and-sealed`, `02 absent-before-success-then-
observed`. Fixed requires nonzero digest; other rules require Zero32 in authority
and one exact observed digest in evidence. No glob, regex, prefix, Cargo-default,
optional row, unlisted output, or post-source row is legal. Concrete DCCARGO4,
registry DCTREE4, and DCBUILD4 bytes are custody freeze attachments.

## Successor receipt family

All successor magics are new, version 4, and have exactly one layout:

```text
DCK4 = "DCK4" || U16(4) || U32(subject) || Digest32(public_entry) ||
  U64(regions_reserved) || U64(reserved_bytes) ||
  U64(operations_attempted) || U64(operations_committed) ||
  U64(payload_byte_work_charged) || U64(payload_bytes_committed) ||
  U64(freezes_committed) || U64(bound_refusals) ||
  U64(collection_saturated) || U64(semantic_trace_events) ||
  Digest32(SHA256(all preceding DCK4 bytes))

DCR4 = "DCR4" || U16(4) || U32(subject) || U8(channel) ||
  Digest32(public_manifest) || Digest32(public_entry) || Digest32(fabric) ||
  Digest32(proof) || Bytes(terminal) || Digest32(DCK4) ||
  Digest32(result_DCTREE4) || Digest32(artifact_or_Zero32)

DCJ4 = "DCJ4" || U16(4) || Digest32(profile) || Digest32(public_manifest) ||
  U32(subject_count) || Digest32(complete_joint_DCTREE4)

DCA4 = "DCA4" || U16(4) || U8(result) || U8(stage) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(public_manifest) || Digest32(a_DCJ4_or_Zero32) ||
  Digest32(b_DCJ4_or_Zero32) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32)

DCE4 = "DCE4" || U16(4) || U8(result) || U8(stage) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(expected_or_Zero32) || Digest32(actual_or_Zero32) ||
  Digest32(expected_DCK4_or_Zero32) || Digest32(actual_DCK4_or_Zero32)

DCS4 = "DCS4" || U16(4) || U32(subject) || Digest32(stage1_executable) ||
  Digest32(public_manifest) || Digest32(public_entry) ||
  Digest32(stage0_DCK4) || Digest32(stage1_DCK4) ||
  Digest32(stage0_DCTREE4) || Digest32(stage1_DCTREE4) ||
  U8(compare) || U32(first_row_or_ffffffff) ||
  Digest32(first_expected_or_Zero32) || Digest32(first_actual_or_Zero32)

DCC4 = "DCC4" || U16(4) || U8(verdict) || U8(stage) ||
  U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
  Digest32(profile) || Digest32(public_manifest) ||
  Digest32(DCA4_or_Zero32) || Digest32(examiner_tree_or_Zero32) ||
  Digest32(stage1_tree_or_Zero32) || Digest32(first_expected_or_Zero32) ||
  Digest32(first_actual_or_Zero32)
```

DCR4 channels are exactly target-success, Scry-refused, BBR1-refused, RTR1-refused
as tags `00..03`. `collection_saturated` is U64 zero or one. DCA4 results are `00`
equal, `01` different, `02` unavailable; only equal is nonterminal and permits only
sealed-authority release. DCE4/DCS4 compare is `00` equal or `01` different. DCC4
verdicts are `00` GO-quarantined, `01` HOLD-quarantined, `02` INFRA-HOLD and are
absorbing. Stage tags and first-difference order are a closed custody attachment.

## Deterministic runtime-examiner interface

The examiner is an interface, not an implementation. Inputs are exact profile and
public bytes; seed A/B DCJ4 plus equal DCA4; a single-use sealed capability released
after equality; ordered DCR4/DCK4/DCTREE4 subject evidence; ordered finite sealed
denials; exact DCCARGO4/DCBUILD4 and DCS4; and bounded owners reserved all-or-zero.

It emits once-only content-addressed events in order: `profile-verified`,
`public-verified`, `ab-equal`, `sealed-released`, one `subject-examined` per subject,
one `denial-examined` per denial, one `stage1-compared` per subject,
`evidence-sealed`, `terminal-emitted`. Unavailable observation yields INFRA-HOLD;
contradiction yields HOLD. MELT, RED/USE, golden signals, logs, and traces may
describe execution but cannot affect bytes, state, event order, verdict, or refusal.

There is no source write, candidate choice, repair, retry, replacement, network,
clock, random, shell, compiler, or promotion port. Examiner implementation identity,
resource constants, stage table, and event codec are freeze attachments.

## Freeze and nonclaims

The independent observation request is exact and nonauthorizing:

- authority evidence commit `b53d8750108c6e203db6d06cc9be019ed345b659`,
  SHA-256 `43e68f997ebab210e35255e69b97bd96fade13eeaca0e4571f74c16ed28f1231`;
- corrected observer qualification commit
  `79c53cb0a839e9641a4930c729b9ed699ac396f6`, evidence SHA-256
  `2975e380291680b520e71e2f20aa5356d0898b3db0d17f4538c830fd29c9cb75`,
  observer source SHA-256
  `9a5a1c613b92ff05a9d0cbb1a3bcd4644553a0fb69dbcd61ac5ad3415462e639`;
- consumed v3 INFRA-HOLD observation commit
  `23973c354c0846d5ed8163c9e7875e68f6c0469c`, evidence SHA-256
  `a37a7520036637bbdc7ed843e36e6bbdf958fefcb80df1cc2535ee5419417323`;
- consumed v4 path-refusal observation commit
  `6e2226734fa5b9c988ab0817f3067308393af3f5`, evidence SHA-256
  `fd5097e5dd14d6801330c09bc1b19255d457da4bee24fa84d39a9c59e370e969`;
- one initially absent shared authority root
  `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-authority`, materialized
  once, content-addressed, made read-only, and used without mutation by both runs for
  exact toolchain and Cargo-home bytes;
- initially absent, single-use roots
  `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-a` and
  `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-b`, each containing only
  `input/work`, `scratch/tmp`, `output/build`, and `evidence`;
- exact top-level linker
  `/Library/Developer/CommandLineTools/usr/bin/clang`, 124,676,976 bytes,
  SHA-256 `1590ac950a3d627817d09ade5cb60b2115f17a72182a3141e010b4bcc482a0c9`,
  Apple clang 21.0.0; SDK root
  `/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk`, version 27.0, build 26A425;
- clean offline registry input containing exact config and index metadata for all 43
  locked external packages. Archive bytes exist only for these 39 target-used
  packages unless Cargo proves one more is required: `anstream-1.0.0`, `anstyle-1.0.14`,
  `anstyle-parse-1.0.0`, `anstyle-query-1.1.5`, `block-buffer-0.10.4`,
  `cfg-if-1.0.4`, `clap-4.6.6`, `clap_builder-4.6.6`, `clap_derive-4.6.4`,
  `clap_lex-1.1.0`, `colorchoice-1.0.5`, `cpufeatures-0.2.17`,
  `crypto-common-0.1.7`, `digest-0.10.7`, `generic-array-0.14.7`, `heck-0.5.0`,
  `is_terminal_polyfill-1.70.2`, `itoa-1.0.18`, `lexpr-0.2.7`,
  `lexpr-macros-0.2.2`, `libc-0.2.189`, `memchr-2.8.3`,
  `prettyplease-0.2.37`, `proc-macro2-1.0.107`, `quote-1.0.47`, `ryu-1.0.23`,
  `serde-1.0.229`, `serde_core-1.0.229`, `serde_derive-1.0.229`,
  `serde_json-1.0.151`, `sha2-0.10.9`, `strsim-0.11.1`, `syn-2.0.119`,
  `syn-3.0.3`, `typenum-1.20.1`, `unicode-ident-1.0.24`, `utf8parse-0.2.2`,
  `version_check-0.9.5`, and `zmij-1.0.23`. Index metadata additionally includes
  `anstyle-wincon-3.0.11`, `once_cell_polyfill-1.70.2`, `windows-link-0.2.1`, and
  `windows-sys-0.61.2`; those four have no admitted archive. Every present archive
  SHA equals Cargo.lock;
- environment cleared then set only to shared-authority-root `CARGO_HOME` and exact
  `RUSTC`, run-root `HOME` and `TMPDIR`, exact linker/SDK fields,
  `CARGO_NET_OFFLINE=true`,
  `SOURCE_DATE_EPOCH=0`, `TZ=UTC`, `LC_ALL=C`, and `LANG=C`;
- exact argv, shown on one physical line with no shell interpretation:
  `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-authority/toolchain/bin/cargo build --frozen --offline --release --target aarch64-apple-darwin --manifest-path input/work/src/rust/Cargo.toml --package smith --bin smith --target-dir output/build`;
- one attempt per root, bounded captures, no network/retry; seal complete input and
  output DCTREE4, DCCARGO4/DCBUILD4, target result, status/captures, then reverse
  cleanup and prove both roots absent.

The shared authority is materialized first. Before either A/B root is allocated,
custody validates every frozen executable and input path for exact relative path,
kind, mode, size, and complete SHA-256, plus the complete read-only toolchain and
Cargo-home DCTREE4 identities. Any missing, extra, mutable, wrong-kind, wrong-mode,
wrong-size, or wrong-hash path consumes and cleans only the authority root and emits
INFRA-HOLD when unavailable or HOLD when contradictory; it creates zero A/B roots.

Windows-only locked packages have exact resolution metadata but no archive in this
target closure. Ordinary unprivileged verbose link diagnostics may be retained as
telemetry but are not authority. `.rustc_info.json` remains an ordinary complete
output-tree row; it is never excluded, normalized, or rewritten.

Freeze requires two isolated baseline builds with byte-identical target result,
complete input/output DCTREE4, exact DCCARGO4/DCBUILD4, linker/SDK top-level
identities, bounded captures, evidence seal, and cleanup.
Roots and output remain quarantined; neither run is candidate or stage-1 evidence.

This authorizes no candidate/provisional source inspection or authorship, overlay,
seed, stage-1, examiner/codec implementation, compiler/platform change, recursive
linker/SDK qualification, retry, admission, restoration, promotion, release,
production, self-hosting, or correctness claim.
