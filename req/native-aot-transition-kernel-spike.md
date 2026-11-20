# Native AOT transition-kernel spike

Status: **bounded experiment; not an admitted Smith target or production runtime**.

## Intent

Test whether one Scry-qualified, deliberately non-Turing Rune machine can be
lowered into a small ahead-of-time arm64 transition kernel while preserving the
same executable obligations as Smith's qualified Rust projection. The spike
must measure feasibility without weakening Rune, introducing runtime code
generation, or representing a host linker, loader, operating system or effect
adapter as part of a closed trusted kernel.

## Governing invariant

For admitted source `M`, Scry IR `I`, normalized execution IR `E`, reference
evaluator `R`, generated Rust `G`, arm64 kernel `A`, state `s`, and bounded
obligation evidence `e`:

```text
obligations(M) = obligations(I) = obligations(E)
R(E, s, e) = G(I, s, e) = A(E, s, e)
```

Equality includes success, emitted signal, next state and typed refusal. A
backend that cannot enforce one admitted obligation emits no object bytes.

## Version-one experiment boundary

The first spike admits only a pure transition kernel:

- arm64 on macOS;
- one exact machine and immutable lineage;
- at most 4,095 states, signals and transitions;
- compelled states with zero or one outgoing edge;
- transition preconditions and destination postconditions represented by at
  most 64 exact digest-bound evidence bits;
- no guards, invoked children, effects, authority gates, permits, world
  conditions, relations, dynamic allocation, syscalls, FFI, writable-executable
  memory or runtime code generation; and
- no claim that producing or executing the kernel settles an owner effect,
  advances a durable workflow, authorizes rollout or proves the design correct.

Smith's existing emitted-signal directionality remains invariant. The kernel
does **not** accept an event/signal as caller input. Its stable experimental ABI
is conceptually:

```text
rune_step(current_state: u32, evidence: u64) -> outcome: u64
```

The kernel derives the only compelled edge. A success outcome contains the
next-state and emitted-signal identifiers. A refusal outcome contains a closed
reason such as invalid state, missing obligation evidence or incompatible IR.
Callers cannot select an authored signal.

## Execution IR

The versioned execution IR is a closed ordered value containing:

- source, typed-IR and Smith identities;
- ordered state and signal dictionaries;
- initial state;
- for each admitted state, zero or one edge with source, destination, emitted
  signal and ordered precondition/postcondition evidence identities; and
- an evidence dictionary from bit position to obligation kind and digest.

Lowering refuses unknown fields, duplicate identifiers, non-compelled choice,
more than 64 obligations, unsupported semantics or any identity mismatch. The
reference evaluator and arm64 emitter consume this same value; neither walks
the richer Actor independently.

Refusals retain obligation kind and evidence identity. A missing precondition
and a missing postcondition are therefore distinct native outcomes rather than
being normalized into a generic false result.

## Artifact boundary

The spike should emit arm64 machine code in a minimal Mach-O object with one
exported pure function and immutable lineage/evidence metadata. A separately
identified host harness may use the platform linker and loader to form and run
an executable for differential qualification. Those tools remain outside the
kernel and must be reported as experimental dependencies. Success does not yet
claim a closed binary toolchain, code signing, a custom executable-format
loader or production sandbox.

## Qualification

The spike passes only when it:

1. lowers one real Scry result through the public Rune→Scry path;
2. exhaustively compares the reference evaluator, generated Rust and arm64
   kernel for every admitted state and every relevant evidence combination;
3. proves missing obligation evidence, invalid states and unsupported semantics
   refuse before state advancement or object emission;
4. mutation-tests branch direction, state/signal packing and evidence masking;
5. binds and verifies source, IR, compiler, execution-IR and object identities;
6. measures compiler latency, link latency, object/executable size, kernel
   throughput and resident-memory observations with method and gaps explicit;
7. emits content-free RED/USE/golden-signal observations without making them
   compilation control flow; and
8. records the host linker, loader, kernel, CPU and harness as retained external
   dependencies rather than claiming “no external risk.”

## Promotion gate

Promotion into a Smith target requires a separate accountable-human decision,
an independently implemented verifier, reproducible artifact/signature policy,
and explicit treatment of effects, authority, invoked children, choice and
platform expansion. The spike itself cannot make that decision.

