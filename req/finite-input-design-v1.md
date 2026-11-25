# Minimal finite-input Rune design v1

Status: G1 design candidate only. This document is not Rune source, semantic authority, implementation, admission, IR evidence, or PASS. Its only purpose is to make the proposed canonical CODE change finitely reviewable before that CODE Rune is authored. The immutable G0 RED subject is commit `0ee68684393e1c4b75d293995ab78605e395706b`.

## Scope and one-Rune invariant

The change extends the one existing Rune machine syntax and actor IR with a finite input alphabet. TEST and CODE remain uses of the same Rune kind. There is no TEST language, primitive registry, host predicate, callback, fact store, function, record-program substrate, ambient EOF, effect/resume behavior, or consumer policy.

Only these source forms are added:

```text
(input-symbol TYPE (bytes W))
(input-stream (vector N TYPE))
(input-cost (on-symbol CS) (on-end CE) (transition CT) (emit CO))
(on-symbol TYPE L:HEX)
(on-end)
```

`TYPE` is one nonempty Rune atom of at most 128 UTF-8 bytes. `W` is U8 in `[0,32]`; it is a maximum payload width, not an exact length. `N` is U16 in `[0,65535]`. `L` is U8, `L<=W`, and HEX contains exactly `L` bytes in lowercase canonical hex. `CS`, `CE`, `CT`, and `CO` are U64 and must equal `1+W`, `1`, `1`, and `1`; the authored cost form is an independently checkable witness, not a policy knob.

The three machine clauses are either all absent or each occurs exactly once, in the displayed order. When absent, incumbent source and actor-IR behavior is byte-identical. When present, every edge contains exactly one input label, either `on-symbol` or `on-end`; legacy `(precondition ...)`, `(gate ...)`, and `(invoke ...)` on that edge are refused `UnsupportedSemantic`. Output `(emit SIGNAL)` remains output only and never becomes input.

`on-symbol` TYPE must equal the declared TYPE. Duplicate machine clauses, more than one input-label clause on the same edge, unknown fields, wrong arity/order/type, `L>W`, `N>65535`, noncanonical hex, and a partial finite-input declaration refuse during parsing/lowering before IR emission. Equal `on-symbol` literals on distinct outgoing edges are deliberately admitted so the total runtime selector can return `AmbiguousTransition`; they are not a duplicate-clause error.

## Closed semantic values

```text
InputEvent = OnSymbol(TYPE, BYTES<=W) | OnEnd
InvocationPhase = Running | Ended | Refused(reason)
StepResult = Continue(next-state, cursor, outputs, cost, Running)
           | Accept(next-state, cursor, outputs, cost, Ended)
           | Refuse(reason, state, cursor, outputs, cost, Refused(reason))
RunResult  = Advanced(final-state, cursor, outputs, cost)
           | Refused(reason, cursor, outputs, cost)
```

`cursor` and `InvocationPhase` are explicit immutable invocation state, never source-authored or ambient and never observable by selection. Cursor is in `[0,count]`. RunWord constructs its initial cursor and every successor; standalone Step is a total mathematical boundary over an explicitly supplied typed snapshot and makes no provenance or unforgeability claim for that snapshot. `outputs` is the immutable bounded prefix of emitted signals. `Refuse` and `Refused(reason)` phase are absorbing. Phase has the canonical runtime codec `01=Running`, `02=Ended`, `03 || canonical-refusal-reason=Refused(reason)`; decode requires full consumption. Effect and child outcomes are unreachable in this tranche.

## Decoder and canonical input wire

`Symbol = 06 || payload-length-U32LE || payload`. The length must be at most W. `Stream = 08 || count-U32LE || Symbol*`. Count must be at most the declared N. The decoder requires full byte consumption. Integers are minimal fixed-width little-endian; tags, lengths, order, and payload bytes are exact.

