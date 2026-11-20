# Instrumented Test-Driven Development (ITDD)

Status: **Implemented.** The canonical pair is
`rune/fsm/test-driven-change.machine.rune` for explicitly low-path-value TDD
and `rune/fsm/instrumented-tdd.machine.rune` for ITDD. Its domain-grounding
routes are `test-oracle-design -> tester`,
`instrumenting-test-pathways -> observability`,
`security-test-design -> security, security.stride`, and
`adversarial-security-validation -> adversarial-tester`,
`architecture-flow-review -> architecture, network, identity, data`, and
`instrumentation-fortification -> security` in
`rune/sme/triggers.fold.rune`.

## Statement of practice

**Tests define the end state. Instrumentation measures the pathway(s).**

The test remains the correctness oracle: it specifies the externally meaningful
result and must first fail for the intended reason. Instrumentation supplies a
second, independent body of evidence about how the result was produced—such as
the operations, branches, retries, transitions, fallbacks, ordering constraints,
and component boundaries traversed.

A green test is necessary but may conceal an unintended route. A plausible
trace is informative but cannot prove the required result. ITDD therefore
requires both claims to pass and forbids either from waiving the other.

## Security tests for any code change

At framing, inventory the code and data-flow elements the change touches:
inputs, outputs, state, dependencies, effects, actors, and trust boundaries.
Apply all six STRIDE categories to each affected element: Spoofing, Tampering,
Repudiation, Information Disclosure, Denial of Service, and Elevation of
Privilege. This applies to parsers, workers, libraries, CLI tools, persistence,
and local processes as well as HTTP endpoints. A category with no credible
threat for a particular element gets a short reason, not a fabricated test.

For each identified threat, name the owning countermeasure and write a
falsifiable regression test at the cheapest faithful boundary. Prove a test
red where the defense is missing; a test for a defense already present may
start green. Validation checks the threat tests independently of telemetry,
and a missing or unjustified threat case returns to framing. An identified
vulnerability introduced by the change blocks ITDD completion until its
countermeasure and regression evidence pass; it does not become routine
cleanup debt. A distinct adversarial Check stage then attempts to break every
applicable introduced control at an authorized, bounded real boundary. A bypass
returns to implementation; an incorrect threat model returns to framing;
missing or compromised attack-path evidence returns to instrumentation. An unattempted or
inconclusive introduced threat blocks completion.
The adversary maps actor, entry, authority, crossings, controls, evidence,
and protected effect. The telemetry used to judge the route is itself
fortified: source/correlation binding, emitter and reader authority, loss
indicators, secret minimization, and forged/suppressed/reordered/duplicated
signal tests. A trace cannot attest to its own integrity; corroborate a
security-relevant path claim against protected effects or trusted boundary
records. If evidence integrity or completeness fails, the path verdict is
inconclusive rather than green.
The general STRIDE role permits an explicit accepted-risk disposition; this
ITDD completion gate is stricter for vulnerabilities introduced by the change.

## Why this is an FSM, not an SME

ITDD governs activity ordering and revision: frame, establish red, implement,
instrument, execute, validate, live-verify, adversarially challenge, triage
findings, complete.
That is FSM territory. Tester owns the outcome oracle; observability owns path
evidence; security and STRIDE own control design and threat categorization;
adversarial-tester owns attack attempts. These roles do not perform or order the
work.
Framing also consults architecture, network, identity, and data grounding to
map affected flows or record why a flow is not applicable. This is an
architectural complement, not a new language or HTTP prerequisite. Triage
repairs findings critical to the current ask, including introduced
vulnerabilities and false path verdicts, and retains adjacent discoveries in
the project's durable backlog with evidence, owner, and priority.

The machine grew out of repeated experience with ordinary TDD: end-state tests
could be green while the system reached the result through a non-optimal,
accidental, or misunderstood pathway. Discovering that late created avoidable
rework and invited diagnosis by guesswork. ITDD deliberately pays the minimum
observability cost up front so pathway evidence can challenge the implementation
while it is still cheap to revise.

ITDD is therefore the presumptive frame whenever pathway uncertainty is
material. Select the simpler `test-driven-change` frame only after stating why
the end condition is sufficient and pathway evidence could not change a
decision. Typical TDD-only work is a local, deterministic leaf behavior without
meaningful retries, branches, ordering, fan-out, fallbacks, state transitions,
or component crossings. This selection rule is not blanket tracing and does not
require one exact sequence when concurrency admits a family or partial order of
valid paths.

## Failure ownership

Validation classifies a mismatch before revision:

- a wrong end state or an accurately observed forbidden path returns to
  implementation;
- absent, broken, ambiguous, excessive, or misleading path evidence returns to
  instrumentation;
- a valid path omitted or overconstrained by the expected model returns to
  framing.

This prevents changing behavior to appease a broken probe, changing telemetry
to hide wrong behavior, or overfitting the model to one observed run.

## Evidence design

Instrumentation belongs at production-representative boundaries and must remain
outside application decision logic. Correlation must cross asynchronous and
distributed handoffs. Tests need deterministic capture or an equivalent
bounded evidence seam; production sampling is not proof that an absent test
event never happened. Record only the minimum stable facts required by the path
question, with explicit privacy, cardinality, and retention limits.

This combines the established red/green/refactor TDD loop described by the
Agile Alliance with OpenTelemetry's model of a trace as causally related spans
and W3C Trace Context's interoperable correlation across service boundaries.
Those sources ground the two component practices; the explicit two-oracle
separation and three-owner revision loop are this corpus's ITDD synthesis.

References:

- [Agile Alliance: Test-Driven Development](https://agilealliance.org/glossary/tdd/)
- [OpenTelemetry tracing overview](https://opentelemetry.io/docs/specs/otel/overview/)
- [OpenTelemetry tracing API](https://opentelemetry.io/docs/specs/otel/trace/api/)
- [W3C Trace Context](https://www.w3.org/TR/trace-context/)

## Verification

`make test-itdd` verifies both canonical TDD machines, their selection contract,
ITDD's three revision paths, six-category security test gate, Scry validity,
and live fold resolution to the testing, observability, security, and STRIDE
roles. Dendrite's real operational configuration loads `rune/fsm` at
bootstrap so the machines are independently addressable as
`rune/fsm/test-driven-change` and `rune/fsm/instrumented-tdd`.
