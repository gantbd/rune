# DirectC0TargetOwnerDevV1

Status: **immutable DESIGN seed for independent review; no source authorship,
execution, TEST, candidate, artifact use, or promotion is authorized**.

## 1. Decision and boundary

`DirectC0TargetOwnerDevV1` is the one explicitly enlarged, disposable DEV C0
trust root selected by the accountable sponsor. It is not an adapter around an
existing owner: no admitted callable target owner exists. A future implementation
of this design must itself completely own the bounded source/proof replay,
projection, target, verification, custody, repeatability, and stage-1 comparison
described here. Partial delegation does not discharge that ownership.

The seed accepts only the exact bounded affine-byte-builder input family already
defined by the projection authority. Its successful output remains permanently
quarantined DEV evidence. The seed is deliberately discarded after stage-1
reprojection evidence is sealed. It is not a general Rust backend, a reusable
target-owner API, or an admitted compiler component.

This DESIGN freezes the algorithm and its claim boundary. It does not freeze an
implementation language or authorize source. A future source tranche must bind
this exact DESIGN and receive independent review before any byte is executed.

## 2. Bound authorities

All identifiers below are exact and indivisible:

| Role | Commit / identity | Disposition |
| --- | --- | --- |
| Closed DEV pre-run mechanics | `40b69dff02a0e97c84c457441f6e366e6bef6843`; contract `b91063badbd2f4c62a8c36fc6f7f065a2b75244429d4064e7b3028dacef38d91`; FSM `ffa4943e32052fe1a678aaac4ef391a47fcb48fe5290a60f43d310d42ad3077d` | Normative custody, identity, attempts, codecs, and zero-promotion law. |
| Rejected lightweight source | `a70f0597ec5b5c91c13a412765034251279d75dc`; generator `0d4f967ae63ab099a4c0e13df8869cb06d83dcfd3e7a8bcc7737eae69dad6bc7`; comparator `280e6c558647019444f35ba409217b8aeb05af239b846e925108faf18e2f6276` | Counterevidence only. No code, algorithm, receipt, or identity is reusable. |
| Independent source DESIGN HOLD | `d6e6569937fea9a54a2554be7f3004ed939128bb`; evidence `939a443c4645bac43cb64977457706a005211321db19beab467d7ba46086d447` | S1-S6 are mandatory successor requirements. |
| Independent source/custody HOLD | `521d7df5d24e35ef6bbb43da3dbe2082c3ce07d0`; evidence `53d5653c2ac1b6126504b63339b8e71d63a274d5c2c78a6c1a023db6e5dd0889` | Complete replay, `|B|<=K`, and total evidence preservation are mandatory. |
| Target-owner boundary assessment | `0ed1a998470af0eb7b9eb5cb07eaf1e429bd4a44`; evidence `8a8d02fd705f676ee1fd0196281821d26903c34a2bf69ee87d45797373fca4c0` | Option 1 is accepted: enlarge and name the disposable DEV seed TCB. |
| Rust target law | commit `20f615644034c302566cc584856c405401c5da09`; contract `314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06`; FSM `2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275`; `RustTargetLawDesignId=06f11f54199e38a72511037e42e3449bc11a1c06d985956bd691f7a8b119e1ba` | Normative RAST1, LayoutV1, target, toolchain, RTR1, and custody law. |
| Builder projection law | commit `6844891b11f9ac5a927b4e97a333bf8714600b3a`; contract `7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5`; FSM `8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8` | Normative fabric/proof, BBA1, exact builder RAST1, BBR1, identities, and bounds law. |

The latter two laws are incorporated by exact identity, not copied selectively.
If either exact authority is unavailable or disagrees with this DESIGN, the seed
refuses before output. The five requested commits above remain the controlling
decision and counterevidence chain.

## 3. Closed input and no TEST leakage

The only semantic input is the exact complete canonical fabric-v3 plus its exact
entry/proof/authority tuple admitted by the builder projection law. Custody inputs
are the frozen `DC0I1`, `DC0G1`, toolchain/profile, fresh-root, attempt-slot, and
resource-plane values admitted by the pre-run law. Every byte is length bounded,
completely consumed, identity bound, and checked before allocation or use.

