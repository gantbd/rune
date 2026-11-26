# Actor Execution Profile v1

Status: **design-only candidate; implementation and release remain prohibited until the canonical Profile and TEST Runes pass independent review**.

## Boundary

Rune is Boolean. Evaluators and choosers are Maybe ports. Accountable human
judgment remains Mu. Profile v1 does not evaluate whether an external assertion
is true, decide whether a choice is wise, identify who has standing, or perform
an effect. It deterministically applies one complete, externally supplied port
transcript to one exact Actor state.

Profile v1 is atomic. It has no waiting or resume state. Invocation settlement
is a read-only lookup of an already settled child result and must not dispatch a
child as a side effect of eligibility calculation. `Unknown` is an exact child
verdict and maps to `InvokedMachineUnknown`. A later attempt requires a new
operation identity and a complete new transcript; retry policy belongs outside
Rune.

## Field disposition

| Actor IR field | Profile-v1 disposition |
| --- | --- |
| `name`, `states`, `initial`, `events` | Semantic and identity-bound. Events are emitted signals, never caller commands. |
| transition `from`, `to`, `event` | Semantic, preserved in authored order. |
| transition `precondition` | External `Evaluate` port exchange returning `true` or `false`. |
| destination `postconditions` | External `Evaluate` exchanges after selection and before advancement. |
| `rungs` | Semantic: `compelled` or `choose`. |
| transition `invoke` | One-level read-only `SettleInvocation` exchange returning `Succeeded`, `Refused`, or `Unknown`. |
| compass and narrative | Nonsemantic retained context; never interpreted. |
| authoritative source attachment and lineage | Identity-bound; not behavioral authority. |
| transition `guard` and declared `guards` | Unsupported; typed refusal. |
| transition `effects` and `effect_decls` | Unsupported; typed refusal. |
| `permits` | Unsupported; typed refusal. |
| `gates` and `criteria` | Unsupported; typed refusal. |
| `conditions` | Unsupported; typed refusal. |
| `relations` | Unsupported; typed refusal. |
| semantic `ambient` reader | Unsupported; typed refusal. |
| recursive or multilevel execution, domain artifacts, unknown fields | Unsupported; typed refusal. |

Compass, narrative, source attachment, and lineage may be transported without
becoming behavior. An executable target may not ignore any other populated
field. Compatibility refusal emits zero target bytes.

## Port transcript

The transcript is an ordered sequence. Each exchange carries a unique checked
ordinal, closed kind, exact descriptor digest, and closed response:

```text
Evaluate(Obligation) -> true | false
SettleInvocation(Invocation) -> Succeeded | Refused | Unknown
Choose(CurrentState, OrderedEligibleCandidates) -> Index | Declined
```

The descriptor binds the profile, source and typed-IR identities, current
state, authored edge identity, obligation kind, and applicable expression,
child, or candidate-set identity. A chooser index addresses the frozen
authored-order eligible set. A singleton never calls the chooser. A compelled
rung with more than one eligible candidate refuses. A choose rung with multiple
candidates consumes exactly one chooser exchange.

Missing, surplus, duplicated, reordered, stale, malformed, over-bound, or
descriptor-mismatched exchanges return `TranscriptRefused`. That adapter-level
refusal is distinct from valid `false`, `Unknown`, and `Declined` responses and
admits no state advancement. A qualified Engrave runner adapts the transcript
to the existing evaluator and chooser interfaces; those interfaces remain the
correct boundary.

## Total execution law

For the current state, visit outgoing transitions once in authored order.
Consume each precondition response. For an otherwise eligible invoked edge,
consume one settled-child response. Freeze the candidate set. Apply the rung
and optional chooser response. Consume selected-destination postconditions in
authored order. Only then construct `Advanced`.

The measure is the lexicographic pair of remaining outgoing edges and remaining
selected-destination postconditions. Both are finite values encoded in bounded
typed IR, and every loop step strictly decreases one component. Child execution,
effect execution, retry, recursion, filesystem mutation, network access, clock,
randomness, environment lookup, and Rosetta interpretation are absent.

Source bytes, typed-IR bytes, transcript bytes, and result bytes are each
limited to 2,097,152 bytes. Counters use checked unsigned arithmetic. An
over-bound input or overflow refuses before semantic success. One attempt makes
at most one chooser call and at most one child-settlement lookup per otherwise
eligible invoked outgoing edge.

## Semantic result and observation

The canonical result binds the profile version, source and typed-IR identities,
initial/current state, final state and emitted signal when advanced, refusal
class and applicable digest when refused, ordered transcript digest, and
deterministic counts for inspected edges, obligations, child lookups, eligible
candidates, and chooser calls.

Wall-clock duration, allocator capacity, queue depth, observer delivery, and
host aggregation are operational observations, not semantic result fields.
Observation happens after the result is fixed. Loss, duplication, delay,
reordering, forgery, sink failure, or observer panic cannot select or rewrite a
result.

RED, USE, and golden-signal evidence is mandatory but content-minimal:

- RED: attempt rate, typed refusal/error category, and duration;
- USE: bounded buffer utilization, saturation, and resource errors;
- golden signals: hosted traffic, latency, errors, and saturation.

Metrics use closed low-cardinality labels. Lineage and descriptor digests may
appear in bounded traces, not metric labels. Source, IR, transcript responses,
obligation prose, state, signal, chooser business data, human identity, paths,
and generated bytes do not appear in operational telemetry.

## Equivalence law

For admitted Actor IR `A`, state `S`, and complete transcript `T`:

```text
Invoke_v1(A, S, T) = EngraveTarget_v1(A, S, T)
```

Equality covers every semantic result, refusal, digest, deterministic count,
port-call order, and transcript-consumption field. It excludes only explicitly
noncontrolling operational observations. A target without complete equality is
unsupported and emits no executable artifact.

The existing finite-input interpreter remains a separate profile and is not
modified by this design.
