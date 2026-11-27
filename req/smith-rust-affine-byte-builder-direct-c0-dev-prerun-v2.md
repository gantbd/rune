# DirectC0BuilderDevV1 pre-run request v2

Status: **DESIGN successor only; no C0 or comparator source, execution,
candidate, Rust, TEST run, promotion, or containment project is authorized**.

## BLUF and bounded delta

This packet succeeds pre-run commit
`d0a9fff64a02f7eb777de2c84c379c239620fe8c` and closes only four mechanical
ambiguities from its independent HOLD: exact codecs/comparison, noncircular
generator identity, complete SmokeV3/baseline identities, and separate bounded
attempt accounting. Every other v1 law remains unchanged.

Ruby/macOS, the supervisor, kernel, filesystem, CPU/hardware, incomplete effect
observation, and Ruby-oracle common mode are an explicit sponsor-accepted DEV
residual risk. They are not a hermeticity claim or a new work program. PASS
still promotes zero files and establishes no self-hosting claim.

## Exact byte primitives

All integers are unsigned big-endian. `U16`, `U32`, and `U64` are fixed width;
`Digest32` is 32 raw bytes. `Text(n)=U16(|n|)||n`, where `n` is ASCII. Decoders
require complete input. Unknown version/tag, duplicate, reordering,
noncanonical decimal or hex, missing field, and trailing bytes refuse.
`SP` and `LF` below denote the single bytes `20` and `0a`, not those letters.

`LowerHex32` is exactly 64 lowercase ASCII hex digits. Decimal is `0` or a
nonzero digit followed by digits, with no sign or leading zero. Relative paths
use `/`, never begin with `/`, and contain no empty, `.` or `..` component.

## Closed input manifest `DC0I1`

The custody-created, read-only manifest is exactly:

```text
DC0I1 LF
LowerHex32 SP DecimalSize SP 100400 SP RelativePath LF
```

It has exactly these eight raw-path-byte-sorted rows:

| Relative path | Size | SHA-256 |
| --- | ---: | --- |
| `baseline/src/rust/Cargo.lock` | 16163 | `a82398d37856a21d88338c4898bdcf1caa71b9b81e73654825a665ab69e9ec83` |
| `baseline/src/rust/Cargo.toml` | 296 | `0f8dc064a9c11005e4518c5473734c8caa8b3dd9cfa4fe29066c26bec446b9ee` |
| `baseline/src/rust/smith/Cargo.toml` | 1577 | `bcb5733d4cf7253d2767526ae9230bb928e35e6eed113530b525aea0217938ac` |
| `baseline/src/rust/smith/src/main.rs` | 58160 | `18e39b6b81cc997c701f10f5b6e45174d2f9fcfe01cf2fe57dd5a218d6105a0e` |
| `projection/fsm/smith-rust-affine-byte-builder-projection-v1.machine.rune` | 18883 | `8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8` |
| `projection/req/smith-rust-affine-byte-builder-projection-v1.md` | 26742 | `7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5` |
| `target/fsm/smith-affine-runtime-rust-target-v1.machine.rune` | 6075 | `2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275` |
| `target/req/smith-affine-runtime-rust-target-v1.md` | 67029 | `314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06` |

Its SHA-256 is recorded after literal encoding. TEST artifacts, identities,
expected bytes, oracles, goldens, and prior candidates remain absent.

## Noncircular generator identity `DC0G1`

After future source freeze, custody—not the generator—creates:

```text
DC0G1 = "DC0G1" || U16(1) || U64(source_size) ||
        Digest32(SHA256(exact DirectC0BuilderDevV1.rb bytes)) ||
        Text("DirectC0BuilderDevV1.rb")
```

Custody verifies source size/digest against the same sealed `DC0G1` immediately
before A and B. The generator may read `DC0G1`, but never its source or a
self-hash. Commands are exactly:

```text
/usr/bin/ruby --disable-gems -- generator/DirectC0BuilderDevV1.rb input custody/DC0G1 run-a
/usr/bin/ruby --disable-gems -- generator/DirectC0BuilderDevV1.rb input custody/DC0G1 run-b
```

Source mismatch is pre-execution HOLD, consumes no attempt, and authorizes no
replacement. `DC0G1` is provenance, not projection semantics.

## Canonical lineage JSON

