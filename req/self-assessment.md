# Rune assesses Rune

Rune's self-assessment runs from this repository alone. Pies is an optional
consumer and historical source of some ideas, not an audit runtime, grammar
authority, or prerequisite. Dendrite may expose the same corpus to an agent,
but the local checks do not require its server.

Run `make self-assess` from the Rune root. It builds Rune's Rust and OCaml
tools and then checks:

| Claim | Rune-owned evidence | Limit |
| --- | --- | --- |
| Top-level corpus files are structurally valid | `scry` checks every file under `fsm/` and `sme/` | This is not semantic or runtime correctness. |
| Authored FSM context tags reach real roles | `corpus_check` parses every shared machine, the canonical fold, and each routed grounding | An ad-hoc tag chosen by an agent is outside this denominator. |
| Development-method paths cannot skip required review | `machine_path_check` checks reachable states, a sole completion sink, return paths, and mandatory adversarial/triage/user-review stages | It does not interpret guards, preconditions, or prose outcomes. |
| Routed SMEs expose the layered contract | SME-surface and routed-role suites | A complete surface can still give inadequate advice. |
| Development methods retain their authored gates | ITDD, BDD, UADD, and adversary suites | These test structure and selected wording, not a real attack. |
| Typed flow graphs project to three formats and SHACL shapes | `flow_export` suite checks Rune validation and Mermaid, PlantUML, RDF, and SHACL output | String-level output checks do not prove external renderer or SHACL-processor compatibility or domain-specific semantics. |
| Groundings and machines survive projection | Smith roundtrip suite | Lossless projection does not prove intent. |

`corpus_check` fails on an unmatched authored tag, absent role file, or
misidentified grounding; its test suite proves the missing-tag and
missing-role failures. `machine_path_check` refuses a synthetic completion
bypass. The established qualified filenames
`security.stride.grounding.rune` and `ui.tui.grounding.rune` have explicit
compatibility mappings to their `security-stride` and `ui-tui` grounding
heads. New name mismatches are not normalized away.

For an interpretive pass, use the local
[`gap-analysis` machine](../fsm/gap-analysis.machine.rune) for a bounded
review or [`audit-cycle`](../fsm/audit-cycle.machine.rune) for recurring
baseline drift. Consult [`auditor`](../sme/auditor.grounding.rune) to name the
upstream baseline and denominator, [`gap-analysis`](../sme/gap-analysis.grounding.rune)
to distinguish absence from inadequacy and test negative space,
[`tester`](../sme/tester.grounding.rune) for oracle and coverage questions,
and [`live-verification`](../sme/live-verification.grounding.rune) before
making a runtime claim. These are Rune-owned roles. A consumer using Dendrite
can query them there; a local reviewer can read the same files directly.

Report findings by exact artifact, invariant, evidence, and scope. Keep
structural checks distinct from heuristic semantic judgments and real-entry
observations. In particular, machine terminal outcomes are prose: neither
`scry` nor `machine_path_check` can prove that the prose matches the terminal
state's meaning. `make self-assess` cannot prove adversarial control
effectiveness or perform the user's UADD challenge. Record such items as
unassessed or inconclusive, never as a passing audit. Critical defects in the
current change block completion; adjacent discoveries remain in a durable
backlog with reproduction and ownership.

## Open follow-ups from the first Rune-on-Rune pass

These are not failures of `make self-assess` and must not be silently promoted
to passes:

| Question | Evidence and next check | Disposition |
| --- | --- | --- |
| Does `epistemic-tier bool` on the five development FSMs describe only the structural machine, or overstate human adversarial and UADD acceptance judgments? | The five declarations are present; review their intended tier semantics against an actual UADD/adversarial execution record. | Semantic review, not a confirmed defect; Rune corpus maintainers. |
| How does a bounded gap-analysis pass reliably bring in relevant SMEs? | `gap-analysis.machine.rune` has no authored context tags; the first self-review supplied tags ad hoc. Evaluate a Rune-owned stage route or bounded support-request contract. | Interaction-gap candidate; Rune corpus maintainers. |
| Can the current accepted dialects have a standalone formal grammar? | `scry.ml` is executable authority; the superseded Pies EBNF is not. Derive and reconcile a local grammar from `scry` and its fixtures before claiming one exists. | Documentation/tooling follow-up; Rune maintainers. |
| Can prose outcomes be mechanically matched to terminal states? | `machine_path_check` proves graph shape and required stages only. Explore a typed outcome binding separately; do not infer it from the current pass. | FSM/tooling follow-up; Rune maintainers. |