Decoder result is either `(stream,count,DecodeSteps)` or canonical refusal. Each consumed byte costs one `DecodeStep`. Before reading a payload, a declared length greater than W refuses `BoundExceeded`; malformed/unknown tag, impossible/truncated fixed-width field, insufficient payload, or trailing encoded byte refuses `CodecMalformed`. Count greater than N refuses `BoundExceeded` before element decoding. Checked length/count arithmetic refuses `ArithmeticOverflow`. Decoder refusal performs zero semantic steps and produces no output.

## Total Step law

Inputs to `Step` are admitted finite-input IR, current state, canonical `InvocationPhase`, cursor, decoded count/stream, accumulated outputs, remaining U64 budget, and one explicit `InputEvent`. No other input exists. `Running` executes the laws below. `Refused(reason)` returns the same `Refuse` without charge or mutation. `Ended` handles exactly one later event by charging its single event cost when budget permits, returning `Refuse(UnexpectedEntry, ..., Refused(UnexpectedEntry))` without state/cursor/output mutation; insufficient budget instead returns absorbing `Refuse(CostExceeded, ..., Refused(CostExceeded))`.

For `OnSymbol(t,b)`:

1. Validate `t=TYPE`, `len(b)<=W`, and `cursor<count`; otherwise refuse `TypeMismatch`, `BoundExceeded`, or `UnexpectedEntry` respectively without cursor/state/output mutation. Then perform checked `Get(stream,cursor)` and require exact typed equality with `(t,b)`. A caller-supplied event that differs from the canonical current stream element preflights and charges CS once, then refuses `RequestMismatch` without cursor/state/output mutation and changes phase to `Refused(RequestMismatch)`; insufficient budget instead refuses `CostExceeded` with no new charge. `Get` failure refuses `UnexpectedEntry`. Thus standalone Step cannot advance over a caller-substituted event.
2. Enumerate every outgoing `OnSymbol` edge from current state in authored ordinal order. Let `K` be that finite count.
3. If `K=0`, charge CS once and refuse `UnexpectedEntry` when the state has an outgoing `OnEnd`; otherwise refuse `NoTransition`. Either result changes phase from Running to `Refused(reason)`.
4. If `K>0`, charge CS for every candidate and compare `(TYPE,literal-bytes)` by exact typed byte equality. All K candidates are evaluated; selection never stops at the first true candidate.
5. Zero true candidates refuse `NoTransition`; more than one refuses `AmbiguousTransition`. Refusal retains the original state, cursor, and outputs, includes the charged comparison cost, and changes phase to `Refused(reason)`.
6. Exactly one true candidate preflights checked `CT + emitted-signal-count*CO`, output capacity, cursor increment, and remaining budget. Any overflow/bound/budget failure refuses atomically with original state/cursor/outputs. On success, consume exactly once (`cursor'=cursor+1`), move to the edge target, append emitted signals in authored order, and return `Continue`.

For `OnEnd`:

1. Require `cursor=count`; otherwise preflight and charge CE, then refuse `MissingRequiredEntry` without state/cursor/output mutation and change phase to `Refused(MissingRequiredEntry)`. If CE cannot be reserved, refuse `CostExceeded` with no new charge or mutation.
2. Enumerate outgoing `OnEnd` edges in authored ordinal order. If K=0, charge CE once and refuse `MissingRequiredEntry`. If K>0, charge `K*CE`; zero is impossible, more than one refuses `AmbiguousTransition`. Refusal changes phase to `Refused(reason)`.
3. One candidate preflights `CT + emitted-signal-count*CO`, capacity, arithmetic, and budget. On success it changes state and appends outputs atomically, does not change cursor, changes phase from Running to Ended, and returns `Accept`.

After `Accept`, any further `OnSymbol` or `OnEnd` follows the explicit Ended-phase rule above; it never changes state/cursor/output. No ambient absence, host EOF, timeout, or empty read constructs `OnEnd`.

Every positive charge is checked and reserved before the associated comparison or mutation. Insufficient budget returns `CostExceeded` without that work or any partial state. U64 overflow returns `ArithmeticOverflow`. The invocation-wide budget never refills.