TEST expectations, oracle bytes, expected Rust, expected manifest/artifact hashes,
mutants, prior candidate bytes, prior run output, and stage-1 output are forbidden
inputs. Stage-1 comparison occurs only after both clean seed runs have completed
and their custody is sealed. There is no repair, retry, fallback, template, raw
target escape, ambient repository read, backend dispatch, or normalization of
semantic input.

## 4. Complete canonical fabric and proof replay

The seed independently decodes the entire canonical fabric-v3 grammar. It checks
magic, version, declared length, complete consumption, root, limits, capability
manifest, value tags, types, functions, codec structure, entry membership,
multiplicity, bound-only role, direct `(bounded-bytes N)` result, source order,
closed type proof, affine ownership, feature exclusions, resource/halting proof,
and output/refusal roles. It recomputes every identity required by the projection
law, including fabric, Scry authority/proof, entry, subject, and Rust target law.

The supplied Scry proof is an input to be verified, never authority to skip replay.
The supported builder expression must consume the whole selected function body.
All surrounding syntax is parsed and checked. Unsupported forms are classified
structurally in first canonical source order. Literal append proves `1<=K<=4`,
`1<=N<=4`, even canonical literal encoding, and `|B|<=K` before semantic
`|B|>N` classification. Any failure returns the exact inherited BBR1 and constructs
zero BBA1, RAST1, target bytes, or files.

## 5. BBA1 to exact RAST1

For an admitted source, the seed derives exactly one canonical BBA1 using the four
legal sequences and exact postorder, atoms, ordinals, bounds, counters, and runtime
overflow meaning from the projection law. It then derives RAST1 solely from that
BBA1 using the exact six-root builder construction, exact declarations, names,
lifetimes, field/variant/argument order, bodies, checked writes, prefix slice,
node ordinals, and counters in the incorporated contract.

There is one construction path:

```text
complete fabric/proof -> BBA1 -> canonical RAST1 -> LayoutV1 document -> seed Rust
```

No handwritten Rust renderer, parallel AST, string template, inferred helper,
raw fragment, or alternate target construction exists.

Before rendering, the seed independently decodes and validates the complete RAST1:
magic/version/root count, complete consumption, tag/atom/arity schema, child order,
name uniqueness/resolution, exact six roots, exact builder declarations and body,
node ordinals, depth, work, types, lifetimes, affine use, bounds, unsupported forms,
and identities. It re-encodes the validated value and requires byte equality with
the input RAST1. A mismatch returns exact inherited RTR1 and exposes zero target
bytes.

## 6. LayoutV1, normalization, and verification

Only the incorporated `NodeDocV1` and `LayoutV1` equations render the validated
RAST1. The complete private seed file and the exact three-file manifest are bounded
before any visible custody transition. The manifest is bytewise ordered exactly:

```text
Cargo.toml
rustfmt.toml
src/lib.rs
```

Cargo and rustfmt configuration bytes, target triple, tool executable/content
identities, loader/sysroot closure, environment, flags, path remapping, and resource
ceilings are exactly those of the Rust target law.

Rustfmt is a two-capture operation. The first admitted invocation normalizes the
private seed. The owner reads the complete bounded file as provisional bytes and
records length and digest. The same admitted rustfmt then runs once in check-only
mode. The owner reads the complete bounded file again and requires exact byte,
length, and digest equality. The provisional and verification captures remain
private until this equality holds. Any difference is `FormatFailed`; both captures
are invalidated and zero target bytes become visible.

Rustc then runs exactly once with the frozen flags in the private root. Zero status
is necessary but insufficient: the owner verifies the complete metadata/rlib set,
lineage, deterministic artifact digests, exact manifest, and absence of extra paths
before custody. Diagnostics, paths, time, locale, host, process identity, directory
order, and scheduling never enter semantic or artifact identities.

## 7. Identities and deterministic refusals

