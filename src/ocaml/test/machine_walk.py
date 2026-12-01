"""Independent checks and a host-style walker for machines under test.

Reads the canonical typed IR (never the Rune source or the OCaml tables), so it is an oracle
independent of Scry's own front end and of Weave. check_body proves the design rules of a
refinement body: acyclic with the authored state order as its strict rank, and exactly the
declared terminal states as its exits. walk drives an engraved image as a host would, answering
only the questions the image names from a closed policy: the precondition of the chosen edge is
true and every other is false, and every outcome is true."""
import re, subprocess


def parse_ir(path):
    ir = open(path).read()
    states = re.search(r'\(states ([^)]*)\)', ir).group(1).split()
    edges = re.findall(r'\(from ([^\s)]+)\)\s*\(to ([^\s)]+)\)', ir)
    return states, edges


def check_body(states, edges, exits):
    """Rank = authored state order. Every edge must strictly increase it, so no cycle exists."""
    rank = {s: i for i, s in enumerate(states)}
    for a, b in edges:
        assert rank[a] < rank[b], f'edge {a} -> {b} does not increase the rank'
    terminals = {s for s in states if not any(a == s for a, _ in edges)}
    assert terminals == set(exits), f'exits {sorted(terminals)} are not the declared {sorted(exits)}'
    # every state is reachable from the initial state and reaches a declared exit
    reach = {states[0]}
    for _ in states:
        reach |= {b for a, b in edges if a in reach}
    assert reach == set(states), f'unreachable: {sorted(set(states) - reach)}'
    for s in states:
        seen = {s}
        for _ in states:
            seen |= {b for a, b in edges if a in seen}
        assert seen & set(exits), f'{s} reaches no declared exit'
    return len(edges)


def has_cycle(states, edges):
    rank = {s: i for i, s in enumerate(states)}
    return any(rank[b] <= rank[a] for a, b in edges)


def run(image, state, answers):
    req = bytes([state >> 8, state & 255]) + answers
    p = subprocess.run([image], input=req, capture_output=True)
    return p.returncode, p.stdout


def walk(image, states, edges, path, limit=64):
    """Drive the image along `path` (a list of destination state names from the initial state).
    Returns the visited state names. Raises if the image deviates from the chosen edge."""
    state, visited = 0, [states[0]]
    for dest in path:
        src = states[state]
        choices = [i for i, (a, b) in enumerate(edges) if a == src and b == dest]
        assert choices, f'no edge {src} -> {dest}'
        want = choices[0]
        answers = b''
        for _ in range(limit):
            code, out = run(image, state, answers)
            if code == 0:
                taken = (out[1] << 8) | out[2]
                assert taken == want, f'{src}: image took edge {taken}, expected {want}'
                state = (out[3] << 8) | out[4]
                break
            assert code == 2 and out[1] == 0, f'{src}: unexpected reply {code} {out.hex()}'
            kind, ident = out[2], (out[3] << 8) | out[4]
            if kind == 1:
                answers += b'\x01' if ident == want else b'\x00'
            elif kind == 4:
                answers += b'\x01'
            else:
                raise AssertionError(f'unexpected question kind {kind}')
        else:
            raise AssertionError(f'{src}: the image did not settle within {limit} exchanges')
        assert states[state] == dest, f'{src}: image reached {states[state]}, expected {dest}'
        visited.append(dest)
    return visited
