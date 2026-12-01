# Smith retirement and self-hosting migration

Smith is retired to [`archive/`](../archive/README.md). Language projection becomes a
native Weave output taken from canonical `.rune.ir`; Engrave stays the native-binary
exit. No lifecycle route may call Smith. The goal is a toolchain that Rune can build
with Rune.

## Order

| # | Capability (was Smith) | Native replacement | Notes |
| --- | --- | --- | --- |
| 1 | Language projection plumbing | `rune weave --target rust --out-dir D X.rune.ir`: native emitter, receipt binding source, IR, and target identities (Oracle L13) | **Done** (`rust-machine-v1`, `make test-projection`); machine IR only, enums plus a total `step` |
| 2 | Richer FSM to Rust (what `codegen rust` added: signals, rungs, obligations, refusals; about 1.6k lines) | Extend the Weave `rust` target over `machine` IR | Re-home semantic-parity fixtures from `archive/rust/smith/test/` |
| 3 | Domain artifacts (`domain-rust`, `domain-test-rust`, about 2.4k lines) | Weave `rust` target over `domain` and `domain-test` IR | **Done** (OCaml translation: `rust-domain-v1` for types, ports, functions, codecs, bounded collections, `fold`; and `rust-domain-test-v1` for `domain-test` with digest-verified subject). Next: re-home generic acceptance and hostile `reject-*` fixtures; consumer-owned corpora stay in their own repositories and are never vendored here |
| 4 | Other language targets (Erlang, Gleam, Elixir, TypeScript, NIF, Go) | One Weave target each, on demand | Not all need to survive |
| 5 | Presentation projections and roundtrip | Decide per format; `flow_export` already covers flow graphs | Candidates to drop |
| 6 | Actor Profile native equivalence | Re-establish against the native Rust target | Restores the asserted equivalence |
| 7 | `fmt`, LSP | Separate decision | Not on the lifecycle path |

Each step lands with its own `make` target in `self-assess`, an Oracle L14 status change
from Deferred to Implemented, and a v6 FSM edge, in that order of evidence.

## Self-hosting gate

