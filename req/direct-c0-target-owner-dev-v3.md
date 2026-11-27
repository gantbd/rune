# DirectC0TargetOwnerDevV3 identity and custody successor

Status: **DESIGN FROZEN; D1 and Oracle V1-V4 are closed normatively below and
independent TEST V3 authority is bound verbatim. No source or execution is
authorized. Concrete DCCARGO3/DCBUILD3 instances remain mandatory pre-source
custody inputs, not future DESIGN discretion.**

## 1. Bounded delta

This successor incorporates DirectC0TargetOwnerDevV2 commit
`fb5774ab043a3f15c323fdb2d2315ed32091d310`, contract
`a98a3e5e69373b5d9ca3be82e95ab66c761a30bf673a641bc7ebb4267f88949e`,
and FSM `0f40537772c9ae6ca98b0a18cad73f8453ff204471f61db2ca5b1eebaafd964c`
without weakening H1-H4, sparse tags, projection/target laws, quarantine, or
nonclaims.

It closes only:

- custody D1 from `dae6615bb255eafe81ce2341c3b1dbc00557bfc8`:
  exact generator `ARGV` arity and positional grammar;
- Oracle V1-V4 from `55c067597dcf6e9e29aae2030c73ebae4f047185`:
  public/sealed authority separation, nonterminal A/B equality, observable
  deterministic counters, and exact stage-1 closure/tree custody.

Oracle V5 and custody T1/T2 remain independent TEST V3 work. V3 adds no source
language, compiler feature, implementation, platform-hardening program, or new
semantic refusal.

## 2. Exact five-value generator interface

Ruby excludes its script pathname from `ARGV`. Each seed invocation receives exactly
five `ARGV` values in this positional grammar:

| Index | A | B | Meaning |
| ---: | --- | --- | --- |
| 0 | `input` | `input` | exact input-root path |
| 1 | `custody/DC0G1` | `custody/DC0G1` | inherited source identity |
| 2 | `custody/DC0G2` | `custody/DC0G2` | V2 attachment/design identity join |
| 3 | `input/req/direct-c0-target-owner-dev-v3-public-subjects.json` | same | public input-only subject manifest |
| 4 | `run-a` | `run-b` | single-use custody slot selector |

The physical argv sequences are exactly:

```text
/usr/bin/ruby --disable-gems -- generator/DirectC0TargetOwnerDevV1.rb input custody/DC0G1 custody/DC0G2 input/req/direct-c0-target-owner-dev-v3-public-subjects.json run-a
/usr/bin/ruby --disable-gems -- generator/DirectC0TargetOwnerDevV1.rb input custody/DC0G1 custody/DC0G2 input/req/direct-c0-target-owner-dev-v3-public-subjects.json run-b
```

Missing, extra, reordered, alternate, empty, normalized, or repeated values refuse
before slot start. No stdin, environment-derived argument, response file, option
alias, default, or positional ambiguity exists.

## 3. Public subjects and sealed examiner

Independent TEST V3 must freeze two disjoint complete-input JSON authorities before
source reveal:

```text
DC0PublicSubjectsV3
  authorities
  six ordered subject identities
  exact fabric/proof paths, bytes, sizes, hashes
  source-subject identities
  no expected output, expectation pointer, channel, target identity,
     denial, mutation, oracle, verifier behavior, or receipt

DC0SealedExaminerV3
  public-authority SHA-256
  six ordered expected channels/results/identities
  exact finite denial/mutation derivations and expected observations
  executable verifier/comparison-adapter source and executable identities
  tool/closure identities and terminal evidence law
```

The seed A and B processes can read only the public manifest and its exact six
materialized fabric/proof pairs. The sealed manifest is absent from their namespace,
argv, environment, filesystem closure, descriptors, and evidence inputs. Stage-1
Smith likewise receives only the public manifest and current fabric/proof pair.

The independent TEST orchestrator retains the sealed authority unreadable until the
nonterminal `DC0A2` receipt below seals A/B equality for all six public subjects.
Only the independent postgeneration verifier receives sealed expectations and
mutations. Stage-1 is launched later by the orchestrator, but no sealed byte, path,
digest, expected channel, or derived value enters its input or executable identity.