`direct-c0-builder-dev-v1.lineage.json` is ASCII, one line plus LF, with exact
key order, no optional whitespace, escapes, extra key, TEST identity, run label,
path, clock, PID, host name, or candidate-derived value:

```text
{"format":"DirectC0BuilderDevLineageV1","version":1,"projection_commit":"6844891b11f9ac5a927b4e97a333bf8714600b3a","projection_contract_sha256":"7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5","projection_fsm_sha256":"8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8","target_commit":"20f615644034c302566cc584856c405401c5da09","target_contract_sha256":"314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06","target_fsm_sha256":"2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275","baseline_commit":"389954d2b61696fbc1551237abe2e8f84f39f3ba","baseline_tree":"10df794113f3a400334e3eca96fa3fc302e5aadf","input_manifest_sha256":"I64","generator_identity_sha256":"GI64","generator_source_size":GSIZE,"generator_source_sha256":"G64","ruby_sha256":"4d57327e7abe67e1c3f84a0869f4239b3324a3d7ea20a70077450e688282fe4f","profile":"DirectC0BuilderDevV1"} LF
```

`I64`, `GI64`, and `G64` are lowercase hex of `SHA256(DC0I1)`,
`SHA256(complete DC0G1)`, and the `DC0G1` source-digest field; `GSIZE` is
canonical decimal. These are typed substitutions, not literal template syntax.
A and B lineage bytes must be identical.

## Payload manifest `DC0P1`

`direct-c0-builder-dev-v1.payload.sha256` is exactly:

```text
DC0P1 LF
LowerHex32 SP DecimalSize SP 100600 SP RelativePath LF
```

It has exactly three raw-path-byte-sorted rows for:

```text
direct-c0-builder-dev-v1.lineage.json
src/rust/smith/src/builder_projection.rs
src/rust/smith/src/main.rs
```

It excludes itself to avoid self-reference. The enclosing fixed set is exactly
those three regular mode-0600 files plus regular mode-0600 `DC0P1`, and the four
necessary mode-0700 directories `src`, `src/rust`, `src/rust/smith`, and
`src/rust/smith/src`. No other entry, symlink, hard-link alias, device, socket,
or extended attribute exists.

## Independent comparator and `DC0C1`

`DirectC0PayloadComparatorV1` is custody-owned semantics; no implementation is
authored here. For each root it:

1. walks only the eight fixed paths above and rejects every other entry;
2. requires the four directory kinds/modes and, for each file, regular kind,
   mode `0600`, link count one, and no xattrs;
3. completely decodes `DC0P1` and requires the three exact sorted paths;
4. streams each listed file once with checked byte count and SHA-256;
5. requires every recomputed size/digest to equal its row;
6. compares A/B path, kind, mode, size, and all bytes of all four files; then
7. compares lineage with sealed `DC0I1`, `DC0G1`, authority, baseline, and Ruby.

No path/JSON/newline normalization, digest-only shortcut, early success,
repair, or rewrite exists. First mismatch uses this registry:

```text
0 success  1 missing  2 extra  3 kind-mode-link-xattr  4 manifest-codec
5 manifest-row  6 size-digest  7 byte-mismatch  8 lineage-mismatch
```

The external receipt codec is:

```text
DC0C1 = "DC0C1" || U16(1) || result:U8 || reason:U8 || ordinal:U32 ||
        Digest32(SHA256(DC0I1)) || Digest32(SHA256(generator_source)) ||
        Digest32(SHA256(A/DC0P1)) || Digest32(SHA256(B/DC0P1))
```

Success is `result=0,reason=0,ordinal=ffffffff`. Failure is `result=1` and the
first reason. Its ordinal is `16*step + path`, where step is zero-based in the
seven-step list, path is zero-based in raw-byte order over the fixed eight-path
set, and path-independent failures use path `15`; unavailable digest is 32 zero
bytes. Other values refuse. Comparator source/host identity must be separately
frozen before use, cannot be the generator, and cannot consume TEST expected
values.

## Exact SmokeV3, TEST, and baseline identities