Self-hosting is Deferred in Oracle L14. It needs steps 1 to 3 (a native Rust projection
of Rune's own machine and domain artifacts) before Rune's tools can be generated from
Rune sources.

## Temporary allowances

None. The emitted modules carry no lint allowances (`make test-projection` fails on any
`allow(`), and the tests link generated modules as library crates so they need none.

## Generated-code obligations (`run_rust_quality_gates_tests.sh`)

Every emitted Rust module must meet, as executable gates: `clippy::all -D warnings`; no lint
allowances; no panic path (`unwrap`, `expect`, `panic!`, `unreachable!`, `todo!`); and the
closed set (no `unsafe`, `loop`, `while`, `extern`, `include!`, dynamic dispatch, heap
indirection, or ambient `process`/`fs`/`net`/`time`/`env`/`thread`/`io`). Status:

| Gate | Status |
| --- | --- |
| clippy::all, no allowances, panic-free, closed set | **Enforced** on machine, domain, and test outputs |
| rustfmt-canonical output | **Tracked ratchet**: the fixed runtime is formatted; expression bodies are not yet. `door` is enforced clean; the rest is reported. Needs a width-aware layout engine that reproduces rustfmt's heuristics (call args 60, struct literal 18, chain 60, if/else 50, line 100) |
| Byte-chunk (BCM4) intrinsic | **Not in the Rust fork**: it belongs to the neutral route (BCM4 Weave, then Invoke and Engrave); the Rust projection refuses it with a typed `UnsupportedConstruct` |
| RED/USE/golden-signal observation of the projection operation (`req/domain-artifacts.md` instrumentation acceptance) | **Not yet emitted** by Weave: one content-free terminal record (red, use, golden signals, lineage) to an optional `RUNE_OBSERVATIONS` sink; telemetry never decides the outcome |

## Direction: AST to AST

The Rust projections lower typed `.rune.ir` to a Rust AST and a single printer renders it;
they should not concatenate strings. A small, closed, typed Rust AST (items, types, patterns,
expressions, attributes) makes the lowering total, keeps type-directed choices (Copy, idioms)
in one place, and puts every rustfmt layout rule (line 100, call args 60, struct literals 18,
chains 60, if/else 50) in the printer, where it can be tested against rustfmt on a corpus.
The fixed codec and bounded-collection runtime stays a rustfmt-formatted, reviewed text block.
The same shape is the template for the other language targets (Go, Ada/SPARK).

## Fidelity law: the FSM is canonical

Once Scry has settled an IR, every later phase and every target must be faithful
to the FSM it came from. A populated semantic field is either enforced or refused
with zero output; it is never ignored, dropped, or merely disclosed. Disclaimers
in generated output do not satisfy this law.

Tracked gaps against the law (each is a defect, not an allowance):

| Target | Gap | Required fix |
| --- | --- | --- |
| `rust-machine-v1` (Implemented) | `step(state, event)` does not enforce edge preconditions or destination postconditions. Unknown clauses (guards, invocation, effects, input) already refuse `UnsupportedConstruct`. | A successor takes the Boolean evaluation of each obligation as an input and refuses `PreconditionFalse` or `PostconditionFalse`, as `machine-kernel-v1` specifies; then the parent lifecycle admits it. |
| `machine-kernel-v1` (Deferred, design) | None by construction: obligations are explicit inputs and the kernel must equal the Actor Profile v1 reference on equal answers. | Qualify before any Oracle pin. |

## Alignment: Oracle, Scry, Weave, Invoke, Engrave

Oracle L15 (fidelity) and L16 (evidence) bind every phase. "Zero output" in any
earlier law or frozen FSM means zero artifact bytes only: a refusal always yields
its typed refusal record and one terminal observation carrying RED (per edge),
USE (per bounded resource of a state), and the golden signals, to the optional
`RUNE_OBSERVATIONS` JSONL sink. Telemetry never decides an outcome and a failing
sink never changes the exit status.

| Phase | Typed refusal record | L16 terminal observation | L15 fidelity |
| --- | --- | --- | --- |
| Scry | Yes (closed taxonomy, file custody) | Phase level (Implemented) | Defines the IR; unknown clauses refuse |
| Weave neutral (BCM4) | Yes (`RUNEWR01`) | Phase level (Implemented) | Frozen BCM4 slice |
| Weave target rust (machine) | Yes | Per-edge (Implemented) | Gap: obligations not enforced; unknown clauses refuse |
| Weave target rust (domain, domain-test) | Yes | Per-edge (Implemented) | Type-checked, no unknown forms |
| Weave `machine-kernel-v1` | Yes (`RUNEWR01`, frozen ordinals) | Per-edge (Implemented) | Closed admission: every populated field carried or refused; obligations are inputs to `step`. Invoke runs the Actor Profile v1 attempt law over an answer stream and Engrave emits an executable of the same law (Implemented); equal to the Actor Profile v1 reference; admitted by Oracle v7 L14 and lifecycle v6 |
| Invoke (finite-input, Actor Profile v1, BCM4) | Yes | Phase level, including delegated routes (Implemented) | Actor Profile v1 is the reference |
| Weave `domain-native-v1` and Engrave (aarch64-apple-darwin) | Yes (`RUNEWR01`) | Per-edge (Implemented) | Records, enums, pairs, options, results and scalars; everything else refuses; equals compiled Rust on every vector and every encoding equals the assembler |
| Engrave `machine-kernel-v1` (aarch64-apple-darwin) | Yes | Per-edge (Implemented) | Signed executable equals Invoke for every state, edge, and answer |
| Engrave (literal cell) | Yes | Phase level (Implemented) | Equality-checked against Invoke |

The observation module is `src/ocaml/frontdoor/observation.ml`, specified by
`fsm/rune-observation-v1.machine.rune` and qualified by
`run_observation_v1_tests.sh`. Remaining gaps: per-edge timing for Scry, neutral
Weave, Invoke, and Engrave (phase level only today); observation of the internals
of the BCM4 and Actor Profile children; and a Rust successor for `rust-machine-v1`
that enforces obligations. `machine-kernel-v1` is implemented in
`src/ocaml/frontdoor/machine_kernel.ml` and qualified by
`run_machine_kernel_v1_tests.sh`; `rune invoke machine-kernel-v1` steps its table. `rune engrave --target aarch64-apple-darwin-machine-kernel-v1` emits a signed executable of
the table step (`native_machine_image.ml`, `fsm/rune-engrave-machine-kernel-v1`, qualified by
`run_engrave_machine_kernel_v1_tests.sh`). The Oracle (L14) and lifecycle v6 admit the profile, Invoke step, and Engrave target; the FSM digests are bound and the tests fail on drift. Next: agreement with Actor Profile v1
on equal answers (tested today only against rust-machine-v1), and extending admission beyond pure transition tables.

## Self-hosting evidence

`run_self_hosting_v1_tests.sh` takes Rune's own lifecycle machines (observation, the two
machine-kernel cells, parent lifecycle v1 and v6) through Scry, Weave `machine-kernel-v1`,
and Engrave, then checks each signed executable against the typed IR on every edge,
refusal, and obligation answer. A survey of every `fsm/*.machine.rune` shows 103 of 110
weave to a kernel object; five are config or test grammars that Scry refuses and one is
not an actor. No lifecycle FSM in the repo uses guards, invocations, or effects, so the
pure-table slice already covers every Rune machine. Parallel edges are carried as
distinct edges selected by index. Remaining for true self-hosting: the toolchain itself
(Scry, Weave, the front door) still runs as OCaml, not as engraved Rune.

