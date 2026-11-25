# Finite-input CODE Rune v1 — G2 design packet

Status: canonical-source design candidate only. This packet authorizes no parser, evaluator, Smith projection, executable artifact, or Stage0 edit. Exactly one Rune kind exists; CODE is only this machine's use.

## Exact source and authority boundary

The sole G2 source is `fsm/rune-finite-input-code-v1.machine.rune`:

- bytes: `4720`
- raw SHA-256: `237ed4ca370def33d364b352bcef0074057a4753cd70e865b071569512275bc6`
- `SourceBytesId` and `FiniteInputLawSourceBytesId`: `5da6527ab2714c0c79240aa5baabd16f563d1f066e2d56a9bbe060c10d514261`
- identity preimage: `U16LE(20) || UTF8("rune-source-bytes-v1") || U16LE(1) || U8(1) || U32LE(4720) || exact-source-bytes`

Incumbent Scry must remain RED before P0: exit `3`, empty stdout, and exact stderr `scry: 1:1: node rune: machine 'rune-finite-input-code-v1': unknown clause (input-symbol …) — the grammar is closed (skip not)`.

The source is the canonical finite-input v1 **instance and conformance anchor**. Its typed declarations and topology directly authorize only its nominal alphabet, W/N bounds, exact cost witnesses, ordered states/signals/transitions, initial state, input direction, literal, targets, and authored output order. Rosetta text is nonsemantic.

The source name or digest never supplies, dereferences, or defaults omitted semantics. It is not falsely claimed to encode the generic algorithms below.

## Sponsor-authorized one-time Stage0 semantic authority

The sponsor explicitly authorizes the exact closed resealed G1 design bytes, SHA-256 `12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a`, as temporary Stage0 semantic authority for exactly the eight primitives enumerated there. This is the explicit resolution of `G2-LAW-AUTHORITY-001`. The digest is also the exact `Stage0LawDigest[32]` carried by RFTB-v1 immediately after `FiniteInputLawSourceBytesId`; because `ArtifactId` hashes all RFTB bytes, artifact identity binds the authorized law.

The exception is narrow, expiring, and nonprecedential. It authorizes only the closed parser/validator/lowerer, IR encoder/decoder/identity, Symbol/Stream decoder, Step/RunWord reference law, Smith recognize-and-hard-refuse custody, and RFTB-v1 table projection already specified by G1. It authorizes no ninth primitive, alias, default, callback, source recovery, hidden helper, host choice, executable target, or interpretation of Rosetta prose. Any behavior not exactly represented in those G1 bytes is `UnsupportedSemantic`.

The frozen G0 TEST bytes and this G2 source remain the conformance and exit authority. P0, P1, and P2 retain separate identity gates; independently authored expectations precede candidate results; exhaustive finite-domain or bounded-equivalence partitions, differential comparison, hostile codec cases, mutations, exact restoration, and clean rerun are mandatory. Smith must first round-trip and hard-refuse, then may project only the backend-neutral RFTB table after the preceding gates pass.

The exception expires at G4. Every bootstrap-only allowlist, expectation table, private entry, fallback, and bypass must be removed, and the identical public corpus must reproduce every source, IR, artifact, result, state, phase, cursor, output, trace, refusal, cost, and identity byte before and after removal. Any mismatch returns to HOLD. Successful expiry creates no precedent for another prose or host semantic authority.

## Exact finite machine

- nominal type: `finite-input-symbol-v1`
- symbol width W: `0`; its finite literal domain contains exactly the empty byte string
- stream bound N: `1`
- costs: `CS=1`, `CE=1`, `CT=1`, `CO=1`
- states in authored order: `awaiting-symbol`, `awaiting-end`, `accepted`
- initial state: `awaiting-symbol`
- signals in authored order: `finite-input-accepted`
- transition 0: `awaiting-symbol -- OnSymbol(finite-input-symbol-v1, empty) --> awaiting-end`, emits none
- transition 1: `awaiting-end -- OnEnd / emit finite-input-accepted --> accepted`
- `accepted` has no authored outgoing edge

No gate, precondition, invoke, effect, child, resume, nested machine, callback, function, record, chooser, derived fact, alternate spelling, compatibility branch, ambient input, or host verdict is present or admitted.

## PreProjection rows

These rows are independently derived from the frozen source plus the exact sponsor-authorized G1 Stage0 law bytes. They are RED expectations, not results from candidate execution, and assert no `SemanticIrId`.

