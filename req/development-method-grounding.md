# Development methods: orthogonal SME support and adversarial gate

Status: **Implemented.** The five shared, language- and interface-neutral
activity FSMs are `test-driven-change` (TDD), `instrumented-tdd` (ITDD),
`behavior-driven-development` (BDD), `instrumented-bdd`, and
`user-acceptance-driven-development` (UADD). Dendrite serves them from the
Rune corpus; it does not hard-code a framework, language, or HTTP pathway.

## Select the method by its unresolved question

| Activity | Distinct question and completion evidence |
| --- | --- |
| TDD | Is the settled observable contract met? Red-to-green outcome, real-entry proof where applicable, and adversarial security challenge. Use only when route evidence cannot change a decision. |
| ITDD | Is the outcome met through an acceptable route? Separate result and correlated path verdicts, plus real-entry and adversarial evidence. |
| BDD | Did the behavior owner agree on rules and examples before code? Intended-red executable example, observable result, real-entry and adversarial evidence. |
| Instrumented BDD | Did the agreed example hold through an acceptable route? Independent example-result and path verdicts, real-entry and adversarial evidence. |
| UADD | Does the actual user accept the delivered version? Verified criteria, the named user's conclusive adversarial challenge, then a separate explicit acceptance decision. |

These methods can govern code in any language, including libraries, batch
jobs, parsers, local processes, CLIs, storage, UIs, protocols, and services.
“Real entry” means the actual applicable invocation boundary; if no live
surface applies, record why. Do not manufacture a web endpoint or trace merely
to satisfy a method name.

## SME responsibilities

| Context tag | SME | Owns; does not own |
| --- | --- | --- |
| `test-oracle-design` | `tester` | Falsifiable observable assertions; not path telemetry or activity order. |
| `instrumenting-test-pathways` | `observability` | Minimum correlated pathway signals; not the result oracle. ITDD and instrumented BDD only. |
| `instrumentation-fortification` | `security` | Emitter/read/write authority, integrity, loss, and confidentiality for evidence that supports a security verdict; not the result oracle. Paired with observability in instrumented methods. |
| `behavior-example-design` | `domain-expert`, `user-experience` | Rule provenance and user task; not test implementation or acceptance on a user's behalf. BDD, instrumented BDD, and UADD only. |
| `architecture-flow-review` | `architecture`, `network`, `identity`, `data` | Screen changed boundaries and map relevant flows; not method sequencing, attack execution, or a requirement to invent a network for a local task. All five methods at framing. |
| `security-test-design` | `security`, `security.stride` | Assets, controls, and six-category per-element threat inventory; not a claim that an attack was attempted. All five methods. |
| `adversarial-security-validation` | `adversarial-tester` | Authorized attempts to falsify mapped controls, protected-effect observations, and reproducible findings; not threat inventory or user acceptance. All five methods. |
| `user-acceptance-review` | `user-experience` | Task-level review prompts and feedback interpretation; not authority to accept or adversarially act instead of the user. UADD only. |

The FSM, not an SME, owns sequencing and exit gates. A tag is placed at the
decision point where its SME can shape work. A folded SME never acquires the
human's decision authority.

## Complementary architectural flow review

At framing, trace the affected flow through the owning code and actual
runtime, recording non-applicability where appropriate. Network asks which
peers, transports, intermediaries, retries, timeouts, and buffers carry the
operation. Identity asks which principal, credential, session, delegation,
policy decision, and enforcement point grant authority. Data asks what each
datum means, its source and owner, transformations, storage, consumers, and
lineage. Architecture joins these into responsibilities, trust crossings,
failure boundaries, and protected effects. This is a complementary design
review, not a replacement for the selected development FSM or a demand that
every task have a network path.

## Adversarial Check

After the method's own tests and applicable real-entry proof pass, an
authorized adversary attempts each applicable introduced STRIDE threat
against an isolated or otherwise bounded, non-destructive target. Map the
attack path as actor/capability → entry → claimed authority → network,
identity, and data crossings where applicable → guards → evidence points →
protected effect. Record the hypothesis, attempted input/action, expected
denied result and side effect, observed result, and reproduction. An
inapplicable category retains
its reason; an unattempted, unsafe-to-attempt, unavailable, or inconclusive
challenge remains explicitly open and does not masquerade as a pass. A bypass
returns to implementation; a wrong threat model returns to framing or
formulation; a missing consequential attack path in an instrumented method
returns to instrumentation. Repeat validation and challenge after repair.

For ITDD and instrumented BDD, the measurement path is itself a security
surface. Identify who can emit, alter, read, or delete each security-relevant
signal. Test forged, suppressed, reordered, duplicated, and lost evidence;
bind source and correlation identity; bound access, retention, and secret
exposure. Corroborate an attack-path claim against a separately observed
protected effect or trusted boundary record. If the evidence channel can
mislead or its completeness cannot be assessed, the route verdict is
**inconclusive**, never green. Repair it in instrumentation without changing
correct behavior to suit the probe. Non-instrumented methods still record the
attack route and protected effect; they do not acquire blanket tracing.

## Findings disposition

Each method has a `finding-triage` state after adversarial validation.
Separate findings on the **current ask's critical path**—including any
vulnerability introduced by this change, failed required behavior, missing
flow boundary, or false security/path verdict—from **adjacent discoveries**.
Critical findings return to the owning implementation, instrumentation, or
framing/formulation state and block completion. Adjacent findings go to the
project's durable backlog with source, reproduction, impact, owner, priority,
and follow-up reference. Do not silently drop them or relabel an introduced
vulnerability as adjacent. Escalate an urgent unrelated risk rather than
quietly deferring it. Completion records the disposition of both classes.

For UADD, the named user or authorized delegate is the adversary. The team
provides the safe target and STRIDE map, but cannot perform the user challenge
on the user's behalf. Successful resistance to attack is necessary and still
does not imply acceptance: the user makes that separate decision about the
same verified version, after findings triage. If they are unavailable, the
slice remains pending.

This bounded challenge draws on [NIST SP 800-115](https://csrc.nist.gov/pubs/sp/800/115/final)
for security-test planning and findings, and
[ISO/IEC/IEEE 29119-2:2021](https://www.iso.org/standard/79428.html)
for lifecycle-neutral test processes; neither source prescribes an HTTP-only
test or asserts that finite testing proves absolute security.

`make test-development-adversary`, `make test-itdd`, `make test-bdd`, and
`make test-uadd` verify the authored method gates and routes. Scry checks
machine structure; Smith roundtrip guards the corpus representation.
