# MCP Wrapper — Requirements

Status: DRAFT, first pass. Follows the same reqs → specs → machines → tests
→ code discipline `axon/req/REQUIREMENTS.md` established — this document is
the requirements stage only; nothing here is a spec yet.

## Context

`rune_loader` (task #4, complete) resolves an entry rune's `(ref …)` targets
transitively and builds a queryable index in one shot, then exits. It has
no persistent state and no query interface beyond its own stdout dump.
The design discussion that led here (see the session's own record)
concluded: MCP should be the *transport* exposing a query layer over a
loaded rune set, giving persistent load/query/unload semantics "for free"
rather than reinventing them on stateless CLI subprocesses — but the query
layer itself, as a distinct, independently-testable thing, doesn't exist
yet. This document's job is to settle what that query layer plus its MCP
exposure actually need to do, before any spec or code gets written.

## Blocking dependency

**This wrapper is blocked from shipping.** Query vocabulary scope
(below) settled on all four vocabularies as one atomic surface, with
narrative/semantic search requiring citations to become structured data
first (not done — see `## Open Questions` history, prior session). The
explicit decision, when offered "ship three vocabularies now, add
narrative search later" vs. "hold for the full four": **hold**. No spec
or code for this wrapper starts until citation-structuring lands
elsewhere. Task #5 stays pending on that external prerequisite; it is
not actionable work right now.

## Component Requirements

### Query vocabulary — scope

All four vocabularies are in scope, as one surface shipped together,
not incrementally:
- dependency graph (what a loaded entry's closure resolves to, transitively)
- orthogonality checks (via `lattice_check`'s concern-lattice logic)
- structural lookup (namespace-qualified `(ref …)` target → resolved file,
  the `ref_resolve` query already implemented as a CLI tool)
- full-text / semantic search over narrative-tier content

The fourth item is the blocker: narrative-tier search needs citations
structured as data rather than free text, and that work isn't done. See
`## Blocking dependency` above — this isn't "ship without it," it's a
hold on the whole wrapper.

### State model — concurrency

Multiple concurrent named loads, not a single implicit "current" context.
Driving use case, stated directly by the user: this is being built to
work across axon, dendrite, and engram roughly simultaneously — an agent
(or a human driving several agents) needs more than one project's rune
set loaded and queryable at once, addressed by name, without one load's
unload or failure affecting another's.

Each query tool call takes an explicit, required `load_id` parameter —
no implicit "current" or "most recently loaded" default. Matches the
fail-closed trust-boundary decision already made: no hidden state an
agent has to track or get wrong.

`dendrite` inspected directly (previously an open question). Findings:
- Rust project (own toolchain, like `pies` — unrelated to this wrapper's
  own Elixir choice, which is about the wrapper process, not the target
  project's implementation language).
- Exactly one `.rune` file: `fsm/machine.dendrite.machine.rune` (70
  lines, `(machine dendrite …)`). Zero `(ref …)` clauses — dendrite
  doesn't yet exercise cross-project referencing itself, so it validates
  the "load a third named project" case but not yet a "resolve a ref
  that crosses into dendrite" case.
- Confirms a real, live example of the drift this query layer exists to
  catch: `dendrite/README.md` and `arch/sketch/0001-…md` cite
  `runes/sme/ensemble.sme.rune` (plural project name, stale `.sme.rune`
  dialect suffix). The actual current file is
  `rune/sme/ensemble.grounding.rune`. This is a genuine dangling
  reference sitting in the corpus today, not a hypothetical — worth a
  follow-up fix in dendrite's own docs, tracked separately from this
  requirements doc.

### Tool surface

Several distinct named tools, one per vocabulary — not one generic tool
with a vocabulary-selector parameter. E.g. `query_dependencies`,
`query_orthogonality`, `resolve_ref`, `search_narrative` (the last
blocked, see above). Self-documenting to an agent via each tool's own
MCP schema/description; no string parameter for an agent to get wrong.

### Transport — HTTP, not stdio

Exposed over MCP's Streamable HTTP transport, not stdio. Follows
directly from the state-model decision: stdio ties one server process
to one client's process lifetime, which fights "multiple concurrent
named loads" surviving independently of any single caller. An
Elixir/OTP process supervised under a `Registry` and reached over HTTP
matches the actual shape — long-lived, addressable by multiple clients,
loads outlive any one request.

### Hosting / language — Elixir (BEAM)

Decided: Elixir, not OCaml or Rust (the two languages `rune/`'s toolchain
uses today).

Reasoning: "multiple concurrent named loads" is an OTP-shaped problem —
one supervised process per load-id under a `Registry`, load/unload as
process start/terminate, no hand-rolled state machine needed for the
concurrency itself. Elixir has multiple real, currently-maintained MCP
SDKs to build on (an SDK implementing MCP protocol version 2024-11-05,
and Anubis MCP — formerly Hermes MCP — offering full client+server
implementations). OCaml's only MCP option is a single unofficial
community repo built on Jane Street's *experimental* effects library —
not a foundation to build a persistent server on.

Tradeoff accepted: this introduces BEAM as a second toolchain language
into `rune/` (currently pure OCaml + Rust). Scope is deliberately kept
thin to limit that cost — the wrapper shells out to `rune_loader` and
`ref_resolve` as subprocesses, the same composition pattern `smith`
already uses to invoke `scry`. This is a new process supervisor around
the existing CLI tools, not a reimplementation of their resolution logic
in Elixir.

### Trust boundary

Configured namespace map only — the wrapper resolves `(ref NS:name)`
targets solely through namespace→directory bindings it was explicitly
configured with (the same `--namespace NS=DIR` mechanism `ref_resolve`
and `rune_loader` already take as CLI args). An unconfigured namespace
is refused, not searched for or guessed at. Fail-closed by construction,
not by an added check.

## Open Questions

- What does citation-structuring (the prerequisite for narrative/semantic
  search) actually involve, and who/what is doing it? Not scoped in this
  session at all — it was identified as a dependency, not investigated
  as its own piece of work. This is now the single gating item for task
  #5 and deserves its own requirements pass rather than staying an
  offhand reference.
- Dendrite's single `.rune` file has no `(ref …)` clauses yet — when (if
  ever) dendrite starts referencing `rune/sme/*` or other cross-project
  runes, does it need to happen before this wrapper's structural-lookup
  vocabulary can be considered validated against all three named target
  projects, or is axon's existing ref usage sufficient coverage?
- The dangling `runes/sme/ensemble.sme.rune` reference found in
  dendrite's docs during this pass — worth fixing directly (not blocked
  on anything), separate small task, not yet queued.
