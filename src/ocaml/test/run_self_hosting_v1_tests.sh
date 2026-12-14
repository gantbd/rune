#!/bin/sh
# Self-hosting qualification: Rune's own lifecycle FSMs travel Scry -> Weave
# (machine-kernel-v1) -> Engrave to signed native executables, and each executable's
# every edge, refusal, and obligation answer is checked against the typed IR itself,
# independently of the kernel code. A machine the kernel refuses must refuse closed.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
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

def law(states, edges, rungs, outcomes, gates, literal_ids, state, ans):
    """The Actor Profile v1 attempt law, written independently from the typed IR.
    edges: (src, dst, event_index, has_pre, n_posts, has_invoke, gate); gates: gate -> list of clauses,
    each a list of (literal key, negated); returns the canonical reply bytes."""
    if not 0 <= state < len(states): return bytes([2, 9])
    pos = 0; fault = None; missing = (0, 0, 0)
    def ask(kind, ident, extra):
        nonlocal missing
        if fault is None: missing = (kind, ident, extra)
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
    memo = {}
    def literal(key):
        if key not in memo:
            ask(2, literal_ids[key], 0); memo[key] = evaluate()
        return memo[key]
    for i, (src, dst, ev, has_pre, n_posts, has_invoke, gate) in enumerate(edges):
        if src != state: continue
        if has_pre:
            ask(1, i, 0)
            if not evaluate():
                if first is None: first = (1, i)
                continue
        if gate is not None:
            holds = any(all((literal(k) != neg) for k, neg in clause) for clause in gates[gate])
            if not holds:
                if first is None: first = (9, i)
                continue
        if has_invoke:
            ask(3, i, 0)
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
        ask(5, len(eligible), 0)
        c = choose()
        if c == 0: selected = None; out = bytes([1, 6])
        elif c - 1 >= len(eligible): selected = None; out = bytes([1, 7]) + u16(c - 1) + u16(len(eligible))
        else: selected = eligible[c - 1]; out = None
    if selected is not None:
        _, dst, ev, _, n_posts, _, _ = edges[selected]
        for p in range(n_posts):
            ask(4, selected, p)
            if not evaluate():
                out = bytes([1, 4]) + u16(selected) + bytes([p]); break
        else:
            out = bytes([0]) + u16(selected) + u16(dst) + u16(ev)
    if fault == 0: return bytes([2, 0, missing[0]]) + u16(missing[1]) + bytes([missing[2]])
    if fault is not None: return bytes([2, fault])
    if pos != len(ans): return bytes([2, 1])
    return out

import itertools

def tree_eval(expr, truth):
    """Evaluate a source criteria tree: (all e...), (any e...), (not e), or a predicate (p arg...)."""
    if expr[0] == "all": return all(tree_eval(e, truth) for e in expr[1:])
    if expr[0] == "any": return any(tree_eval(e, truth) for e in expr[1:])
    if expr[0] == "not": return not tree_eval(expr[1], truth)
    return truth[tuple(expr)]

def source_gates(ir):
    """The original criteria trees, from the rune-source echo, keyed by gate name."""
    out = {}
    def walk(x):
        if isinstance(x, list) and x and x[0] == "gate" and len(x) > 1:
            crit = head(x, "criteria")
            if crit: out[x[1]] = crit[0]   # an edge's (gate NAME) reference has no criteria
        if isinstance(x, list):
            for y in x: walk(y)
    walk(head(ir, "rune-source") or [])
    return out

R = ('(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x")'
     ' (why "x") (how "x") (extent "x") (examples "x"))')
extra = {
  "gated": f"(machine gated {R} (initial a) (condition ready {R}) (state a {R}) (state b {R}) (state c {R}) "
           f"(gate human-ok {R} (criteria (all (human) (may approve)))) "
           f"(gate pick {R} (criteria (any (ready) (all (agent) (not (distinct)))))) "
           f"(gate ask {R} (criteria (all (claim x y) (approved)))) "
           f"(edge (from a) (to b) (gate human-ok) {R}) (edge (from a) (to c) (gate pick) {R}) (edge (from b) (to c) (gate ask) {R}))",
  "effectful": f"(machine effectful {R} (initial a) (permits read write) (condition ready {R}) (state a {R}) (state b (permits read) {R}) (state c {R}) "
               f"(gate pick {R} (criteria (any (ready) (all (agent) (not (distinct)))))) "
               f"(edge (from a) (to b) (reads notes) (writes log) {R}) (edge (from b) (to c) (reads notes) {R}) (edge (from a) (to c) (gate pick) {R}))",
  "nested": f"(machine nested {R} (initial a) (condition ready {R}) (state a {R}) (state b {R}) (state c {R}) (state d {R}) "
            f"(gate g1 {R} (criteria (all (any (human) (agent)) (any (may a) (not (distinct)))))) "
            f"(gate g2 {R} (criteria (not (all (human) (ready))))) "
            f"(gate g3 {R} (criteria (any (all (claim p q) (not (authenticated))) (all (approved) (ready)) (service)))) "
            f"(edge (from a) (to b) (gate g1) {R}) (edge (from a) (to c) (gate g2) {R}) (edge (from a) (to d) (gate g3) {R}))",
}
os.makedirs(f"{tmp}/extra", exist_ok=True)
for name, text in extra.items():
    open(f"{tmp}/extra/{name}.machine.rune", "w").write(text + "\n")