## Qualification snapshot — 2026-11-20

`bash src/rust/smith/test/run_native_aot_spike.sh` qualifies the bounded experiment
on an arm64 Mac without admitting it as a Smith target. The observed run:

- passed 24 exact three-way comparisons across the reference evaluator,
  generated Rust and the linked arm64 kernel, including both typed obligation
  refusals, terminal state and invalid-state boundaries;
- refused an invoked-child fixture and emitted neither object nor manifest;
- verified typed-IR and object lineage, mutation checks and content-free
  compile observations;
- emitted 84 bytes of code in a 1,220-byte Mach-O object and linked a
  33,608-byte host executable;
- observed 0.50 seconds source-to-object, 0.05 seconds host linking and 0.02
  seconds for 10,000,000 kernel calls on that single host; and
- could not observe resident set size because the sandbox denies the `sysctl`
  used by macOS `/usr/bin/time -l`.

These are feasibility observations, not portable performance guarantees. Scry,
the Rust spike emitter, Apple arm64 ABI, host compiler/linker, Mach-O loader,
macOS kernel and arm64 CPU remain in the disclosed trusted/dependency surface.
Destination packing is exercised end to end. The one-edge fixture cannot
lawfully manufacture a second signal solely for testing because Rune correctly
refuses unused declarations; the continuation fixture below closes that gap.

## Continuation hypothesis result — 2026-11-20

`bash src/rust/smith/test/run_native_aot_hypothesis.sh` adds a lawful two-edge,
three-state machine and compares the reference evaluator, generated Rust,
minimal independent Rust baseline and arm64 kernel. The observed run establishes:

- 64 exhaustive state/evidence comparisons agree across all four evaluators;
- feeding the first returned state into the next call advances twice, preserves
  terminal refusal and exercises a nonzero signal identity;
- warm native source-to-object compilation is approximately 0.21 seconds for
  both one and two edges; the first 0.50-second observation is cold-cache cost,
  not evidence of reverse scaling;
- generated-Rust projection plus optimized `rustc` takes approximately 1.06
  seconds on the same host;
- native code grows from 84 to 144 bytes and the object from 1,220 to 1,588
  bytes when moving from one edge to two; two points are consistent with, but
  do not prove, linear scaling;
- the native and minimal optimized Rust kernels both take approximately 0.01
  seconds for 10,000,000 calls at the available timer resolution; and
- generated Rust takes approximately 0.59 seconds for the same calls because
  its qualified public `advance` path includes per-step timing, observation and
  unwind isolation. That is an instrumentation-boundary difference, not
  evidence that native instructions are intrinsically faster than optimized
  Rust.

The deterministic-kernel hypothesis is therefore **supported**: direct native
projection preserves the tested semantics while materially reducing build
latency, artifact size and the execution surface. At this stage the stronger
closed-system hypothesis remained **unproven**: the emitter is Rust, the host
linker/loader are external, runtime observation is outside the kernel, and the
independently implemented artifact verifier and durable continuation envelope
described below had not yet been added.

## Comparative dispatch benchmark — 2026-11-20

`bash src/rust/smith/test/run_native_aot_benchmark.sh` generates lawful Rune
machines at 2, 4, 8, 16 and 32 states. Thirty-two is the current honest ceiling:
each nonterminal edge carries a precondition and destination postcondition, so
31 edges consume 62 of the admitted 64 evidence identities. Every timed pair
first proves checksum equality across 100,000 inputs. Measurements use 5,000,000
steps, seven repetitions, optimized C/Rust harnesses and the median below.

| States | Native first | Rust first | Native tail | Rust tail | Native random | Rust random | Code / object bytes |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 2 | 1.84 ns | 1.68 ns | 1.53 ns | 1.69 ns | 9.36 ns | 4.53 ns | 84 / 1,220 |
| 4 | 1.84 ns | 1.84 ns | 2.15 ns | 1.84 ns | 11.16 ns | 9.86 ns | 196 / 1,948 |
| 8 | 1.84 ns | 1.84 ns | 3.37 ns | 2.15 ns | 12.51 ns | 12.40 ns | 420 / 3,404 |
| 16 | 1.84 ns | 2.45 ns | 5.83 ns | 1.84 ns | 13.57 ns | 12.01 ns | 868 / 6,348 |
| 32 | 1.84 ns | 2.45 ns | 10.73 ns | 1.84 ns | 15.24 ns | 12.71 ns | 1,764 / 12,236 |

