# DirectC0BuilderDevV1 pre-run request

Status: **DESIGN request only. No C0 source, generator execution, candidate,
Rust, constructor work, repository mutation, promotion, or TEST execution is
authorized by this packet.**

## 1. Purpose and authority

This request freezes the smallest direct stage-0 experiment that could produce
DEV-only Smith builder-projection evidence after a separate sponsor decision.
It deliberately forfeits the canonical implementation-Rune and self-projection
claim. Its sole proposed result is a quarantined candidate for independent
comparison with the already frozen bounded DEV TEST packet.

The semantic authority is projection design
`6844891b11f9ac5a927b4e97a333bf8714600b3a`:

- contract SHA-256
  `7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5`;
- FSM SHA-256
  `8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8`;
- independent DESIGN GO `b8a2c2ccb2257f338eb53a08fc1a0538fcee30ba`,
  review SHA-256
  `bee08777bc28811ee20e7ccda4aa72d72af8f730b4ffd871ce0a5cbf6346a8d2`;
- formal/security DESIGN GO
  `0aecb04ebea6d5f177b0be82d639d2783c724f1f`, review SHA-256
  `247bbf1cac5f2c22b69ccd59f2b3ed2ecf17c9ce68cbd19642d8f4cc04e06e36`.

The inherited target authority is
`20f615644034c302566cc584856c405401c5da09` (contract SHA-256
`314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06`,
FSM SHA-256
`2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275`).
The Smith integration baseline is the tree at DEV TEST GO
`389954d2b61696fbc1551237abe2e8f84f39f3ba`.

Independent comparison is governed only after generation by bounded DEV
expectation authority `ec3ea380ba4c254990724d015302a41e8eb65e6b` and
SmokeV3/charter `55dc96ea10f4f0021ba375fb4fd05065c51f9354`.
Those TEST artifacts are intentionally not generator inputs.

## 2. Host selection: Ruby, not OCaml

The proposed host is the operating-system Ruby runtime, invoked without RubyGems:

```text
path=/usr/bin/ruby
SHA-256=4d57327e7abe67e1c3f84a0869f4239b3324a3d7ea20a70077450e688282fe4f
version=ruby 2.6.10p210 (2022-04-12 revision 67958)
platform=universal.arm64e-darwin25
host=aarch64-apple-darwin25
OS=macOS 26.6.2 build 25G83 arm64
```

The executable's observed load commands bind Ruby framework `2.6.10`, Security
framework `61901.160.44`, Foundation `5026.6.7`, libSystem `1356.0.0`, and
libobjc `228.0.0`. They are platform observations, not fully content-addressed
dependencies; that limitation is retained as sponsor risk in section 10.

Ruby is the smaller already-available route. The exact current DEV expectation
oracle and SmokeV3 verifier are Ruby at SHA-256
`73b92b9977bca9d72a24263df86a63f649e4e31cb621a22e8fe18c93e63bc526`
and `681dc6ade6a8c3c1a81a782a4b300bd251e4b46c9df6961b1f6384a85153621f`.
That is precedent for bounded binary/identity work, not permission to consume
those files. A Ruby source file runs directly and the proposed generator can use
only core `String`, `Array`, `Integer`, and bounded file I/O while carrying its
own fixed SHA-256 routine.

The available OCaml alternative would introduce at least an OCaml compiler,
standard library, link step, produced executable, and build-command identity.
The observed `/opt/homebrew/bin/ocamlc` is version `5.5.2`, SHA-256
`be9b857f088c32b4b7fefe2ea234721bbc3b11b08353e3f0b05401776b4221dd`;
the alternate OPAM compiler is a different version and binary. OCaml supplies
no semantic reduction for this one finite generator and increases the pre-run
trusted and effectful surface. It is rejected for this request.

No gem, bundle, `require`, `load`, FFI, native extension, shell, subprocess,
compiler, package manager, or network client is permitted. The future complete
generator source, named `DirectC0BuilderDevV1.rb`, must be independently frozen
with an exact SHA-256 before any run. This request creates neither that source
nor its hash.

