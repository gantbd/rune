# Actor Execution Profile v2

Status: **design-only candidate. No implementation, Oracle admission, or release until the canonical v2 Profile and TEST Runes pass independent review.** It is a delta against `actor-execution-profile-v1.md`; everything not changed here is v1.

## Boundary

Runes are the Boolean, deterministic rail for an agent's Maybe and a human's Mu. A machine under this profile must remain **calculable, predictable, and pre-known**:

- **Calculable.** Every step is a total function with a cost bounded by the table alone. There is no data-dependent loop, recursion, or unbounded structure.
- **Predictable.** The same machine, state, and transcript yield the same result bytes in Invoke and in every admitted Engrave target. Observation never decides an outcome.
- **Pre-known.** Before any attempt, Weave computes and binds a **step certificate** and a **question plan** into the object. A reviewer can read, ahead of execution, every question the machine may put to a Maybe port, every effect it may request, and the most work it may do. Nothing outside the certificate can happen.

Rune never judges whether an assertion is true, never performs an effect, and never chooses among options a Maybe port was asked to choose. It constrains, orders, and records those answers as Booleans. Anything that is a judgment stays a port; Rune computes only what is decidable from the table.

## Field disposition (changes from v1)

| Actor IR field | v1 | v2 |
| --- | --- | --- |
| transition `when`, declared `guards` | refused | **Semantic (implemented in the kernel).** A guard names a gate; the gate is Scry's proven DNF. |
| `gates`, `criteria`, `conditions` | refused | **Semantic (implemented in the kernel).** Each literal of the closed criteria vocabulary or a declared condition is one `Evaluate` question, asked at most once per attempt; the DNF is **computed inside Rune** by clause and literal order, with bounded terms and literals. The literal's tier (Boolean fact, Maybe claim, Mu approval) is identity-bound. Relation predicates stay refused. |
| `rungs` | semantic | Semantic, and now derivable: `compelled` when the outgoing eligible sets are pairwise disjoint over every truth vector, otherwise `choose`. The authored and the derived rung must agree. |
| transition `bears`, declared `effects` | refused | **Declared outputs (implemented in the kernel).** The object holds a closed table of effects (`verb × domain`) and, per edge, the ordered effects it bears. A reply names the edge, so the edge's effects are pre-known data, never performed, retried, or confirmed by the kernel, a VM, or an image. |
| `permits` | refused | **Discharged by Scry.** Scry refuses to emit an IR in which an edge bears an effect outside its effective permits and then erases `permits`, so it is not an IR field and a `permits` block in an IR is refused as unknown. Weave and every runner rely on that guarantee instead of re-deriving it. |
| transition `invoke` | one-level verdict (implemented in the kernel) | One-level read-only verdict as in v1, already carried by the kernel, plus a **static closure**: the invoke graph is acyclic, its depth and machine count are bounded, and the child's effect set is within the parent's permits. |
| `relations`, semantic `ambient` reader | refused | Still refused: their reach is not pre-known. |
| `input`, `emits` (finite-input transitions) | refused | Still refused here. Byte and stream processing belongs to the finite-input profiles. |
| recursion, waiting, retry, persistence, unknown fields | refused | Still refused. |

## Port transcript

v1's exchanges are kept and one is added:

```text
Evaluate(Obligation)            -> true | false      (precondition, postcondition)
Evaluate(Literal)               -> true | false      (a gate literal; its tier names who answers)
SettleInvocation(Invocation)    -> Succeeded | Refused | Unknown
Choose(CurrentState, Eligible)  -> Index | Declined
```

The descriptor of each exchange binds profile, source and typed-IR identities, state, authored edge identity, obligation or condition identity, and the candidate or child identity. Missing, surplus, reordered, stale, or descriptor-mismatched exchanges are `TranscriptRefused` with no advancement. A Declined or Unknown answer is a valid response, never an error.

## Total execution law

The decision order is fixed. For one attempt from state `s`:

1. `s` must be a declared state; otherwise `InvalidState`.
2. Scan the outgoing edges in authored order. For each, consume in this order: its precondition, then the DNF of its gate (clauses and literals in authored order, each distinct literal asked once per attempt), then its invoke verdict. An edge is eligible only when every present answer is the required Boolean. A `false` guard or an unsatisfied DNF makes the edge ineligible; a `false` precondition makes it `PreconditionDenied`; a child `Refused` or `Unknown` maps to `InvokedMachineRefused` or `InvokedMachineUnknown`.
3. Apply the rung to the frozen eligible set: `compelled` with zero eligible refuses `NoEligibleTransition`, with more than one refuses `AmbiguousCompelled`; `choose` with more than one consumes exactly one `Choose` exchange, and a singleton never calls the chooser.
4. Check the destination's postconditions in authored order. A `false` refuses `PostconditionFalse`.
5. Commit one result: destination, emitted signal, and the **ordered effect requests of the taken edge**. Every refusal leaves the state unchanged and requests no effect.

