# Folding — Requirements

Status: **Grammar, tooling, and real content all implemented and green.**
`scry.ml` has a real `fold` dialect (`validate_fold`) and a real
`(context …)` clause on `machine`/`state`/`gate`/`signal` nodes;
`rune/bin/fold_check` resolves real context tags against a real fold
rune's rule table; `rune/sme/triggers.fold.rune` is real, grounded
content — 55 rules, each added from a real driving case. `rune/sme/folding.grounding.
rune`'s own prose-only mechanism (real, citation-grounded: Moggi's
monads, Meijer-Fokkinga-Paterson-1991's catamorphisms) now has a real
implementation to match. Dendrite's `query_fold` wraps the same table;
see "Path to v1" and "Implementation record" below for the full
verification account.

## Context

Found via `dendrite/req/REQUIREMENTS.md`'s own "Open Questions" section
(commit `5f78294`): "A trigger system for when an agent automatically
consults which SME rune doesn't exist anywhere in this workspace yet...
flagged directly by the user as likely the single biggest remaining piece
of work in this whole direction." Every consult until now has been
reactive — a human notices a cue and asks, or an agent recognizes one on
its own; nothing makes "always check rigor before stating a design
decision as settled," and domain-shaped cues such as data handling or external
calls
happen on its own.

Investigated directly before drafting this, not assumed: nothing
implementing or even stubbing this exists anywhere across `rune/`,
`axon/`, or `dendrite/` — no head-type, no rule table, no fsm, no
abandoned commit. `scry.ml`'s `recognized_suffixes` is a closed list —
`machine`, `realm`, `world`, `config`, `workspace`, `forge`, `grounding`,
`lattice` — no `fold`/`trigger`/`policy` type exists, stubbed or
otherwise. The one real, adjacent artifact: `rune/sme/folding.grounding.
rune` itself, whose own rosetta already specifies the mechanism's shape
(quoted in full, not paraphrased, since every word here is load-bearing):

- **intent**: "Folding — compose SME processes onto FSM transitions"
- **what**: "folding-domain expertise: loading a base FSM with its
  default ensemble, then folding in domain SMEs whenever a stage's
  declared context matches a fold rule — security when data handling is
  present, network when external calls are present, and so on"
- **where**: "FSM stage definitions and the rules that fold SMEs onto
  them — the fold's own rule table, not the internal content of any one
  folded-in SME"
- **how**: "compose the fold as a monadic bind over the FSM's stages,
  applying each context-match rule as a catamorphism step; verify
  consistency by re-running the fold and checking the resulting SME set
  is stable under model checking; use scry to compile the resulting FSM
  and confirm structural closedness"
- **outcomes**: "given an FSM stage and its context, a reviewer can name
  the specific rule (e.g. 'data handling → fold in security') that
  triggered each SME added to that stage, and re-running the fold on the
  same FSM+context produces the same SME set"

**A real scope gap between what's written and what's needed, surfaced and
settled directly with the user, not assumed either way**: folding's own
stated scope is FSM stages — states someone already authored, with
declared context tags. Dendrite's own Open Question is broader: an
agent's free-form, moment-to-moment task activity ("stating a design
decision") has no FSM, no authored stage, nothing to
attach a context tag to ahead of time. Settled: **one mechanism covers
both** — "folding needs to exist for FSMs as well as through normal
dialogues and prompts" (the user's own words). Not two overlapping
systems; the fold rule table is the one artifact, consumed two ways (see
Component Requirements below).

## Component Requirements

### Context — two consumers, one rule table

The fold rule table (context-tag → role-set, the artifact folding's own
`where` field names) is authored once. Two genuinely different things
consume it:

