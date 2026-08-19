# Config — Requirements

Status: **Formalized, not newly built.** `scry.ml`'s `validate_config`
already implements the real, current scope of this dialect —
structural well-formedness only — and has for some time (ADR-0174).
What was missing, and what this pass adds, is a requirements record
and real test coverage: zero fixtures or tests for `validate_config`
existed anywhere in this repo before this pass, confirmed by direct
search, not assumed. No new grammar, no new validation behavior.

## Context

Found via the earlier batched backlog step (this session's own task
list): "config-as-rune, requirements pass + implementation." Before
writing anything, checked what already exists rather than assuming a
blank slate — `scry.ml` has had a real `config` dialect since ADR-0174
(`validate_config`, `recognized_suffixes` already includes `"config"`,
the head-dispatch `match` already has a `| "config" -> ...` arm). It
just has no requirements doc and no tests.

**Where `config` actually comes from, checked directly rather than
assumed**: ADR-0174 lives in `pies`, not here — "the rune is the
canonical IR; the ADE grounds through scry." `pies`'s own ADE (its
Phoenix LiveView UI, `RuneForm`) needed a real, canonical way to
represent its runtime config as a rune rather than a UI-local
hand-built tree with a one-way unparser (the "simulation" ADR-0174
explicitly rejects). `scry`'s `(config …)` dialect is the resulting
shared grammar. **This is exactly the rune-vs-consumer boundary this
workspace keeps drawing deliberately**: rune owns the grammar and the
validator; `pies` owns everything about what its ADE does with a
validated config rune (the `RuneForm` UI, the parse → render → edit →
re-validate → persist round-trip, the "rosetta enriches IVO"
aspiration). ADR-0174's own "Staged build" list names three items —
"a scry `(config …)` dialect (parse + validate + emit IR)" (done, and
this document's own scope), "the UI ↔ scry round-trip" and "the
rosetta → IVO enrichment" (both `pies`'s own ADE-side work, out of
scope here, same as `axon`'s taxonomy membership was kept out of
folding.md's own scope).

## Component Requirements

### Grammar — confirmed by direct reading, not re-derived

`validate_config` (`scry.ml:265`): a config rune is `(config
SECTION...)`. Each `SECTION` (and recursively, each child) is either a
value atom (a leaf's value) or an atom-headed sub-list — `(NAME
CHILD...)`. Checked structurally:

- the top-level form must be headed by the atom `config`
- every list anywhere in the tree must have an atom as its head — a
  list headed by another list is rejected ("a clause must be headed by
  an atom, not a list")
- an empty list is rejected ("empty list — every clause needs a head
  atom")
- no rosetta is required anywhere in a config rune — unlike
  `machine`/`grounding`/`lattice`/`fold`, `validate_config` never calls
  `rosetta_missing` or any narrative check. This is a real, deliberate
  difference: a config rune is data (the ADE's runtime settings), not
  an entity carrying its own expertise or judgment — nothing here
  needs a rosetta.

No instance name is required (unlike `workspace`/`forge`'s `(head NAME
…)` shape) — `(config …)` alone, mirroring `world`'s and `realm`'s own
no-name-required shape.

### What's explicitly out of scope for this document

- **Typed / per-key invariant checks.** `validate_config`'s own
  comment names this directly: "Typed and per-key invariant checks are
  staged." No driving case for them exists inside `rune` itself yet —
  no consumer has asked scry to reject e.g. a wrong-typed value for a
  known key, because no config schema is registered anywhere in this
  repo. Adding speculative typed-check machinery ahead of a real
  schema would be exactly the "build ahead of a driving case" mistake
  this workspace has repeatedly corrected against this session. Left
  staged, honestly, not implemented here.
- **The ADE's UI round-trip** (`RuneForm` parse → render → edit →
  re-validate → persist), **and the rosetta → IVO enrichment**
  (ADR-0174's own "(aspirational... staged)" item). Both are `pies`'s
  own ADE-side scope, not rune's — `pies` already tracks them in its
  own ADR/ley system; duplicating that tracking here would blur the
  same rune-vs-consumer boundary `axon`'s taxonomy membership and
  folding's own dialogue-triggering question were both kept on the
  correct side of.
- **A real `.config.rune` example file living anywhere in this
  workspace.** No consumer (dendrite, axon, engram) has an actual
  runtime config expressed this way yet — the fixtures added below are
  synthetic test-only content, not a claim that some real tool's
  config was migrated.

## Path to v1

1. ~~Requirements record for the existing `config` dialect.~~ **Done.**
   This document.
2. ~~Real test coverage for `validate_config`, mirroring
   `run_fold_grammar_tests.sh`'s own accept/reject-with-needle
   discipline.~~ **Done.** See Implementation record below.

## Implementation record

- **Coverage gap confirmed before writing anything**: `grep -rn
  "validate_config\|\.config\.rune" src/ocaml/test/` returned nothing
  — no fixture, no suite, anywhere. Since `validate_config` already
  exists and already works, this isn't a red-first TDD cycle the way
  `folding.md`'s grammar work was (there's no new behavior to drive
  red) — it's backfilling real coverage for existing, previously
  untested behavior. Recorded honestly as such, not framed as a TDD
  red-then-green cycle that didn't actually happen.
- **Tests**: `src/ocaml/test/run_config_grammar_tests.sh` +
  `src/ocaml/test/fixtures/config-grammar/` — 6 cases (minimal
  single-section accept, nested multi-section accept, wrong top-level
  head reject, empty-list-clause reject, list-headed-clause reject,
  bare non-list atom-as-section-value accept, since a leaf value atom
  is explicitly legal per `validate_config`'s own `Sexp.Atom _ -> ()`
  arm). Wired into `src/ocaml/test/dune` via a new `(rule (alias
  runtest) ...)` stanza, mirroring the fold-grammar stanza's own shape
  exactly. `dune runtest`: green, no regressions in any other suite.

## Open Questions

None currently open. Typed/per-key invariant checks, the ADE round-trip,
and the rosetta→IVO enrichment are named above as deliberately
out-of-scope-for-now, not unresolved questions this document owes an
answer to — each earns its own pass when a real driving case (a real
config schema; real ADE UI work) shows up, per this workspace's own
standing discipline.