The benchmark falsifies a blanket native-speed claim. The current native
linear baseline is competitive at the head of the chain, but its sequential
`cmp` / `b.ne` dispatch is visibly linear: at the 32-state tail it is about 5.8
times slower than LLVM's optimized Rust match. Random dispatch is about 20%
slower at 32 states. This result was retained rather than explained away.

Artifact compactness remains strongly supported: the linked native harness is
33,872 bytes versus 486,040 bytes for the minimal Rust executable on this host.
Warm Rune-to-native compilation is 0.21–0.24 seconds. Compiling already-emitted
minimal Rust is faster at 0.13–0.14 seconds, while the full observed
Rune-to-generated-Rust-to-optimized-binary path remains about 1.06 seconds.
Thus native wins the current end-to-end projection path, not `rustc` in isolation.

These are single-host microbenchmarks. Fixed scenarios isolate dispatch more
cleanly than the random lane, whose input-generation costs differ between C and
Rust. Runtime observation parity, memory, energy, cache counters and a second
host remain open before any production performance claim.

### Balanced-tree follow-up

The emitter now uses a bounded balanced tree of direct `cmp`, equality, lower
and unconditional branches. The same semantic and checksum gates pass. Its
repeated benchmark is:

| States | Native first | Rust first | Native tail | Rust tail | Native random | Rust random | Code / object bytes |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 2 | 2.15 ns | 1.67 ns | 1.84 ns | 1.66 ns | 8.47 ns | 4.09 ns | 100 / 1,268 |
| 4 | 2.32 ns | 1.74 ns | 1.40 ns | 1.72 ns | 11.41 ns | 9.27 ns | 228 / 2,012 |
| 8 | 2.74 ns | 1.83 ns | 1.84 ns | 2.15 ns | 13.91 ns | 12.21 ns | 484 / 3,500 |
| 16 | 2.91 ns | 2.35 ns | 2.00 ns | 1.69 ns | 16.51 ns | 12.15 ns | 996 / 6,508 |
| 32 | 3.37 ns | 2.45 ns | 2.45 ns | 1.84 ns | 18.77 ns | 12.74 ns | 2,020 / 12,524 |

The tree removes the linear tail pathology: 32-state tail dispatch improves
from 10.73 to 2.45 ns. It is not an overall win. The first state becomes 83%
slower than the linear baseline and random dispatch becomes 23% slower, with
multiple unpredictable conditional branches. Code grows approximately 15%.

Inspection of optimized Rust assembly confirms LLVM uses a bounds check and
jump table for the 32-state fixture; it did not algebraically erase dispatch.
A jump-table experiment is therefore technically justified, but not yet
admitted: an indirect branch adds a distinct speculative-execution and control-
flow threat surface. The next slice should benchmark a bounds-checked,
immutable table alongside the balanced tree and threat-model persisted or
untrusted state input before choosing either topology.

### Descriptor-fabric fold

The holofractal correction is to stop projecting authored graph geometry into
instruction traversal. The current emitter folds each state into a 16-byte
immutable descriptor containing destination, signal, precondition identity,
ordered postcondition mask and terminal classification. One structurally fixed
148-byte kernel bounds-checks the state, uses `csel` to clamp the speculative
table index, directly addresses the descriptor and evaluates the exact authored
obligations. It uses no indirect executable branch.

The same 5,000,000-step, seven-repetition benchmark produces:

| States | Native first | Rust first | Native tail | Rust tail | Native random | Rust random | Code / fabric / object bytes |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 2 | 2.15 ns | 1.66 ns | 1.84 ns | 1.66 ns | 10.81 ns | 4.53 ns | 148 / 32 / 1,428 |
| 4 | 2.15 ns | 1.84 ns | 1.84 ns | 1.84 ns | 10.68 ns | 9.64 ns | 148 / 64 / 2,076 |
| 8 | 2.15 ns | 1.84 ns | 1.84 ns | 2.15 ns | 10.62 ns | 12.25 ns | 148 / 128 / 3,372 |
| 16 | 2.15 ns | 2.45 ns | 1.84 ns | 1.84 ns | 10.86 ns | 12.12 ns | 148 / 256 / 5,996 |
| 32 | 2.15 ns | 2.45 ns | 1.84 ns | 1.84 ns | 10.81 ns | 12.73 ns | 148 / 512 / 11,244 |