## Bounded RunWord

`RunWord` constructs phase Running, decodes once, then calls `Step(OnSymbol(stream[cursor]))` until cursor=count or Refuse. It then calls `Step(OnEnd)` exactly once. `Continue` after OnEnd is impossible; `Accept(...,Ended)` maps to `Advanced`; any `Refuse(...,Refused(reason))` maps to `Refused` with the exact prefix cost/cursor/outputs. RunWord never calls Step after Accept; the Ended rule exists for the separately required repeated-terminal totality test.

The RunWord iteration measure is lexicographic `(count-cursor, end-pending)`, where `end-pending=1` before the unique OnEnd call and 0 afterward. Every successful OnSymbol strictly decreases the first component; refusal phase terminates; the one OnEnd call strictly decreases the second. Maximum RunWord Step calls are `N+1`. Candidate selection uses measure `K-index`; decoding uses remaining bytes and remaining elements. A standalone Step has no recursion; Running returns once, Ended returns Refused once, and Refused returns itself once. All measures are natural, finite, and independently checkable.

Let `E` be the maximum outgoing OnSymbol edges from any state, `D` the maximum outgoing OnEnd edges, and `O` the maximum emits on an edge. A checked semantic upper bound is:

`N*(max(1,E)*CS + CT + O*CO) + max(1,D)*CE + CT + O*CO`.

The decoder upper bound is `5 + N*(5+W)`. Every multiplication/addition is checked U64; overflow refuses admission. These are upper bounds; exact actual cost is the sum of visited candidate/event, selected-transition, and emitted-output charges.

## Refusal mapping and canonical result class

- mismatched symbol with no true candidate: `NoTransition=1`
- multiple true candidates: `AmbiguousTransition=2`
- length/count above admitted bound: `BoundExceeded=7`
- insufficient remaining budget: `CostExceeded=8`
- malformed or trailing encoded byte: `CodecMalformed=9`
- wrong nominal symbol type: `TypeMismatch=21`
- caller-supplied OnSymbol not equal to `stream[cursor]`: `RequestMismatch=14`
- premature OnEnd: `MissingRequiredEntry=23`
- symbol after an end-ready state, or any event after Accept: `UnexpectedEntry=24`
- checked arithmetic failure: `ArithmeticOverflow=6`
- any excluded construct: `UnsupportedSemantic=16`

Canonical expected-result-class bytes remain `40 || 0b` for Advanced/no refusal and `43 || 0c || 78 || refusal-tag-U8` for Refused(reason). This is a test-class projection only; full execution-outcome encoding remains the existing execution law.

## Lossless actor IR and identity

Legacy actor IR is unchanged. A finite-input machine adds, after `(initial ...)` and before `(events ...)`, exactly:

```text
(input (symbol TYPE (bytes W))
       (stream (vector N TYPE))
       (cost (on-symbol CS) (on-end CE) (transition CT) (emit CO)))
```

Every finite-input transition is emitted in authored order as:

```text
(transition (from S) (to T)
  (input (symbol TYPE L:HEX))
  (emits SIGNAL...))

(transition (from S) (to T)
  (input end)
  (emits SIGNAL...))
```

The existing derived `(on EVENT)` field is forbidden for finite-input transitions because emitted signals are outputs, not inputs. The IR contains every semantic field; `rune-source` is retained only as a lossless source attachment and can never recover omitted semantics.

Canonical IR bytes are the existing deterministic S-expression serialization with the exact section and field order above, one ASCII space between atoms, lowercase hex, no comments, and one terminal newline. Decode must consume all bytes; decode then encode is byte-identical. `SemanticIrId = HashFramed("rune-semantic-ir-v1", [(1, exact canonical IR bytes)])`. No ID exists before successful parse, validation, lowering, canonical encode, decode/re-encode, and full consumption.

