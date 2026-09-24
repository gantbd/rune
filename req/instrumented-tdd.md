# Instrumented Test-Driven Development (ITDD)

Status: **Implemented.** The canonical activity frame is
`rune/fsm/instrumented-tdd.machine.rune`; its domain-grounding route is
`instrumenting-test-pathways -> tester, observability` in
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

## Why this is an FSM, not an SME

ITDD governs activity ordering and revision: frame, establish red, implement,
instrument, execute, validate, live-verify, complete. That is FSM territory.
The tester and observability SMEs supply domain grounding inside the relevant
states: test-oracle quality, trace/event design, correlation, sampling,
cardinality, privacy, and operational hazards. They do not perform or order the
work.

The machine is additive to ordinary TDD. Use it when pathway evidence can
change a decision; use the simpler TDD frame when only the end condition
matters. It is not blanket tracing and does not require one exact sequence when
concurrency admits a family or partial order of valid paths.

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

`make test-itdd` verifies the machine's distinguishing contract, all three
revision paths, Scry validity, and live fold resolution to both domain roles.
Dendrite's real operational configuration loads `rune/fsm` at bootstrap so the
machine is independently addressable as `rune/fsm/instrumented-tdd`.
