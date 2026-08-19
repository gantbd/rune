# Audit Cycle — Requirements

Status: **Done.** `rune/fsm/audit-cycle.machine.rune` — a new FSM, no
new grammar (uses the existing `machine` dialect throughout).

## Context

Found via the earlier batched backlog step (this session's own task
list): "audit-cycle governance rune, requirements pass +
implementation," scoped by the user as governing this session's own
review cadence — the Known Gaps / Open Questions review pattern this
session actually ran, repeatedly, across `dendrite/req/REQUIREMENTS.md`
and this session's other req docs (`rune/req/folding.md`,
`rune/req/config.md`): scan a doc's own disclosed gaps, investigate
each directly rather than assume, close what real evidence supports
closing (the `~~strikethrough~~` + `**Fixed**`/`**Done**` convention),
leave what isn't actually resolved disclosed rather than silently
dropped, and repeat.

**Checked for an existing match before writing anything, not
assumed absent**: `rune/sme/auditor.grounding.rune` already exists and
already names almost exactly this — its own `when` field: "whenever a
downstream artifact ... is checked against what its upstream layer
actually specifies, **or on a standing/periodic basis as a corpus
evolves**"; its own `how` field: "compare current content against that
target field by field; report the gap as target-state vs.
current-state ...; note whether a previously-found gap has since
closed (convergence) or widened (divergence)." This is the real
content this task needs to operationalize — not a new role, not new
grammar. What's actually missing: `auditor.grounding.rune` has no
FSM sibling giving its own periodic discipline a shape, the same gap
`sre.grounding.rune` had before `axon/fsm/monitor-and-respond.machine.
rune` gave it one. That pairing (a `.grounding.rune` role plus a
`.machine.rune` operationalizing its own standing discipline) is the
direct precedent this rune follows.

Also checked, and genuinely distinct, not redundant: `rune/fsm/sdca.
machine.rune` (Standardize-Do-Check-Act) and `rune/fsm/gap-analysis.
machine.rune` already exist. Both are real, but neither is this.
`sdca` is abstract process theory with no knowledge of what's actually
being checked or how a finding gets recorded; `gap-analysis` is
explicitly "one bounded gap-analysis pass," not a periodic,
re-entering cycle. Neither names the concrete
investigate-before-closing discipline, the disclose-don't-drop
outcome for what can't yet be closed, or the durable-record-update
step — all three real, load-bearing parts of the pattern this session
actually ran. Building a third, generic abstraction over
"investigate/close/disclose" would duplicate `sdca`'s own scope; this
rune instead grounds `auditor`'s own specific discipline the same
concrete way `gap-analysis` grounds a specific one-shot analysis
method, not a generic maintenance loop.

## Component Requirements

- **Periodic, re-entering** — mirrors `sdca`'s own restart shape (not
  `gap-analysis`'s one-bounded-pass shape), because `auditor`'s own
  `when` field explicitly names "standing/periodic," not one-time.
- **Investigate before closing** — a distinct, named state between
  finding a gap and deciding its disposition, matching this session's
  own repeatedly-applied discipline (e.g. the MCP-client-staleness
  investigation, the engram/smith grammar mismatch investigation) and
  `auditor`'s own "compare ... field by field" method, not a rubber
  stamp.
- **Two real dispositions, not one** — closing (real evidence
  supports it) and disclosing (investigated, not yet resolved, kept
  visible rather than dropped) are different outcomes with different
  meaning; collapsing them into one "handled" state would lose exactly
  the distinction `dendrite/req/REQUIREMENTS.md`'s own Known Gaps
  section depends on throughout this session (e.g. the `pies` roots
  entry, disclosed and explicitly kept, not force-closed).
- **The record is the artifact** — closing or disclosing a gap isn't
  complete until the durable doc itself is updated; per `auditor`'s
  own extent field ("does not itself fix drift ... it measures and
  reports the gap"), this FSM's own scope is the audit cycle itself,
  not fixing whatever the gap turns out to be — a real, disclosed
  finding might spawn separate follow-on work outside this cycle
  entirely, the same way this session's own "Migrate now" decision on
  the engram/smith mismatch was a separate decision from finding it.

## Path to v1

1. ~~Requirements record, including the check for an existing
   match.~~ **Done.** This document.
2. ~~`rune/fsm/audit-cycle.machine.rune`.~~ **Done.** See
   Implementation record below.

## Implementation record

- **Grammar**: none needed — the existing `machine` dialect covers
  this; no `scry.ml` change.
- **Citations**: reused `auditor.grounding.rune`'s own two citations
  directly (Wiener-1948, the cybernetics feedback/error-correction
  framing; EIA-649-B, the Configuration Verification and Audit
  practice) rather than sourcing new ones — this FSM operationalizes
  that role's own already-grounded discipline, the same way
  `monitor-and-respond.machine.rune`'s own `why` field cites
  `sre.grounding.rune` directly instead of re-deriving citations.
- **Verified**: `scry` accepts the file clean; a live `load`/`describe`
  round-trip through the running dendrite server against the real
  corpus succeeds.

## Open Questions

None currently open. What triggers a cycle to actually start (a
schedule, a manual invocation, another workflow's own completion) is
each consuming client's own standing-behavior problem — the same
boundary `folding.md` already drew around "what makes an agent
actually check this at the right moment."
