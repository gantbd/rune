# DirectC0BootstrapEvidenceProfileV6

Status: **P10 RECEIPT-SEQUENCING SUCCESSOR FROZEN / DEV / NONOPENING.** This
profile separates preimplementation qualification recipes from exact post-binding
receipt bytes. It authorizes no implementation or candidate execution.

## 1. Authority and version boundary

This successor binds profile V5 commit
`d4e413de9274fe38a6250b0f93c42b2a8f62edce`, requirement SHA-256
`464a7420ca41ef574516b276ebda86b75df20eec1501f9550781a28005caa8be`,
and FSM SHA-256 `2993a1cee468503c45b591bceb5b9aebe6792294615805cd7352d709d42d1d83`.

No V5/V6/V7/V8 byte grammar is reinterpreted. V9 is a new authority domain.
V8's seven-role schema, Option-1-derived non-Mu DCAU authorship permission,
post-authorship binding/reobservation/review, candidate blindness, qualification
phases, 285-pair execution spine, acyclic settlement, verdict-inert archive,
three absorbing verdicts, quarantine, and no retry remain invariant.

Every “exact structural successor” below has one normative meaning: replace the
complete ASCII magic suffix `8` with `9`, replace `U16(8)` with `U16(9)`, replace
each referenced V8 codec identity with its same-named V9 identity, then apply only
the explicitly stated inserted fields. Field order, widths, tags, counts, stages,
exclusions, and self-digest position otherwise remain byte-for-byte unchanged.

Integers are unsigned big-endian. `Bytes(x) = U64(length(x)) || x`.
`Digest32(x)` is SHA-256 of exact complete bytes. Complete-input decoding refuses
wrong magic/version/tag/count/order/digest, duplicate, omission, truncation,
overflow, trailing byte, or unavailable required byte with zero advancement.

## 2. Preimplementation TEST recipe authority

V9 `RoleRows9`, `DCSCH9`, `DCST9`, `DCAU9`, `DCB9`, `BindingSet9`, `DCID9`,
`IdentityDecisions9`, and `DCRV9` are exact V8 structural successors: replace only
ASCII suffix `8` with `9` and `U16(8)` with `U16(9)`. DCSCH9 additionally binds
`Digest32(PreimplementationTestSchema9)` immediately before its self-digest. No
future implementation locator, size, digest, BindingSet9, IdentityDecisions9, or
dependent receipt byte is legal in this preimplementation schema.

The canonical non-Turing mutation bytecode is:

```text
DCMB9 = "DCMB9" || U16(9) || U32(instruction_count) ||
  Bytes(instruction[0]) || ... || Bytes(instruction[count-1]) ||
  Digest32(SHA256(all preceding DCMB9 bytes))

instruction 0 only:
  U8(00 ASSERT_INPUT) || U64(input_length) || Digest32(input_bytes)

instruction 1..count-2 only:
  U8(01 SPLICE) || U64(offset_in_current_bytes) || U64(delete_length) ||
  Digest32(deleted_bytes) || Bytes(insert_bytes)

instruction count-1 only:
  U8(02 END) || U64(output_length) || Digest32(output_bytes)
```

Count is `2..1024`. Input/output are at most 16 MiB. Each insert and cumulative
insert/delete are at most 16 MiB. SPLICE applies sequentially to the current byte
vector; offset plus delete length must not overflow and must be within current
length. Deleted bytes must hash exactly. ASSERT_INPUT and END occur once at their
fixed positions. No branch, loop, jump, recursion, host call, clock, random,
network, filesystem lookup, shell, evaluator, or chooser exists. The halting
measure is `instructions_remaining`, strictly reduced once per instruction; each
instruction has bounded linear byte work.

Refusal codes are exact: `00 malformed`, `01 wrong-input`, `02 wrong-order`, `03
out-of-bounds`, `04 deleted-digest`, `05 ceiling`, `06 wrong-output`, `07 trailing`.
Any refusal returns no derived bytes, performs zero authority advancement, and
cannot be repaired or retried in the same run.

```text
DCMF9 = "DCMF9" || U16(9) || U32(fixture_ordinal) || Bytes(fixture_name) ||
  Bytes(pristine_bytes) || Digest32(pristine_bytes) ||
  Digest32(SHA256(all preceding DCMF9 bytes))

DCMS9 = "DCMS9" || U16(9) || U32(operation_ordinal) ||
  Digest32(DCMF9) || Digest32(DCMB9) || U8(expected_run_verdict) ||
  U8(expected_semantic_verdict) || U8(expected_archive_status) ||
  U8(derivation_kind) ||
  Digest32(SHA256(all preceding DCMS9 bytes))

PreimplementationTestSchema9 = U32(fixture_count) ||
  Bytes(DCMF9[0]) ... Bytes(DCMF9[n-1]) || U32(operation_count) ||
  Bytes(DCMS9[0]) ... Bytes(DCMS9[m-1]) || U64(max_input_bytes=16777216) ||
  U64(max_output_bytes=16777216) || U32(max_instructions=1024) ||
  Digest32(refusal_law) || Digest32(derivation_law)
```

Fixtures and operations are finite, nonempty, uniquely ordinaled, and stored in
raw authority order. Fixture count is `1..1024`; operation count is `1..4096`.
Derivation kind is `00 positive`, `01 semantic-HOLD`, `02
INFRA-HOLD`, or `03 archive-verdict-inert`. This schema freezes exact mutation
programs and expected verdict/status cells, but contains no future implementation
identity and no DCQS9/DCQMR9/DCQRT9/DCQR9 byte or digest.