The state-count curve is gone. At 32 states native first-state dispatch is about
12% faster than optimized Rust, tail dispatch is equivalent, and randomized
dispatch is about 15% faster. The fixed descriptor overhead loses badly to
Rust's two-state specialization on the smallest random fixture, then crosses
over between four and eight states. Code shape and size remain constant; only
the state-count immediate and immutable fabric vary. Object growth above the
16-byte descriptors is dominated by retained lineage/evidence metadata.

This supports the fold hypothesis: physical traversal can disappear while the
authored transition law, typed refusals and continuation traces remain exactly
equal across all qualification cases. This first fold deliberately kept the
descriptor literal pool in read-only/executable `__text` to isolate the shape
before implementing cross-section relocation. The trust-closure tranche below
removes that temporary layout rather than treating it as acceptable.

## Trust-closure tranche — 2026-11-20

`bash src/rust/smith/test/run_native_aot_trust_closure.sh` closes the bounded
artifact and continuation gaps without admitting the target. Descriptor data is
now in a distinct non-executable `__TEXT,__const` section. The fixed kernel is
152 bytes and reaches the fabric through exact arm64 PAGE21/PAGEOFF12
relocations. A separately implemented verifier rejects any mismatch in Mach-O
shape, section permissions, relocations, symbols, instruction template,
descriptor bounds, authored observation contract, lineage or object digest.
It also rejects a structurally invalid descriptor after the qualification
harness recomputes the object's manifest digest, proving the check is not merely
hash equality.

The continuation host invokes that verifier before every advance, derives the
initial state from the verified manifest and resumed state from the verified
prior envelope, and never accepts caller-selected state. Its no-overwrite,
synced checkpoint binds target, machine, source, execution IR, object, runner,
verifier, sequence and previous envelope. Two lawful advances and the terminal
refusal qualify end to end. Tampered envelopes, a foreign runner and checkpoint
overwrite are refused; terminal and obligation refusals emit no checkpoint.

Runtime observations report outcome, evaluated obligation count, eligible
transition count, candidate capacity, checkpoint result and content-free
lineage. The verifier derives and checks that observation contract against the
compiled fabric. The disclosed duration boundary is the qualified host process,
not kernel-only time. Closing the observation sink still permits the durable
checkpoint, proving telemetry failure does not control execution.

The complete post-separation rerun preserves all 24 base comparisons and 64
continuation comparisons. At 32 states the kernel remains 152 bytes with a
512-byte fabric in an 11,409-byte object. Median kernel measurements are 2.15 ns
for the first state, 1.84 ns for the tail and 10.87 ns for randomized dispatch,
versus 2.45 ns, 1.84 ns and 12.68 ns for optimized Rust. Warm native compilation
is 0.36–0.38 seconds after retaining the canonical source, typed IR and execution
IR and hashing the exact Scry binary. The native host executable is 33,904 bytes versus 486,040
bytes for the Rust comparison. These remain single-host microbenchmarks, not
portable performance claims.

Trust closure is deliberately incomplete. The self-digest detects accidental or
unmediated mutation but is not a signature or owner authorization: a writer can
recompute it. The verifier is independently derived code in the same repository,
not organizational IV&V. Effects, authority settlement, invoked children,
choice, cross-platform qualification, memory/energy measurement and a closed
toolchain remain outside this tranche. Promotion therefore remains a human
decision and is not implied by any passing script.

## Bounded sponsor-authorization rail — 2026-11-20

`bash src/rust/smith/test/run_native_aot_authorization.sh` adds an external
human trust root without allowing the experiment to promote itself. The tool
prepares an immutable request for exactly one closed decision:
`continue-bounded-experiment`. The request binds the sponsor identity, external
allowed-signers policy, protected system SSH signature verifier, machine/source/
typed-IR/emitter/execution-IR/object identities, manifest, artifact verifier,
runner, continuation verifier, exact continuation envelope and exact
trust-closure qualification evidence. Preparation re-runs artifact and
continuation verification and refuses inputs that change during those checks.