The exact public/sealed paths, byte lengths, SHA-256 values, case identities, profile
identities, and verifier/adapter source/invocation identities are bound in section 8
verbatim without re-encoding.

## 4. Nonterminal A/B equality receipt

`DC0A2` is the sole nonauthorizing receipt that completes seed A/B and permits the
orchestrator to reveal the sealed examiner to independent postgeneration TEST:

```text
DC0A2 = "DC0A2" || U16(2) || U8(result) || U8(stage) ||
        U32(subject_or_ffffffff) || U32(row_or_ffffffff) ||
        Digest32(public_manifest_sha256) ||
        Digest32(a_joint_tree_sha256_or_zero) ||
        Digest32(b_joint_tree_sha256_or_zero) ||
        Digest32(outer_dc0c1_sha256_or_zero) ||
        Digest32(first_expected_or_zero) || Digest32(first_actual_or_zero)
```

`result` is exactly `00 equal`, `01 different`, or `02 observation-unavailable`.
Stages are exactly `00 authority`, `01 attachment`, `02 public-subject`, `03 outer`,
`04 inner`, `05 counters`, `06 joint-custody`, `07 comparison`, and `08 cleanup`.
Equal uses stage `08` and both ordinals `ffffffff`. Different names the first exact
contradiction and terminates in HOLD-quarantined. Observation-unavailable terminates
in infrastructure-HOLD. Only exact `result=00` is nonterminal; it is immutable,
content-addressed, quarantined, and authorizes only the independent examiner reveal.
It is not GO, source authority, stage-1 authority by itself, or publication authority.

Terminal `DC0C2` is emitted exactly once only after postgeneration TEST, stage-1,
evidence sealing, and quarantine. Its three V2 verdicts remain GO-quarantined,
HOLD-quarantined, and INFRA-HOLD. No terminal receipt is mutable, provisional, or a
prerequisite for later work. There is no terminal-to-stage1 transition.

## 5. Canonical deterministic counters

Every positive or semantic-overflow subject has one exact canonical TEST V3 counter
artifact:

```text
DCK3 = "DCK3" || U16(3) || U32(subject_ordinal) ||
       U64(regions_reserved) || U64(reserved_bytes) ||
       U64(operations_attempted) || U64(operations_committed) ||
       U64(payload_byte_work_charged) || U64(payload_bytes_committed) ||
       U64(freezes_committed) || U64(bound_refusals) ||
       U64(collection_saturated) || U64(semantic_trace_events) ||
       Digest32(SHA256(every preceding DCK3 byte))
```

`collection_saturated` is exactly U64 zero or one; other values refuse. All
arithmetic is checked before encoding. The artifact is exactly 122 bytes and its
codec id is
`615240e0aed48e83d55f1144c32585eca96812e03d6ef224ef7bde007f72b784`.
Fields and values are exactly the inherited `BuilderCountersV1::Values` declaration
and subject law; there are no host, elapsed, allocator, compiler, or observation
counters in DCK3.

For every subject, the joint evidence tree contains exactly
`inner/OOOO/counters.dck3`. DCR2 carries `Bytes(exact DCK3)` and
`Digest32(SHA256(DCK3))` immediately before terminal bytes. DCT2 carries the same
counter digest after its three target-file rows; it does not add the sidecar to the
three-file target artifact manifest. DC0J2 includes the sidecar as a normal evidence
row and therefore binds it into `JointIdentityV2`.

DCS1 carries, in order, `Digest32(stage0_DCK3)`, `Digest32(stage1_DCK3)`, and
`U8(counter_compare)` immediately before its result-tree digests. Counter compare is
exactly `00 equal` or `01 different`. Full byte equality of the two DCK3 values is
required; field-wise or digest-only assertion is insufficient. A counter difference
is the first stage-1 mismatch when it precedes the first tree row difference.

No control-flow assertion, log line, JSON number, source comment, or inferred
runtime result substitutes for DCK3 bytes.

## 6. Canonical tree manifest and digest

