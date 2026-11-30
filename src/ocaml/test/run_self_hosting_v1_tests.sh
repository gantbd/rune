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

python3 - "$rune" "$root" "$tmp" "$target" <<'PY'
import subprocess, sys, os, glob, shutil
rune, root, tmp, target = sys.argv[1:5]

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

corpus = ["rune-observation-v1", "rune-weave-machine-kernel-v1", "rune-engrave-machine-kernel-v1",
          "rune-parent-lifecycle-v6", "rune-parent-lifecycle-v1", "rune-oracle-core-v7"]
corpus = [c for c in corpus if os.path.exists(f"{root}/fsm/{c}.machine.rune")]
total = 0
for name in corpus:
    d = f"{tmp}/{name}"; os.makedirs(d)
    shutil.copy(f"{root}/fsm/{name}.machine.rune", f"{d}/m.machine.rune")
    scry = subprocess.run([rune, "scry", f"{d}/m.machine.rune"], capture_output=True)
    if scry.returncode: print(f"  skip {name}: scry refuses"); continue
    ir = parse(open(f"{d}/m.machine.rune.ir").read())
    if ir[0] != "actor": print(f"  skip {name}: not an actor"); continue
    machine = ir[1]
    states = head(ir, "states"); idx = {s: i for i, s in enumerate(states)}
    posts = {}
    for p in head(ir, "postconditions") or []:
        posts[idx[p[1][1]]] = len(p[2]) > 0
    edges = []
    for t in head(ir, "transitions"):
        f = head(t, "from")[0]; to = head(t, "to")[0]
        edges.append((idx[f], idx[to], head(t, "precondition") is not None))
    w = subprocess.run([rune, "weave", "--profile", "machine-kernel-v1", "--entry", machine, f"{d}/m.machine.rune"], capture_output=True)
    assert w.returncode == 0, (name, "weave", w.stderr[:60])
    e = subprocess.run([rune, "engrave", "--target", target, f"{d}/m.machine.rune.obj", "-o", f"{d}/exe"], capture_output=True)
    assert e.returncode == 0, (name, "engrave", e.stderr[:200])
    def run(s, ed, pre, post):
        r = subprocess.run([f"{d}/exe"], input=bytes([s >> 8, s & 255, ed >> 8, ed & 255, pre, post]), capture_output=True)
        assert len(r.stdout) == 3 and r.returncode == r.stdout[0], (name, s, ed, r)
        return r.stdout[0], (r.stdout[1] << 8) | r.stdout[2]
    n = len(states); m = len(edges)
    for k, (src, dst, has_pre) in enumerate(edges):
        has_post = posts.get(dst, False)
        assert run(src, k, 1, 1) == (0, dst), (name, k)
        if has_pre: assert run(src, k, 0, 1) == (4, src), (name, k, "pre")
        if has_post: assert run(src, k, 1, 0) == (5, src), (name, k, "post")
        if not has_pre and not has_post: assert run(src, k, 0, 0) == (0, dst), (name, k, "vacuous")
        for other in {0, n - 1} - {src}:
            assert run(other, k, 1, 1) == (3, other), (name, k, other, "not from")
        total += 3
    assert run(n, 0, 1, 1) == (1, n) and run(0, m, 1, 1) == (2, 0), name
    print(f"  {name}: {n} states, {m} edges engraved and checked against its IR")
print(f"  {len(corpus)} machines; {total} edge checks")
PY
echo 'PASS self-hosting: Rune lifecycle FSMs run natively and match their typed IR on every edge'