There are two disjoint identity planes. The inner target plane is the exact
`Cargo.toml`, `rustfmt.toml`, `src/lib.rs` projection result governed by RAST1,
LayoutV1, RTR1, and `BuilderRustArtifactId`. The outer C0 source-custody plane is
the exact pre-run payload: `direct-c0-builder-dev-v1.lineage.json`,
`src/rust/smith/src/builder_projection.rs`, and
`src/rust/smith/src/main.rs`, plus its excluding-self `DC0P1`. Inner target bytes
never replace outer source-custody bytes, and neither identity can satisfy the
other plane.

The seed recomputes and validates `FabricId`, `BuilderSourceSubjectId`, `BBQ1`,
`BBA1`, `RAST1`, `CanonicalLayoutV1Id`, `RustToolchainProfileId`, the exact sorted
output-manifest digest, and:

```text
BuilderRustArtifactId=SHA256(Frame(
  "rune-smith-builder-rust-core-artifact-v2",
  Digest32(BuilderProjectionDesignId),
  Digest32(BuilderSourceSubjectId),
  Digest32(SHA256(BBQ1)),
  Digest32(SHA256(BBA1)),
  Digest32(SHA256(RAST1)),
  Bytes(exact complete sorted output manifest bytes)))
```

BBR1 remains the sole deterministic pre-target source/projection refusal. RTR1
remains the sole deterministic post-RAST target/toolchain refusal. Their closed
registries, field order, first-failure order, impossible-tuple rejection, and
zero-output law are incorporated without aliases. The seed may wrap their exact
bytes in custody evidence, but may not translate, coalesce, repair, or replace them.

External inability to establish the frozen host/resource plane is DEV HOLD, not
BBR1/RTR1. Once a digest is available, every later failure receipt retains it;
only an unavailable digest uses the specified zero sentinel. Every parse, I/O,
filesystem, formatter, compiler, capture, comparison, and cleanup failure has one
closed ordered custody outcome. An exception, panic, partial receipt, or ordinary
untyped failure is forbidden.

## 8. Bounds and halting

All inherited static limits remain exact: fabric 1,048,576 bytes; BBQ 1,049,000;
BBA 512 bytes and three nodes; `N,K,literal<=4`; RAST 65,535 nodes, depth 256;
Rust source 262,144 bytes; three target files; projection work 4,194,304; and the
target manifest, artifact, capture, descriptor, process, RSS, and wall ceilings of
the Rust target law. Checked arithmetic precedes allocation, indexing, rendering,
or process use.

The lexicographic measure is:

```text
(remaining_phase,
 remaining_input_bytes,
 remaining_fabric_nodes,
 remaining_proof_obligations,
 remaining_BBA_nodes,
 remaining_RAST_nodes,
 remaining_layout_work,
 remaining_manifest_rows,
 remaining_tool_invocations,
 remaining_capture_bytes,
 remaining_custody_entries,
 remaining_comparison_rows,
 remaining_cleanup_owners)
```

Phases are authority-bind, decode, proof-replay, BBA-derive, RAST-derive,
RAST-validate, layout, normalize-capture, zero-change-capture, compile, artifact-
verify, custody-commit, run-compare, stage1-reproject, quarantine. Phase order is
acyclic. Within a phase exactly one finite component strictly decreases per step;
all earlier components are zero and later components do not increase beyond their
prechecked maxima. There is no recursion, unbounded loop, retry, repair, reclamation,
or transition back to an earlier phase.

## 9. All-or-zero custody and two clean runs

Every run begins from a separately created empty private root and all-or-zero
reservation of its complete byte, slot, trace, capture, artifact, and evidence
planes. No output path is visible before successful complete validation. Commit is
one atomic custody transition of exactly the three target files, exact manifest,
identities, and terminal evidence. Failure publishes zero target files and
permanently quarantines every acquired owner and partial/private byte. Cleanup
failure cannot make an artifact visible or an owner reusable.

There are exactly two single-use clean slots, A then B. B is unreachable until A
succeeds and is sealed. A or B crash, timeout, refusal, excess, nonempty forbidden
channel, partial output, cleanup failure, or custody mismatch permanently fails that
slot. No reset, third run, replacement, repaired source, or reused root exists.