## 3. Pure finite generator boundary

The future generator has one pure semantic function:

```text
generate(authority_bytes, baseline_bytes) -> four candidate payload files
```

It must first byte-verify every input against the closed input manifest, then
derive the complete projection implementation from the equations in the frozen
projection and target authorities. Its semantic core is total and side-effect
free. A minimal wrapper may perform only the named reads and create-only writes
below. The generator may not read its own output, use a previous run, dispatch
on TEST fixtures, or contain an expected candidate hash or expected manifest.

The generator must implement the complete bounded positive and refusal domain,
not six-row fixture dispatch: exact BBQ1 -> proof validation -> source scan ->
BBA1 -> RAST1 -> LayoutV1 for the four core chains; semantic `BoundExceeded`;
canonical counters; upstream affine-invalid/no-Smith; and zero-output BBR for
tag 7, dynamic, helper, and all unsupported forms. All authority bounds and
first-failure laws remain unchanged.

The only candidate payload paths, relative to an empty output root, are:

```text
src/rust/smith/src/main.rs
src/rust/smith/src/builder_projection.rs
direct-c0-builder-dev-v1.lineage.json
direct-c0-builder-dev-v1.payload.sha256
```

`main.rs` is a complete deterministic successor of the exact baseline, not a
patch. `builder_projection.rs` contains the bounded capability. The canonical
lineage JSON contains authority, baseline, generator, Ruby, environment, and
resource-profile identities but no run path, time, host name, PID, or nonce.
The payload manifest is UTF-8 with LF, sorted bytewise by relative path, and has
one `SHA256 SP size SP path LF` row for the other three payload files. It cannot
hash itself. No other stdout, stderr, file, symlink, socket, or extended
attribute is a successful output.

## 4. Closed inputs and excluded TEST material

Before a separately authorized run, custody must copy these exact immutable
files into `input/` under their listed relative names and construct a sorted
input manifest from these identities:

| Input | SHA-256 |
| --- | --- |
| `projection/req/smith-rust-affine-byte-builder-projection-v1.md` | `7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5` |
| `projection/fsm/smith-rust-affine-byte-builder-projection-v1.machine.rune` | `8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8` |
| `target/req/smith-affine-runtime-rust-target-v1.md` | `314af8e9cd8a056ea48fc545d59678551e0edcfe40e428d697a9c4d5adbcdf06` |
| `target/fsm/smith-affine-runtime-rust-target-v1.machine.rune` | `2c55ebba629dd60ace6f36491cba74585b8d051f8b6ccaa3d96663857af58275` |
| `baseline/src/rust/smith/src/main.rs` | `18e39b6b81cc997c701f10f5b6e45174d2f9fcfe01cf2fe57dd5a218d6105a0e` |
| `baseline/src/rust/smith/Cargo.toml` | `bcb5733d4cf7253d2767526ae9230bb928e35e6eed113530b525aea0217938ac` |
| `baseline/src/rust/Cargo.toml` | `0f8dc064a9c11005e4518c5473734c8caa8b3dd9cfa4fe29066c26bec446b9ee` |
| `baseline/src/rust/Cargo.lock` | `a82398d37856a21d88338c4898bdcf1caa71b9b81e73654825a665ab69e9ec83` |

The Cargo files are lineage constraints only; the generator may verify but not
rewrite them. The input manifest itself is prepared by custody, frozen before
the attempt, and included in run evidence; it is not semantic authority.

The read denylist is categorical: no `expectations.json`, `expected.bbsmoke`,
DEV oracle, Smoke verifier, golden Rust, expected manifest, mutant result,
restoration receipt, candidate, previous output, `.git`, network response,
clock, random source, locale database, home directory, process table,
environment-derived path, or ambient repository file may be opened. A TEST file
present anywhere in the sandbox is an effect-boundary failure even if no access
is observed; the run roots therefore contain none.

## 5. Workdir, environment, command, and effects