## Native domain compilation (domain-native-v1)

`rune weave --profile domain-native-v1 --entry NAME` admits a slice of the domain language
and `rune engrave --target aarch64-apple-darwin-domain-native-v1` compiles it with
`src/ocaml/frontdoor/domain_native.ml` and `aarch64.ml`: a stack-machine code generator over
a word layout (scalars, records, enums, pairs, options, results) and a closed instruction
encoder, with no host compiler, assembler, or linker. Requests and replies are canonical
u64be word sequences; the program validates booleans, tags, and padding before use.
The oracle is the already-qualified Rust projection: `run_domain_native_v1_tests.sh` and
`domain_native_diff.py` derive types, vectors, Rust literals, and canonical words from the
typed IR, compile the projection with rustc, and compare every function on boundary
covering vectors; injected codegen faults (carry polarity, a field offset, a sum payload
offset) are each killed by the suite. Every encoder is also compared with the system
assembler (a test oracle only). Language-level gap this exposed: the shared checker
refuses `match` over user enums (rust-domain-v1 Deferred too).

### What this is not

Rune is not a general-purpose language. It is deliberately non-Turing: the `.rune` FSMs
are the source code, and domain functions are total, bounded, non-recursive pure
functions that an FSM's guards, effects, and obligations may call. There is no unbounded
loop, no recursion, no ambient I/O, and no general program. "Self-hosting" therefore means
that Rune's own lifecycle and cell machines (observation, Weave and Engrave cells, the
parent lifecycle) run as engraved FSMs, with I/O only at the edges as ports outside Rune
(a Maybe port with a Boolean consequence inside), never that the OCaml toolchain is
rewritten as Rune programs. Domain slices are added only when an FSM needs them.

## One kernel (Oracle L10)

`machine-kernel-v1` has one step law: `Machine_kernel.attempt`, the Actor Profile v1 total
execution law (edge scan in authored order, one precondition consultation per edge, rung,
one chooser consultation, one outcome at a time with the first false stopping). The earlier
caller-selects-the-edge `step` was removed. The table carries v1's own obligation identities
(the descriptor digests), so a v1 transcript binds the kernel's questions exactly.

Three layers share that law and are compared:

- `Kernel_transcript` is the transcript adapter. `kernel_unification_test.ml` compares it
  with the independent reference `Actor_profile.execute` on every machine both admit (116
  machines, over 50,000 transcripts: every answer assignment, plus dropped, duplicated,
  reordered, flipped, wrong-descriptor, wrong-kind, wrong-header, wrong-candidate-set and
  surplus mutations), outcome, refusal identity, fault, and all six counters. Injected
  kernel faults are each caught.
- `Kernel_native` is the compact answer stream used by Invoke and by engraved images: the
  transcript without descriptors, because the question plan already names every question.
- The engraved image runs the law natively. `run_self_hosting_v1_tests.sh` checks it against
  a third, independent reading of the typed IR written in Python, and against Invoke, on
  every answer stream of eight of Rune's own machines. `kernel_native_vectors` supplies the
  streams, and image faults (rung, outcome loop, surplus, first denial) are each caught.

