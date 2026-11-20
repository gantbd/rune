# User Acceptance-Driven Development (UADD)

Status: **Implemented as a shared activity frame.** Canonical load id:
`rune/fsm/user-acceptance-driven-development`.

## Meaning and selection

Here UADD means **User Acceptance-Driven Development**. Robert F. Rose
uses the term for a development cycle in which user feedback and acceptance
drive the work, encompassing specification by example, BDD, and ATDD. This
frame adopts that meaning; if a team uses the acronym differently, it should
select or author the appropriate activity rather than silently reinterpret
this machine.

Choose UADD when a named user or authorized delegate's actual acceptance
decision controls closure of a bounded slice. BDD emphasizes discovering
rules and executable examples before implementation; UADD can use those
examples, but green scenarios do not make the user decision. Instrumented
BDD is for independently verifying consequential execution pathways; UADD
does not imply blanket instrumentation. A slice may combine UADD's acceptance
gate with BDD or instrumented BDD's method where both questions matter.

## Cycle and evidence

Name the acceptance authority, desired task outcome, feedback channel, and
open assumptions. Map affected network, identity, and data flows with
architecture grounding, or record why a flow is inapplicable. Agree on
observable criteria and representative normal,
boundary, and rejection cases. For affected code and data-flow elements,
assess all six STRIDE categories: record inapplicable reasons and give each
credible introduced threat a countermeasure and executable abuse/negative
test. This is technology-neutral, applying to libraries, parsers, workers,
CLIs, storage, UIs, protocols, and HTTP alike.

Implement the smallest slice, run focused and proportional broader checks,
and exercise the applicable real entry point. Do not offer known failing
behavior or security cases as complete. The named user or authorized delegate
then acts as the adversary: with a safe fixture and mapped STRIDE cases, they
attempt to bypass the introduced controls and inspect protected effects. Map
actor, entry, authority, crossings, guards, evidence, and protected effect;
if pathway instrumentation is used, challenge its integrity and corroborate
its claim independently. An
attack finding returns to implementation or acceptance design. An absent or
inconclusive user challenge leaves this gate pending; the team does not
impersonate the user's attempt. Triage the resulting discoveries: fix anything
critical to this ask, including introduced vulnerabilities, and durably track
adjacent items with owner, evidence, and priority. Only after the challenge
and triage hold is the same delivered version presented for a separate
task-level acceptance decision.
Feedback about the goal returns to
framing; feedback about criteria returns to acceptance design; a defect
against still-valid criteria returns to implementation. Only the named
authority's explicit acceptance of the verified version reaches completion.
Silence, reviewer unavailability, a passing build, or a green scenario leaves
acceptance pending. Do not fabricate a user's decision from test evidence.

The machine is a bounded PDCA cycle: framing/design are Plan, implementation
is Do; verification, user adversarial challenge, finding triage, and user
review are Check; explicit accepted completion is Act. It does not prescribe
a Gherkin format or require every
user to review implementation details.

## Grounding and verification

- [Robert F. Rose, *Software Development Activity Cycles*](https://link.springer.com/book/10.1007/978-1-4842-8239-7)
- [Publisher sample, UADD definition and relation to BDD/ATDD](https://pocketbook.de/en/downloadable/download/sample/sample_id/5635804/?bookId=MTUzNTA5MzA%3D)

`make test-uadd` verifies the authored frame's Scry validity, review and
feedback loops, explicit acceptance gate, and STRIDE completion condition.
Dendrite loads the shared Rune FSM directory; no HTTP-specific or
Dendrite-specific behavior branch is required.