corpus = ["rune-observation-v1", "rune-weave-machine-kernel-v1", "rune-engrave-machine-kernel-v1",
          "rune-weave-domain-native-v1", "rune-engrave-domain-native-v1", "rune-parent-lifecycle-v6",
          "rune-parent-lifecycle-v1", "rune-parent-lifecycle-v4", "rune-actor-profile-v1"]
corpus = [(c, f"{root}/fsm/{c}.machine.rune") for c in corpus if os.path.exists(f"{root}/fsm/{c}.machine.rune")]
corpus += [(n, f"{tmp}/extra/{n}.machine.rune") for n in extra]
machines = 0; checked = 0; edge_total = 0; gates_checked = 0
for name, source in corpus:
    d = f"{tmp}/{name}"; os.makedirs(d)
    shutil.copy(source, f"{d}/m.machine.rune")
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
    guards = [g[1] for g in (head(ir, "guards") or [])]
    gates = {}
    def lit(x):
        # (not (pred p a...)) or (pred p a...): the key is the predicate with its atoms
        if x[0] == "not": return (tuple(x[1][1:]), True)
        return (tuple(x[1:]), False)
    for i, g in enumerate(guards): gates[i] = [[]]   # a guard with no criteria is always true
    literal_ids = {}
    for gate in (head(ir, "criteria") or []):
        gates[guards.index(gate[1])] = [[lit(l) for l in clause[2:]] for clause in gate[2:]]
        for clause in gate[2:]:
            for l in clause[2:]:
                literal_ids.setdefault(lit(l)[0], len(literal_ids))
    edges = []
    for t in head(ir, "transitions"):
        dst = idx[head(t, "to")[0]]
        edges.append((idx[head(t, "from")[0]], dst, events.index(head(t, "on")[0]),
                      head(t, "precondition") is not None, posts.get(dst, 0),
                      head(t, "invoke") is not None,
                      (lambda w: None if w is None else guards.index(w[0]))(head(t, "when"))))
    w = subprocess.run([rune, "weave", "--profile", "machine-kernel-v1", "--entry", machine, f"{d}/m.machine.rune"], capture_output=True)
    if w.returncode != 0:
        print(f"  skip {name}: kernel refuses ({w.stderr[:40]!r})"); continue
    e = subprocess.run([rune, "engrave", "--target", target, f"{d}/m.machine.rune.obj", "-o", f"{d}/exe"], capture_output=True)
    assert e.returncode == 0, (name, "engrave", e.stderr[:200])
    # the sealed plan and certificate equal an independent reading of the IR
    plan = subprocess.check_output([rune, "invoke", "machine-kernel-v1", f"{d}/m.machine.rune.obj", "--plan"]).decode()
    bound = next(l for l in plan.split("\n") if l.startswith("bound "))
    exch = abytes = work = outdeg = 0
    for st in range(len(states)):
        out = [e for e in edges if e[0] == st]
        lit_keys = {k for e in out if e[6] is not None for clause in gates[e[6]] for k, _ in clause}
        uses = sum(len(clause) for e in out if e[6] is not None for clause in gates[e[6]])
        pres = sum(1 for e in out if e[3]); settles = sum(1 for e in out if e[5])
        chooser = 1 if len(out) >= 2 and rungs[st] == 2 else 0
        npost = max([e[4] for e in out], default=0)
        evals = pres + len(lit_keys) + npost
        ex = evals + settles + chooser
        exch = max(exch, ex); abytes = max(abytes, evals + settles + 2 * chooser)
        work = max(work, len(out) + ex + uses); outdeg = max(outdeg, len(out))
    bears = [[b[1] for b in t if isinstance(b, list) and b and b[0] == "bears"] for t in (head(ir, "transitions") or [])]
    per_edge = max([len(b) for b in bears], default=0)
    want = f"bound exchanges={exch} answer-bytes={abytes} work={work} out-edges={outdeg} effects-per-step={per_edge}"
    assert bound == want, (name, bound, want)
    # every effect an edge bears is exactly the plan's effects for that edge
    plan_bears = []
    for line in plan.split("\n"):
        if line.startswith("edge "): plan_bears.append([])
        elif line.startswith("  bears "): plan_bears[-1].append(line.split()[1])
    assert plan_bears == bears, (name, plan_bears, bears)
    bound_bytes = abytes
    # the DNF Scry proved means exactly what the authored criteria tree means
    trees = source_gates(ir)
    for gi, clauses in gates.items():
        tree = trees.get(guards[gi])
        if tree is None: continue
        gates_checked += 1
        keys = sorted({k for clause in clauses for k, _ in clause})
        for bits in itertools.product([False, True], repeat=len(keys)):
            truth = dict(zip(keys, bits))
            dnf = any(all(truth[k] != neg for k, neg in clause) for clause in clauses)
            assert dnf == tree_eval(tree, truth), (name, guards[gi], truth)
    lines = subprocess.check_output([vectors, f"{d}/m.machine.rune.obj"]).decode().split("\n")
    count = 0
    for line in lines:
        if not line: continue
        parts = line.split(" ")
        state = int(parts[0]); stream = bytes.fromhex(parts[1]) if len(parts) == 3 else b""
        expected = bytes.fromhex(parts[-1])
        # three implementations of one law: the kernel, an independent reading of the IR, the image
        assert law(states, edges, rungs, posts, gates, literal_ids, state, stream) == expected, (name, state, stream.hex(), expected.hex())
        r = subprocess.run([f"{d}/exe"], input=u16(state) + stream, capture_output=True)
        assert r.stdout == expected and r.returncode == expected[0], (name, state, stream.hex(), r.stdout.hex(), expected.hex())
        # an attempt never consumes more than the certificate says (a transcript fault is not an attempt)
        if expected[0] != 2: assert len(stream) <= bound_bytes, (name, state, stream.hex(), bound_bytes)
        count += 1
    machines += 1; checked += count; edge_total += len(edges)
    print(f"  {name}: {len(states)} states, {len(edges)} edges, {count} answer streams equal the IR law and the image")
