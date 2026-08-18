# MCP Wrapper — Requirements

Status: Requirements settled; spec in progress
(`rune/fsm/mcp-server.machine.rune` + `rune/fsm/load-session.machine.rune`,
both compile clean and have been through one adversarial review round —
rigor/architecture/security lenses, fixes applied). Follows the same reqs
→ specs → machines → tests → code discipline `axon/req/REQUIREMENTS.md`
established.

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

## Blocking dependency — resolved

Query vocabulary scope (below) settled on all four vocabularies as one
atomic surface, with narrative/semantic search requiring citations to
become structured data first. That prerequisite is now implemented in
full — see `rune/req/citation-structuring.md`'s own "Implementation
record": `scry` enforces the new `(citation "KEY" (rationale "...")?)`
grammar, and all 59 real grounding runes across `rune/sme/` and
`axon/sme/` are migrated and re-verified. The hold is lifted; spec work
for this wrapper is unblocked and underway.

## Component Requirements

### Query vocabulary — scope

All four vocabularies are in scope, as one surface shipped together,
not incrementally:
- dependency graph (what a loaded entry's closure resolves to, transitively)
- orthogonality checks (via `lattice_check`'s concern-lattice logic)
- structural lookup (namespace-qualified `(ref …)` target → resolved file,
  the `ref_resolve` query already implemented as a CLI tool)
- full-text / semantic search over narrative-tier content

The fourth item needed citations structured as data rather than free
text before it could be implemented — see `## Blocking dependency`
above, now resolved.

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

Plus `list_loads`: returns every `load_id` currently in the registry
together with its own state (resolving/ready/unloading). Closes a real
gap the architecture-lens review found — a caller that loses track of a
`load_id` (crashed client, lost state) previously had no way to
rediscover or reclaim it. Cheap to add: the load registry this requires
already exists for routing purposes, this just exposes a read over it.

### Transport — HTTP, not stdio

Exposed over MCP's Streamable HTTP transport, not stdio. Follows
directly from the state-model decision: stdio ties one server process
to one client's process lifetime, which fights "multiple concurrent
named loads" surviving independently of any single caller. An
Elixir/OTP process supervised under a `Registry` and reached over HTTP
matches the actual shape — long-lived, addressable by multiple clients,
loads outlive any one request.

**Two distinct implementation phases, not one — surfaced only once the
test suite existed and had to say plainly what it did and didn't cover.**
Everything spec'd (`mcp-server.machine.rune`, `load-session.machine.rune`)
and tested (`rune/src/elixir/test/rune_mcp/server_test.exs`, 27
scenarios) so far is the **core process/registry layer** — a plain
Elixir API (`RuneMcp.Server.load/3`, `.query_dependencies/2`, …), driven
directly in tests via `:sys.get_state/1` and function calls, the same
way `axon/test/axon/boot_test.exs` drives `Axon.Boot` directly rather
than through axon's own eventual HTTP API. This transport requirement —
actual MCP protocol framing (JSON-RPC method names, tool-call schemas,
Streamable HTTP request/response shapes) — is a **separate, not-yet-
designed layer** that sits on top of the core process once it exists.
Nothing spec'd or tested to date exercises MCP protocol framing at all.
Tracked as its own task, not assumed to be included in "implement
`RuneMcp.Server`."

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

Two layers, kept distinct on purpose — one governs which *files* a load
can reach, the other governs which *clients* can reach this server at
all:

- **File access**: configured namespace map only — the wrapper resolves
  `(ref NS:name)` targets solely through namespace→directory bindings it
  was explicitly configured with (the same `--namespace NS=DIR`
  mechanism `ref_resolve` and `rune_loader` already take as CLI args).
  An unconfigured namespace is refused, not searched for or guessed at.
  Fail-closed by construction, not by an added check.
- **Caller access**: loopback-only bind (127.0.0.1), no application-layer
  credential, for v1. The real threat model today is a single operator's
  local workspace — every intended caller (an agent working axon,
  dendrite, or engram) already runs as a subprocess on the same trusted
  machine, so the OS's own process/network boundary is the actual
  security boundary. This is a deliberate scope decision, not an
  oversight: real per-caller auth is deferred, not designed away — the
  intended direction is SPIFFE/SPIRE workload identity (see Open
  Questions below), not a bespoke token scheme, once the driving case
  (a master axon supervising multiple per-directory axon instances)
  is actually being built. It must be designed for real before this server is
  ever bound beyond loopback.

### Crash handling

A `load-session` process that terminates unexpectedly (not through its
own `unloading`→`unloaded` or `resolving`→`load-failed` edges) is not
auto-restarted. `mcp-server`'s own registry detects the death,
deregisters the `load_id`, and frees it for reuse — the client must
issue a fresh `load` call. Decided over auto-restart-with-same-inputs
because a `load-session` holds no state that isn't fully reconstructible
from the entry rune and namespace map a fresh `load` call supplies again
— there's nothing unique to silently recover, so auto-restart would be
real complexity (a new restart strategy, a new failure mode if the
restart itself fails) spent on a benefit a client can already get by
calling a tool it already knows how to call. Matches OTP's own "let it
crash" idiom directly. See `rune/fsm/mcp-server.machine.rune`'s `ready`
state for where this is spec'd — crash detection/cleanup lives there,
not in `load-session.machine.rune`, because a crashed process cannot
transition itself anywhere; recognizing and reacting to the crash is
inherently the supervisor's own concern.

**A crash reaching a session while a `load` call for that exact
`load_id` is still outstanding** — the session dies mid-`resolving`,
before `rune_loader`'s own delegated outcome was ever known — is a
distinct case from the above, surfaced only once the test suite tried to
genuinely induce it (`rune/src/elixir/test/rune_mcp/server_test.exs`'s
`:test_resolve_delay_ms` seam) and found neither spec answered what the
blocked caller gets back. Decided: `{:error, :crashed}`, a top-level
variant distinct from `{:error, {:load_failed, cause}}` — the session
never reached `load-failed`, so it never produced a real
`rune_loader`-reported `%{unresolved:, cycles:}` cause, and reporting one
anyway would fabricate it. Reflected in `mcp-server.machine.rune`'s
`ready` state.

## Open Questions

- Per-caller authentication/authorization beyond the loopback-only bind
  — direction identified, full design still open. Precedent: SPIFFE/SPIRE
  (confirmed current — both CNCF *Graduated* since August 2022, actively
  maintained, real production adoption at GitHub, Netflix, Pinterest,
  Square, Uber; https://www.cncf.io/projects/spiffe/,
  https://www.cncf.io/projects/spire/), not a bespoke token scheme.
  Concrete driving case, not just an abstract "someday network-exposed"
  hedge: axon's own emerging topology of a master axon supervising
  multiple per-directory axon instances gives each sub-instance (and the
  master) a natural SPIFFE workload identity, attested via SPIRE rather
  than invented — the same shape this wrapper's own multiple-concurrent-
  named-loads design already assumes callers are distinguishable
  processes, not one trusted blob. Still open: how SPIRE Agent/Server
  gets deployed alongside a local-first, single-operator tool without
  reintroducing the operational weight loopback-only was chosen to avoid
  for v1 — full integration design deferred until the master-axon
  topology itself is being built, not before.
- Dendrite's single `.rune` file has no `(ref …)` clauses yet — when (if
  ever) dendrite starts referencing `rune/sme/*` or other cross-project
  runes, does it need to happen before this wrapper's structural-lookup
  vocabulary can be considered validated against all three named target
  projects? Resolved by reasoning, not left open: the resolution
  mechanism itself is validated once, generically, by
  `rune-loader`'s own test suite (collision/diamond/shared-alias
  fixtures) — which project first exercises it in production doesn't
  gate that mechanism's correctness. Dendrite not yet using refs is a
  fact about dendrite, not a gap in this wrapper's own validation.