1. **FSM-stage folding** (folding's own originally-stated scope): a
   `.machine.rune` file's own states carry declared context tags,
   authored ahead of time; a tool (mirroring `lattice_check`) walks the
   FSM, applies the rule table per stage, and produces (or verifies) the
   resulting SME set — checkable, reproducible, per folding's own
   `outcomes` field.
2. **Dialogue/prompt folding** (the generalization just settled): an
   agent mid-conversation has no FSM and no authored stage — it has
   whatever it's currently doing. Context tags here are supplied
   *ad hoc*, at query time, by the consuming agent itself — "I am about
   to state a design decision as settled" — not read from any file.

### Settled — first round, direct with the user

- **One shared context-tag vocabulary**, not two namespaces. Same rule
  table regardless of whether a tag came from an authored FSM stage or
  an agent's own ad-hoc query — nothing about a tag needs to know its
  own source. Folding's own structural examples ("data handling",
  "external calls") and dialogue-supplied decision cues ("stating a design
  decision as settled") are all tags in the same table. Activity control such
  as TDD sequencing belongs in an FSM rather than an SME fold rule; the former
  `tdd-request` rule was retired when that boundary was made explicit.
- **Lives in `rune/`, general-purpose** — not an axon-curated instance.
  Matches the user's own "through normal dialogues and prompts" framing,
  which isn't scoped to axon at all; any consumer (axon, dendrite's own
  users, a free-form agent) reads the same table. Unlike
  `axon-concerns.lattice.rune`, which deliberately curates a *subset* of
  `rune/sme/`'s roster for axon's own specific ensemble use — this table
  has no equivalent reason to be narrowed per-project.
- **"What makes an agent actually check this at the right moment" is
  out of scope here.** This document specifies the rule table's own
  grammar and the tooling to query it — agent-agnostic data, queryable
  by any client. Getting any specific agent (Claude Code or otherwise)
  to actually invoke that tooling at the right moment in its own work is
  each consuming client's own standing-behavior problem, the same
  boundary this document already draws around what folding governs
  (the rule table, the fold mechanism) versus what it doesn't (any one
  folded-in SME's own substantive content, per folding's own `extent`
  field).
- **Language and runtime routes remain layered.** `elixir-code` resolves both
  `elixir-engineering` and `beam-otp` because real Elixir execution inherits
  both language and runtime hazards. `beam-otp-code` remains the narrower
  runtime-only route for Erlang, Gleam-on-BEAM, or a generic OTP boundary.
  Rust, JavaScript, OCaml, and Bash each have one language-level route. This
  does not create one route per library or framework: those are activated
  references unless a real recurring domain boundary earns a separate role.

### Settled by direct scry.ml inspection — grammar shape

Investigated directly before designing, not assumed from `lattice`'s own
shape (`/Users/brian/Workspace/github.com/gantbd/rune/src/ocaml/scry.ml`,
2061 lines):

- **Dispatch is genuinely isolated** — the same real, bounded blast
  radius citation-structuring.md found for its own grammar change. A new
  dialect touches exactly four points: one entry in `recognized_suffixes`
  (line 329, the filename-suffix gate per ADR-0280 — a separate list
  from dispatch itself, not the same mechanism); one new
  `validate_fold` function; one new `| "fold" -> ...` arm in the head
  `match` (~line 2044); one update to the `other ->` fallback error
  message's dialect-name list (line 2057, a plain string, not derived
  from `recognized_suffixes` — easy to miss, confirmed by reading the
  real code rather than assumed consistent).
- **`(member A B)` is not the right template — `concern`'s own shape
  is.** `validate_lattice`'s real implementation (lines 1836–1912)
  enforces `(member A B)` as *exactly two atoms* via direct pattern
  match (`Sexp.List [ Sexp.Atom "member"; Sexp.Atom a; Sexp.Atom b ]`),
  because a facet groups orthogonality *pairs* — that pairing has no
  equivalent here. A fold rule maps *one* context tag to a *set* of
  roles, which is structurally `(concern A B C ...)`'s own shape:
  `validate_grounding`'s real check (lines 1778–1810) is `atoms xs` — a
  flat, variable-length list of bare atoms, no pairing, non-empty
  required. **Settled**: `(rule CONTEXT-TAG role-1 role-2 ...)`, roles as
  a flat atom list directly under `rule`, not wrapped in per-role
  `(member ROLE)` sub-clauses.