The function is total, takes no other input, and performs no effect. Effects requested in one attempt never change eligibility in the same attempt; a later attempt may learn their outcome only through a new complete transcript.

## Pre-known artifacts

Implemented for the kernel profile. Weave computes these from the table and seals their digest into the object; every inspector (the reference VM, Invoke, and every Engrave target) recomputes them and refuses a mismatch, and none may exceed them. `rune invoke machine-kernel-v1 OBJECT --plan` prints them.

**Step certificate**

- states, edges, conditions, criteria terms and literals, effects per edge;
- the maximum number of port exchanges in one attempt;
- the maximum work units of one step, as a closed-form function of the table;
- the closed set of effect identities the machine can ever request;
- the invoke closure: machines, depth, and the union of child effects.

**Question plan**

- for each edge, in authored order, the exact ordered list of exchange descriptors the machine can put to a Maybe port (precondition, conditions, DNF literals, invoke, postcondition), plus the chooser candidate sets that are statically possible.

Both are identity-bound by digest in the result lineage. A certificate or plan that disagrees with the table refuses admission. The certificate's maxima are exactly the bounds of the L16 USE resources (states, edges, exchanges, work units, effects per step), so saturation is always measured against a pre-known number.

## Bounds (proposed)

4095 states and edges; 64 conditions; criteria of at most 8 terms of 8 literals; at most 8 effects per edge; invoke depth at most 8 and at most 64 machines in a closure; one transcript of at most the maximum exchanges the certificate names.

## One kernel

Oracle L10 forbids a duplicated kernel. `machine-kernel-v1`, Actor Profile v1, and `rust-machine-v1` currently implement overlapping step semantics. The machine kernel's `attempt` is now the single core, equal to the v1 reference on every machine both admit (see `self-hosting-migration.md`); under v2 it remains the single core and is only extended; the Actor Profile transcript (Evaluate, SettleInvocation, Choose) is an adapter that turns an ordered, descriptor-bound transcript into the kernel's Boolean inputs and back into a result. v1 remains the reference for the cases it covers: the v2 kernel must agree with it exactly on every v1-admitted machine and transcript, and v1's refusals remain refusals. No second step function is admitted.

## Oracle alignment

- **L09/L14.** Invoke and Engrave of this profile become Implemented only through the Oracle's capability statement, after review; until then the profile is design-only. Self-hosting remains Deferred and is defined as the controller model: the engraved lifecycle FSM decides, the host tools supply Boolean facts.
- **L10.** Total, bounded, deterministic, complete input, exact first refusal, no repair, one kernel.
- **L11.** Maybe investigates and proposes (answers, chooses among eligible candidates) but never chooses a Boolean decode; Mu authorizes but cannot change bytes, bounds, or capability facts, so the certificate is authoritative. Finite obligations survive each phase: the question plan carries every obligation digest from Scry through Weave to Invoke and Engrave.
- **L15.** Guards, gates, conditions, effects, and invoke are semantic: enforced or refused, never ignored. A native image that cannot be faithful refuses.
- **L16.** Every attempt settles at one FSM terminal state with RED per edge and USE per bounded resource against the certificate; telemetry never decides an outcome.

## Equivalence law

For every machine and every complete transcript, Invoke, each Engrave target, and the machine kernel return the same result bytes, and the observed work never exceeds the certificate. Qualification is exhaustive over condition vectors and answers for small machines and bounded-random for large ones, compared with an independent reference implementation of this document.

## Non-goals

No evaluation of truth, no performing effects, no waiting or retry or persistence, no ambient reads, no recursion, no computation that could be a Maybe judgment. Total, bounded, decidable functions over typed input may later be offered as a separately admitted profile; until then any condition that could be a judgment stays an `Evaluate` port.

## Decisions for the human (Mu)

1. Whether the question plan and certificate are part of the Oracle's capability statement or stay per-object.
2. Whether `relations` may later be admitted with a pre-known reach bound, or remain outside the Boolean rail.
3. Nothing about the rung: a derived rung that differs from an authored rung refuses at Weave. Oracle L10 and L15 forbid repair, normalization, and approximation, so the authored rung never silently wins.