SmokeV3 commit `55dc96ea10f4f0021ba375fb4fd05065c51f9354`, tree
`aa8a9885b26e126dc2e4de628caa7662cf2025aa`, binds contract
`7bdcedae0ad9f1c7c820e41d5c189f46dba16135a172330e3ee33c9738b0b673`, FSM
`0255b4f5adae7853100f2b09ab417c366b97ece6a32790776fa62075286dfe98`, verifier
`681dc6ade6a8c3c1a81a782a4b300bd251e4b46c9df6961b1f6384a85153621f`, expected
bytes `27c0bb8cfa52f37971000a925a0b16820f22793f5df79f715dc901b7b44957b2`,
TEST charter `faa68cc84997e36fc6df4c60e35bcca1e9b0ef665400e5d6bc9e465416b6ad54`,
and TEST FSM `0f7c28023dc935ee3ebdacb29e1d95996698549a559f22f42f80ab1bebe20107`.

DEV expectation commit `ec3ea380ba4c254990724d015302a41e8eb65e6b` binds contract
`40727940c75ab410e96a54a76cb1523b4f4e5317b7c4feb058b5dd9e06cd3203`, FSM
`40871bb64d6a07a020b1c2fa5efdb1f20a9edd29714bcdc0007767b5016303e6`, oracle
`73b92b9977bca9d72a24263df86a63f649e4e31cb621a22e8fe18c93e63bc526`, and
expectations `2a0d03995a4d9fb0af13517602209af4a387663208a6b7a524651b5d1a021f3c`.
The candidate-blind TEST outline is commit
`88f5aba559980de07e42702c7e4399e1e8f6458f`, request SHA-256
`26984888943db03d32a6e6d5a2f22af48f8b9e518731a91f9aef6b2399b27193`.

The clean baseline is commit `389954d2b61696fbc1551237abe2e8f84f39f3ba`,
root tree `10df794113f3a400334e3eca96fa3fc302e5aadf`, canonical
`git ls-tree -r -z --full-tree` SHA-256
`8825b2612f0ca794b3f0d7de9309957845785897b8763266bef56332c21b084a`,
Rust subtree `5244d3cb7d41d6ac4879847a90a75918316eb284`, and Smith subtree
`d8d5d0f0159421876d321f23be5b99a1e641a022`. Independent TEST materializes
that commit fresh, overlays only the three manifest-listed candidate payloads,
and rejects dirty, untracked, or alternate bytes. This is an identity/custody
rule, not build-containment work. TEST identities become visible only after
successful `DC0C1` equality.

## Bounded attempts and honest accounting

There are two single-use production-seed slots. A moves once from `unspent` to
`started` and then `succeeded|failed`. B is `unreachable` until sealed A success,
then moves once through the same states. Crash, timeout, nonzero status,
nonempty channel, partial output, detected policy violation, manifest failure,
or cleanup failure fails the started slot. Failed A leaves B unreachable. No
slot resets; no third, replacement, or repaired generator exists.

`TestMutantExecutionsAuthorized=0` here. Future independent TEST must bind its
own finite mutant count; mutants never spend/replace A or B and their outputs
never enter candidate custody.

Static bounds remain generator source <=262144 bytes, input <=524288 bytes,
exactly four output files totaling <=524288 bytes, and loops only over fixed
tables or checked bounded bytes. V1's logical primitive-step equation and
generator peak-live formula are withdrawn as executable claims because no
charge registry/runtime counter exists.

The proposed 60 CPU seconds, 90 wall seconds, 1 GiB RSS, 16 descriptors, one
intended Ruby process, zero intended children, and file/output caps are DEV
observation limits, not proven enforcement. A detected breach is HOLD; an
undetected/deterministic breach is sponsor-accepted residual risk. No containment
implementation or qualification is prerequisite work under this successor.

## Sponsor risk and nonclaims

The sponsor must accept as one indivisible external TCB macOS 26.6.2 build
25G83; `/usr/bin/ruby` SHA-256
`4d57327e7abe67e1c3f84a0869f4239b3324a3d7ea20a70077450e688282fe4f`;
its loader/framework/library closure; supervisor/evidence adapters; kernel,
filesystem, CPU/hardware; and Ruby common mode with the DEV oracle. There is no
complete platform manifest or hermeticity claim. Deterministic compromise can
make A, B, comparator, and TEST agree; bounded TEST remains incomplete.

This authorizes no generator/comparator source, execution, candidate, Rust,
expectation, mutant, TEST run, compiler expansion, containment project,
implementation Rune, Smith self-projection, self-hosting, fixed point, DDC,
constructor, generalized C0, CompilerRune, BSM2, backend, restoration,
admission, release, production, push, or promotion. Promotion is zero for every
outcome. Anything beyond independent DESIGN review remains HOLD.