Known limit: Scry emits a `compelled` rung only for single-edge states, so compelled
cardinality and multi-edge `choose` are exercised with hand-authored canonical IR.
`invoke` is in the kernel profile: a one-level read-only settlement answer (Succeeded, Refused,
Unknown) consulted after a true precondition, identified by v1's invocation descriptor digest
and carried through the adapter, the answer stream (a one-byte Settle answer), Invoke, and the
engraved image; a Refused or Unknown child makes its edge ineligible and, if first, is the
reported denial. The kernel now admits everything Actor Profile v1 admits (119 machines, over
50,000 transcripts compared). Effects, the sealed plan, and the certificate are in too (below); the v2 static invoke closure (acyclic, bounded, effect-bounded)
is a Weave-time check on top of the runtime settlement.

### Guards and gates

A guard is a gate and a gate is Scry's proven DNF over a closed vocabulary, so the kernel does
not parse criteria; it evaluates the clauses Scry emitted. A literal is a predicate of the
vocabulary (`human`, `agent`, `service`, `authenticated`, `distinct`, `may X`, `claim A B`,
`approved`) or a declared condition, possibly negated. Its tier says who must answer: a
Boolean literal is a fact of the environment, a Maybe literal is an agent's claim, a Mu literal
is a human's approval. The kernel treats every answer as a Boolean and never judges it, but
the tier is identity-bound in the object, so the question plan names the authority each
answer needs. Law order per edge: precondition, then gate, then invoke; clauses and literals
in authored order; a false literal ends its clause; the first true clause ends the gate; each
distinct literal is asked at most once per attempt, so one attempt cannot hold two answers to
one question. A false gate makes its edge ineligible and, if first, is the reported
`GateDenied`. Relation predicates are refused because their reach is not pre-known.

Qualification: Actor Profile v1 refuses gates, so the v1 reference cannot judge them. The
kernel still equals v1 on every v1-admitted machine (119 machines, 50,000+ transcripts). For
gates the oracles are independent of the kernel: a Python reading of the typed IR written from
the law (`run_self_hosting_v1_tests.sh`), which the engraved image and Invoke must equal on
every answer stream, and a semantic check that each gate's DNF equals its authored criteria
tree on every assignment of its literals (nested `all`, `any`, and `not` included). Injected
faults (negation ignored, a literal asked twice, clauses conjoined, literals disjoined within a
clause, and four in the native program) are each caught. Scry emits `compelled` only for a
state with one edge or provably disjoint gates, so gated machines also exercise real
compelled and choose rungs.

### The object is the one program

`rune weave` produces a `.rune.obj`; the object is the contract. A virtual machine (not yet
built; `rune invoke` is its reference interpreter) and an Engrave target are two runners of the
same object. Everything pre-known therefore lives in the object, not in a runner, and a runner
only verifies and runs it:

- **Effects.** A closed table of declared effects (`reads`, `writes`, `creates`, `destroys` on a
  domain) and, per edge, the ordered effects it bears. A reply names the edge taken, so its
  effects are known data; no runner performs, retries, or confirms them. The host that acts
  on an effect reports its outcome only through a later attempt's answers.
- **Permits.** Scry discharges them: it refuses to emit an IR in which an edge bears an effect
  outside its effective permits, then erases `permits`. The IR has no permits field, so a
  runner cannot re-derive the lattice and a `permits` block is refused as unknown.
- **Sealed plan and certificate.** The canonical question plan (every question per edge in
  authored order, the closed effect set, the chooser sets) and the bounds of one attempt (most
  exchanges, answer bytes, work units, effects per step, derived from the law's own
  consultation order) are sealed into the object by digest. Every inspector recomputes them and
  refuses any mismatch. Invoke prints them (`--plan`) and measures each attempt's answer bytes
  against the bound in its L16 USE record, so saturation is a ratio against a pre-known number.
