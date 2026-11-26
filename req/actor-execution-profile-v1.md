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

### Shared classifier

Invoke and Engrave consume one closed field-classifier contract. The classifier
preimage is the following exact UTF-8, including the final LF and no CR bytes:

```text
actor-execution-profile-classifier-v1
semantic=name,states,initial,events,transitions.from,transitions.to,transitions.event,transitions.precondition,postconditions,rungs,transitions.invoke
nonsemantic=compass,narrative,source_override
refused=transitions.guard,guards,transitions.effects,effect_decls,permits,gates,criteria,conditions,relations,ambient,unknown
```

Its SHA-256 classifier identity is
`593194dc804fb547718b90ff1910a75d651df17b282c1e764a42ac67a893798f`.
Neither implementation may maintain a second target-specific field list. The
classifier returns either `Complete(classifier_identity)` or the ordered set of
unsupported populated fields in the exact `refused` order above. Unknown fields
sort after the closed list by their canonical UTF-8 bytes. Classification is
complete before transcript decoding or artifact rendering.

Every state with at least one outgoing transition has exactly one explicit
`compelled` or `choose` rung in typed IR. Missing, duplicate, unknown-state, or
unknown-value rungs refuse profile classification. Terminal states have no rung.
There is no default rung.

### Canonical primitives

All profile codecs use these primitives and consume the complete input:

```text
U8(x)       = one unsigned byte
U32(x)      = four-byte unsigned big-endian integer
U64(x)      = eight-byte unsigned big-endian integer
Blob(b)     = U32(byte_length(b)) || b
Text(s)     = Blob(exact UTF-8 bytes from typed IR; no normalization)
Digest(d)   = exactly 32 raw digest bytes
List(xs)    = U32(item_count) || encoding(x0) || ... || encoding(xN-1)
```

Lengths and counts are checked before allocation. Non-canonical UTF-8, integer
overflow, truncation, trailing bytes, an unknown tag, or a non-minimal variant
encoding refuses the codec. Encoders emit exactly the forms below.

For new identities, define:

```text
Frame(b) = U64(byte_length(b)) || b
D(label, fields...) = SHA256(Frame(UTF8(label)) || Frame(field0) || ...)
```

The existing obligation and invocation digests remain byte-compatible with
Engrave and therefore deliberately omit a new label:

```text
ObligationDigest = SHA256(
  Frame(machine) || Frame(from) || Frame(to) || Frame(signal) ||
  Frame("precondition" | "postcondition") || Frame(expression))

InvocationDigest = SHA256(
  Frame(machine) || Frame(from) || Frame(to) || Frame(signal) ||
  Frame("invoke") || Frame(child))
```

Every string in these preimages is its exact UTF-8 IR value. Every integer used
by a new identity is its fixed-width canonical encoding, never decimal text.

### Candidate codec and identities

The canonical candidate encoding is:

```text
Candidate =
  U32(authored_edge_ordinal) ||
  Text(from_state) || Text(to_state) || Text(emitted_signal) ||
  Digest(CandidateDigest)

CandidateDigest = D("actor-candidate-v1",
  classifier_identity,
  source_sha256,
  typed_ir_sha256,
  U32(authored_edge_ordinal),
  UTF8(from_state), UTF8(to_state), UTF8(emitted_signal))

CandidateSetDigest = D("actor-candidate-set-v1",
  classifier_identity,
  source_sha256,
  typed_ir_sha256,
  UTF8(current_state),
  Candidate0, ..., CandidateN-1)
```

Candidate order is authored edge order. The chooser response is an index into
that exact list; it is not a state or signal lookup. Candidate digests and the
set digest are recomputed and compared during decode.

### Transcript codec and digest

The transcript begins with ASCII `RAET`, `U8(1)`, the classifier digest, source
digest, typed-IR digest, current-state text, then a `List` of exchanges:

```text
Transcript =
  "RAET" || U8(1) || Digest(classifier_identity) ||
  Digest(source_sha256) || Digest(typed_ir_sha256) ||
  Text(current_state) || List(Exchange)

Exchange = U32(exchange_ordinal) ||
  U8(0) || ObligationDescriptor || U8(0=false | 1=true)
| U32(exchange_ordinal) ||
  U8(1) || InvocationDescriptor || U8(0=Succeeded | 1=Refused | 2=Unknown)
| U32(exchange_ordinal) ||
  U8(2) || Text(current_state) || List(Candidate) ||
  Digest(CandidateSetDigest) || U8(0=Declined | 1=Selected) ||
  [U32(selected_index) when Selected]
```

`ObligationDescriptor` carries machine, from, to, signal, kind, expression,
and the raw obligation digest. `InvocationDescriptor` carries machine, from,
to, signal, child, and the raw invocation digest, each using `Text` plus
`Digest`. Exchange ordinals begin at zero and increase by exactly one.

