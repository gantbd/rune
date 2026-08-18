defmodule RuneMcp.LoadSession do
  @moduledoc """
  Runtime implementation of `rune/fsm/load-session.machine.rune`. One
  process per `load_id`, started (unlinked — `RuneMcp.Server` monitors
  rather than links, so a crash here never propagates to the server) and
  supervised entirely by `RuneMcp.Server`'s own registry, per that
  machine's own `extent` field: this module models only the states it
  transitions itself into (`requested`/`resolving`/`ready`/`unloading`);
  a genuine crash is not something this module ever observes about
  itself — by definition nothing executes after a crash — so detecting
  and reacting to one is `RuneMcp.Server`'s own concern.
  """

  use GenServer

  @doc "Starts unlinked — see moduledoc for why."
  def start(args), do: GenServer.start(__MODULE__, args)

  @impl true
  def init(args) do
    state = %{
      load_id: args.load_id,
      entry_path: args.entry_path,
      namespace_map: args.namespace_map,
      rune_loader_path: args.rune_loader_path,
      ref_resolve_path: args.ref_resolve_path,
      resolve_delay_ms: args.resolve_delay_ms,
      unload_delay_ms: args.unload_delay_ms,
      server_pid: args.server_pid,
      signals: [:resolve_requested],
      index: nil
    }

    {:ok, {:resolving, state}, {:continue, :resolve}}
  end

  @impl true
  def handle_continue(:resolve, {:resolving, state}) do
    if state.resolve_delay_ms > 0, do: Process.sleep(state.resolve_delay_ms)

    case run_rune_loader(state) do
      {:ok, index} ->
        new_state = %{state | signals: state.signals ++ [:loaded], index: index}
        send(state.server_pid, {:session_ready, state.load_id})
        {:noreply, {:ready, new_state}}

      {:error, cause} ->
        # the exit reason itself carries the outcome — no separate message
        # needed; RuneMcp.Server's own :DOWN handler reads it directly,
        # distinguishing this clean, reported failure from a genuine crash
        # (any other exit reason)
        {:stop, {:load_failed, cause}, state}
    end
  end

  @impl true
  def handle_call(:query_dependencies, _from, {:ready, state} = full) do
    {:reply, {:ok, state.index}, full}
  end

  def handle_call(:query_orthogonality, _from, {:ready, state} = full) do
    # disclosed stub — see rune/src/elixir/test/rune_mcp/server_test.exs's
    # own moduledoc: no vocabulary's real answer shape is spec'd yet at
    # this layer, only that a live load_id gets routed here at all
    {:reply, {:ok, state.index}, full}
  end

  def handle_call({:resolve_ref, _target}, _from, {:ready, state} = full) do
    {:reply, {:ok, state.index}, full}
  end

  def handle_call({:search_narrative, _query}, _from, {:ready, state} = full) do
    {:reply, {:ok, state.index}, full}
  end

  @impl true
  def handle_cast(:begin_unload, {:ready, state}) do
    # RuneMcp.Server already marked this load_id as no longer accepting
    # queries in its OWN registry the instant it received the unload call
    # — before casting here. This sleep (test-only outside its default of
    # 0) delays only the actual release, never query refusal; see
    # load-session.machine.rune's own `unloading` state
    if state.unload_delay_ms > 0, do: Process.sleep(state.unload_delay_ms)
    {:stop, :normal, state}
  end

  # ---------------------------------------------------------------------
  # rune_loader subprocess invocation and real-output parsing
  # ---------------------------------------------------------------------

  defp run_rune_loader(state) do
    ns_args =
      Enum.flat_map(state.namespace_map, fn {ns, dir} -> ["--namespace", "#{ns}=#{dir}"] end)

    args = [state.entry_path] ++ ns_args ++ ["--ref-resolve", state.ref_resolve_path]

    case System.cmd(state.rune_loader_path, args, stderr_to_stdout: true) do
      {output, 0} -> {:ok, parse_index(output)}
      {output, _nonzero} -> {:error, parse_failure(output)}
    end
  end

  defp parse_index(output) do
    output
    |> String.split("\n", trim: true)
    |> Enum.reject(&String.starts_with?(&1, "ready:"))
    |> Enum.map(fn line ->
      case String.split(line, " ", parts: 2) do
        [qualified_name, path] -> {qualified_name, path}
        [only] -> {only, nil}
      end
    end)
  end

  # mirrors rune_loader.ml's own real stderr shape exactly (see that
  # file's final match arm): "rune_loader: load failed", then optionally
  # "unresolved targets:" followed by "  TARGET" lines, then optionally
  # "cycles:" followed by "  A -> B -> ..." lines
  defp parse_failure(output) do
    {unresolved, cycles} =
      output
      |> String.split("\n", trim: true)
      |> Enum.reduce({:none, [], []}, fn line, {mode, u, c} ->
        case line do
          "rune_loader: load failed" -> {:none, u, c}
          "unresolved targets:" -> {:unresolved, u, c}
          "cycles:" -> {:cycles, u, c}
          _ when mode == :unresolved -> {mode, [String.trim(line) | u], c}
          _ when mode == :cycles -> {mode, u, [String.split(String.trim(line), " -> ") | c]}
          _ -> {mode, u, c}
        end
      end)
      |> then(fn {_mode, u, c} -> {Enum.reverse(u), Enum.reverse(c)} end)

    %{unresolved: unresolved, cycles: cycles}
  end
end
