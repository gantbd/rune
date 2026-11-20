# Code-generation semantic preservation

Status: **required; Rust self-hosting and one-level invoked-child slices qualified, broader implementation incomplete**.

## Intent

Smith must never weaken an accepted Rune machine while projecting it to an
executable target. A generated target may choose a stronger type or a more
explicit representation, but it may not erase, bypass, reinterpret as success,
or make optional any source obligation that can affect whether a transition is
lawful.

This requirement was driven by compiling
`fsm/task-agent-journey.machine.rune`: Scry's typed IR retains every edge
precondition, while the historical Rust and current Erlang projections emitted
an unconditional state transition. Rust now qualifies emitted-signal
directionality, compelled/choose causality, preconditions, destination
postconditions, rungs, executable lineage, pre-emission target verification and
content-free runtime observation. Gleam retains guard and
invoked-machine evaluation, but does not enforce the same complete set of
preconditions and effects. Rust now also retains a source edge's exact `(invoke
CHILD)` identity through Scry and requires the runtime to report `Succeeded`,
`Refused`, or `Unknown`; only `Succeeded` makes that edge eligible. The
remaining gaps are open compiler defects, not
permission to reduce any target to a common denominator.

## Preservation law

For source machine `M`, typed IR `I = scry(M)`, target `T`, and generated
artifact `A = smith(T, I)`, let `obligations(x)` be the transition conditions,
authority gates, invoked-machine settlement, effects, preconditions and
postconditions that constrain an edge in `x`.

```text
obligations(M) = obligations(I) = obligations(A)
```

Target-specific safety is a separate conjunct, not a mutation of the Rune
machine: `lawful_A = obligations(M) ∧ target_safety(T)`. It is not enough for
an artifact to carry an obligation in comments or metadata if its public
transition operation can advance without satisfying it.

Compilation is a Kleisli composition over an explicit success/refusal result:

```text
compile_T = smith_T <=< scry
```

An unsupported semantic therefore binds to a named refusal. It cannot bind to
a smaller successful machine. Identity and associativity apply: introducing or
removing a composition boundary must not change the obligations, authority,
identity or refusal carried through the fold.

## Holofractal composition

The preservation law is scale-invariant. Machine, node, state, transition,
invoked sub-machine, compiled target and supervised work unit are projections
of the same governed object, not layers allowed to invent weaker local laws.
The whole is shaped like its parts and each part carries enough of the whole's
identity and law to remain honest when operated independently.

Consequently:

- there is no privileged target, root machine or execution path exempt from
  the same preservation and refusal contract;
- nesting and re-association preserve the verdict: an unmet or unknown child
  obligation cannot be laundered into success by a parent summary;
- context is Reader-folded through the same containment spine rather than
  appended as optional side data;
- a projection must factor through the validated source/IR identity and its
  lawful extraction boundary; and
- flattening is a deliberate presentation. It never becomes the authority for
  semantics that the projection omitted.

This is monadic enrichment, not additive migration. A newly discovered
requirement is folded into the governed value and carried through subsequent
binds. It is not bolted alongside the value where an older path can bypass it.

## Required compiler behavior

1. **No silent erasure.** If a target cannot faithfully project one source
   semantic, compilation for that target refuses and names the unsupported
   semantic, target and transition. It never emits a weaker executable.
2. **No regression to a common denominator.** Adding parity to one target must
   preserve every capability already enforced by another target. In
   particular, existing Gleam guard and invoked-machine evaluation cannot be
   replaced by an inert plan or unconditional refusal.
3. **Monadic migration.** Existing generated public operations remain
   available and retain their qualified behavior while their context and
   evidence are folded through the same governed transition. A new
   plan/evidence representation must compose through that transition; it cannot
   sit beside it as an escape hatch, duplicate authority, or silently change a
   previously lawful call into permanent refusal.
4. **Owner settlement remains external.** Generated code may describe and
   validate transition requirements. It does not invent owner evidence,
   perform effects without the owning adapter, infer effect settlement from a
   dispatch, or become the durable machine owner.
5. **Effect ordering is explicit.** Prepare, authorize, dispatch, observe,
   reconcile and commit are distinct where the source contract distinguishes
   them. Timeout is not cancellation, and a sent request is not a settled
   effect.
6. **Artifact provenance is executable evidence.** A generated artifact binds
   the exact canonical source/IR identity and target/compiler identity used to
   produce it. Comments alone are not sufficient identity.
7. **Compatibility is proved, not presumed.** A generated API or behavior
   change requires a versioned migration and an explicit human decision when a
   current consumer can be affected.

## Design-proof and lineage contract

The machine is an economical design artifact before it is a production
runtime. Its deterministic transition and obligation model should let a team
falsify a design, shape tests and define instrumentation before paying the cost
of target implementation. That does not make a machine self-validating: SME
grounding, adversarial examples, owner evidence and named-human decisions remain
distinct inputs to the governed fold.

Every qualified executable projection will therefore belong to one immutable,
verifiable lineage bundle containing at least:

- the canonical machine bytes, semantic version and content digest;
- the typed-IR bytes and digest produced from that exact machine;
- Scry and Smith build identities plus the selected target identity;
- the executable projection digest and its compatibility-report version;
- the test-oracle and instrumentation-contract identities used to qualify it;
  and
- an authorized signature over the bundle, with signer identity and applicable
  trust policy explicit rather than inferred from possession of a file.

A signature attests provenance and authorization under its stated policy; it
does not prove that the design is correct. Runtime events, logs, metrics and
traces should carry the lineage identity so Oculus can distinguish evidence
from different machine or projection versions. A source, IR, executable, test
result or telemetry stream whose lineage cannot be joined exactly is
inconclusive and cannot satisfy a release gate.

This creates an explicit drift rail: source evolution yields a new machine
identity; compiler evolution yields a new projection identity; test or
instrumentation evolution yields new qualification evidence. None may borrow a
green verdict from a different bundle. The signed bundle format, signing
authority and key lifecycle remain subsequent implementation slices. Rust's
current qualified slice carries exact source, typed-IR and executing-Smith
digests and emits bounded command/runtime observations; it does not claim a
signature, external trust policy, or cross-target provenance. Other executable
targets continue to refuse wherever their required provenance or semantics are
unsupported.

## Qualification matrix

Every executable Smith target—currently Rust, Erlang, Gleam, NIF, Elixir and
TypeScript—must pass the same semantic fixture containing at least:

- one structural transition with no additional obligation;
- one precondition;
- one condition guard;
- one invoked sub-machine;
- one nested sub-machine whose child refuses or remains unresolved;
- one typed effect;
- one transition carrying all four together;
- one failed or absent requirement for each category;
- one unknown state/event pair;
- escaping and round-trip cases for every emitted identifier or phrase.

For each target, qualification must prove:

- the structural edge is still usable through its existing public operation;
- every previously supported evaluated path remains usable;
- no obligation-bearing edge advances when any required evidence is absent;
- regrouping or nesting cannot turn a child refusal into parent success;
- exact evidence permits only the authored edge and target state;
- effects cannot be reported settled before the owning adapter's receipt;
- removing any one obligation from generated output makes the parity test fail;
- the emitted source/IR identity matches the artifact actually executed; and
- the target parser/compiler accepts the generated artifact, not merely a
  string-contains test in Smith.

Presentation targets such as Markdown, Mermaid, PlantUML, D2 and natural
language remain subject to lossless source recovery and provenance, but they
are not executable transition authorities and must not be counted as runtime
semantic qualification.

## Ownership and gates

- Scry owns source validation and typed IR production.
- Smith owns law-preserving target projection and target-specific refusal.
- The consuming runtime owns evidence evaluation and effect adapters.
- The sovereign workflow owner owns durable state advancement.
- The accountable human sponsor owns approval of any incompatible generated
  API migration and final production go/no-go.

The first implementation slice begins only after a baseline records each
target's current preserved and missing semantics. Completion requires the full
matrix, real target compilation, and a representative failure through the
public compiler entry point. A green unit test for one generator is not parity.

## Grounded review record

The design review used Dendrite fold
`sha256:14fad3a0af935394c7484e88304d7e2d9636ff76ff7517301808c638b4d31be8`
with `architecture-decision`, `rust-code`, `beam-otp-code` and
`test-oracle-design`. It resolved architecture, engineering, Rust, BEAM/OTP
and tester groundings. Their activated probes require an explicit invariant
owner, exclusion of representable invalid states, real-entry-point execution,
failure testing at effect boundaries and mutation-sensitive test oracles.
`agent-systems` was manually consulted because its grounding is applicable to
supervision but currently has no Dendrite fold route; that routing gap remains
separately owned rather than silently omitted.

The holofractal and monadic correction is grounded in prior implementations,
not metaphor alone:

- Pies ADR-0095 defines the same law and tensor structure at every scale while
  treating a graph as a deliberately lossy presentation.
- Pies ADR-0186 defines Rune as one well-founded inductive node, folds context
  with a Reader monad, presents through a cofree comonad, and makes compilation
  the static discharge of the node's proof obligations.
- Pies ADR-0203 requires the deterministic rail to reject every semantic it
  cannot consume; silent projection loss is forbidden.
- Pies ADR-0358 names the stronger projection obligation: a Smith morphism must
  factor through cofree extraction rather than authoring a parallel semantic.
- Engram's `Engram.Agent.Fold` uses one recursive shape at every depth and makes
  an unresolved (`mu`) child absorbing, preventing re-grouping from laundering
  disagreement into success.
- Engram's `Engram.Focus` realizes the containment spine as a cofree comonad and
  resolves governing context through the monadic fold over that same spine.
- Engram's holofractal architecture law forbids a privileged center and applies
  the same structure to every artifact and server.

These sources are prior art and design evidence. Rune still requires its own
target-by-target executable proof; citation does not qualify an implementation.
