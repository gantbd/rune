# Behavior-Driven Development (BDD)

Status: **Implemented as shared activity frames.** The canonical activity frames are
`rune/fsm/behavior-driven-development.machine.rune` (BDD) and
`rune/fsm/instrumented-bdd.machine.rune` (instrumented BDD).

## Boundary and selection

BDD starts with a conversation about a user or domain outcome, discovers
rules and concrete examples with the people who own that outcome, formulates
examples in shared domain language, then automates an example before changing
production behavior. A scenario is an executable acceptance contract, not a
test renamed with Given/When/Then. The owner of the behavior must be named;
where no user or domain representative is available, assumptions and open
questions stay explicit rather than being attributed to an imaginary one.

Use BDD when agreement about externally observable behavior is the main
uncertainty. Use ordinary TDD for a bounded implementation behavior whose
end-state contract is already settled and needs no discovery conversation.
Use instrumented BDD when an agreed scenario can pass through materially
different paths and the route matters: authorization, retries, ordering,
fallbacks, fan-out, state transitions, or component crossings. The scenario
remains the outcome oracle; correlated instrumentation independently answers
the path question. Do not make a trace or a step definition the acceptance
oracle, and do not prescribe a single total order when several paths are
valid.

Both frames are bounded PDCA cycles with a terminal verified change:
discovery and formulation are Plan, automation and implementation are Do,
validation, applicable real-entry verification, adversarial challenge, and
findings triage are Check; completion records examples and remaining questions.
Failed examples revise
implementation; a wrong rule or omitted example returns to formulation or
discovery. Instrumented BDD also sends missing or misleading path evidence to
instrumentation and an incomplete path model to formulation.

## Security and evidence

Discovery maps relevant network, identity, and data flows with architecture
grounding, or records why one is not applicable. For every affected code or
data-flow element, formulation checks the six
STRIDE categories. Each credible introduced threat gets a named countermeasure
and an executable negative or abuse example at the cheapest faithful boundary.
An inapplicable category gets a reason. Introduced vulnerabilities without
passing countermeasure and adversarial evidence block completion. This applies to parsers,
workers, local libraries, CLI tools, and storage as well as HTTP surfaces.

The first automated behavior example must fail for its intended absent
outcome before production implementation. A security example for an existing
defense may already pass; a missing defense gets its own observed red test.
Validation checks the scenario result and applicable security examples without
consulting telemetry. Instrumented BDD then assesses correlated path evidence
as an independent claim. Live verification uses the real entry point where one
applies, including relevant abuse cases.
After those checks, an authorized reviewer independently attempts the mapped
STRIDE threats against the affected boundary, inspects protected effects,
and records a reproducible finding or conclusive resistance. A bypass returns
to implementation; a missing threat or wrong scenario returns to formulation.
Map the attack's actor, entry, authority, crossings, guards, evidence points,
and protected effect. Instrumented BDD also treats telemetry as an attackable
dependency: test forged, suppressed, reordered, duplicated, or lost signals;
constrain access and secret exposure; corroborate consequential route claims
against protected effects or trusted boundary evidence. A compromised trace
makes the path verdict inconclusive, not green, and returns to instrumentation.
The reviewer need not be the user in BDD; UADD gives that role to the named
user or delegate.

Findings triage follows the challenge. A defect or introduced vulnerability
critical to the current ask returns to implementation or formulation; an
adjacent discovery is retained in a durable backlog with owner, reproduction,
impact, and priority. Neither class is silently discarded or deferred as
ordinary cleanup debt.

## Grounding

Dan North's original account grounds behavior language, business value, and
executable acceptance criteria. Cucumber's current practice names Discovery,
Formulation, and Automation as distinct stages and treats concrete examples as
the bridge between conversation and automated behavior. Instrumented BDD is a
local synthesis of that practice with the separate outcome/path evidence rule
in `req/instrumented-tdd.md`; it is not claimed as a Cucumber standard.

- [Dan North, Introducing BDD](https://dannorth.net/blog/introducing-bdd/)
- [Cucumber, Behaviour-Driven Development](https://cucumber.io/docs/bdd/)
- [Cucumber, Example Mapping](https://cucumber.io/docs/bdd/example-mapping/)

## Verification

`make test-bdd` checks the authored machines, their selection and revision
contracts, STRIDE and example-design routing, Scry validity, and live fold
resolution. Dendrite loads `rune/fsm` and `rune/sme` as generic corpus roots,
so these activities can be addressed by name without Dendrite-specific
behavior branches.