## 3. Deterministic post-binding receipt instantiation

Receipt instantiation occurs only after exact DCAU9, BindingSet9,
IdentityDecisions9, and independent DCRV9 GO exist. It invokes no bound artifact.

The V9 qualification codecs are exact V8 structural successors with suffix/version
9. Each DCQS9 additionally binds BindingSet9, IdentityDecisions9, DCRV9, and DCMS9
immediately after profile. DCQMR9, DCQRT9, and DCQR9 inherit those identities
transitively through DCQS9. Their existing fields are filled mechanically from
DCMS9 expected cells and exact DCMB9-derived fixture bytes. `actual_*` fields in
the frozen oracle receipt equal the expected cells; later qualification execution
must reproduce the exact bytes.

```text
ReceiptRow9 = U32(operation_ordinal) || Bytes(DCQS9) ||
  Bytes(DCQMR9_or_empty) || Bytes(DCQRT9) || Bytes(DCQR9)

ReceiptRows9 = U32(operation_count) ||
  Bytes(ReceiptRow9[0]) || ... || Bytes(ReceiptRow9[count-1])

DCINST9 = "DCINST9" || U16(9) || Digest32(DCSCH9) || Digest32(DCST9) ||
  Digest32(DCAU9) || Digest32(BindingSet9) ||
  Digest32(IdentityDecisions9) || Digest32(DCRV9) ||
  Digest32(PreimplementationTestSchema9) || Digest32(ReceiptRows9) ||
  U32(receipt_count) ||
  Digest32(SHA256(all preceding DCINST9 bytes))

DCIR9 = "DCIR9" || U16(9) || U8(result) || Digest32(DCINST9) ||
  Digest32(instantiation_source) || Digest32(instantiation_fsm) ||
  Digest32(path_proof) || Digest32(independent_review) ||
  Digest32(first_expected_or_Zero32) || Digest32(first_actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCIR9 bytes))
```

`receipt_count == operation_count`; rows are in exact DCMS9 order. Positive rows
have empty DCQMR9; other rows contain it. Every codec field is a pure function of
the frozen schema, reviewed bindings/decisions, and bytecode output. No ambient
input, implementation execution, placeholder, symbolic digest, omitted field,
late fill, post-freeze mutation, or implementation-selected default exists.
Instantiation's lexicographic halting measure is `(operations_remaining,
instructions_remaining)`; each instruction reduces the second component and each
completed row reduces the first. Both are frozen within the stated ceilings.

DCIR9 results are `00 GO`, `01 contradiction`, `02 unavailable`. Only GO permits
qualification execution. Review independently regenerates every row and compares
complete bytes. Instantiation source and FSM are deterministic tools, not examiner
or candidate execution.

## 4. Exact instantiation failure terminals

```text
DCIF9 = "DCIF9" || U16(9) || U8(disposition) || U8(stage) ||
  U32(operation_or_ffffffff) || U8(field) || Digest32(DCSCH9) ||
  Digest32(BindingSet9) || Digest32(IdentityDecisions9) ||
  Digest32(expected_or_Zero32) || Digest32(actual_or_Zero32) ||
  Digest32(SHA256(all preceding DCIF9 bytes))
```

V9 authority frames/events/terminal are exact V8 successors `DCAP9/DCAE9/DCAT9`.
V8 success sequences 0..18 remain unchanged except versioned identities. Sequence
19 is DCINST9 receipt-instantiation; sequence 20 is DCIR9 independent instantiation
review. At the first contradiction, next port/event `0d` carries DCIF9 disposition
01, followed by terminal HOLD. At the first unavailable input, `0e` carries DCIF9
disposition 02 with actual Zero32, followed by terminal INFRA. Stage is `06
receipt-instantiation` or `07 instantiation-review`. Ordering is stage, operation,
field, byte. These terminals are absorbing; no placeholder, partial authority,
later correction, mutation, reuse, or qualification execution is legal.

## 5. Qualification and main execution

Only after DCIR9 GO is frozen may the finite qualification runner be invoked. Each
invocation first rehashes DCSCH9, DCAU9, BindingSet9, IdentityDecisions9, DCRV9,
PreimplementationTestSchema9, DCINST9, and DCIR9. Mismatch is HOLD; absence is
INFRA-HOLD; neither invokes the runner.

The runtime produces observed DCQS9/DCQMR9/DCQRT9/DCQR9 bytes and must compare
equal to the corresponding ReceiptRows9 oracle. Two positive runs, every operation,
and restoration still precede DCQ9. DCQ9 binds DCINST9 and DCIR9 in addition to
its V8 fields. No receipt is rewritten after observation.

The V9 main codecs are exact V8 structural successors with suffix/version 9 and
BindingSet9/IdentityDecisions9. Main success remains exactly 285 pairs: profile 0,
DCQ9 1, public 2, A/B 3, sealed 4, subjects 5..10, denials 11..276, stage1
277..282, DCP9 283, DCC9 284. DCPT9 covers only 0..282; DCP9 follows its sealed
tree; DCC9 hashes prior bytes only; DCO9 is postterminal and verdict-inert. V5
domain evidence remains verbatim.

## 6. Nonopening law

This profile freezes recipe/receipt sequencing only. It issues no schema TEST,
DCAU9, implementation, binding, review, instantiated receipt, or execution
authority. No candidate or implementation artifact is inspected, authored, or
invoked by this commit. No tool/compiler/platform change, trust attachment,
admission, restoration, promotion, release, production, push, bootstrap seed, or
self-hosting transition is authorized.
