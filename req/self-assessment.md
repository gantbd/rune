# Rune assesses Rune

Rune's self-assessment is restricted to the language and deterministic
toolchain owned by this repository. The sibling `runes/` repository owns the
Dendrite-facing knowledge corpus and assesses that corpus separately.

Run `make self-assess` from the Rune root. It builds Rune and checks:

| Claim | Rune-owned evidence | Limit |
| --- | --- | --- |
| Canonical front-door routing preserves its owners | entrypoint parity exercises `rune scry`, `rune invoke`, and `rune engrave` against the direct compatibility commands | Routing parity does not establish that an authored Rune expresses the right intent. |
| Scry custody is bounded, exact, and file-to-file | regular-file Scry fixtures covering the closed refusal taxonomy, exact reuse, conflict, and refusal of non-regular transport such as stdin | File-custody coverage is not general parser correctness. |
| Accepted language dialects enforce their closed grammar | isolated config, citation, fold, grounding-surface, semantic-effect, and loader fixtures | Fixture conformance does not assess a live knowledge corpus. |
| Typed flow graphs project deterministically | `flow_export` fixtures for Mermaid, PlantUML, RDF, and SHACL | String-level checks do not qualify external renderers or domain truth. |
| Domain artifacts validate in Scry and project natively to Rust (slices 1a-1c) | `domain` and `domain-test` Scry fixtures; `make test-projection` projects the ledger, kitchen, bags, and chunks domains, checks canonical codec bytes including bounded collections and the byte-chunk IR4 and identity against independently computed values, runs the emitted `domain-test` cases (and a deliberately false one that must fail), compiles under `rustc -D warnings`, and exercises typed refusals | Component and consumer corpora are qualified in their own repositories; the archived hostile suite is not yet re-qualified against generic fixtures. |

The finite-input P0/P1/P2 qualification suites are stronger, separately invoked
release evidence for the current bounded interpreter and table projection. They
remain language/toolchain evidence; Dendrite and the Runes corpus are outside
their trust boundary.

Rune's checks must not read `../runes`, use a Dendrite service, or infer corpus
quality from grammar acceptance. A missing external corpus is therefore not a
Rune build failure. Conversely, a Runes corpus failure must be repaired or
adjudicated in that repository rather than weakened in Rune.

Self-assessment cannot prove prose truth, stakeholder legitimacy, threat-control
effectiveness, or user acceptance. Report those as unassessed or inconclusive;
never reinterpret structural success as semantic approval.