print(f"  {machines} machines; {edge_total} edges; {checked} answer streams; {gates_checked} gates equal their authored criteria on every literal assignment")
assert gates_checked >= 6, gates_checked
PY
# the independent law must be able to fail: faults injected into the kernel's gate evaluation
if [ -z "${MUTANT_RUN:-}" ]; then
  src="$ocaml/frontdoor/machine_kernel.ml"
  cp "$src" "$tmp/machine_kernel.ml.orig"
  restore() { cp "$tmp/machine_kernel.ml.orig" "$src"; }
  trap 'restore; (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./frontdoor/kernel_native_vectors.exe >/dev/null 2>&1) || true; rm -rf "$tmp"' EXIT HUP INT TERM
  gate_mutant() {
    label=$1 from=$2 to=$3
    restore
    python3 - "$src" "$from" "$to" <<'PY'
import sys
p, a, b = sys.argv[1:4]
s = open(p).read()
assert s.count(a) == 1, a
open(p, 'w').write(s.replace(a, b))
PY
    (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./frontdoor/kernel_native_vectors.exe >/dev/null 2>&1) || { echo "FAIL mutant does not build: $label" >&2; exit 1; }
    if MUTANT_RUN=1 sh "$0" >/dev/null 2>&1; then restore; echo "FAIL gate mutant survived: $label" >&2; exit 1; fi
    echo "  caught: $label"
  }
  gate_mutant "negated literal ignored" "if negated then not (answer id) else answer id" "if negated then answer id else answer id"
  gate_mutant "literal asked again instead of remembered" "                  | Some v -> v
                  | None ->" "                  | Some _
                  | None ->"
  gate_mutant "clauses conjoined instead of disjoined" "                  List.exists
                    (fun clause ->" "                  List.for_all
                    (fun clause ->"
  gate_mutant "literals disjoined inside a clause" "                      List.for_all (fun (id, negated) -> if negated" "                      List.exists (fun (id, negated) -> if negated"
  gate_mutant "chooser omitted from the certificate" "let chooser = if List.length edges >= 2 && table.rungs.(state) = Choose then 1 else 0 in" "let chooser = 0 in"
  gate_mutant "an edge's effects reordered" "{ source; destination; event; pre; gate; bears; invoke; posts }" "{ source; destination; event; pre; gate; bears = List.rev bears; invoke; posts }"
  restore
  (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./frontdoor/kernel_native_vectors.exe)
fi

echo 'PASS self-hosting: Rune lifecycle FSMs run natively and match their typed IR on every edge'
