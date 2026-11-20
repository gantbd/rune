# SME surfaces — Requirements

Status: **Implemented and green for every routed SME.** Scry validates the
closed surface grammar; Dendrite projects exact requested surfaces through its
standalone registry and real HTTP/MCP path; every role reachable from the
canonical fold now authors all three depths with stable ambient entry IDs.

## Driving case

Fold resolution identifies an SME role and exact whole-grounding digest, but a
consumer cannot retrieve the ambient kernel, state-local activation material,
or on-demand reference material independently. A few roles encode these layers
as labels inside free-form Rosetta strings; other roles do not. Asking each
consumer to parse prose or invent a default would make layered SME value
non-portable and would give application runtimes ownership of corpus semantics.

Rune owns authored SME content. Dendrite may expose that content to any client.
The client—not Rune or Dendrite—decides which depth its current activity needs.

When an ambient entry's theoretical warrant or transfer scope materially
affects its use, the caller can resolve `grounding-ambient-sme` through the
canonical fold. This brings in `theory` for the entry-to-warrant mapping,
`researcher` for primary-source discovery, and `rigor` for challenge. It does
not automatically append theory prose to every ambient entry or replace the
subject SME's own judgment; see [`theory-grounding.md`](theory-grounding.md).

## Grounding grammar

A grounding may add zero to three repeatable clauses:

```rune
(surface ambient
  (entry guidance "model ownership before adding shared indirection")
  (entry hazard "a broad lock may hide the real owner"))

(surface activated
  (entry question "who owns the resource and when is it released?")
  (entry probe "cancel at every material suspension boundary"))

(surface reference
  (entry reference "The Rust Reference — active edition and target semantics"))
```

The depth is exactly `ambient`, `activated`, or `reference`. Each depth appears
at most once per grounding. A surface contains one through 64 ordered entries.
Each entry is exactly `(entry KIND "TEXT")`, where `KIND` is `guidance`,
`question`, `hazard`, `probe`, or `reference` and `TEXT` is non-empty UTF-8.
The source order is semantic and preserved. Scry rejects unknown depths, kinds,
subclauses, duplicate depths, empty surfaces, and malformed entries.

An authored surface may instead opt into stable entry identity by using only
`(entry ID KIND "TEXT")` entries. `ID` is lower-kebab-case and unique within
that surface. Identified and anonymous entries may not be mixed in one surface:
the whole surface is either the original anonymous v1 form or the identified
v2 form. Identity is scoped by grounding target and depth, so consumers can
record which exact recommendation changed, reinforced, conflicted with, or had
no effect on a decision without treating mutable prose or source order as its
identity. Existing anonymous surfaces remain valid and byte-for-byte
compatible.

The grammar does not impose depth-specific entry-kind allowlists.
Those would prevent legitimate concise roles without evidence that the added
restriction improves consumers. Corpus tests may still require particular
kinds for a named pilot role.

Groundings with no `surface` clause remain valid legacy whole-role artifacts.
No tool or consumer may silently reinterpret a legacy whole role as an ambient
or activated surface.

## Tool and service projection

Rune's parser/tooling must expose surfaces structurally rather than requiring a
consumer to scrape source strings. The canonical surface document is:

```json
{"version":1,"depth":"activated","entries":[{"kind":"question","text":"..."}]}
```

An identified surface uses version 2 and includes `id` before `kind` and
`text` in every ordered entry. Dendrite returns that surface version in the
top-level `query_surface` result. Version 1 remains unchanged for anonymous
surfaces; a consumer never has to infer the format from entry shape.

Its `surface_digest` is lowercase `sha256:` plus SHA-256 of canonical JSON.
This identity is subordinate to, and returned beside, the exact whole-grounding
digest; it does not replace source authority.

Dendrite's additive public query accepts only `{load_id, target, depth}`. It
returns the namespace-qualified target, exact whole-grounding digest, requested
canonical surface plus digest, and available depths. A grounding with no
surfaces returns a named `legacy_whole_role` outcome. A partially surfaced
grounding missing the requested depth returns `surface_not_authored` plus its
available depths. Dendrite does not choose depth and accepts no consumer run,
state, provider, journal, or checkpoint identity.

Existing `query_fold`, `describe`, and `read_ref` behavior remains unchanged.

## MVP evidence

- Scry accept/reject fixtures for all closed grammar invariants.
- A Rune structural projection test proving source order and canonical digest.
- Dendrite registry and real HTTP/MCP tests for a surfaced grounding, legacy
  whole-role grounding, missing depth, malformed content, and reload/digest
  change.
- At least one real corpus pilot migrated without deleting its whole Rosetta.
- A standalone Dendrite invocation using no Axon process or identity.

## Implementation record

The grammar suite was first red at **1/6**: the legacy grounding remained
valid, while the new valid surface and all named refusal paths stopped at the
old closed-schema boundary. `validate_grounding_surfaces` then made the full
expanded suite green at **9/9**, covering valid three-depth content, legacy
compatibility, unknown depth/kind, duplicate depth, empty surface/text,
malformed entry, and the 64-entry ceiling. The complete OCaml `dune runtest`
suite passes.

