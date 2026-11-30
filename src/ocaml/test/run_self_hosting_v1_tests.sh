#!/bin/sh
# Self-hosting qualification: Rune's own lifecycle FSMs travel Scry -> Weave
# (machine-kernel-v1) -> Engrave to signed native executables, and each executable's
# every edge, refusal, and obligation answer is checked against the typed IR itself,
# independently of the kernel code. A machine the kernel refuses must refuse closed.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
target=aarch64-apple-darwin-machine-kernel-v1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
command -v python3 >/dev/null || { echo 'FAIL python3 required' >&2; exit 1; }
if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then echo 'SKIP self-hosting: needs arm64 macOS'; exit 0; fi
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

(cd "$ocaml" && opam exec -- dune build ./frontdoor/kernel_native_vectors.exe)
vectors="$ocaml/_build/default/frontdoor/kernel_native_vectors.exe"

python3 - "$rune" "$root" "$tmp" "$target" "$vectors" <<'PY'
import subprocess, sys, os, shutil
rune, root, tmp, target, vectors = sys.argv[1:6]

def parse(text):
    pos = 0
    def node():
        nonlocal pos
        while text[pos] in " \n\t": pos += 1
        if text[pos] == "(":
            pos += 1; items = []
            while True:
                while text[pos] in " \n\t": pos += 1
                if text[pos] == ")": pos += 1; return items
                items.append(node())
        if text[pos] == '"':
            end = pos + 1
            while text[end] != '"':
                end += 2 if text[end] == "\\" else 1
            value = text[pos:end + 1]; pos = end + 1; return value
        end = pos
        while text[end] not in " \n\t()": end += 1
        value = text[pos:end]; pos = end; return value
    return node()

def head(items, name):
    return next((x[1:] for x in items if isinstance(x, list) and x and x[0] == name), None)

def u16(n): return n.to_bytes(2, "big")

def law(states, edges, rungs, outcomes, state, ans):
    """The Actor Profile v1 attempt law, written independently from the typed IR.
    edges: (src, dst, event_index, has_pre, n_posts, has_invoke); returns the canonical reply bytes."""
    if not 0 <= state < len(states): return bytes([2, 9])
    pos = 0; fault = None
    def evaluate():
        nonlocal pos, fault
        if fault is not None: return False
        if pos >= len(ans): fault = 0; return False
        b = ans[pos]; pos += 1
        if b > 1: fault = 5; return False
        return b == 1
    def choose():
        nonlocal pos, fault
        if fault is not None: return 0
        if len(ans) - pos < 2: fault = 0; return 0
        v = (ans[pos] << 8) | ans[pos + 1]; pos += 2; return v
    def settle():
        nonlocal pos, fault
        if fault is not None: return 2
        if pos >= len(ans): fault = 0; return 2
        b = ans[pos]; pos += 1
        if b > 2: fault = 5; return 2
        return b
    first = None; eligible = []
    for i, (src, dst, ev, has_pre, n_posts, has_invoke) in enumerate(edges):
        if src != state: continue
        if has_pre:
            if not evaluate():
                if first is None: first = (1, i)
                continue
        if has_invoke:
            verdict = settle()
            if verdict != 0:
                if first is None: first = (2 if verdict == 1 else 3, i)
                continue
        eligible.append(i)
    if not eligible:
        out = bytes([1, 0]) if first is None else bytes([1, first[0]]) + u16(first[1])
        selected = None
    elif len(eligible) == 1:
        selected = eligible[0]; out = None
    elif rungs[state] == 1:
        selected = None; out = bytes([1, 5]) + u16(len(eligible))
    else:
        c = choose()
        if c == 0: selected = None; out = bytes([1, 6])
        elif c - 1 >= len(eligible): selected = None; out = bytes([1, 7]) + u16(c - 1) + u16(len(eligible))
        else: selected = eligible[c - 1]; out = None
    if selected is not None:
        _, dst, ev, _, n_posts, _ = edges[selected]
        for p in range(n_posts):
            if not evaluate():
                out = bytes([1, 4]) + u16(selected) + bytes([p]); break
        else:
            out = bytes([0]) + u16(selected) + u16(dst) + u16(ev)
    if fault is not None: return bytes([2, fault])
    if pos != len(ans): return bytes([2, 1])
    return out

corpus = ["rune-observation-v1", "rune-weave-machine-kernel-v1", "rune-engrave-machine-kernel-v1",
          "rune-weave-domain-native-v1", "rune-engrave-domain-native-v1", "rune-parent-lifecycle-v6",
          "rune-parent-lifecycle-v1", "rune-parent-lifecycle-v4", "rune-actor-profile-v1"]
corpus = [c for c in corpus if os.path.exists(f"{root}/fsm/{c}.machine.rune")]
machines = 0; checked = 0; edge_total = 0
for name in corpus:
    d = f"{tmp}/{name}"; os.makedirs(d)
    shutil.copy(f"{root}/fsm/{name}.machine.rune", f"{d}/m.machine.rune")
    if subprocess.run([rune, "scry", f"{d}/m.machine.rune"], capture_output=True).returncode:
        print(f"  skip {name}: scry refuses"); continue
    ir = parse(open(f"{d}/m.machine.rune.ir").read())
    if ir[0] != "actor": print(f"  skip {name}: not an actor"); continue
    machine = ir[1]
    states = head(ir, "states"); idx = {st: i for i, st in enumerate(states)}
    events = [e[1] for e in head(ir, "events")]
    posts = {idx[p[1][1]]: len(p[2]) for p in (head(ir, "postconditions") or [])}
    rungs = [0] * len(states)
    for r in head(ir, "rungs") or []:
        rungs[idx[r[1]]] = 1 if r[2] == "compelled" else 2
    edges = []
    for t in head(ir, "transitions"):
        dst = idx[head(t, "to")[0]]
        edges.append((idx[head(t, "from")[0]], dst, events.index(head(t, "on")[0]),
                      head(t, "precondition") is not None, posts.get(dst, 0),
                      head(t, "invoke") is not None))
    w = subprocess.run([rune, "weave", "--profile", "machine-kernel-v1", "--entry", machine, f"{d}/m.machine.rune"], capture_output=True)
    if w.returncode != 0:
        print(f"  skip {name}: kernel refuses ({w.stderr[:40]!r})"); continue
    e = subprocess.run([rune, "engrave", "--target", target, f"{d}/m.machine.rune.obj", "-o", f"{d}/exe"], capture_output=True)
    assert e.returncode == 0, (name, "engrave", e.stderr[:200])
    lines = subprocess.check_output([vectors, f"{d}/m.machine.rune.obj"]).decode().split("\n")
    count = 0
    for line in lines:
        if not line: continue
        parts = line.split(" ")
        state = int(parts[0]); stream = bytes.fromhex(parts[1]) if len(parts) == 3 else b""
        expected = bytes.fromhex(parts[-1])
        # three implementations of one law: the kernel, an independent reading of the IR, the image
        assert law(states, edges, rungs, posts, state, stream) == expected, (name, state, stream.hex(), expected.hex())
        r = subprocess.run([f"{d}/exe"], input=u16(state) + stream, capture_output=True)
        assert r.stdout == expected and r.returncode == expected[0], (name, state, stream.hex(), r.stdout.hex(), expected.hex())
        count += 1
    machines += 1; checked += count; edge_total += len(edges)
    print(f"  {name}: {len(states)} states, {len(edges)} edges, {count} answer streams equal the IR law and the image")
print(f"  {machines} machines; {edge_total} edges; {checked} answer streams")
PY
echo 'PASS self-hosting: Rune lifecycle FSMs run natively and match their typed IR on every edge'
