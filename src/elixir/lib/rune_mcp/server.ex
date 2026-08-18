defmodule RuneMcp.Server do
  @moduledoc """
  Runtime implementation of `rune/fsm/mcp-server.machine.rune`: the
  long-lived, loopback-bound process owning the load registry and
  routing load/query/unload/list_loads calls to `RuneMcp.LoadSession`
  instances, one per `load_id`.

  This is the core process/registry layer only — see
  `rune/src/elixir/test/rune_mcp/server_test.exs`'s own moduledoc for
  the disclosed boundary between this and the still-undesigned MCP/HTTP
  protocol transport layer (task #26).

  ## Known, deliberately deferred gaps (adversarial review, not silently missed)

  - **No real `Supervisor`/`DynamicSupervisor` tree.** Sessions are
    started unlinked (`RuneMcp.LoadSession.start/1`) and only
    `Process.monitor`'d — a deliberate choice, since auto-restart was
    explicitly rejected (`req/mcp-wrapper.md`'s Crash handling section)
    and a session crashing must never propagate back here. `terminate/2`
    now explicitly tears down every live session on the server's own
    termination, closing the concrete orphaning risk this review found —
    but this process still isn't part of a real supervision tree the way
    a production deployment eventually needs (e.g. this server itself
    being restarted by something above it). Tracked, not silently
    accepted as final.
  - **`state.sessions` is a hand-rolled map, not a real `Registry`.**
    `req/mcp-wrapper.md`'s Transport section names `Registry` as the
    intended mechanism. The map is not unsafe today — every lookup goes
    through this one GenServer's own serialized mailbox, so there is no
    genuine concurrent-registration race to protect against — but it
    duplicates what `Registry` gives for free and is a real, if currently
    harmless, divergence from the stated design.
  - **`System.cmd/3` in `RuneMcp.LoadSession.run_rune_loader/1` has no
    timeout.** A hung `rune_loader` binary hangs that session's
    `resolving` state forever, and any caller blocked in `load/3`
    (`:infinity` timeout) along with it — nothing currently recovers
    from this. Neither FSM spec addresses subprocess timeouts, so this
    isn't a spec violation, but it's a real unbounded-hang risk worth
    closing before this is relied on beyond local, trusted use.
  """

  use GenServer

  # ---------------------------------------------------------------------
  # public API
  # ---------------------------------------------------------------------

  def start_link(opts) do
    causes =
      []
      |> check_namespace_map(opts)
      |> check_dependency(opts, :rune_loader_path, "rune_loader")
      |> check_dependency(opts, :ref_resolve_path, "ref_resolve")

    case causes do
      [] -> start_after_bind(opts)
      _ -> {:error, {:start_failed, {:initialization_failed, causes}}}
    end
  end

  # binds BEFORE spawning the GenServer, in the caller's own process — not
  # inside init/1. GenServer.start_link links the caller to the new
  # process; if init/1 itself returned {:stop, reason} on a bind failure,
  # that reason propagates as a real linked EXIT signal and crashes the
  # caller (a genuine Elixir/OTP gotcha, not a hypothetical — this is
  # exactly what happened the first time this was tried, against the
  # real "port already bound" fault-injection test). Binding first makes
  # a failure just a return value, the same as the namespace-map/
  # dependency checks above; ownership of the successfully-bound socket
  # is handed to the new process only once it exists, via
  # controlling_process/2
  defp start_after_bind(opts) do
    port = Keyword.get(opts, :port, 0)

    case :gen_tcp.listen(port, [:binary, active: false, ip: {127, 0, 0, 1}, reuseaddr: true]) do
      {:ok, socket} ->
        {:ok, real_port} = :inet.port(socket)

        case GenServer.start_link(__MODULE__, {opts, socket, real_port}) do
          {:ok, pid} ->
            :ok = :gen_tcp.controlling_process(socket, pid)
            {:ok, pid}

          error ->
            :gen_tcp.close(socket)
            error
        end

      {:error, reason} ->
        {:error, {:start_failed, {:bind_failed, reason}}}
    end
  end

  def load(pid, load_id, entry_path),
    do: GenServer.call(pid, {:load, load_id, entry_path}, :infinity)

  def unload(pid, load_id), do: GenServer.call(pid, {:unload, load_id}, :infinity)

  def list_loads(pid), do: GenServer.call(pid, :list_loads)

  def whereis_session(pid, load_id), do: GenServer.call(pid, {:whereis_session, load_id})

  def query_dependencies(pid, load_id), do: GenServer.call(pid, {:query, load_id, :query_dependencies})

  def query_orthogonality(pid, load_id),
    do: GenServer.call(pid, {:query, load_id, :query_orthogonality})

  def resolve_ref(pid, load_id, target),
    do: GenServer.call(pid, {:query, load_id, {:resolve_ref, target}})

  def search_narrative(pid, load_id, query),
    do: GenServer.call(pid, {:query, load_id, {:search_narrative, query}})

  # ---------------------------------------------------------------------
  # start_link-time validation — runs BEFORE any process exists, so every
  # independent check runs and every failure is named, not just the first
  # (starting's own rosetta requirement)
  # ---------------------------------------------------------------------

  defp check_namespace_map(causes, opts) do
    namespace_map = Keyword.get(opts, :namespace_map, %{})
    if map_size(namespace_map) > 0, do: causes, else: [:namespace_map_missing | causes]
  end

  defp check_dependency(causes, opts, key, name) do
    path = Keyword.get(opts, key)
    if path && File.exists?(path), do: causes, else: [{:dependency_unreachable, name} | causes]
  end

  # ---------------------------------------------------------------------
  # GenServer callbacks
  # ---------------------------------------------------------------------

  @impl true
  def init({opts, socket, port}) do
    # the socket already exists and is already bound — see
    # start_after_bind/1 for why binding happens before this process is
    # even spawned. controlling_process/2 is called by start_link's own
    # caller right after this returns {:ok, pid}, so this process doesn't
    # yet fully own the socket for the instant between returning here and
    # that call landing — harmless, since nothing in this state touches
    # the socket beyond holding and eventually closing it (no accept loop
    # exists yet; see task #26)
    state = %{
      signals: [:initialized, :bound],
      port: port,
      socket: socket,
      namespace_map: Keyword.fetch!(opts, :namespace_map),
      rune_loader_path: Keyword.fetch!(opts, :rune_loader_path),
      ref_resolve_path: Keyword.fetch!(opts, :ref_resolve_path),
      test_unload_delay_ms: Keyword.get(opts, :test_unload_delay_ms, 0),
      test_resolve_delay_ms: Keyword.get(opts, :test_resolve_delay_ms, 0),
      sessions: %{}
    }

    {:ok, {:ready, state}}
  end

  @impl true
  def terminate(_reason, {:ready, state}) do
    # sessions are deliberately unlinked from this process (a session's
    # own crash must never propagate here — see handle_info's own :DOWN
    # clause) but that same choice means the reverse doesn't happen for
    # free: without this, every live session would outlive a terminated
    # server as a fully orphaned, unmonitored process (an adversarial
    # review finding, not a hypothetical)
    Enum.each(state.sessions, fn {_load_id, session} -> Process.exit(session.pid, :shutdown) end)
    :gen_tcp.close(state.socket)
    :ok
  end

  @impl true
  def handle_call({:load, load_id, entry_path}, from, {:ready, state}) do
    if Map.has_key?(state.sessions, load_id) do
      {:reply, {:error, :load_id_in_use}, {:ready, state}}
    else
      session_args = %{
        load_id: load_id,
        entry_path: entry_path,
        namespace_map: state.namespace_map,
        rune_loader_path: state.rune_loader_path,
        ref_resolve_path: state.ref_resolve_path,
        resolve_delay_ms: state.test_resolve_delay_ms,
        unload_delay_ms: state.test_unload_delay_ms,
        server_pid: self()
      }

      {:ok, session_pid} = RuneMcp.LoadSession.start(session_args)
      ref = Process.monitor(session_pid)

      session = %{pid: session_pid, ref: ref, status: :resolving, load_from: from, unload_from: nil}
      new_sessions = Map.put(state.sessions, load_id, session)

      {:noreply, {:ready, %{state | sessions: new_sessions}}}
    end
  end

  def handle_call({:unload, load_id}, from, {:ready, state}) do
    case Map.fetch(state.sessions, load_id) do
      :error ->
        {:reply, {:error, :unknown_load_id}, {:ready, state}}

      # load-session.machine.rune's unload-requested edge only exists
      # ready -> unloading — there is no resolving -> unloading edge, and
      # a session already :unloading has no re-entrant edge into itself
      # either. Refusing both cleanly, rather than accepting them, closes
      # two real bugs an adversarial review found in the first version of
      # this handler: a second concurrent unload silently overwrote
      # unload_from, permanently dropping the first caller's reply; an
      # unload against a still-:resolving session crashed the session
      # process outright (no handle_cast clause matches {:resolving, _}).
      {:ok, %{status: status}} when status != :ready ->
        {:reply, {:error, :not_ready}, {:ready, state}}

      {:ok, session} ->
        # mark unloading in THIS registry immediately — fast, synchronous,
        # before the session's own (possibly delayed) release even
        # begins. This is what makes a concurrent query refused from the
        # unload-requested instant, not merely once release finishes: the
        # query path below checks this flag directly and never has to
        # reach the (possibly still-busy) session process at all
        GenServer.cast(session.pid, :begin_unload)
        new_session = %{session | status: :unloading, unload_from: from}
        new_sessions = Map.put(state.sessions, load_id, new_session)

        {:noreply, {:ready, %{state | sessions: new_sessions}}}
    end
  end

  def handle_call(:list_loads, _from, {:ready, state} = full) do
    loads = Enum.map(state.sessions, fn {load_id, s} -> %{load_id: load_id, state: s.status} end)
    {:reply, loads, full}
  end

  def handle_call({:whereis_session, load_id}, _from, {:ready, state} = full) do
    pid =
      case Map.fetch(state.sessions, load_id) do
        {:ok, s} -> s.pid
        :error -> nil
      end

    {:reply, pid, full}
  end

  def handle_call({:query, load_id, query}, _from, {:ready, state} = full) do
    # the registry's OWN :ready flag is the sole authority here — a
    # load_id currently :resolving or :unloading is refused without ever
    # attempting to reach its (possibly busy) session process
    case Map.fetch(state.sessions, load_id) do
      {:ok, %{status: :ready, pid: pid}} ->
        {:reply, GenServer.call(pid, query), full}

      _ ->
        {:reply, {:error, :unknown_load_id}, full}
    end
  end

  @impl true
  def handle_info({:session_ready, load_id}, {:ready, state}) do
    case Map.fetch(state.sessions, load_id) do
      {:ok, session} ->
        if session.load_from, do: GenServer.reply(session.load_from, :ok)
        new_session = %{session | status: :ready, load_from: nil}
        {:noreply, {:ready, %{state | sessions: Map.put(state.sessions, load_id, new_session)}}}

      :error ->
        {:noreply, {:ready, state}}
    end
  end

  def handle_info({:DOWN, ref, :process, _pid, reason}, {:ready, state}) do
    case find_session_by_ref(state.sessions, ref) do
      nil ->
        {:noreply, {:ready, state}}

      {load_id, session} ->
        new_sessions = Map.delete(state.sessions, load_id)

        case {session.status, reason} do
          {:unloading, :normal} ->
            if session.unload_from, do: GenServer.reply(session.unload_from, :ok)

          {_, {:load_failed, cause}} ->
            if session.load_from, do: GenServer.reply(session.load_from, {:error, {:load_failed, cause}})

          _ ->
            # neither a clean unload completion nor a clean reported
            # load-failed — a genuine crash. Only a caller still
            # synchronously blocked on this exact load_id (load or
            # unload) ever sees it; an idle :ready session crashing with
            # no one waiting is just cleaned up silently, per
            # req/mcp-wrapper.md's Crash handling section
            if session.load_from, do: GenServer.reply(session.load_from, {:error, :crashed})
            if session.unload_from, do: GenServer.reply(session.unload_from, {:error, :crashed})
        end

        {:noreply, {:ready, %{state | sessions: new_sessions}}}
    end
  end

  defp find_session_by_ref(sessions, ref) do
    Enum.find(sessions, fn {_load_id, s} -> s.ref == ref end)
  end
end