The proposed custody root is an empty, non-repository directory
`/private/tmp/direct-c0-builder-dev-v1/` containing read-only `generator/` and
`input/`, plus initially absent `run-a/` and `run-b/`. Each run receives its own
fresh output directory created with mode `0700`; neither directory exists when
Ruby starts. Symlinks, hard links to writable files, mounts, inherited file
descriptors beyond standard channels, and shared caches are forbidden.
Supervisor umask is exactly `077`; successful payload files are regular mode
`0600`. Generator and input files are read-only to the run identity.

The exact environment allowlist is:

```text
PATH=/usr/bin:/bin
LANG=C
LC_ALL=C
TZ=UTC
SOURCE_DATE_EPOCH=0
RUBYOPT=
RUBYLIB=
GEM_HOME=
GEM_PATH=
BUNDLE_GEMFILE=
```

All other variables are absent. The generator must not call `ENV`, so even these
values are execution constraints rather than semantic inputs. The two commands
differ only in the final output-root literal:

```text
/usr/bin/ruby --disable-gems -- generator/DirectC0BuilderDevV1.rb input run-a
/usr/bin/ruby --disable-gems -- generator/DirectC0BuilderDevV1.rb input run-b
```

The current directory is exactly the custody root. Standard input is closed.
Successful stdout and stderr are empty. The host supervisor allows reads only
from the frozen Ruby/runtime, generator, and input set; create-only writes only
below the selected run root; and no network, IPC, process creation, dynamic
code loading, device, clock, random, repository, or other filesystem access.
Any attempted disallowed effect terminates the attempt and preserves a
content-free effect receipt outside the generator's output root.

## 6. Bounds, halting, and resources

The future generator source is at most 262,144 bytes. Closed input payload is at
most 524,288 bytes. Output limits are:

```text
main.rs <= 131072
builder_projection.rs <= 262144
lineage.json <= 65536
payload.sha256 <= 65536
total output <= 524288 bytes; exactly four regular files
```

Projection-internal bounds remain exactly:

```text
MaxFabricBytes=1048576 MaxBbqBytes=1049000 MaxBbaBytes=512 MaxBbaNodes=3
MaxN=4 MaxLiteralBytes=4 MaxRastNodes=65535 MaxRastDepth=256
MaxRustSourceBytes=262144 MaxOutputFiles=3 MaxProjectionWork=4194304
```

Generator loops range only over a fixed table, bounded input bytes, bounded
output bytes, or the frozen RAST ceiling. Recursion, retry, repair, discovery,
and unbounded collection growth are forbidden. A sufficient logical work cap is

```text
W <= 64*input_bytes + 256*output_bytes + MaxProjectionWork
  <= 171966464 charged primitive steps.
```

Every append checks its destination bound first. Peak live generator-owned byte
storage is at most `generator + 2*input + 3*output <= 2,883,584` bytes;
host-runtime overhead is separately capped at 1 GiB resident memory. Supervisor
ceilings are 60 CPU seconds, 90 wall seconds, 16 file descriptors, one Ruby
process, zero child processes, and a 1 MiB per-file OS limit. Reaching any
logical or supervisor bound is failure with zero promoted files. These ceilings
are containment, not evidence that the algorithm is correct.

## 7. Two fresh runs and complete equality

Run A is attempted once. Only after it exits successfully, has empty channels,
exactly four allowed regular files, a valid lineage file, and a manifest that
recomputes over all three payloads may its directory be sealed read-only. Run B
then starts once from the same read-only generator and input bytes in a newly
absent directory. It may not observe Run A.

Reproduction succeeds only if all of the following are byte-identical:

1. the complete `payload.sha256` files;
2. each of the three manifest-listed files;
3. relative file names, sizes, modes, and file count; and
4. the independently recomputed complete payload manifests.

Directory metadata, inode, and absolute path are observations but identity
noninputs. Missing, extra, changed, reordered, or malformed content is mismatch.
There is no third run, majority vote, normalization, repair, patch, fallback,
or tolerance. Mismatch, timeout, disallowed effect, nonempty channel, cleanup
failure, retry request, or repair request produces zero promotion and HOLD.