Smith must report the finite-input obligation as unsupported until a target preserves the input direction, explicit OnEnd, cursor, refusal class, bounds, costs, and canonical IR identity. Lowering an input label to an output event, source echo, comment, callback, or private helper is a hard refusal.

### Canonical backend-neutral table artifact

Primitive 8 projects exactly one `FiniteInputTableArtifactV1`. Its byte sequence is:

```text
ASCII("RFTB")
|| U16LE(1)
|| SourceBytesId[32]
|| FiniteInputLawSourceBytesId[32]
|| Stage0LawDigest[32]
|| SemanticIrId[32]
|| SymbolTypeAtom
|| U8(W)
|| U16LE(N)
|| U64LE(CS) || U64LE(CE) || U64LE(CT) || U64LE(CO)
|| StateVector
|| U32LE(initial-state-index)
|| SignalVector
|| TransitionVector
```

`SourceBytesId = HashFramed("rune-source-bytes-v1", [(1, exact projected machine source bytes)])`; it identifies the particular TEST or CODE machine being projected. `FiniteInputLawSourceBytesId` is the same framed identity function applied to the exact G2 finite-input CODE Rune; for that CODE Rune's own artifact the two IDs are equal. Neither ID is dereferenced to recover omitted semantics.

`Stage0LawDigest` is exactly the raw SHA-256 of the exact sponsor-authorized G1 design bytes selected by the unanimous gate. It is semantic-version identity data, not a signature, receipt, custody assertion, or source dereference. Every P0, P1, and P2 entry recomputes it from the locally supplied exact G1 bytes before any work and compares all 32 bytes; missing, substituted, malformed, or mismatched law bytes refuse `RequestMismatch`. The field remains in canonical RFTB-v1 bytes after G4 so pre/post-removal artifact bytes stay identical, although its temporary Stage0 authority expires.

`SymbolTypeAtom` uses the Atom encoding below and must exactly equal the projected machine's declared nominal TYPE. `StateVector = U32LE(count) || Atom*`; `SignalVector` has the same form. `Atom = U16LE(utf8-byte-length) || UTF8`, with nonempty canonical Rune atom bytes of length at most 128. Vectors preserve authored source order, require unique atoms, and have count at most 65535. `initial-state-index` is a zero-based index into StateVector.

`TransitionVector = U32LE(count) || Transition*`, count at most 65535, in authored ordinal order. Each Transition is:

```text
U32LE(ordinal) || U32LE(from-state-index) || U32LE(to-state-index)
|| InputLabel || U16LE(emit-count) || U32LE(signal-index)*
```

Ordinals must be the exact consecutive sequence `0..count-1`; state/signal indices must resolve; emit count is at most 65535 and preserves authored order. `InputLabel = 01 || U8(literal-length) || literal-bytes` for OnSymbol, or exactly `02` for OnEnd. OnSymbol length must be at most W. Costs must equal the validated witnesses `CS=1+W`, `CE=CT=CO=1`. Total artifact bytes are at most 16,777,216; all count/length/arithmetic checks precede allocation or append.

RFTB version 1 itself normatively selects the complete G1/G2 Step and RunWord law: phase tags `Running=01`, `Ended=02`, `Refused=03`; canonical refusal-reason tags and mappings listed above; all-candidate ambiguity detection; exact event/stream binding; atomic single consume; explicit OnEnd; checked costs/budget; and absorbing refusal. These laws are fixed by the recognized version and implemented from the decoded fields; they are never recovered from source text, an opaque digest, defaults, or host callbacks. Any other version refuses `UnsupportedSemantic`.