The sponsor signs the exact request bytes in the dedicated
`rune.native.authorization.v1` SSH namespace. Verification re-runs the live
lineage checks and requires the signature identity to be admitted by the bound
policy. Qualification proves refusal of unsigned byte changes, foreign
identities, a cryptographically valid replacement policy, another signature
namespace, degraded qualification evidence and a correctly self-digested
`production-rollout` request signed by the otherwise valid test sponsor. A
valid signature therefore cannot broaden the tool's closed decision scope.

The automated qualification uses an ephemeral test identity; it is not the
accountable human's decision. A signed request attests authorization under the
exact external policy and evidence it names. It does not prove the evidence,
design or runtime behavior correct, settle an effect, admit a Smith target or
authorize production rollout. Trust-policy provisioning, key lifecycle,
revocation, organizational IV&V and the real sponsor ceremony remain explicit
operational work.

## Reproducible release bundle — 2026-11-20

The release tranche closes two provenance gaps discovered while attempting to
package the authorization evidence. The emitter now publishes the exact
canonical source, decoded Scry typed IR and normalized execution IR through one
atomic no-overwrite operation. The manifest and signed authorization request
also bind the exact Scry and Smith emitter binaries. The executable lineage is
therefore source → Scry → typed IR → emitter → execution IR → object rather
than beginning at an unretained digest.

`bash src/rust/smith/test/run_native_aot_release_bundle.sh` produces one closed,
deterministically encoded bundle containing 16 entries: the three semantic
representations, Scry, emitter, native object, manifest, runner, artifact and
continuation verifiers, continuation, qualification evidence, authorization
tool, trust policy, request and signature. Reassembling identical inputs is
byte-identical. Verification requires the exact external trust anchor and
refuses corruption, overwrite, foreign policy and unsigned source substitution.

The qualified bundle is 6,934,892 bytes, of which 6,933,939 bytes are retained
payload and 953 bytes are framing/digests—approximately 0.014% format overhead.
Moving from path-bearing debug tools to stripped reproducible release tools
reduced the measured bundle from 19,902,084 bytes by 65.2%.

`bash src/rust/smith/test/run_native_aot_reproducibility.sh` performs two clean
builds in independent target directories. With debug information disabled,
symbols stripped, source/target paths remapped, and dependencies locked/offline,
all 10 compared outputs are byte-identical: five native tools plus canonical
source, typed IR, execution IR, object and manifest. This removes the observed
path-dependent cascade in which differing emitter bytes changed the execution
IR, object and manifest despite identical source and typed IR.

The result establishes same-host, same-Rust/Apple-toolchain reproducibility. It
does not establish hermetic dependencies, cross-toolchain or cross-platform
reproducibility, artifact transparency, key revocation or organizational IV&V.
The automated test identity is not the accountable sponsor; the separate human
ceremony below closes that decision gate without implying the others.

## Accountable sponsor ceremony — 2026-11-20

Brian, acting as the accountable human sponsor through the configured identity
`gantbd@users.noreply.github.com`, signed the exact
`continue-bounded-experiment` request in the
`rune.native.authorization.v1` namespace. The verified request identity is
`sha256:9ac194426c0f90d383802c46956c3524e7a87350570b7df02dcf8260f50af7d0`.
The resulting 6,934,876-byte bundle identity is
`sha256:d5a0902792522e46d7b86fafd264f037b78631a9f917c85a4046d271335bfed9`.

The bundle, external allowed-signers policy, request, signature, trust result,
authorization result, final verification and checksums are retained under the
ignored `artifacts/native-aot/2026-11-20-bounded-experiment/` workspace path.
The archived copy was reverified against that external policy and every archived
checksum passed. This human decision closes the bounded-experiment gate only;
Smith admission, effect settlement and production rollout remain explicitly
unauthorized.

## Smith admission candidate — 2026-11-20

The governing journey is
[`fsm/native-smith-admission.machine.rune`](../fsm/native-smith-admission.machine.rune).
Scry validates its exact source before the candidate can advance from admitted
intent to immutable freeze, qualification, provenance, transparency checkpoint,
and accountable human review.

