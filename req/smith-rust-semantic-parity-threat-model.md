# Smith Rust semantic-parity threat model

Status: **Rust self-hosting and one-level invoked-child slices qualified; production rollout not authorized**.

## Scope and protected claim

This slice makes the Rust target capable of projecting
`fsm/smith.machine.rune` without weakening it. The protected claim is stronger
than producing valid Rust: the generated public operation derives lawful
eligible edges from runtime evidence, enforces every source obligation, emits
the selected edge's signal as an output, advances only after destination
postconditions hold, and exposes executable lineage for the exact source, IR,
Smith build and target.

The consuming runtime owns evidence evaluation and any choice at a `choose`
rung. Smith owns the closed obligation vocabulary, exact obligation supplied to
that evaluator, transition ordering, refusal absorption and generated API. An
unqualified or dishonest evaluator is outside Smith's proof and cannot produce
qualified runtime evidence merely because generated code accepted its trait
implementation.

The initial slice did not implement invoked-machine settlement. The bounded
extension now retains one edge's exact child identity from Rune source through
Scry and Smith, and requires the runtime adapter to return one closed verdict:
`Succeeded`, `Refused`, or `Unknown`. Refused and unknown children remain typed
parent refusals; only success makes the edge eligible. The adapter reports
settlement evidence and must not dispatch work as a side effect of eligibility
calculation. Guards, effects, authority gates and other targets remain outside
this slice and cause compile-time refusal. Recursive multi-level orchestration
is not yet qualified. This does not authorize production rollout.

## Trust boundaries

1. Rune source bytes enter Scry as untrusted compiler input.
2. Scry stdout crosses into Smith as typed but still identity-bearing IR.
3. Smith's compatibility analyzer crosses into the Rust renderer with a closed
   capability decision.
4. The generated Rust API crosses into a sovereign runtime evaluator and, at a
   `choose` rung, an explicit chooser.
5. Candidate bytes cross into a target parser/compiler before public emission.
6. Qualification evidence and operational telemetry cross into external
   storage and must join the exact lineage without carrying obligation prose.

## STRIDE dispositions

| Category | Threat | Required control | Falsifiable oracle |
| --- | --- | --- | --- |
| Spoofing | Raw `smith codegen` IR, a stale Scry result, or a familiar path impersonates the admitted source/IR pair. A caller-provided evaluator impersonates qualified owner evidence. | Compile retains exact source and Scry-output bytes. Codegen requires verifiable source/IR provenance. Generated lineage binds both digests plus compiler and target identity. Qualification names the evaluator implementation and policy identity; an arbitrary trait implementation is not qualified evidence. | Mutate source, IR, compiler identity, target identity, or evaluator identity one at a time; exact-lineage verification or qualification must fail before success is claimed. |
| Tampering | A caller selects an emitted signal as an input, reuses a true verdict for a different transition, omits a pre/postcondition, changes a rung, or mutates generated lineage. | Generated `advance` derives eligible edges from the current state and exact embedded obligation descriptors. Signals are return values, never transition-authority inputs. Evidence requests bind machine, state, edge, obligation kind and digest. Destination checks occur before commit. Lineage is immutable executable data. | The generated API has no public `step(state, event)` bypass. Reusing evidence across edge/state/kind is rejected. Removing any one check, changing a descriptor, or changing a lineage byte makes mutation-sensitive qualification fail. |
| Repudiation | Smith or the runtime reports success without distinguishing no eligible edge, unresolved choice, denied precondition, failed postcondition, invalid current state, lineage mismatch or target-verification failure. | Versioned typed refusal variants name the stage and obligation digest. Compatibility and compile use one analyzer. Success contains exact lineage; failure emits zero candidate bytes. | Exercise every refusal variant through the public compiler/generated API and prove it cannot be reported as success. Verify stdout is empty for compiler refusal. |
| Information disclosure | Obligation prose, source paths, source bytes, runtime context or evidence values leak through logs, metrics, traces or refusal text. | Generated code necessarily contains source-authored obligations needed by its evaluator, but operational evidence carries only lineage and obligation digests, kind, outcome and bounded duration. Compiler diagnostics may name semantic categories, not runtime evidence or secrets. Source paths are not executable identity. | Capture diagnostics and telemetry for allow/deny/refusal paths; reject fields containing source bytes, paths, obligation prose, evidence values or runtime context. |
| Denial of service | Malicious runes create unbounded obligation evaluation, recursive child settlement, output size or repeated target work. | Scry's finite machine is the bound. One `advance` inspects only the current state's finite outgoing edges and finite destination outcomes. Child settlement is one bounded adapter lookup per otherwise-eligible invoked edge; generated code never recursively executes the child. Counts and generated size receive explicit checked limits before allocation/emission. No retry occurs after uncertain output commit. | Generate boundary and over-bound fixtures; boundary compiles and advances in bounded work, over-bound input refuses before rendering. One runtime call cannot loop, recursively invoke, or scan unrelated states. |
| Elevation of privilege | Predicate evaluation performs effects, a chooser bypasses `compelled`, Smith treats an effect or unresolved child as settled, or generated code grants authority beyond state transition. | The evaluator and chooser interfaces are decision-only and receive immutable descriptors. Invocation settlement uses a closed three-way verdict and defaults to `Unknown`; only exact `Succeeded` makes an edge eligible. `compelled` accepts the sole eligible edge without chooser discretion; `choose` requires an explicit chooser only after eligibility. Effects and gates remain unsupported. Generated advancement returns a proposed next state and signal; sovereign persistence remains external. | A chooser cannot select an ineligible edge or participate at a compelled rung. Unknown and refused invocation fixtures cannot advance; removing the invocation check fails the executable parity test. Fixtures with effects or gates continue to refuse compilation. No generated operation writes state, executes effects or claims settlement. |

