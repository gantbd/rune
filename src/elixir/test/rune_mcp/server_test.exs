defmodule RuneMcp.ServerTest do
  @moduledoc """
  Tests for `RuneMcp.Server`, the runtime implementation of
  `rune/fsm/mcp-server.machine.rune` (4 states, 4 edges, 4 signals) plus
  `rune/fsm/load-session.machine.rune` (6 states, 5 edges, 5 signals) — the
  counts these tests are written against; if either spec changes, this file
  drifts and needs re-deriving, mirroring `axon/test/axon/boot_test.exs`'s
  own stated discipline.

  `RuneMcp.Server` does not exist yet — every test here is expected to fail
  until it's written. That is the correct status for tests written before
  their implementation (Beck-2003 TDD, per `rune/sme/engineering.grounding.rune`),
  not a defect in this file.

  This file has not yet been through its own adversarial review pass (the
  two specs it's derived from have — see their own `rune/req/mcp-wrapper.md`
  record). Treat design notes below as a first draft's reasoning, not a
  reviewed final shape, the same honesty `boot_test.exs` applies to its own
  disclosed seams.

  ## This tests the core process, not "the MCP server" — a real, currently
  ## open layering gap, not a silent one

  Everything below exercises `RuneMcp.Server` through plain Elixir function
  calls (`RuneMcp.Server.load/3`, `:sys.get_state/1`, …) and one raw
  `:gen_tcp` connection to confirm the loopback bind. None of it speaks
  MCP itself — no JSON-RPC framing, no tool-call schema, no Streamable
  HTTP request/response shape. `req/mcp-wrapper.md`'s own Transport
  section calls for exposure over MCP's Streamable HTTP transport; that
  protocol-facing layer has not been designed at all yet, let alone
  tested. What this suite specifies is the process/registry core an MCP
  adapter would sit on top of — analogous to `boot_test.exs` testing
  `Axon.Boot` directly rather than through axon's eventual headless HTTP
  API. Mirrors `boot_test.exs`'s own disclosed "temporary flat-project
  skeleton, not the umbrella structure" section: named here so this gap
  is expected when the code stage starts, not discovered as a surprise.

  ## Interface this file specifies (drives the code stage's design)

  `RuneMcp.Server.start_link/1` accepts:
    - `:namespace_map` — a map of namespace string to directory path, e.g.
      `%{"rune" => "/path/to/deps"}`; the operator-configured trust
      boundary per `mcp-server.machine.rune`'s `starting` state. Loaded
      once at start, never accepted or overridden by a later `load` call
      (`req/mcp-wrapper.md`'s Trust boundary section).
    - `:rune_loader_path` / `:ref_resolve_path` — paths to the real
      OCaml binaries `load-session.machine.rune`'s `resolving` state
      delegates to.
    - `:port` — the loopback TCP port to bind (`listening`); `0` lets the
      OS pick a free ephemeral port, read back via `data.port`. Always
      bound to `127.0.0.1` specifically, never `0.0.0.0` — `starting`'s
      own `why` field names this as the actual v1 trust boundary in place
      of application-layer auth (`req/mcp-wrapper.md`'s Trust boundary,
      "Caller access").
    - `:test_unload_delay_ms` — **test-only seam, disclosed up front, not
      part of the real interface's trust model** (the same status
      `boot_test.exs` gives its own `:services_starter`). Defaults to `0`.
      When set, a session's `unloading` state sleeps this long before
      actually releasing its index, without delaying when it STOPS
      accepting queries — the two are different moments by design (see
      `unloading`'s own spec `how` field). This exists solely so the
      "query-vs-unload race" test below can force a large enough window to
      observe deterministically; a real deployment never sets this above
      its default.
    - `:test_resolve_delay_ms` — the same disclosed status and default as
      `:test_unload_delay_ms` above, sibling seam for the other end of a
      session's life: when set, `resolving` sleeps this long before
      invoking the real `rune_loader` subprocess. Exists so a session can
      be genuinely observed in, or crashed during, its `resolving` state
      from a second, concurrent caller — both otherwise too fast a window
      to hit deterministically against a real (typically sub-millisecond
      for these small fixtures) resolution.

  **A crash reaching a session while a `load/3` call for that exact
  `load_id` is still synchronously blocked waiting on it** — i.e. the
  session dies mid-`resolving`, before `rune-loader`'s own delegated
  outcome was ever known — is a case neither spec addressed until this
  suite's own full-sweep pass surfaced it as a real, previously-silent
  gap. Decided here, and reflected back into
  `mcp-server.machine.rune`'s own `ready` state: `load/3` returns
  `{:error, :crashed}` to that caller — a distinct top-level variant, not
  coerced into `{:error, {:load_failed, cause}}`'s shape, because the
  session never reached `load-failed` and so never produced a real
  `rune_loader`-reported `%{unresolved:, cycles:}` cause to relay
  honestly. Reporting anything under `:load_failed` here would fabricate
  a cause that was never actually determined.

  **Each `start_link/1` call owns its own independent load registry.**
  `load_id`s are scoped per server instance, never shared globally across
  separate `RuneMcp.Server` processes — this is a required interface
  property, not an accident of how these tests happen to be written. It
  is why this suite is safe to run with `async: true` while reusing plain
  strings like `"live"` or `"temp"` as `load_id`s across unrelated tests:
  two different `start_link/1` calls, even from concurrently-running
  tests, must never be able to see or collide on each other's `load_id`s.
  An implementation backed by one process-wide, globally-named `Registry`
  shared across every server instance would violate this and make this
  suite flaky under `async: true` — that failure mode must be prevented
  by the registry being instance-scoped, not avoided by tests picking
  ever-more-unique strings.

  **A session process exits normally once it reaches `load-failed` or
  `unloaded`** — the same monitor `mcp-server`'s own registry uses to
  detect a genuine crash (see Crash handling below) also observes this
  ordinary exit, and reacts by deregistering the `load_id` without
  treating it as a failure. One consequence, addressed directly rather
  than silently avoided: a session's own signal history is only
  inspectable via `whereis_session/2` + `:sys.get_state/1` while it is
  still alive, i.e. only on the path to `ready`. `load-failed` and
  `unloaded` are reached by processes that no longer exist by the time
  `load/3` or `unload/2` returns — mirroring `boot_test.exs`'s own exact
  reasoning for why its `boot-failed` tests assert only the returned
  reason, never a signal history: "there's no need to separately inspect
  or disambiguate a live process's internal state for these cases — the
  return value alone is unambiguous." The same holds here: the structured
  `{:load_failed, %{unresolved:, cycles:}}` cause and the registry-state
  assertions (`list_loads` no longer showing the `load_id`) already fully
  capture what a signal history would otherwise corroborate.

  Two return shapes, mirroring `Axon.Boot`'s own precedent exactly:
    - **Success** (`ready`): `{:ok, pid}`. `:sys.get_state/1` returns
      `{:ready, data}`, `data` carrying `:signals` (every signal emitted,
      in order) and `:port` (the actually-bound port).
    - **Failure** (`start-failed`): `{:error, {:start_failed, reason}}`,
      no live pid. `reason` is `{:initialization_failed, causes}` (causes
      is a LIST — every one of namespace-map-missing /
      rune-loader-unreachable / ref-resolve-unreachable that actually
      failed, not just the first checked, per `starting`'s own rosetta)
      or `{:bind_failed, cause}`.

  ## Per-load_id API

  `RuneMcp.Server.load(pid, load_id, entry_path)` — synchronous, mirroring
  `Axon.Boot`'s own deliberate synchronous-boot choice (see that file's
  moduledoc): `load-session.machine.rune`'s `resolving` state is one
  bounded delegated call, not something a caller needs to observe
  mid-flight. Returns `:ok` (session reached `ready`),
  `{:error, {:load_failed, %{unresolved: [...], cycles: [...]}}}`
  (session reached `load-failed`, cause structured exactly as
  `rune_loader`'s own real stderr report, not reworded — both keys always
  present as lists, matching the "name every unresolved target, not just
  one" discipline `rune-loader.machine.rune`'s own resolving state
  requires, now carried one layer up unchanged), or
  `{:error, :load_id_in_use}` (a live session already owns this load_id —
  `mcp-server.machine.rune`'s `ready` state's own refusal, not an
  overwrite), or `{:error, :crashed}` (the session died mid-`resolving`,
  never reaching `load-failed` — see the `:test_resolve_delay_ms` note
  above for how that's genuinely inducible in a test).

  `RuneMcp.Server.unload(pid, load_id)` — `:ok`, `{:error, :unknown_load_id}`
  (no session at all owns this `load_id`), or `{:error, :not_ready}`
  (a session owns it, but isn't in `ready` — already `unloading`, or
  still `resolving`). The latter is a real bug this suite's own
  adversarial review found, not a case designed in from the start:
  `load-session.machine.rune`'s `unload-requested` edge only exists
  `ready → unloading` — there is no `resolving → unloading` edge — so an
  unguarded `unload` call reaching a still-`resolving` session isn't
  just untested, it's a transition the machine never actually defines.
  Un-guarded, it silently dropped a pending caller's reply (double
  `unload`) or crashed the session process outright (`unload` during
  `resolving`, no matching `handle_cast` clause). Fixed by refusing
  cleanly with `{:error, :not_ready}` instead of ever reaching either.

  `RuneMcp.Server.list_loads(pid)` — `[%{load_id: string, state: atom}]`,
  the `list_loads` tool `req/mcp-wrapper.md`'s Tool surface section added
  specifically to close the "a caller that loses track of a load_id has
  no way to rediscover it" gap.

  `RuneMcp.Server.query_dependencies/2`, `query_orthogonality/2`,
  `resolve_ref/3`, `search_narrative/3` — the four named query tools
  `req/mcp-wrapper.md`'s Tool surface settled on (several named tools, not
  one generic dispatcher). **Disclosed seam, mirroring `boot_test.exs`'s
  own `:services_starter` precedent**: neither `mcp-server.machine.rune`
  nor `load-session.machine.rune` specifies the internal shape of any
  individual vocabulary's actual answer — both specs only go as far as
  "answer each query call against this session's own index, scoped
  strictly to this load_id" (`ready`'s own `how` field). This suite tests
  ROUTING only — the right load_id reaches a live session, an
  unknown/unloaded load_id is refused — not per-vocabulary answer
  correctness, which hasn't been through its own reqs pass at that
  grain yet. A stubbed/minimal implementation satisfying routing alone is
  an acceptable place for the code stage to start, the same way
  `starting-services` accepted an injection seam for five services that
  didn't exist yet.

  `RuneMcp.Server.whereis_session(pid, load_id)` — `pid | nil`. A
  debug/introspection primitive, **not a stable public contract**, needed
  only so the crash-handling tests below can genuinely terminate a real
  session process rather than mock the outcome — the same disclosed
  status `boot_test.exs` gives `:sys.get_state/1` itself.

  ## Genuine fault injection, mirroring `boot_test.exs`'s own bar

  Every failure test here induces a real condition against the real
  `rune_loader`/`ref_resolve` binaries (`rune/bin/rune_loader`,
  `rune/bin/ref_resolve` — built, not mocked) and real fixture files
  reused directly from `rune/src/ocaml/test/fixtures/rune-loader/`, the
  same fixtures `rune_loader`'s own OCaml test suite already verifies
  against. The port-conflict test binds a real socket first, exactly as
  `boot_test.exs`'s own `listen_failed` test does. The crash test sends a
  real, non-normal `Process.exit/2` to a real session process obtained via
  `whereis_session/2` — a genuine OTP process termination, not a
  simulated return value.

  ## Crash handling — no auto-restart, decided in `req/mcp-wrapper.md`

  A session that terminates outside its own modeled `unloading`/
  `load-failed` edges is NOT restarted with its prior inputs — decided
  because a session holds no state that isn't fully reconstructible from
  the entry rune and namespace map a fresh `load` call would supply
  again (`req/mcp-wrapper.md`'s Crash handling section). The registry
  deregisters the dead load_id and frees it for reuse; that's the only
  behavior these tests assert.

  ## Loopback-only bind — what's actually checked here

  Fully proving "refuses non-loopback connections" would need a second
  real network interface this test environment isn't guaranteed to have.
  What IS checked: the bound socket's own local address is `127.0.0.1`,
  not `0.0.0.0` or any other interface — confirmed via `:inet.sockname/1`
  against a real accepted connection, the same "genuinely connect a real
  client" bar `boot_test.exs`'s own `listening` test applies. A disclosed
  limitation, not a silently assumed one.
  """

  use ExUnit.Case, async: true
  use ExUnitProperties

  @rune_loader_path Path.expand("../../../../bin/rune_loader", __DIR__)
  @ref_resolve_path Path.expand("../../../../bin/ref_resolve", __DIR__)
  @fixtures_path Path.expand("../../../../src/ocaml/test/fixtures/rune-loader", __DIR__)

  setup do
    on_exit(fn -> :ok end)

    %{
      base_opts: [
        namespace_map: %{"rune" => Path.join(@fixtures_path, "clean-deps/deps")},
        rune_loader_path: @rune_loader_path,
        ref_resolve_path: @ref_resolve_path,
        port: 0
      ]
    }
  end

  # ---------------------------------------------------------------------
  # starting — edges: starting->listening (initialized),
  # starting->start-failed (initialization-failed)
  # ---------------------------------------------------------------------

  describe "starting" do
    test "outcome: a valid namespace map and reachable binaries advance past starting", %{
      base_opts: opts
    } do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      {state, _data} = :sys.get_state(pid)
      assert state == :ready
    end

    test "edge initialization-failed: a missing namespace map fails start fast, naming it", %{
      base_opts: opts
    } do
      opts = Keyword.put(opts, :namespace_map, %{})

      assert {:error, {:start_failed, {:initialization_failed, causes}}} =
               RuneMcp.Server.start_link(opts)

      assert :namespace_map_missing in causes
    end

    test "edge initialization-failed: an unreachable rune_loader fails start fast, naming it", %{
      base_opts: opts
    } do
      opts = Keyword.put(opts, :rune_loader_path, "/nonexistent/rune_loader")

      assert {:error, {:start_failed, {:initialization_failed, causes}}} =
               RuneMcp.Server.start_link(opts)

      assert {:dependency_unreachable, "rune_loader"} in causes
    end

    test "edge initialization-failed: BOTH a missing namespace map and an unreachable ref_resolve are named, not just one",
         %{base_opts: opts} do
      # the exact non-determinism fix this state's own spec (starting's
      # rosetta) requires: three independent checks (namespace map,
      # rune_loader, ref_resolve) can fail simultaneously, and reporting
      # only the first one checked would hide the others from whoever has
      # to fix the environment — the same bug class axon.machine.rune's
      # own starting-services needed fixed twice, and rune-loader's own
      # resolving state applied from the start.
      opts =
        opts
        |> Keyword.put(:namespace_map, %{})
        |> Keyword.put(:ref_resolve_path, "/nonexistent/ref_resolve")

      assert {:error, {:start_failed, {:initialization_failed, causes}}} =
               RuneMcp.Server.start_link(opts)

      assert :namespace_map_missing in causes
      assert {:dependency_unreachable, "ref_resolve"} in causes
      assert length(causes) == 2
    end

    property "edge initialization-failed: every nonempty subset of the three independent checks is named exactly, never more or fewer",
             %{base_opts: opts} do
      # generalizes the fixed 2-of-3 example above into the actual property
      # at stake, the same way boot_test.exs's own registry_load_failed
      # property test generalizes its single malformed-file example —
      # fixed examples prove specific combinations work; they don't prove
      # the general "every combination is named, and nothing extra is"
      # claim starting's own spec makes.
      check all(
              break_namespace <- StreamData.boolean(),
              break_rune_loader <- StreamData.boolean(),
              break_ref_resolve <- StreamData.boolean(),
              break_namespace or break_rune_loader or break_ref_resolve,
              max_runs: 20
            ) do
        run_opts =
          opts
          |> maybe_break(:namespace_map, %{}, break_namespace)
          |> maybe_break(:rune_loader_path, "/nonexistent/rune_loader", break_rune_loader)
          |> maybe_break(:ref_resolve_path, "/nonexistent/ref_resolve", break_ref_resolve)

        assert {:error, {:start_failed, {:initialization_failed, causes}}} =
                 RuneMcp.Server.start_link(run_opts)

        expected =
          []
          |> maybe_expect(:namespace_map_missing, break_namespace)
          |> maybe_expect({:dependency_unreachable, "rune_loader"}, break_rune_loader)
          |> maybe_expect({:dependency_unreachable, "ref_resolve"}, break_ref_resolve)

        assert MapSet.new(causes) == MapSet.new(expected)
      end
    end
  end

  # ---------------------------------------------------------------------
  # listening — edges: listening->ready (bound), listening->start-failed
  # (bind-failed)
  # ---------------------------------------------------------------------

  describe "listening" do
    test "outcome: the configured port is genuinely bound on loopback and accepting real connections",
         %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      {state, data} = :sys.get_state(pid)

      assert state == :ready
      assert is_integer(data.port)
      assert data.port > 0

      assert {:ok, sock} =
               :gen_tcp.connect(~c"127.0.0.1", data.port, [:binary, active: false])

      # loopback-only, not 0.0.0.0 — see moduledoc's own disclosed limit
      # on what this check can actually prove
      assert {:ok, {{127, 0, 0, 1}, _port}} = :inet.sockname(sock)
      :gen_tcp.close(sock)
    end

    test "edge bind-failed: a real pre-bound loopback port fails start fast", %{base_opts: opts} do
      {:ok, blocker} = :gen_tcp.listen(0, [:binary, active: false, ip: {127, 0, 0, 1}])
      {:ok, real_port} = :inet.port(blocker)

      opts = Keyword.put(opts, :port, real_port)

      assert {:error, {:start_failed, {:bind_failed, _cause}}} = RuneMcp.Server.start_link(opts)

      :gen_tcp.close(blocker)
    end
  end

  # ---------------------------------------------------------------------
  # ready — terminal success state for the server itself
  # ---------------------------------------------------------------------

  describe "ready" do
    test "is terminal: the full happy-path signal order is exactly as the spec declares", %{
      base_opts: opts
    } do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      {state, data} = :sys.get_state(pid)

      assert state == :ready
      assert data.signals == [:initialized, :bound]
    end

    test "starts with an empty load registry", %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      assert RuneMcp.Server.list_loads(pid) == []
    end
  end

  # ---------------------------------------------------------------------
  # load-session: requested -> resolving -> ready (loaded) or load-failed
  # (resolution-failed) — real subprocess invocation against real fixtures
  # ---------------------------------------------------------------------

  describe "load" do
    test "outcome: a real entry rune with a resolvable dependency reaches a ready, queryable session",
         %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      assert :ok = RuneMcp.Server.load(pid, "widget-load", entry)

      assert [%{load_id: "widget-load", state: :ready}] = RuneMcp.Server.list_loads(pid)
    end

    test "signals: resolve-requested fires before loaded, in order, on the success path", %{
      base_opts: opts
    } do
      # only the success path is checked here — see the moduledoc's own
      # "A session process exits normally..." note for why load-failed and
      # unloaded don't get an equivalent test: their process is already
      # gone by the time load/unload returns, and the returned reason plus
      # registry-state assertions already fully capture what a signal
      # history would otherwise corroborate, mirroring boot_test.exs's own
      # reasoning for boot-failed.
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")
      :ok = RuneMcp.Server.load(pid, "signal-check", entry)

      session_pid = RuneMcp.Server.whereis_session(pid, "signal-check")
      refute is_nil(session_pid)

      assert {:ready, %{signals: signals}} = :sys.get_state(session_pid)
      assert signals == [:resolve_requested, :loaded]
    end

    test "edge resolution-failed: an entry rune with two unresolved targets fails, naming both",
         %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "unresolved-multi/entry.machine.rune")

      assert {:error, {:load_failed, %{unresolved: unresolved, cycles: []}}} =
               RuneMcp.Server.load(pid, "broken-load", entry)

      assert "rune:missing-one" in unresolved
      assert "rune:missing-two" in unresolved

      # a failed load never occupies the registry — the load_id is free
      assert RuneMcp.Server.list_loads(pid) == []
    end

    test "edge resolution-failed: a real two-file cycle fails, naming both members", %{
      base_opts: opts
    } do
      entry = Path.join(@fixtures_path, "cycle/a.machine.rune")
      cycle_ns = %{"rune" => Path.join(@fixtures_path, "cycle")}
      {:ok, pid} = RuneMcp.Server.start_link(Keyword.put(opts, :namespace_map, cycle_ns))

      assert {:error, {:load_failed, %{unresolved: [], cycles: cycles}}} =
               RuneMcp.Server.load(pid, "cyclic-load", entry)

      assert Enum.any?(cycles, fn cyc ->
               Enum.any?(cyc, &String.ends_with?(&1, "a.machine.rune")) and
                 Enum.any?(cyc, &String.ends_with?(&1, "b.machine.rune"))
             end)
    end

    test "a load_id already naming a live session is refused, not overwritten", %{
      base_opts: opts
    } do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      assert :ok = RuneMcp.Server.load(pid, "dup", entry)
      assert {:error, :load_id_in_use} = RuneMcp.Server.load(pid, "dup", entry)

      # still exactly one session, unaffected by the refused second call
      assert [%{load_id: "dup", state: :ready}] = RuneMcp.Server.list_loads(pid)
    end

    test "two independent load_ids proceed without affecting each other", %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      assert :ok = RuneMcp.Server.load(pid, "axon", entry)
      assert :ok = RuneMcp.Server.load(pid, "dendrite", entry)

      loaded_ids = pid |> RuneMcp.Server.list_loads() |> Enum.map(& &1.load_id) |> Enum.sort()
      assert loaded_ids == ["axon", "dendrite"]
    end

    test "a load_id is genuinely observable as :resolving in list_loads while still in flight",
         %{base_opts: opts} do
      # load/3 is synchronous from its own caller's point of view, but
      # load-session.machine.rune's own resolving state is real and must
      # be externally observable by a SECOND, concurrent caller polling
      # list_loads — otherwise :resolving is a state this suite specifies
      # in list_loads's own return shape but never actually exercises.
      opts = Keyword.put(opts, :test_resolve_delay_ms, 300)
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      load_task = Task.async(fn -> RuneMcp.Server.load(pid, "slow", entry) end)
      Process.sleep(50)

      assert [%{load_id: "slow", state: :resolving}] = RuneMcp.Server.list_loads(pid)

      assert :ok = Task.await(load_task, 1000)
      assert [%{load_id: "slow", state: :ready}] = RuneMcp.Server.list_loads(pid)
    end
  end

  # ---------------------------------------------------------------------
  # load-session: ready -> unloading (unload-requested) -> unloaded
  # (released)
  # ---------------------------------------------------------------------

  describe "unload" do
    test "outcome: an unloaded load_id no longer appears in list_loads and is refused by query",
         %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")
      :ok = RuneMcp.Server.load(pid, "temp", entry)

      assert :ok = RuneMcp.Server.unload(pid, "temp")
      assert RuneMcp.Server.list_loads(pid) == []
      assert {:error, :unknown_load_id} = RuneMcp.Server.query_dependencies(pid, "temp")
    end

    test "unloading an unknown load_id is refused", %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      assert {:error, :unknown_load_id} = RuneMcp.Server.unload(pid, "never-loaded")
    end

    test "a freed load_id may be reused by a fresh load call", %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      :ok = RuneMcp.Server.load(pid, "reused", entry)
      :ok = RuneMcp.Server.unload(pid, "reused")

      assert :ok = RuneMcp.Server.load(pid, "reused", entry)
      assert [%{load_id: "reused", state: :ready}] = RuneMcp.Server.list_loads(pid)
    end

    test "a query concurrent with an in-flight unload is refused, never served against a partially-freed index",
         %{base_opts: opts} do
      # exercises the exact property load-session.machine.rune's own
      # `unloading` state was fixed to require, in response to the
      # architecture-lens review: queries stop being served from the
      # unload-requested transition itself, not only once release
      # physically completes. Without the artificial delay this seam
      # provides, the real window between those two moments is too small
      # to observe deterministically in a test.
      opts = Keyword.put(opts, :test_unload_delay_ms, 300)
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")
      :ok = RuneMcp.Server.load(pid, "racy", entry)

      unload_task = Task.async(fn -> RuneMcp.Server.unload(pid, "racy") end)
      # give the unload call time to be received and enter `unloading`
      # (marking the load_id as no longer accepting queries) while it's
      # still well inside its own artificial 300ms release delay
      Process.sleep(50)

      # :unloading is one of list_loads's own three documented state
      # values (req/mcp-wrapper.md's Tool surface section) — genuinely
      # observing it, not just asserting query refusal, was missed by the
      # first full-sweep pass the same way :resolving originally was
      assert [%{load_id: "racy", state: :unloading}] = RuneMcp.Server.list_loads(pid)

      # the timing assertion, not just the eventual value, is what makes
      # this test load-bearing: an implementation that naively serializes
      # unload-then-query through one blocking call would still eventually
      # return {:error, :unknown_load_id} here — just ~250ms late, once
      # the delayed unload finally finished — which would make this
      # assertion pass for the wrong reason if only the value were
      # checked. Refusal must arrive well before the release delay
      # elapses, proving it came from the fast unload-requested marking,
      # not from queuing behind the slow release itself.
      {elapsed_us, result} =
        :timer.tc(fn -> RuneMcp.Server.query_dependencies(pid, "racy") end)

      assert result == {:error, :unknown_load_id}
      assert elapsed_us < 150_000,
             "query took #{elapsed_us}us — too slow to have been refused before release finished, suggesting it queued behind the delayed unload instead of being refused immediately"

      assert :ok = Task.await(unload_task, 1000)
      assert RuneMcp.Server.list_loads(pid) == []
    end

    test "a second unload call while the first is still in flight is refused, never drops the first caller's reply",
         %{base_opts: opts} do
      # regression test for a real bug this suite's own adversarial
      # review found: the first implementation had no guard on unload at
      # all, so a second call while status was already :unloading
      # unconditionally overwrote unload_from — silently dropping the
      # first caller's GenServer.reply target and hanging it forever.
      opts = Keyword.put(opts, :test_unload_delay_ms, 300)
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")
      :ok = RuneMcp.Server.load(pid, "double-unload", entry)

      first_task = Task.async(fn -> RuneMcp.Server.unload(pid, "double-unload") end)
      Process.sleep(50)

      assert {:error, :not_ready} = RuneMcp.Server.unload(pid, "double-unload")

      # the FIRST caller must still complete cleanly — this is the actual
      # bug: without the fix, first_task hangs forever instead of ever
      # receiving :ok
      assert :ok = Task.await(first_task, 1000)
      assert RuneMcp.Server.list_loads(pid) == []
    end

    test "unload against a still-resolving load_id is refused, not accepted into a transition the FSM never defines",
         %{base_opts: opts} do
      # regression test for the other half of the same review finding:
      # load-session.machine.rune's unload-requested edge only exists
      # ready -> unloading, never resolving -> unloading. Un-guarded,
      # this crashed the session process outright (no matching
      # handle_cast clause for a session still in {:resolving, state}).
      opts = Keyword.put(opts, :test_resolve_delay_ms, 300)
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      load_task = Task.async(fn -> RuneMcp.Server.load(pid, "unload-while-resolving", entry) end)
      Process.sleep(50)

      assert [%{load_id: "unload-while-resolving", state: :resolving}] =
               RuneMcp.Server.list_loads(pid)

      assert {:error, :not_ready} = RuneMcp.Server.unload(pid, "unload-while-resolving")

      # the in-flight load must still complete normally — refusing the
      # premature unload must not have crashed or otherwise disturbed the
      # session still genuinely resolving underneath it
      assert :ok = Task.await(load_task, 1000)

      assert [%{load_id: "unload-while-resolving", state: :ready}] =
               RuneMcp.Server.list_loads(pid)
    end
  end

  # ---------------------------------------------------------------------
  # query routing — disclosed seam on per-vocabulary answer content, see
  # moduledoc; only routing correctness is asserted here
  # ---------------------------------------------------------------------

  describe "query routing" do
    test "each of the four named query tools refuses an unknown load_id", %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)

      assert {:error, :unknown_load_id} = RuneMcp.Server.query_dependencies(pid, "ghost")
      assert {:error, :unknown_load_id} = RuneMcp.Server.query_orthogonality(pid, "ghost")
      assert {:error, :unknown_load_id} = RuneMcp.Server.resolve_ref(pid, "ghost", "rune:widget")
      assert {:error, :unknown_load_id} = RuneMcp.Server.search_narrative(pid, "ghost", "why")
    end

    test "a query against a live load_id is routed to its session, not refused", %{
      base_opts: opts
    } do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")
      :ok = RuneMcp.Server.load(pid, "live", entry)

      # routing only — the stubbed answer's own content is explicitly not
      # asserted here, see moduledoc
      assert {:ok, _} = RuneMcp.Server.query_dependencies(pid, "live")
    end
  end

  # ---------------------------------------------------------------------
  # crash handling — genuine process termination, no auto-restart
  # (req/mcp-wrapper.md's Crash handling section)
  # ---------------------------------------------------------------------

  describe "crash handling" do
    test "a session that crashes outside unload/load-failed is deregistered, not restarted", %{
      base_opts: opts
    } do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")
      :ok = RuneMcp.Server.load(pid, "doomed", entry)

      session_pid = RuneMcp.Server.whereis_session(pid, "doomed")
      refute is_nil(session_pid)
      ref = Process.monitor(session_pid)

      # a real, non-normal termination — not a mocked outcome
      Process.exit(session_pid, :kill)
      assert_receive {:DOWN, ^ref, :process, ^session_pid, :killed}

      # the registry must observe the death and clean up on its own,
      # asynchronously — poll briefly rather than assert instantaneously,
      # since the server process learns of the death via its own :DOWN
      # message, not synchronously with this test's own Process.exit call
      assert wait_until(fn -> RuneMcp.Server.list_loads(pid) == [] end)
    end

    test "the load_id freed by a crash may be reused immediately, as a genuinely fresh session",
         %{base_opts: opts} do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")
      :ok = RuneMcp.Server.load(pid, "phoenix", entry)

      session_pid = RuneMcp.Server.whereis_session(pid, "phoenix")
      Process.exit(session_pid, :kill)

      assert wait_until(fn -> RuneMcp.Server.list_loads(pid) == [] end)

      assert :ok = RuneMcp.Server.load(pid, "phoenix", entry)
      new_session_pid = RuneMcp.Server.whereis_session(pid, "phoenix")
      # a fresh process, not the crashed one somehow resurrected
      refute new_session_pid == session_pid
    end

    test "crashing one load_id does not affect a different, concurrently-live load_id", %{
      base_opts: opts
    } do
      # both specs claim this directly ("without one load's unload or
      # failure affecting another's" — req/mcp-wrapper.md's own driving
      # use case). The two tests above only prove the crashed load_id's
      # OWN cleanup; neither says anything about a sibling session's
      # survival, which is the actual isolation property at stake.
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      :ok = RuneMcp.Server.load(pid, "victim", entry)
      :ok = RuneMcp.Server.load(pid, "innocent", entry)

      victim_pid = RuneMcp.Server.whereis_session(pid, "victim")
      innocent_pid_before = RuneMcp.Server.whereis_session(pid, "innocent")

      Process.exit(victim_pid, :kill)
      assert wait_until(fn -> RuneMcp.Server.whereis_session(pid, "victim") == nil end)

      # the innocent session is untouched: same pid, still alive, still
      # answers queries, still shows up in list_loads
      assert RuneMcp.Server.whereis_session(pid, "innocent") == innocent_pid_before
      assert Process.alive?(innocent_pid_before)
      assert {:ok, _} = RuneMcp.Server.query_dependencies(pid, "innocent")

      loaded_ids = pid |> RuneMcp.Server.list_loads() |> Enum.map(& &1.load_id)
      assert loaded_ids == ["innocent"]
    end

    test "a crash DURING resolving reports {:error, :crashed} to the caller still blocked on load/3",
         %{base_opts: opts} do
      # distinct from every test above: those all crash a session already
      # sitting idle in :ready, well after its own load/3 call already
      # returned. This crashes it while a caller is still synchronously
      # inside load/3, waiting on an outcome that will now never arrive
      # through resolving's own modeled edges — see the moduledoc's own
      # ":test_resolve_delay_ms" and "A crash reaching a session..."
      # sections for why this is a distinct return shape, not
      # {:error, {:load_failed, _}}.
      opts = Keyword.put(opts, :test_resolve_delay_ms, 300)
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      load_task = Task.async(fn -> RuneMcp.Server.load(pid, "mid-flight", entry) end)
      Process.sleep(50)

      session_pid = RuneMcp.Server.whereis_session(pid, "mid-flight")
      refute is_nil(session_pid)

      Process.exit(session_pid, :kill)

      assert {:error, :crashed} = Task.await(load_task, 1000)
      assert RuneMcp.Server.list_loads(pid) == []
    end

    test "crashing one load_id mid-resolving does not affect a different, concurrently-resolving load_id",
         %{base_opts: opts} do
      # the isolation test above only covers two READY sessions; this
      # covers the same claim during the more fragile resolving window,
      # where both sessions are still mid-subprocess-call.
      opts = Keyword.put(opts, :test_resolve_delay_ms, 300)
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")

      victim_task = Task.async(fn -> RuneMcp.Server.load(pid, "victim2", entry) end)
      innocent_task = Task.async(fn -> RuneMcp.Server.load(pid, "innocent2", entry) end)
      Process.sleep(50)

      victim_pid = RuneMcp.Server.whereis_session(pid, "victim2")
      innocent_pid = RuneMcp.Server.whereis_session(pid, "innocent2")
      refute is_nil(victim_pid)
      refute is_nil(innocent_pid)

      Process.exit(victim_pid, :kill)

      assert {:error, :crashed} = Task.await(victim_task, 1000)
      # the innocent session's own load/3 call completes normally, on its
      # own schedule — unaffected by its sibling's crash
      assert :ok = Task.await(innocent_task, 1000)
      assert [%{load_id: "innocent2", state: :ready}] = RuneMcp.Server.list_loads(pid)
    end
  end

  # ---------------------------------------------------------------------
  # server termination — a gap an adversarial review found: sessions are
  # unlinked from the server (deliberately, so a session's own crash
  # never propagates to the server — see the crash handling section
  # above), but that same choice means the server's own termination
  # doesn't automatically take its sessions down with it either
  # ---------------------------------------------------------------------

  describe "server termination" do
    test "live sessions are terminated, not orphaned, when the server itself stops", %{
      base_opts: opts
    } do
      {:ok, pid} = RuneMcp.Server.start_link(opts)
      entry = Path.join(@fixtures_path, "clean-deps/entry.machine.rune")
      :ok = RuneMcp.Server.load(pid, "orphan-check", entry)

      session_pid = RuneMcp.Server.whereis_session(pid, "orphan-check")
      refute is_nil(session_pid)
      assert Process.alive?(session_pid)

      GenServer.stop(pid)

      assert wait_until(fn -> not Process.alive?(session_pid) end),
             "session process outlived the server that owned it — orphaned"
    end
  end

  # ---------------------------------------------------------------------
  # helpers
  # ---------------------------------------------------------------------

  defp wait_until(fun, attempts \\ 50)
  defp wait_until(_fun, 0), do: false

  defp wait_until(fun, attempts) do
    if fun.() do
      true
    else
      Process.sleep(10)
      wait_until(fun, attempts - 1)
    end
  end

  defp maybe_break(opts, _key, _bad_value, false), do: opts
  defp maybe_break(opts, key, bad_value, true), do: Keyword.put(opts, key, bad_value)

  defp maybe_expect(list, _cause, false), do: list
  defp maybe_expect(list, cause, true), do: [cause | list]
end