- **No cross-rule uniqueness constraint, unlike lattice's cross-facet
  one — a real, considered difference, not an oversight.** Lattice
  enforces a concern pair belongs to *exactly one* facet, because facets
  partition concerns by design. Nothing here should stop the same role
  from folding in under multiple different tags (`rigor` firing for both
  "stating a design decision" and "reviewing an ensemble's
  convergence") — those are genuinely different, independently valid
  triggers for the same role, and forcing one-tag-per-role would be a
  wrong invariant, not a safety net. What *is* checked, mirroring
  lattice's own "facet declared more than once" catch: no duplicate
  `CONTEXT-TAG` within one file — two `(rule tdd-request ...)` clauses
  in the same fold rune is ambiguous, not a legitimate additive case.

Full grammar, settled: `(fold NAME (rosetta …) (rule CONTEXT-TAG
role-1 role-2 …)+)` — at least one `rule`, each `rule` at least one
role atom, no duplicate `CONTEXT-TAG` across rules in one file.

### Settled by direct scry.ml inspection — `(context …)` on states

`machine`/`state`/`gate`/`signal` share exactly one clause allowlist (no
separate per-kind list), enforced by one `reject_unknown_clauses` call
in `parse_node` (scry.ml:1101–1117): `rosetta`, `permits`, `ref`,
`initial`, `state`, `machine`, `gate`, `signal`, `edge`, `relation`,
`condition`, `criteria`, `ensemble`, `epistemic-tier`. No existing
precedent for a state carrying its own flat atom-tag clause — but
`grounding`'s `(concern A B …)` (scry.ml:1792–1800: optional, `atoms
xs`-validated, non-empty when present) is the exact template. **Settled**:
add `"context"` to that one shared allowlist, validate with the same
`find_clause` + `atoms` pattern `concern` already uses — small and
isolated, automatically legal on `state`/`gate`/`signal`/`machine` alike
since it's a flat clause, not a motion-bearing one `has_compound_clause`
would reject.

**One real decision this raises that `concern` never had to make**:
unlike `grounding` (validate-only, never projected to an `(actor …)` IR
sexp at all — citation-structuring.md's own "zero blast radius on
smith/ir.rs" record), `machine` runes *are* lowered via
`node_to_actor_sexp` for `smith` codegen. **Settled**: `context` is
scry-validated metadata only, not lowered into the actor IR — it
describes which SMEs should review a stage, not anything about the
stage's own runtime behavior, so it has no business affecting generated
code. Zero blast radius on `node_to_actor_sexp`/`ir.rs`/any codegen
target, the same property citation-structuring.md's own grammar change
had, for the same underlying reason (a tooling-facing annotation, not a
behavioral one).

### Settled — `fold_check`, one tool for both consumers

`lattice_check LATTICE.rune ROLE ROLE [ROLE …] [--roles-dir DIR]`'s own
CLI shape is the template: `fold_check FOLD.rune TAG [TAG …]` — prints
which roles fold in for the given tag(s). Deliberately source-agnostic:
the tool's only job is "given a fold rune and tags, resolve roles," the
same pure-lookup scope `lattice_check` itself keeps. It doesn't care
whether tags came from an FSM's own `(context …)` states or were
supplied ad hoc by a dialogue agent — matching the "one shared
vocabulary, one rule table" decision already settled above. FSM-stage
extraction (walking a `.machine.rune`'s own states, reading each one's
`(context …)`, calling `fold_check` per state, aggregating) is a
genuinely separate, thin orchestration concern layered on top of this
core tool, not part of it — buildable later without redesigning
anything here, once the core mechanism exists. The dialogue/ad-hoc case
— the one actually named as the driving need ("through normal dialogues
and prompts") — is what a new dendrite query tool wraps directly,
mirroring `query_orthogonality`'s own precedent for wrapping
`lattice_check`.

### Settled — teach the canonical vocabulary without closing it

A real Dendrite consumer exposed a discoverability failure after this first
surface shipped: plausible role-derived tags such as `sre-decision` and
`distributed-systems-decision` correctly produced an unmatched result, while
the applicable authored routes were `reliability-decision` and
`external-calls`. The open-world rule above remains correct — an unmatched
tag is still a normal context for which nothing additional folds in — but a
consumer must not have to inspect this source file to learn the vocabulary.

`fold_check FOLD.rune --list-rules [--role ROLE] [--roles-dir DIR]` therefore
projects the fold's canonical rules in source order. With no `--role`, it
prints every `TAG: role, ...` mapping; with one exact role filter, it prints
only rules whose role set contains that role. An unknown or currently
unrouted role returns an empty list successfully. Every emitted rule still
validates that its named grounding files exist. This is introspection over the
authored rule table, not a closed tag registry: ordinary unmatched queries
retain their existing successful meaning, and no aliases or approximate
matches are introduced.

Rune owns this projection because Rune owns fold syntax, rule ordering, and
role membership. Consumers may teach or filter the returned vocabulary, but
must not reparse `.fold.rune` source or invent synonymous tags independently.

### Settled — consistency verification

Folding's own `how` field ("verify consistency by re-running the fold
and checking the resulting SME set is stable under model checking") is
cited theory, not yet an implementable check. Since `fold_check` is a
pure function (tags → role-set, no hidden state, no randomness),
"stable under re-running" is trivially true for any correct
implementation and not worth a dedicated check. **The real, meaningful
verification** — mirroring `lattice_check`'s own `role_not_found`
check exactly — is confirming every role atom named in a `(rule …)`
clause actually resolves to a real `.grounding.rune` file under a
configured namespace, the same trust-boundary discipline `resolve_ref`/
`lattice_check` already apply. A fold rule silently naming a
typo'd/nonexistent role would otherwise fail only when someone actually
tries to consult it — caught here instead, at validation time.

## Path to v1

Mirroring citation-structuring.md's own TDD-red-first discipline:

1. ~~`scry.ml` grammar: `validate_fold` (new dialect) + `context` clause
   on `parse_node`.~~ **Done.** See "Implementation record" below.
2. ~~`rune/bin/fold_check`, mirroring `lattice_check`'s own real
   structure and error-shape discipline.~~ **Done.** `src/ocaml/
   fold_check.ml`, wired into `src/ocaml/dune` + `Makefile`'s
   `OCAML_BINS`. 9 real-invocation tests
   (`src/ocaml/test/run_fold_check_tests.sh`, against a scry-verified
   fold rune and isolated role stubs, not the live corpus): a matched
   tag resolves its real roles (single and multi-role cases), two tags
   union into one summary, an unmatched tag is confirmed *not* an
   error, a role a matched rule names but that doesn't resolve to a
   real file is confirmed a real, named error; canonical source-order
   listing, exact reverse-role filtering, exclusion, and successful empty
   reverse lookup cover vocabulary discovery. `dune runtest` green, no
   regressions.
3. **Checked, still missing — flagged, not fixed, matching this
   session's own established discipline for exactly this situation.**
   `rune/sme/folding.grounding.rune` itself has no `(concern …)` tag —
   confirmed directly (`grep concern` on the file: no hits). Same
   unregistered-role pattern `gap-analysis`/`security`/`engineering`/
   `sre` already hit this session. Not fixed here: adding a role to
   axon's curated orthogonality taxonomy needs its own real driving
   case and explicit sign-off (the precedent `gap-analysis`'s own
   addition set, and `engineering`/`sre` were deliberately left
   unregistered rather than added the same way again without one) —
   this document's own scope is the fold mechanism, not axon's taxonomy
   membership.
4. ~~A dendrite query tool wrapping `fold_check`.~~ **Done.** `query_fold`
   — see dendrite's own `req/REQUIREMENTS.md` Query vocabulary section
   for the full record, including a real bug found live (`RuneMcp.
   Watcher`'s dialect-suffix stripping not knowing about `fold`).
5. ~~Author the real fold rule table content.~~ **Done.** `rune/sme/
   triggers.fold.rune` — initially 8 rules and now 31, each traced to a real source in its
   own rosetta `how` field: `folding.grounding.rune`'s own two literal
   examples (one corrected on the way in — its own prose names a
   "network" role that, checked directly, doesn't actually exist;
   `distributed-systems` used instead), `dendrite/req/REQUIREMENTS.md`'s
   own two literal examples, and concrete situations this actual
   session hit (an OTP/architecture decision made without consulting
   `architecture`/`engineering` — a real, disclosed gap; the Phase 3
   audit's own `rigor`+`auditor` ensemble-convergence check; a
   tech-stack decision; a coverage claim). Verified against the real
   corpus via `fold_check`, not just scry-parsed.

## Implementation record

- **Tests** (TDD red → green): `src/ocaml/test/run_fold_grammar_tests.sh`
  + `src/ocaml/test/fixtures/fold-grammar/` — 8 cases (multi-rule
  accept, minimal single-rule accept, no-rules reject, empty-rule
  reject, duplicate-tag reject, unknown-clause reject, valid `(context
  …)` accept, empty `(context …)` reject). Confirmed genuinely red
  before the grammar change — the two `fold`-dialect accept fixtures
  rejected by the ADR-0280 filename-suffix gate (`fold` not yet a
  recognized suffix), the two `fold`-dialect reject-fixture tests
  failing their own needle check (rejected for the wrong reason — the
  suffix gate, not the semantic one), the `context`-clause accept
  fixture rejected as an unknown clause — not a crash or a coincidental
  pass. Green after, 8/8.
- **Grammar**: `validate_fold` in `scry.ml`, wired into
  `recognized_suffixes`, the head-dispatch `match`, and the
  `unrecognized rune head` fallback message (four isolated touch
  points, confirmed by direct inspection before writing any code — see
  Component Requirements above). `(context …)` added to `parse_node`'s
  one shared clause allowlist (machine/state/gate/signal alike),
  validated the same `atoms`-based, non-empty-when-present way
  `validate_grounding`'s own `(concern …)` already is — deliberately
  not lowered into `node_to_actor_sexp`'s actor IR, zero blast radius
  on any `smith` codegen target, confirmed by inspection, not assumed.
- **Corpus regression check**: every real `.rune` file across
  `rune/sme/`, `rune/fsm/`, `axon/sme/`, `axon/spec/`, `dendrite/fsm/`,
  and `engram/.engram/smes/` (92 files) re-checked against the rebuilt
  `scry` — 86/92 pass clean; the remaining 6 are the exact same,
  already-disclosed `engram/smes` `rune_loader`-vs-`smith` dialect
  mismatch (`dendrite/req/REQUIREMENTS.md`'s own Known Gaps —
  "`describe` fails on 100% of the `engram/smes` root — 6 of 6"),
  unrelated to this change and unchanged by it — zero regressions.
- **Full `dune runtest` suite**: green, exit 0, no regressions in any
  other suite (citation-grammar, ADR-0280 suffix gate, rune-loader,
  the three provers).
- **`fold_check`**: `src/ocaml/fold_check.ml`, mirroring `lattice_check.
  ml`'s own real structure (`die`/`read_file`/`parse_file` helpers,
  `--roles-dir` argument parsing) directly rather than reinventing the
  shape. Deliberately source-agnostic about where tags come from
  (rune/req/folding.md's own "one tool for both consumers" decision) —
  an unmatched tag is confirmed *not* an error (the tag vocabulary is
  open by design), while a role a matched rule actually names failing
  to resolve to a real file *is* one, mirroring `resolve_role`'s own
  fail-closed shape. Smoke-tested by hand against the real fixtures
  first (matched tags, an unmatched tag, an unresolvable role) before
  the formal suite, per this project's own "verify before trusting"
  habit; 9 real-invocation tests
  (`src/ocaml/test/run_fold_check_tests.sh`) against a scry-verified
  fold rune and isolated role stubs — not the live corpus, so this
  suite doesn't break if that corpus changes, the same reasoning
  dendrite's own `test/fixtures/lattice/` already documents.
- **Real content**: `rune/sme/triggers.fold.rune` — initially 47 rules, each
  traced to a real source (see Path to v1 item 5 below for the full
  account), verified against the real corpus with `fold_check` itself,
  not merely `scry`-parsed. One real, disclosed correction along the
  way: `folding.grounding.rune`'s own second literal example names a
  "network" role that did not exist at the time — checked directly, not
  assumed — initially used `distributed-systems`. A later real Axon driving
  case added dedicated network doctrine and now composes both roles.

## Open Questions

None currently open — items 2–5 above are the real remaining work, not
open design questions; this document's own decisions (grammar shape,
tag vocabulary, table location, tooling shape) are all settled as of
this pass.