The bounded compiler is now exposed through `smith native-candidate`. This is a
deliberately narrow Smith surface, not an alias for production code generation.
It requires an explicit `--non-production` acknowledgement, retains canonical
source, typed IR and normalized execution IR, and refuses unsupported semantics
before publishing any output. `run_native_aot_smith_candidate.sh` compares all
64 transition-kernel outcomes with the independently exercised spike, proves
the retained semantic representations are identical, and proves refusal is
zero-output both without the acknowledgement and for an invoked child.

The admission candidate also closes two operational trust gaps without changing
the signed version-1 release-bundle format:

- release verification can apply a separately managed SSH revocation file;
  qualification proves that a previously valid sponsor signature is refused
  after revocation and that a correctly signed request is refused outside the
  allowed-signers validity interval;
- `smith-native-build-environment-spike` captures a durable, self-digested
  statement of the exact committed Git tree, Git, Rust, Cargo, C compiler,
  Scry, lockfile, target and reproducibility profile and re-verifies it against
  the live environment. Capture and verification refuse a mismatched commit or
  a worktree containing tracked or untracked changes.

The build evidence says `hermetic: false`. Locked, offline dependency use and
same-host byte reproducibility are proven, but Git and its object database, the
Rust toolchain and registry cache, Apple compiler/linker/SDK/ABI/loader, and
host kernel/CPU remain external dependencies. This is an explicit
machine-checkable limit, not a hermeticity claim.

`smith-native-transparency-spike` maintains a durable, no-overwrite local hash
chain. Before recording, it re-verifies the release bundle under the exact
trust and revocation policies and binds the candidate commit, release verifier,
build-environment evidence and sponsor decision. Qualification proves refusal
of duplicate bundles, entry tampering, and a revoked sponsor. The resulting
head is independently copyable and signable, but the local ledger alone cannot
detect deletion or rollback; admission requires the head to be included in the
human review packet and retained outside the ledger directory.

### Admission decision boundary

The accountable sponsor may make exactly one next decision: admit or return
this bounded, non-production Smith target. A go decision means only that the
qualified `smith native-candidate` surface may be used for further controlled
development. It does **not** authorize production rollout, effect settlement,
ambient authority, semantic fallback, cross-platform claims, or weakening a
refusal. Those require their own evidence and later human gates.

The admission packet must bind:

1. the candidate Git commit and exact qualification commands/results;
2. the release bundle and signed bounded-experiment request identities;
3. the external trust policy and current revocation policy;
4. the build-environment evidence and its retained nonclaims;
5. the transparency-chain head retained outside the ledger; and
6. known gaps, dissent, and an explicit production-rollout no-go.

Admission is a no-go if any identity fails re-verification, the sponsor is
revoked or outside policy validity, the evidence claims hermeticity, the local
chain is not externally checkpointed in the packet, unsupported semantics emit
bytes, or the requested decision is broader than bounded Smith admission.

### Closed sponsor-decision control

`smith-native-admission-spike` projects the governing machine's
`human-review → admitted` and `human-review → returned` edges into closed
cryptographic operations. Prepare
revalidates the exact packet checksum schema and every packet entry, requires
the retained non-hermeticity and known gaps, binds the candidate commit,
machine, typed IR, qualification bundle, build evidence, transparency head,
live trust policy, live revocation policy, protected signature verifier and the
admission tool itself, then emits an immutable unsigned request for exactly
one of `admit-bounded-native-smith-target` or `return-for-remediation` in the
dedicated `rune.native.smith-admission.v1` signature namespace.

Verification checks the human signature against both the live allowed-signers
and revocation policies, revalidates the packet and requires exact payload
equality. Qualification proves refusal of overwrite, a cryptographically valid
signature over a broadened production decision, a revoked sponsor, another
signature namespace, a mutated packet entry and a recomputed packet that
falsely claims hermeticity. It also proves that an accountable return is
reported as not admitted and that unknown decisions are refused. The automated
identity is ephemeral and does not admit the real candidate. Only the
accountable sponsor can cross the real human-review edge; production rollout
and excluded semantics remain separate no-go decisions.