After both succeed, an independent custody comparison completely decodes and
rehashes every manifest row and compares path, kind, mode, length, bytes, lineage,
manifest identity, artifact identity, refusal absence, and terminal evidence. A and
B must be byte-identical over the complete sealed result. First mismatch is retained
in exact order. Equality is evidence of reproducibility only; it does not establish
correctness against deterministic common mode.

The outer payload is exactly the three pre-run paths above plus the excluding-self
`DC0P1`, with the exact directory/file kinds, modes, link counts, xattr absence,
sort order, lineage, `DC0I1`, and `DC0G1` joins frozen by `40b69dff`. The independent
comparator requires the literal frozen `DC0I1` bytes and digest; a merely well-formed
substitute is a mismatch. Every comparator input, codec, filesystem, metadata, xattr,
I/O, hash, comparison, and cleanup failure emits one total exact `DC0C1`. It preserves
each A/B manifest digest once available and uses the zero sentinel only for the
specific unavailable digest. No Ruby exception or ordinary process failure may
escape without `DC0C1` or an earlier external DEV HOLD.

## 10. Stage-1 Smith reprojection

During each clean seed run, the seed applies its owned projection algorithm to one
exact canonical fabric/proof/authority input and seals the complete inner target
result separately from the outer C0 payload. Only after outer-payload A/B equality
and inner-result A/B equality, the quarantined stage-1 Smith built from that outer
payload may receive the same input in a fresh, separately bounded root. It runs the
complete projection once. Its inner target manifest, every file byte, manifest
identity, `BuilderRustArtifactId`, BBR1/RTR1 absence, and deterministic counters must
exactly equal the seed's separately sealed inner result. It is not compared to the
outer C0 source payload.

The comparison is complete byte/manifest reprojection equality, not a golden or a
semantic approximation. It consumes no TEST expectation and permits no normalization,
repair, subset comparison, or digest-only shortcut. Failure permanently quarantines
both subjects and records first counterevidence. Success seals nonauthorizing
stage-1 bootstrap evidence only. Neither result replaces independent TEST.

## 11. Permanent quarantine

Seed output, A/B roots, stage-1 root, captures, compiled artifacts, receipts, and
comparison evidence never enter a production, release, admission, restoration, or
ordinary workspace path. Every owner is terminally marked quarantined after evidence
capture; no later invocation can reacquire or publish it. Logical authority is
invalidated before best-effort private-directory discard. No secure erase, media
sanitization, or recovery-resistance claim is made.

## 12. Explicit DEV TCB and residual risk

The residual DEV TCB includes the future hand-authored seed and comparator source;
Ruby if selected; macOS 26.6.2 build 25G83; admitted rustfmt/rustc and their complete
loader/framework/sysroot closure; SHA-256 and codec implementations; custody and
supervisor adapters; process creation and observation; kernel, filesystem, memory,
CPU/hardware; and the independent comparison implementation. Deterministic common
mode can make A, B, stage-1, comparator, and later TEST agree incorrectly. The host
limits are observed qualification ceilings, not a hermetic sandbox proof.

The seed reduces no trusting-trust risk by itself. This larger named TCB is accepted
only to obtain bounded walking-skeleton evidence before the canonical implementation
can replace and delete it.

## 13. Nonclaims and prohibitions

This DESIGN authorizes no TEST goldens, expectations, mutants, source code, source
execution, generated Rust, candidate, tool invocation, artifact use, repository
overlay, promotion, release, admission, restoration, production, or push. It changes
no Rune, Scry, Smith, Engrave, compiler, interpreter, target contract, projection
contract, or refusal registry. It adds no production target owner and makes no
self-hosting, fixed-point, DDC, hermeticity, formal verification, memory-safety-of-
the-host, secure deletion, supply-chain, or correctness claim.

Any implementation omission, weakened inherited clause, additional input, changed
identity, retry, repair, raw target path, TEST dependency, untyped failure, partial
custody, nonquarantined byte, or broader claim is DESIGN drift and returns to a new
DESIGN review. Sponsor acceptance cannot waive a Boolean mismatch.
