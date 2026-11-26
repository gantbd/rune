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

The named tests are behavioral mutant kills. The current harness does not
materialize and compile a separate source rewrite for every listed mutant; that
broader mutation-campaign automation is maturity work, not evidence claimed by
this map.
