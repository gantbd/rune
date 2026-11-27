# Actor Execution Profile v1 release-evidence map

This map names the behavioral counterexample that kills each mutant required by
the canonical TEST Rune. It does not substitute test agreement for the Profile
Rune: Invoke and Engrave still have independent implementations and compare
exact RAER bytes against fixed oracles.

| Required mutant / boundary | Killing evidence |
| --- | --- |
| Fork the classifier or ignore an unsupported field | The shared classifier identity and ordered field-classifier tests, plus every populated refused-field row in the classifier matrix, require the one versioned contract. Unknown fields are sorted after the closed list. |
| Default a missing rung | `complete_actor_requires_explicit_total_rungs` and the Actor classifier matrix refuse missing, duplicate, terminal, unknown-state, and unknown-value rungs; generated control has no fallback rung. |
| Clear a sticky fault or publish a provisional result/observation | `replay_fault_is_sticky_and_never_advances_after_mismatch`, the OCaml two-edge sticky test, and the generated-adapter hostile matrix require the first fault, zero later consumption, and canonical `TranscriptRefused` instead of the buffered result. |
| Choose a later refusal, default to the first edge, or change authored order | The differential `all-fail-first` rows, both chooser-index rows, identical-candidate row, and authored-edge candidate digests fix first-refusal precedence and authored order. |
| Consult a chooser at a compelled rung | The OCaml compelled-cardinality test and generated compelled runner require `chooser=0` for compelled singleton and compelled-multiple paths. |
| Accept an ineligible or out-of-range chooser index | Differential declined, out-of-range, candidate-substitution, and candidate-set-substitution rows fix the eligible set and closed refusal. |
| Treat child `Unknown` as `Succeeded` | `invoked_child_refusal_and_unknown_cannot_advance_parent` and the exact child-unknown differential row require `InvokedMachineUnknown`. |
| Omit an obligation or evaluate postconditions after advancement | Exact precondition and postcondition true/false rows bind callback order, counters, and zero advancement on denial; missing and response-kind hostile rows refuse absent evidence. |
| Accept an emitted signal as caller input | Generated controllers expose `advance` over evaluator/chooser/observer ports only; no event/signal input API is emitted, while the emitted signal is fixed in the RAER oracle. |
| Accept surplus or trailing input | `transcript_codec_is_exact_and_consumes_complete_input`, `replay_releases_only_a_complete_exact_transcript`, and hostile surplus/trailing rows require complete consumption. |
| Use host endianness or a shared digest bug | Canonical codec fixtures are big-endian. `result_digest_matches_independent_ruby_vector` fixes `ResultDigest` from an independently computed Ruby SHA-256 vector. |
| Let observation control the result | The generated raw-controller harness uses an observer that panics; the same successful semantic result is returned, proving observation happens only after result construction and cannot rewrite it. |
| Leave mutation residue | The differential qualification runner restores exact fixtures and reruns the admitted corpus after hostile cases. |

## Exact byte ceilings

The OCaml Invoke tests admit and reject `2 MiB` / `2 MiB + 1 byte` at the
captured source, parsed typed-IR, and encoded RAER boundaries. Rust separately
checks exact RAER size and the shared transcript codec ceiling. These are unit
boundary proofs; the differential runner supplies the operational over-bound
request and restoration gate.

`run_actor_profile_v1_mutation_tests.rb` materializes every named perturbation
as one exact implementation-source rewrite in an isolated candidate export.
Each rewrite must make its mapped qualification command fail. The harness then
restores the pristine file, verifies the complete requirement/FSM/tool/adapter/
fixture identity manifest before the next row, and finishes with the restored
Invoke/Engrave differential baseline. A surviving perturbation, restoration
drift, or failed clean baseline fails the campaign.

## Closed codec matrix

| Canonical row | Independent / executable evidence |
| --- | --- |
| Candidate identity and authored ordinal | Ruby `make_choose_transcript.rb` authors two byte-distinct candidates; Invoke and Engrave recompute exact candidate and candidate-set digests and refuse candidate/candidate-set substitution. |
| RAET `Evaluate` | Ruby advance, pre-denied, and post-denied vectors cover both Boolean answers and exact pre/post descriptors. |
| RAET `SettleInvocation` | Ruby child-succeeded, child-refused, child-unknown, and invocation-substitution vectors cover the closed verdict tags. |
| RAET `Choose` | Ruby choose-0, choose-1, declined, out-of-range, and candidate-set mismatch vectors cover both choice variants and frozen candidate order. |
| RAER `Advanced` | Ruby advance and non-initial-advance expected bytes fix final state, emitted signal, current attempt state, identities, transcript digest, and counters. |
| RAER machine refusals 0–7 | Terminal, pre-denied, child-refused, child-unknown, post-denied, compelled-cardinality, declined, and out-of-range differential vectors fix each tag and payload. |
| RAER machine refusal 8 | `result_codec_covers_every_closed_refusal_and_fault_tag` and the independent OCaml encoder test fix `InvalidGeneratedEdge` as tag 8 with no payload. |
| Transcript faults 0–12 | The hostile differential matrix fixes Missing, Surplus, Duplicate, Reordered, StaleIdentity, Malformed, Truncated, Trailing, BoundExceeded, LineageMismatch, DescriptorMismatch, CandidateSetMismatch, and ResponseKindMismatch. |
| Transcript fault 13 | Rust and OCaml encoder tests fix `CounterOverflow` as tag 13. |
| Optional fault identities and unavailable ordinal | Hostile lineage/descriptor/candidate-set rows cover present identities; malformed/trailing/bound rows cover absent identities and the `0xffffffff` unavailable ordinal. The Rust closed-tag test covers both identities present for every tag. |
| Big-endian and complete consumption | Fixed Ruby bytes are big-endian; the Rust wrong-endian count row refuses, while trailing and surplus rows prove complete byte/exchange consumption. |
| Zero, truncation, malformed UTF-8, unknown/nonminimal tags | Shared codec tests plus hostile malformed, truncated, and response-kind vectors close these decoder rows without host parsing defaults. |
| Exact byte ceilings | Source, typed IR, transcript, and RAER admit exactly 2 MiB into their next semantic/codec gate; 2 MiB + 1 returns `BoundExceeded`. |