The decoder accepts only magic `RFTB`, version 1, exact field order/width, canonical UTF-8 atoms, unique tables/ordinals, resolving indices, valid bounds/costs, and full byte consumption. It independently compares SourceBytesId, FiniteInputLawSourceBytesId, Stage0LawDigest, SemanticIrId, SymbolTypeAtom, and every decoded table row to the authorized projected source, G2 law source, exact authorized G1 bytes, and P0 IR. Every OnSymbol row is interpreted with the global SymbolTypeAtom. Malformed/truncated/unknown tag is `CodecMalformed`; a decodable noncanonical form is `CodecNoncanonical`; bound/overflow/reference/identity mismatch is `BoundExceeded`, `ArithmeticOverflow`, `UnresolvedReference`, or `RequestMismatch` respectively. No unknown field, padding, alternative ordering, or trailing byte is accepted.

`ArtifactId = HashFramed("rune-finite-input-table-artifact-v1", [(1, exact artifact bytes)])`. Because Stage0LawDigest is inside those bytes, ArtifactId inseparably binds the exact authorized G1 law without a self-cycle. ArtifactId is returned beside the bytes and is not embedded. Decode→encode must reproduce exact bytes and ArtifactId. Before P2 table enablement, G2 must contain independently authored expected artifact bytes/ArtifactIds for both frozen TEST machines and the CODE Rune, plus projected-source-ID, law-source-ID, Stage0-law-digest, SemanticIrId, SymbolTypeAtom, version, malformed, noncanonical, substitution, removal, mismatch, reordering, index, bound, cost, identity, and trailing-byte mutants. Smith cannot generate a table until those fixtures and independent decode/re-encode checks PASS.

## Expiring Stage0 bootstrap contract

The G2 canonical CODE Rune is an exact future-valid source using the same one Rune syntax and the forms above. Like the frozen TEST sources, incumbent Scry may reject it before the authorized bootstrap. G2 review can prove its bytes, topology, and conformance to this design, but cannot claim incumbent Scry admission or a SemanticIrId. This is the explicit one-time circularity boundary authorized by the sponsor; host code never establishes expected semantics.

The only temporarily trusted host primitives are these closed total operations:

1. parse the three exact machine declarations and two exact edge labels;
2. validate their arity/order/nominal types/bounds/cost witnesses and excluded combinations;
3. lower them losslessly to the exact finite-input actor IR fields in this document;
4. canonical-encode and full-consumption-decode those new IR fields and compute the framed SemanticIrId;
5. decode the bounded Symbol/Stream wire;
6. evaluate the exact typed Step and RunWord laws in this document;
7. make Smith parse, retain, re-encode, and report the finite-input obligation; its first permitted behavior is recognition plus hard `UnsupportedSemantic` compatibility refusal, never code generation or semantic defaulting;
8. after the exact IR identities are independently frozen, project only the `FiniteInputTableArtifactV1` schema/codec/ArtifactId above. RFTB version 1 fixes phase/refusal behavior; projected source, law source, exact Stage0 law digest, nominal symbol type, and every table field are explicit. Executable/native projection remains deferred.

No other temporary primitive, general function evaluator, record language, callback, host chooser, ambient input, source-text lookup after lowering, source echo, defaulted/ignored IR field, private test helper, renamed compatibility alias, or consumer integration is permitted.

Bootstrap proceeds in three separately gated subtranches:

- **P0 parse/lower only.** Authorized inputs are G0 commit `0ee68684393e1c4b75d293995ab78605e395706b`, the exact G2 CODE `SourceBytesId`, and the exact G1 design bytes plus raw SHA-256 selected by the gate. P0 recomputes and compares the 32-byte law digest before parsing any candidate. It may emit canonical IR bytes and diagnostics only; it may not execute Step/RunWord or project Smith output. Independent reviewers compare every IR field to the frozen source, require decode/re-encode identity, and freeze the resulting TEST/CODE SemanticIrIds. Any law/source/IR mismatch voids authorization.
- **P1 codec/reference only.** Authorized inputs additionally include the independently frozen SemanticIrIds. P1 first recomputes and compares the exact G1 law digest, implements only primitives 5 and 6, runs the literal G0 corpus plus exhaustive finite rows, and may emit typed result bytes. It cannot modify parser/lowering expectations or derive expected results from itself.
- **P2 Smith custody only.** Smith first recomputes and compares the exact G1 law digest, then implements primitive 7 and must hard-refuse projection while round-tripping the exact IR. Primitive 8 is separately enabled only after P0/P1 PASS and must produce a lossless backend-neutral table carrying that exact digest, not executable code.