`rust-engineering.grounding.rune` now authors all three surfaces without
removing its whole Rosetta; its focused corpus/routing suite passes **25/25**.
Dendrite's `query_surface` canonicalizes the resolved source through Smith,
retains the SHA-256 of the exact original grounding bytes, computes a canonical
surface digest, rereads source authority before returning, and exposes only
`load_id`, Rune target, requested depth, corpus identities, and surface data.
The real MCP proof succeeds with no Axon server process and confirms the
structured result has no Axon run or checkpoint field.

The 2026-09-25 identified-entry extension preserved the anonymous grammar and
version-one projection unchanged, added opt-in all-identified version-two
surfaces with lower-kebab unique IDs, and made mixed identity modes invalid.
`rust-engineering`'s ambient surface is the first real identified pilot. Its
eight stable recommendation IDs let consumer telemetry attribute impact to a
specific corpus entry while Dendrite remains consumer-neutral and assigns no
meaning to the IDs.

The 2026-09-26 tech-stack expansion applied the same attributable ambient
contract to the other first-order authored languages in the Axon/Dendrite
toolchain. `beam-otp` now has an identified ambient runtime kernel;
`elixir-engineering`, `javascript-engineering`, `ocaml-engineering`, and
`bash-engineering` each provide identified ambient plus activated and reference
surfaces. The shared fold routes language work narrowly, with `elixir-code`
deliberately composing Elixir and BEAM/OTP while the existing
`beam-otp-code` remains runtime-only. Focused corpus checks began red at
**2/73** and now pass **73/73**; Smith roundtrip coverage passes **10/10**.
These results prove authored and projected capability only. Individual stable
IDs earn value classifications later when real implementation slices adopt,
reject, or are materially changed by them.

The same-day cross-cutting expansion makes `strategy`, `architecture`,
`engineering`, `operations`, and `sre` co-equal participants in that contract.
They remain doctrine roles rather than author personas: primary traditions
ground individual recommendations, while stable IDs, activation cues, and an
explicit countercondition make each recommendation attributable and
challengeable. Narrow decision routes select the relevant doctrine instead of
loading all five ceremonially. The focused contract began at **9/70**, exposed
and repaired two substring-based false-positive route assertions, and now
passes **69/69** with exact route equality. Smith coverage now passes **15/15**.

The 2026-09-28 domain-and-practice expansion adds identified three-depth
surfaces for `data`, `network`, `identity`, `humanism`, `creativity`, and
`refactoring`, and upgrades `planning`, `user-experience`, and
`maintainability` from legacy whole-role content to the same attributable
contract. The shared fold now routes the narrow decision tags that exposed
those gaps and composes adjacent lenses where the boundary matters: data with
security or data-lifecycle, network with distributed-systems, identity with
security, and refactoring with maintainability and additive-change. The
focused contract began red at **3/46** and now passes **100/100**, including
exact route equality, stable recommendation IDs, all three surfaces, and the
critical loops and completion contexts of `idea-storming`, `safe-refactoring`,
and `refinement`. Smith roundtrip coverage includes every new or upgraded role
and all three new FSMs so parser acceptance alone cannot mask projection loss.

The same day's operational-and-decision expansion adds attributable ambient,
activated, and reference surfaces for privacy engineering, technology-cost
engineering, and effectiveness/efficiency. Privacy is explicitly distinct
from security: a confidential, correct system can still create privacy
problems through observation, linkage, inference, secondary use, or excessive
retention. Cost doctrine optimizes technology value under quality constraints,
not spend in isolation. Effectiveness names achievement of the intended result
before efficiency relates that result to resources. Six narrow fold routes
compose those roles with existing data, identity, security, humanism,
observability, testing, additive-change, and operations knowledge at their
actual decision points. Four PDCA-shaped FSMs own the activity order for
diagnosis/localization, consequential decisions, migration/cutover, and
post-incident learning; each includes evidence-owned revision loops and a real
terminal state rather than turning its domain SMEs into workflow engines.

The routed-role closure audit on 2026-09-28 stopped treating unlayered SMEs as
merely prospective. It derived its denominator directly from
`sme/triggers.fold.rune`: **42** unique routed roles, of which **23** initially
had all three surfaces and **19** had none. The missing roles included
high-frequency cross-cutting grounding such as security, testing,
observability, rigor, live verification, data lifecycle, context engineering,
and terminal UI engineering. All 19 now author identified ambient guidance,
activated decision material, and references without deleting or reinterpreting
their existing whole-role Rosetta content.

`make test-routed-sme-surfaces` is the durable corpus-completeness gate. It
derives the routed-role set anew on every run, verifies every referenced
grounding through Scry, requires exactly one surface at each depth, and rejects
anonymous ambient entries. The Smith grounding roundtrip suite likewise derives
its grounding set from the canonical fold instead of maintaining a second
handwritten inventory. At closure the gate passes **42/42**, and the Smith
suite passes **52/52** (42 routed groundings, the unsupported-projection refusal,
and nine machines). Unrouted roles are deliberately outside this contract so
the audit does not manufacture speculative corpus expansion.
