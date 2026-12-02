"""An independent decision procedure for a refinement claim (req/machine-data-surface-v1.md, Level 2), written from the
specification and not from scry.ml. Input: the parts of one refinement. Output: the list of violated laws (empty = sound)."""

def violations(body_states, initial, body_edges, exits, coarse_dests):
    """body_states: authored order (the rank). body_edges: (from, to) pairs. exits: (exit_state, coarse_dest) pairs.
    coarse_dests: the destinations of the parent's edges out of the refined state, in authored order."""
    out = []
    index = {s: i for i, s in enumerate(body_states)}
    # rank: every edge strictly increases the authored index
    for a, b in body_edges:
        if index[b] <= index[a]: out.append('rank')
    # every body state is reachable from the entry (Scry refuses a nested machine with an unreachable state),
    # so the exits are exactly the states with no outgoing edge
    succ = {s: [] for s in body_states}
    for a, b in body_edges: succ[a].append(b)
    sinks = [s for s in body_states if not succ[s]]
    names = [s for s, _ in exits]
    for i, (s, d) in enumerate(exits):
        if s in names[:i]: out.append('duplicate-exit')
        elif s not in index: out.append('exit-not-a-state')
        elif s not in sinks: out.append('exit-not-terminal')
        if d not in coarse_dests: out.append('no-coarse-edge')
    for s in sinks:
        if s not in names: out.append('undeclared-exit')
    for i, d in enumerate(coarse_dests):
        if d in coarse_dests[:i]: out.append('ambiguous-coarse')
        if d not in [x for _, x in exits]: out.append('vacuous')
    return out