## 8. Independent DEV TEST handoff

Only after complete A/B equality may an independent DEV TEST custodian receive a
read-only copy of the reproduced payload. The generator and its author do not
receive TEST bytes. The custodian then compares the candidate against:

- expectation contract SHA-256
  `40727940c75ab410e96a54a76cb1523b4f4e5317b7c4feb058b5dd9e06cd3203`
  and FSM SHA-256
  `40871bb64d6a07a020b1c2fa5efdb1f20a9edd29714bcdc0007767b5016303e6`;
- independent oracle SHA-256
  `73b92b9977bca9d72a24263df86a63f649e4e31cb621a22e8fe18c93e63bc526`
  and expected packet SHA-256
  `2a0d03995a4d9fb0af13517602209af4a387663208a6b7a524651b5d1a021f3c`;
- SmokeV3 contract/FSM/verifier/expected-byte hashes
  `7bdcedae...`, `0255b4f5...`, `681dc6ad...`, and `27c0bb8c...` as fully
  bound in commit `55dc96ea10f4f0021ba375fb4fd05065c51f9354`.

The independent custodian owns rustfmt/rustc and targeted Smith regression
execution under their already frozen identities. Generator output is never
used to update a golden, expectation, oracle, or manifest. Any comparison or
tool failure remains counterevidence. Even complete PASS freezes only a
quarantined DEV candidate/evidence packet for separate review.

## 9. Quarantine, cleanup, and zero promotion

The custody root is outside the repository. No generated byte may be copied,
linked, staged, committed, loaded by ordinary Smith, or treated as a baseline
under this request. A and B remain sealed until the independent result and
effect receipts are hashed. On PASS or ordinary FAIL, cleanup is a single
supervisor-owned removal attempt after evidence capture. On mismatch, unknown
effect outcome, custody discrepancy, or cleanup failure, the roots remain
quarantined and inaccessible pending a separate decision. Cleanup is never
retried by the generator and cleanup failure can never become success.

Promotion count is exactly zero on mismatch, effect, retry, repair, TEST
failure, cleanup failure, or outcome uncertainty. It is also zero on PASS under
this DESIGN request: a later candidate-freeze authority would be required even
to move reproduced bytes into a review branch.

## 10. Residual host trust requiring sponsor acceptance

The sponsor must explicitly accept that the complete future Ruby generator and
`/usr/bin/ruby` are a new stage-0 trust root. Ruby dynamically depends on the
macOS loader, Ruby framework, Foundation, Security, libSystem, libobjc, kernel,
filesystem, CPU, and supervisor. The executable hash and OS build constrain but
do not content-address every page loaded by those components. Sandbox policy,
effect observation, and two-run equality can miss a deterministic malicious
runtime, kernel, hardware, or common-mode generator defect. A deterministic
seed can emit the same compromised bytes twice, and the current Ruby DEV oracle
shares language/runtime lineage even though it is independently frozen.

The two-run check detects instability and ambient dependence; it is not DDC and
does not remove trusting-trust risk. Independent DEV TEST challenges behavior
only over its bounded rows and mutants; it does not prove the complete domain.
No run may begin until an accountable sponsor signs this residual-risk statement,
binds the complete generator source and supervisor identities, and authorizes
exactly two attempts under this packet.

## 11. Explicit nonclaims

`DirectC0BuilderDevV1` is not Smith self-projection, Rune -> Scry -> Smith
implementation lineage, an executable implementation Rune, proof of Rune
expressibility, self-hosting, a fixed point, DDC, constructor admission, C0
generalization, CompilerRune, BSM2, backend admission, restoration, admission,
release, production, or push. It does not weaken the constructor ANDON or the
25-row restoration gate. It authorizes no handwritten Rust, post-generation
patch, generator source, execution, candidate, TEST run, or repository change.

The next possible action is independent DESIGN review of this request and its
FSM. Anything else remains HOLD.