Every primitive/subtranche requires: an independently authored expected byte/trace/cost/refusal fixture; reference-versus-candidate differential comparison; at least one omission, substitution, reordering, bound, overflow, and host-authority mutant applicable to that primitive; Stage0-law-digest substitution, removal, and mismatch mutants at every P0–P2 entry and at RFTB decode; failure under mutation; exact source restoration; clean rerun; and a local commit containing only that subtranche. A partial or changed law/source/IR identity returns to HOLD.

The Stage0 exception expires only when all frozen TEST and CODE bytes pass ordinary public Scry; their canonical IR bytes/IDs reproduce; the independent reference and public implementation agree exhaustively on the admitted finite state × event domain; Smith publicly recognizes and round-trips every obligation and the backend-neutral artifact; all mutants/restoration pass; and the full ensemble unanimously re-gates. G4 then removes every bootstrap-only source-identity allowlist, private entry point, expectation table, fallback, and bypass. Re-running the public corpus before and after that removal must change no source, IR, artifact, result, trace, refusal, cursor, output, cost, or identity byte. This exits the exception and special Stage0 authority; it does not claim self-hosting, DDC, hermetic builds, native AOT, release, or supply-chain provenance.

## Determinism and finite composition

Static admission permits overlapping symbol literals so runtime ambiguity can be tested, but transition ordinals are unique and authored order is canonical. Determinism is total-result determinism: each state/event pair yields exactly one `Continue`, `Accept`, or typed `Refuse`; ambiguity deterministically refuses rather than choosing. Finite machines may contain cycles because `RunWord` is bounded by N and consumes on every Continue. Composition, effects, children, resume, callbacks, and recursive input production are excluded.

## Observation noninterference

Optional diagnostic facts are produced only after Step decides: invocation-local step index, input-kind tag, pre/post state IDs, pre/post cursor, selected transition ordinal option, result/refusal tag, charged cost, and remaining budget. Payload and literal contents are omitted or content-digested. Observation construction has separate checked `ObservationWork`, cannot alter or retry a result, performs no I/O, and is not part of TEST acceptance. Dropping or failing observation leaves semantic bytes/result unchanged.

## Required finite proof and mutation matrix

The G2 CODE gate must prove:

1. legacy corpus canonical IR bytes remain byte-identical;
2. exact frozen G0 sources parse without aliases and lower all fields losslessly;
3. source→IR→decode→re-encode is exact and identities recompute;
4. exhaustive reference rows for every candidate state × declared literal plus wrong symbol and OnEnd;
5. N values 0, 11, 72, 65535 and bound-plus-one; W values 0, 31, 32 and 33 refusal;
6. no-consume, double-consume, consume-on-refusal, caller-injected/substituted event, first-true-wins, ignored ambiguity, prefix acceptance, ambient EOF, repeated end, ignored trailing symbol/byte, cost undercharge, overflow wrap, budget refill, partial output, input-as-output, source-echo recovery, host callback, observation feedback, and changed frozen-source mutants all die;
7. exhaustive standalone Step rows bind each supplied OnSymbol to the explicitly supplied `stream[cursor]` and prove every event-payload or event-type substitution relative to that fixed stream/cursor refuses `RequestMismatch` or `TypeMismatch` before selection; arbitrary snapshot/cursor provenance is an explicit nonclaim, not silently inferred;
8. clean restoration and identical rerun;
9. reference and later Stage0/Smith results agree on bytes, state, phase, cursor, outputs, refusal, and exact cost.

G1 may approve only this design. G2 must encode it in canonical TEST-first-informed CODE Rune and receive the same independent formal, composition, TEST/oracle, bootstrap, and adversarial PASS before any Stage0 implementation edit.