- **Qualification.** The plan and certificate are checked against an independent Python
  reading of the IR on every corpus machine (bounds, per-edge effects), no valid answer stream
  exceeds the bound, a forged seal is refused, and injected faults (a chooser left out of the
  certificate, an edge's effects reordered) are caught.

Still open: the VM itself, the static invoke closure (a child's effects within its parent's
permits is Scry's composition check today), and relation predicates, which are refused because
their reach is not pre-known.

## Self-hosting plan: Rune compiles and runs from its FSM source

Goal (owner, 2026-11-30): Rune entirely self-hosts. The OCaml toolchain becomes a secondary
oracle, and Rune compiles and runs from its own FSM source. This stays inside the non-Turing
rail: Rune remains total, bounded, deterministic, and pre-known. Nothing here adds a general
language.

### Architecture

- **Control is an engraved FSM.** The canonical lifecycle machine (Scry, Weave, Invoke, Engrave)
  is engraved with the machine kernel and drives the toolchain. Each phase is a declared effect
  of an edge; the host returns the phase's Boolean verdict as the next attempt's answers.
- **Each phase is an engraved program.** Scry, Weave, and Engrave are total, bounded programs,
  written as FSMs plus domain functions, engraved to native executables by the compiler that
  already exists (`domain-native-v1`). Phases compose by process boundaries, as `rune` does
  today, so no fusion is needed and each phase has its own certificate.
- **Iteration is bounded `fold`.** The domain language's only iteration is `fold` over a bounded
  collection. A tokenizer is a fold over bytes, and a parser is a fold over tokens whose
  accumulator carries an explicit bounded stack (so nesting depth is a declared bound, not
  recursion). Every function's cost is a closed form of its input bounds, sealed into its object
  like the machine certificate, so the program is calculable and pre-known.
- **The host stays thin.** It reads and writes files, starts processes, and reports verdicts.
  It judges nothing, and it is the only code that is not Rune. In the end state it is one small
  launcher (engraved from a Rune FSM where the platform allows it, otherwise the minimum OS shim).
- **OCaml is the oracle.** Every ported phase is differentially tested against the OCaml phase
  over the whole corpus (`fsm/`, fixtures, hand-authored and mutated inputs), exactly as
  `domain-native-v1` is tested against the Rust projection today.

### Milestones

1. **Domain slice D2** (compiler), PAUSED (see "Language growth rule" below; the first two
   sub-slices were built and rolled back): bytes (`u8`, `u32`), bit operations, bounded sequences, sets,
   maps, `fold`, byte-array literals, with static cost certificates. Oracle: the Rust projection,
   which already admits these. The first slice that unblocks every later milestone.
2. **Canonical s-expressions** in Rune: parse and print exactly as `Sexplib0.Sexp.to_string_hum`
   does (every IR digest in the repo depends on the byte form, so the printer is reproduced, not
   redefined). Oracle: every `.rune.ir` in the repo and fuzzed inputs. This is also Weave's
   canonical-IR gate.
3. **SHA-256 and the framing/digest layer** in Rune (the object, receipt, and identity codecs).
   Oracle: OCaml and the system `shasum` on known vectors and the corpus.
4. **Weave in Rune**: machine-kernel admission, table build, object encode and inspect, plan and
   certificate. Oracle: `Machine_kernel` and every existing object byte for byte.
5. **Engrave in Rune**: the aarch64 encoder, Mach-O and signature builder, and the image program
   generator. Oracle: the OCaml images, byte for byte, plus execution equality.
6. **Scry in Rune** (about 3,900 lines of OCaml; the bulk of the work): lexical layer, closed
   grammar, rosetta demand, structural closure, effect lattice, criteria DNF and rungs, IR
   lowering, canonical output, taxonomy and custody refusals. Ported construct by construct, each
   behind the differential oracle; Scry's own error taxonomy is part of the contract.
7. **Bootstrap**: stage 0 is the OCaml toolchain compiling the Rune source of the toolchain to
   stage-1 executables; stage 1 compiles the same source to stage 2. The fixed-point test is that
   stage 1 and stage 2 produce byte-identical outputs on the whole corpus and equal the OCaml
   outputs. Then OCaml is demoted to the oracle: it runs in tests, never in the build.

### Risks recorded now

- **The canonical printer.** `to_string_hum` is the exact byte form of every IR; reproducing its
  layout algorithm is a bounded but fiddly port, and an inexact port silently breaks every
  digest. It gets the strongest oracle (every repo IR plus fuzzing) before anything else relies
  on it.
- **Scry's size and subtlety.** Its taxonomy and the order of its first refusal are part of the
  contract (L10: exact first refusal). The port is judged by refusal-for-refusal equality.
- **Bounds become visible.** A bounded parser needs declared limits (depth, tokens, input size).
  They are already the repo's limits (262144 input bytes); the port must not widen them.
- **Platform.** Everything native is aarch64 macOS today. Self-hosting on another host needs
  another Engrave target, which is itself a Rune program, not a new OCaml module.
- **L14.** Self-hosting is Deferred in the Oracle and stays Deferred until stage-1 and stage-2
  agree; each milestone lands as its own Implemented cell with its own oracle.

### Progress: milestone 2 (canonical s-expressions), step 1: the executable specification

`Sexplib0.Sexp.to_string_hum` is OCaml's `Format` pretty-printer (structural boxes, break hints, a
token queue whose sizes become known lazily, a `pp_infinity` rule for pending tokens, and a forced
break when a box opens beyond the maximum indent). `self/sexp/hum_reference.py` is a direct port of
exactly the parts it uses, taken from the stdlib `format.ml` on disk, and it equals the real printer
on all 118 repo IRs and on thousands of fuzzed s-expressions (nested lists, atoms that need
escaping, multi-line atoms), checked by `run_sexp_hum_reference_tests.sh`. Design findings for the
Rune port, recorded as open questions, not as commitments: whether the language will ever grow to
carry this (see "Language growth rule"), or whether the printer is better kept as a specified
external program until the stateful-FSM question is settled:

- A closed-form "size of the next chunk" is not equivalent to Format: whether a break whose
  remaining text ends exactly at the margin is taken depends on whether the boundary token was
  already enqueued when the break reached the front of the queue (a forced pending token is sized
  `pp_infinity`). The port therefore reproduces the streaming queue, not an offline layout.
- That needs in-place update of an earlier queue entry (`seq-set`), and field-precise liveness so
  that taking a sequence field out of a state record moves it instead of cloning it (a per-variable
  last use would clone every sequence in the state at every step).
- The advance loop becomes a single bounded fold over a tick sequence in which each tick either
  formats the head token (if ready) or enqueues the next event, which is the same interleaving as
  Format's eager `advance_left` and keeps the whole pass linear.

### Language growth rule, and the rollback of D2a and D2b

D2a (sized integers, wrapping arithmetic, bitwise operations, constant shifts and rotates, casts)
and D2b (`seq-get`, native bounded sequences and `fold`, an `mmap` arena, moved-or-cloned ownership)
were implemented, qualified against the Rust projection, and then rolled back by revert
(`af395c6d`, `2f75b8d0`). Reason: they were justified by the self-hosting plan, not by an FSM that
needs them; they changed `rust-domain-v1` (Implemented in Oracle L14) in place; and the arena
introduced runtime refusals (exit 65 and 66, and a host-dependent `mmap` failure) that are not
pre-known. The language surface is back to what `domain-native-v1` compiled: total scalar, record,
enum, pair, option, and result functions, with the Rust projection as oracle. The native compiler's
support for records, enums, pairs, options, and results was kept because it compiles constructs the
language already had.

A construct is admitted to the domain language only if all of these hold, recorded before the code:

1. **A named need** in an existing FSM or machine that cannot be expressed without it.
2. **Totality and a static bound**, with its cost certificate sealed into the object, so no
   runtime refusal is outside the pre-known rail (no host-dependent failure, no exhaustion).
3. **A profile version.** An Implemented profile is never widened in place; a successor profile
   carries the addition, with its own Oracle L14 statement.
4. **One oracle** that can fail: a differential against an independent implementation, plus
   injected faults that it catches.

The self-hosting milestones are paused behind this rule. The printer specification
(`self/sexp/`) stays: it is an external oracle, not a language construct. Open decision for the
owner: whether stateful programs belong inside the FSM model (a machine that carries typed data
and calls total functions from its transitions) or as domain programs, since that decides which
constructs, if any, are ever needed.


## Owner decision 2026-11-30: machines carry typed data

Self-compilation is to be done by machines that carry bounded typed data, not by domain programs. The design candidate is `req/machine-data-profile-v1.md` (profile `machine-data-v1`, design-only until reviewed). It supersedes the paused domain-program milestones. First slice: SHA-256 as a machine, compared with `shasum` and `Finite_input_sha256`.