```text
TranscriptDigest = D("actor-transcript-v1", exact Transcript bytes)
```

### Result codec

The result begins with ASCII `RAER`, `U8(1)`, classifier/source/IR/transcript
digests, initial state, and the six deterministic `U64` counters in this order:
inspected edges, evaluated obligations, child lookups, eligible candidates,
chooser calls, consumed exchanges. It then carries exactly one outcome:

```text
U8(0=Advanced) || Text(final_state) || Text(emitted_signal)

U8(1=MachineRefused) || U8(refusal_tag) || refusal_payload

U8(2=TranscriptRefused) || U8(transcript_fault_tag) ||
  U32(exchange_ordinal) ||
  U8(0=no_expected | 1=expected_follows) || [Digest(expected)] ||
  U8(0=no_actual | 1=actual_follows) || [Digest(actual)]
```

The closed machine-refusal table is:

```text
0 NoEligibleTransition       payload = empty
1 PreconditionDenied         payload = Digest(obligation)
2 InvokedMachineRefused      payload = Digest(invocation)
3 InvokedMachineUnknown      payload = Digest(invocation)
4 PostconditionDenied        payload = Digest(obligation)
5 CompelledCardinality       payload = U64(eligible_count)
6 ChoiceDeclined             payload = empty
7 ChoiceOutOfRange           payload = U64(selected_index) || U64(eligible_count)
8 InvalidGeneratedEdge       payload = empty
```

These are exactly the generated controller's refusal variants for an admitted
profile. Profile-classification and request-binding refusals occur before RAER
construction and emit no executable target or semantic result bytes.

The closed transcript-fault table is:

```text
0 MissingExchange       5 MalformedCodec       10 DescriptorMismatch
1 SurplusExchange       6 TruncatedCodec       11 CandidateSetMismatch
2 DuplicateOrdinal      7 TrailingBytes        12 ResponseKindMismatch
3 ReorderedOrdinal      8 BoundExceeded        13 CounterOverflow
4 StaleIdentity         9 LineageMismatch
```

Faults detected before an exchange ordinal is decodable use
`U32(0xffffffff)` as the unavailable-ordinal sentinel. `expected` and `actual`
carry the most specific identities available; absence is canonical when an
identity cannot be computed. Tags and payloads are versioned with this profile
and have no aliases. The exact result bytes must agree between Invoke and each
admitted Engrave runner. `ResultDigest` is
`D("actor-result-v1", exact Result bytes)`.

### Sticky transcript-fault adapter

The qualified Engrave adapter owns a private, irreversible
`Healthy(cursor) | Fault(first_fault)` sentinel. Each evaluator, child, or
chooser callback compares the next exchange ordinal, kind, descriptor, and
candidate-set identity before returning its response. The first mismatch sets
`Fault` permanently. Subsequent callbacks do not consume transcript bytes and
return only safe provisional values (`false`, `Unknown`, or `Declined`) so the
generated controller can unwind without panic or effect.

The controller result and observation are buffered privately. After it returns,
the adapter checks the sticky sentinel, complete transcript consumption, and
absence of surplus exchanges. On any fault it discards both the controller
result and buffered observation and returns only canonical `TranscriptRefused`.
On a healthy complete run it releases the canonical semantic result and then
may publish the buffered content-minimal observation. A transcript fault can
never be cleared by a later matching callback or observer behavior.

## Total execution law

For the current state, visit outgoing transitions once in authored order.
Consume each precondition response. For an otherwise eligible invoked edge,
consume one settled-child response. Freeze the candidate set. Apply the rung
and optional chooser response. Consume selected-destination postconditions in
authored order. Only then construct `Advanced`.

If at least one candidate is eligible, edge-local precondition or child
refusals do not override selection. If all outgoing edges fail eligibility, the
machine returns the first edge-local refusal encountered in authored order:
`PreconditionDenied`, `InvokedMachineRefused`, or `InvokedMachineUnknown`.
`NoEligibleTransition` is used only when no edge-local refusal exists. A sticky
transcript fault overrides every provisional machine result.

The complete halting measure is lexicographic:

```text
(remaining_phase_rank,
 remaining_input_bytes,
 remaining_classifier_fields,
 remaining_transcript_exchanges,
 remaining_outgoing_edges,
 remaining_selected_postconditions,
 remaining_result_fields)
```

Phases are decode, classify, bind, replay-eligibility, settle-selection,
replay-postconditions, encode-result, and terminal. Phase rank strictly
decreases and no phase transition points backward. Within a phase its active
finite counter strictly decreases on every iteration; all inactive counters
are fixed. Codec refusal is terminal even for truncated or trailing input.
Both transition collections are finite values encoded in bounded typed IR.
Child execution,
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