## Causality and rung contract

The historical Rust target exposes `step(state, event)`. That API treats a Rune
edge's emitted signal as caller-supplied authority and therefore does not
preserve ADR-0186's compelled-edge semantics. Rust parity requires a new public
operation shaped as:

```text
advance(current_state, evaluator, chooser)
  -> Advanced { state, signal, lineage }
   | Refused { reason, obligation_digest?, lineage }
```

For the current state's outgoing edges, Smith supplies exact preconditions to
the evaluator and derives the eligible set. Zero eligible edges refuses. At a
`compelled` rung exactly one eligible edge is required and no chooser is
consulted. At a `choose` rung, two or more eligible edges require one explicit
selection from that frozen set; singleton behavior must follow the source rung
law rather than silently granting discretion. The chosen destination's
postconditions are evaluated before returning `Advanced`. The edge's signal is
returned, not accepted.

This is an incompatible generated API change. The accountable human sponsor
has authorized proceeding with Smith semantic-preservation work, but final
adoption and rollout remain a separate named-human go/no-go.

## Instrumentation contract

Smith compile evidence and generated-runtime evidence use the following
complementary operational methods:

- **RED** for each Smith command and generated `advance` request: rate, errors
  or typed refusals by bounded stage/category, and duration;
- **USE** for bounded compiler resources: utilization, saturation/queueing and
  resource errors for CPU, memory, temporary storage and candidate/output
  buffers; and
- **golden signals** at a hosted Smith or Pantheon tool boundary: traffic,
  latency, errors and saturation.

These are required qualification surfaces, not three duplicate metric sets.
One canonical measurement may satisfy equivalent RED/golden-signal dimensions
when labels and ownership are identical. Standalone CLI operation may emit a
bounded event/trace record rather than require a resident metrics server; a
hosted adapter owns aggregation. Generated runtimes expose observations to
their host rather than selecting a global telemetry backend.

Smith compile evidence and generated-runtime evidence may contain only:

- operation/correlation identity;
- lineage identity and target;
- stage or obligation kind;
- obligation digest, never obligation prose;
- outcome/refusal class;
- bounded counts and duration; and
- tool/schema version.

It must not contain Rune bytes, IR bytes, source paths, obligation prose,
runtime context, evaluator evidence, chosen business data or generated source.
Missing, duplicated, reordered or lineage-mismatched evidence makes the
qualification verdict inconclusive; telemetry never controls compilation or
state advancement.

Metric dimensions are closed and bounded: command, target, stage, semantic or
refusal category, outcome, tool/schema version and lineage identity. Source
name, path, state, signal, obligation expression/digest, evaluator identity and
arbitrary error text are not metric labels. Lineage and obligation digests may
appear in bounded trace/event evidence, but not as unbounded metric dimensions.

## Implemented evidence boundary

Standalone Smith now emits an optional one-record-per-command JSONL observation
when the host selects `SMITH_OBSERVATIONS`; a bounded `SMITH_OPERATION_ID` may
join the record. Sink failure is ignored and cannot change compilation. The
record carries closed command/target/stage/category/outcome labels, duration,
candidate/output counts and bytes, resource errors and saturation events as one
canonical RED/USE/golden-signal measurement. It contains no source path, source
or IR bytes, generated bytes, obligation prose, evaluator evidence or arbitrary
diagnostic text.

Generated Rust requires a host observer on every public `advance`. The record
contains exact lineage, a closed outcome, optional obligation digest, duration,
bounded evaluation/eligibility/capacity counts and resource/saturation flags.
It contains no state, signal, obligation expression or runtime evidence.
Observation occurs after the transition result is computed; observer unwind is
contained and cannot select or rewrite that result. The host owns aggregation.

`smith compile` invokes `rustc` over the complete private in-memory candidate
before stdout commit. `smith build` renders and verifies its complete set,
then stages every candidate beside its destination before the first rename.
Semantic, target-verification and staging refusal expose zero destination bytes;
staging residue is removed. Cross-file crash atomicity and rollback after an
external commit-time filesystem race are not claimed.

## Pre-code decision

The initial four unsupported categories were incomplete. Rust also lacks
emitted-signal directionality and compelled-edge/rung causality. Implementing
only provenance, preconditions, postconditions and a rung label would still
emit a weaker executable. Tests and implementation must therefore derive from
this expanded contract, and the compatibility analyzer must continue refusing
until all six capabilities are qualified through the public paths.