| operation | exact input/event | expected result | cursor | outputs | decode / semantic cost |
|---|---|---|---:|---|---:|
| RunWord exact | `08 01000000 06 00000000` | Advanced, state `accepted`, phase Ended | 1 | `[finite-input-accepted]` | 10 / 5 |
| RunWord empty | `08 00000000` | Refused(MissingRequiredEntry) | 0 | `[]` | 5 / 1 |
| RunWord width+1 | `08 01000000 06 01000000 aa` | Refused(BoundExceeded) | 0 | `[]` | 10 / 0 |
| RunWord malformed tag | `00` | Refused(CodecMalformed) | 0 | `[]` | 1 / 0 |
| RunWord trailing byte | `08 01000000 06 00000000 00` | Refused(CodecMalformed) | 0 | `[]` | 11 / 0 |
| RunWord budget 0 | exact word, initial semantic budget 0 | Refused(CostExceeded) | 0 | `[]` | 10 / 0 |
| Step premature end | Running/awaiting-symbol/cursor 0/count 1 + OnEnd | Refused(MissingRequiredEntry) | 0 | `[]` | n/a / 1 |
| Step wrong type | Running/awaiting-symbol/cursor 0 + OnSymbol(other,empty) | Refused(TypeMismatch) | 0 | `[]` | n/a / 0 |
| Step after Accept | Ended/accepted/cursor 1 + OnEnd | Refused(UnexpectedEntry) | 1 | preserved | n/a / 1 |
| Step absorbing | Refused(r)/snapshot + any event | same Refused(r) | preserved | preserved | n/a / 0 |

Exact success semantic cost is `(CS+CT) + (CE+CT+CO) = 2+3 = 5`. RunWord measure begins `(1,1)`, the successful symbol makes it `(0,1)`, and the unique OnEnd makes it `(0,0)`. Candidate folds each have K=1. Decoder measures are remaining bytes/elements. Every operation therefore halts under the G1 bounds.

The frozen G0 TEST sources remain the broader oracle for nonempty literals, multiple candidates, runtime ambiguity, N=11/N=72, W=32, request substitution, trailing input, and exact result/refusal wires. The G2 source is not inflated to duplicate those tests.

## P0 expected lowering, without fabricated identity

P0 must lower the exact source to the G1 actor-IR extension with:

- states and signal in the authored order above;
- initial state index `0`;
- input section `(symbol finite-input-symbol-v1 (bytes 0)) (stream (vector 1 finite-input-symbol-v1)) (cost (on-symbol 1) (on-end 1) (transition 1) (emit 1))`;
- transition ordinal 0 with input `(symbol finite-input-symbol-v1 0:)`, no emits;
- transition ordinal 1 with input `end`, emit index 0;
- exact lossless Rune source attachment.

No `SemanticIrId`, IR bytes, RFTB bytes, or ArtifactId is asserted before successful P0 canonical encode, full-consumption decode, byte-identical re-encode, and independent recomputation. Once frozen, those actual values must populate separate gate fixtures; they may not be embedded into this law source and may not change its bytes.

## G2 design proof and mutation gate

All five reviewers must independently verify the exact same commit and manifest:

1. one Rune kind/syntax/IR path; CODE and TEST are uses only;
2. source balance, exact bytes/hash/framed identity, and reproducible incumbent RED refusal;
3. every admitted source constructor is one of the G1 forms and every excluded constructor refuses;
4. topology, ordinals, literal, bounds, costs, and output order match this packet without consulting Rosetta;
5. the explicit one-time G1 Stage0 authority boundary makes no hash-dereference, Rosetta interpretation, callback, host-default, or false machine-authority claim and cannot admit behavior outside the exact eight primitives;
6. exact rows and costs are independently recomputed; the full G0 corpus remains unchanged;
7. termination measures and checked upper bound `1*(max(1,1)*1+1+1*1)+max(1,1)*1+1+1*1 = 6` are valid (exact successful cost is 5);
8. missing/duplicate/reordered declaration, wrong type/W/N/cost, unresolved state/signal, wrong literal width, duplicate ordinal, overlap/first-match, consume-on-refusal, double consume, ambient EOF, repeated terminal, budget refill, overflow, partial output, source substitution, source/law-ID substitution, Stage0-law-digest substitution/removal/mismatch at every P0–P2 entry and RFTB decode, source-echo, callback, and trailing-codec mutants are required to die;
9. restoration reproduces the exact source identity and RED result;
10. Stage0 remains P0 parse/lower, P1 codec/reference, and P2 Smith custody/table only, with G4 removal and no executable/native projection.

G2 PASS approves design only. P0 remains prohibited until unanimous formal, composition, TEST/oracle, bootstrap/TCB, and adversarial/authority PASS on one immutable local commit.

## Exclusions

Evidence sealing, receipt or predecessor chains, workspace/observer/build identities, Dendrite, Pantheon, consumer/domain policy, effects, child composition, resume, general products/minimization, functions, records, derived facts, interpreter breadth, native AOT, extra targets, optimization, self-hosting, DDC, hermetic builds, release hardening, production keys, and supply-chain provenance remain outside this tranche.