Every overlay, build-output, stage-0 result, and stage-1 result tree uses one codec:

```text
DCTREE3 = "DCTREE3" || U16(3) || U32(row_count) || TreeRow*
TreeRow = Path || U8(kind) || U32(mode) || U64(size) || Digest32(content)
```

Rows are raw-path-byte sorted and cover every entry below the named root. Kind is
exactly `00 directory` or `01 regular-file`; other kinds refuse. Directories have
size zero and `SHA256(empty)`; files carry complete byte size and SHA-256. Paths are
relative canonical ASCII `/` paths with no empty, `.` or `..` component. Modes are
exact. Duplicate, missing, extra, reordered, hard-link alias, symlink, xattr, device,
socket, unknown kind, overflow, truncation, or trailing bytes refuse.

```text
TreeDigestV3 = SHA256(exact complete DCTREE3 bytes)
```

`post_overlay_tree_sha256`, `stage0_result_tree_sha256`, and
`stage1_result_tree_sha256` mean exactly `TreeDigestV3`; they never mean Git tree,
directory-order, path-only, file-only, or concatenated-digest shortcuts. Tree byte
comparison first orders by row, then path, kind, mode, size, digest, and complete
file byte ordinal.

## 7. Stage-1 Cargo closure and allowed build tree

Independent TEST V3 must freeze before source reveal:

```text
DCCARGO3 = "DCCARGO3" || U16(3) ||
           Digest32(cargo_executable) || Digest32(rustc_executable) ||
           Digest32(rustc_driver) || Digest32(loader_sysroot_closure) ||
           Digest32(cargo_registry_cache_manifest) ||
           Digest32(environment_frame) || Digest32(build_argv_frame)

DCBUILD3 = "DCBUILD3" || U16(3) || U32(row_count) || BuildRow*
BuildRow = Path || U8(kind) || U32(mode) || U8(identity_rule) ||
           U64(max_size) || Digest32(fixed_digest_or_zero)
```

The Cargo registry/cache manifest is a complete DCTREE3 over the read-only closure;
there is no network or ambient Cargo home. Environment and build argv are exact
length-delimited byte-vector frames, not shell text. The working directory is an
exact field in the environment frame.

`identity_rule` is exactly `00 fixed-by-authority`, `01 exact-observed-and-sealed`,
or `02 absent-until-success`. Fixed rows require the nonzero frozen digest. Observed
rows require zero in DCBUILD3, then one complete observed digest in the build receipt;
their path, kind, mode, and maximum remain frozen. Absent-until-success rows must not
exist before successful build and then follow the same observed digest law. No glob,
regex, prefix wildcard, Cargo-default directory, optional row, or unlisted output is
admitted.

The exact DCCARGO3 bytes/identity and exact finite DCBUILD3 rows/identity are
run-custody pre-source gates under the TEST V3-frozen codecs. After one build,
custody encodes the complete observed build tree as
DCTREE3 and verifies its row set against DCBUILD3 before reading the Smith executable.
First mismatch uses DCBUILD3 row order then field/byte order. An unlisted Cargo
artifact is HOLD, not an ignored cache file.

`Stage1SmithExecutableIdV3` is:

```text
SHA256(Frame("direct-c0-stage1-smith-executable-v3",
  Digest32(baseline_tree), Digest32(dc0p1_sha256),
  Digest32(post_overlay_TreeDigestV3), Digest32(DCCARGO3_sha256),
  Digest32(DCBUILD3_sha256), Digest32(observed_build_TreeDigestV3),
  Digest32(executable_sha256), U64(executable_size)))
```

DCS1 binds `Stage1SmithExecutableIdV3`, public subject identity, DCK3 pair,
stage-0 and stage-1 DCTREE3 bytes/digests, and first mismatch. The sealed examiner
is used by the independent comparator only and never enters DCS1 or Smith argv.

## 8. Bound TEST V3 authority and pre-source custody gate

Independent TEST V3 is commit
`d4288f7a22b94a88c19310667daba1273f80575c`. This DESIGN binds verbatim:

- public manifest `req/direct-c0-target-owner-dev-v3-public-subjects.json`, exactly
  18,805 bytes, SHA-256
  `79f18e64fc65f49cfd17d6d94dab549abacb2c39e47d755d878544a1ea890389`;
- its six ordered entry identities:
  `8a6de25000b03797da1c3f0e25b184a54b264580edf3d04cbf920ab21f75c032`,
  `44dcd0294e8eecf7c5bdba6c23c0dba9dd243150dfe8a3a4ec57538c704d32d0`,
  `de4a0b4b05a92c9a14eb5436fd0454f8e44fa9f7e89a51f711b31d5acdfacbc9`,
  `95c12a247487c30a549269d3da419930f1f9efdaed499e74858a1e8e04688d03`,
  `4a5b396e5c683972a3f564db0f897211ac325e0987df975fe35236599e2329e7`,
  and `7284815440d9ac00d0755b31c719ef37e5c849bc4f7e62ce2b34e80cecffd745`;
- sealed manifest `req/direct-c0-target-owner-dev-v3-sealed-test-authority.json`,
  exactly 266,286 bytes, SHA-256
  `f2f8ad2142a6effd11005d27cea3900ad4eb6e588d24aee8219cebf4ff01a275`,
  with exactly 266 ordered total byte-operation rows;
- verifier source SHA-256
  `f197aee35de759cea66da5615aca721402f8d91040ed76fbfe3534c7d45eb283`
  and invocation id
  `25fbb6ac7130371e224e5912b4eecac9ca445a27b957cea2e3e43d5117f558ed`;
- comparison-adapter source SHA-256
  `630ea26de1e9dc2c555d3a6175494b50278a60cb19377926d80d1395a99de4f0`
  and invocation id
  `9b3e4fda87d8b48dcf7716107a83a2305dfa9c9de8465d4c334d309c7b475539`;
- codec ids DCCARGO3
  `8541368e2c223dcae46b3d5c46a3fee16511716f6175f0d102bac74ba1cec0ce`,
  DCBUILD3
  `3ca3e8f01273b41aeda9acdf4a8f940fe89065f66bd1d55f70d512d2eb266528`,
  DCTREE3
  `2f033aeae4275a96dce87db6cea0539a25b6b587f88b4a4be39b83a6ff727a88`,
  DCK3
  `615240e0aed48e83d55f1144c32585eca96812e03d6ef224ef7bde007f72b784`,
  DTR3
  `22768f5f24ea09ef3e4201206190dbda208e66548631bff6526d644b41d9c4b8`,
  and DCE3
  `14bffbf515cb523cb6d2818ec7628ae0ce41ce2d704e810fdaa3c07bd16bdcdf`;
- normative three-terminal TEST FSM SHA-256
  `7d088907781a060f0784ef234d62ede617f8b1a336d63189ab0e6f5fad6498b5`
  and non-normative GO-spine SHA-256
  `4b4bc8a921fc05d3dc77f01f9e9df65ba597f2c02653ae30a389eb78a080b6df`.

Before any source reveal, custody must instantiate and freeze complete nonempty
DCCARGO3 bytes, the registry/cache DCTREE3 bytes, and complete nonempty DCBUILD3
bytes under the exact bound codecs. Their concrete hashes are run-custody authority,
not candidate-selected, host-discovered, post-source, or mutable DESIGN values.
Unavailable exact bytes are infrastructure-HOLD; contradictory bytes are HOLD.

GO-quarantined, HOLD-quarantined, and INFRA-HOLD remain the only absorbing terminal
verdicts. No retry, repair, return edge, replacement source, replacement examiner,
third seed run, terminal mutation, or HOLD-to-GO path exists.

## 9. Nonclaims

This successor authorizes no source/code, source reveal, generator/verifier/adapter
implementation, syntax check, execution, A/B, postgeneration TEST, stage-1 build,
artifact use, platform hardening, compiler/Rune/Scry/Smith change, target/projection
change, restoration, admission, promotion, release, production, push, callable owner,
self-hosting, fixed point, DDC, hermeticity, or correctness claim. H1 remains an
explicit one-time Mu bootstrap seed; all deterministic downstream laws remain Boolean.
