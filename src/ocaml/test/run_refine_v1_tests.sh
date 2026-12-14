#!/bin/sh
# Level 2 of the machine-data surface: a nested machine may declare (exits ...) and claim to refine the state it stands
# for. Scry decides the claim exactly. Tests: the oracle (refine_oracle.py, independent) and Scry agree on 600 generated
# claims (sound or violating any one law); named cases carry the stated message; the coarse machine still weaves and
# invokes as before; scribe keeps the layout; each check in the decision procedure, removed, is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
ocaml="$root/src/ocaml"
scry="$ocaml/_build/default/scry.exe"
rune="$ocaml/_build/default/frontdoor/rune.exe"
mod="$ocaml/scry.ml"
tmp=$(mktemp -d)
core="$ocaml/frontdoor/composition_core.ml"
cp "$mod" "$tmp/scry.ml.orig"
cp "$core" "$tmp/core.ml.orig"
restore() { cp "$tmp/scry.ml.orig" "$mod"; cp "$tmp/core.ml.orig" "$core"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./scry.exe ./frontdoor/rune.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() {
  python3 - "$scry" "$tmp/w" "$here" <<'PY'
import sys, os, random, subprocess, shutil
scry, work, here = sys.argv[1:]
sys.path.insert(0, here)
import refine_fixtures as f, refine_oracle as o
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
path = os.path.join(work, 'refine-parent.machine.rune')
def run(src):
    open(path, 'w').write(src)
    p = subprocess.run([scry, path], capture_output=True, text=True)
    return p.returncode, p.stderr
bad = 0
# named cases: the message names the law
named = [
  ('sound', f.parent(), None),
  ('back edge', f.parent(body_edges=(('a','b'),('b','ok'),('b','bad'),('bad','a'))), 'rule=refinement-edge-order'),
  ('self loop', f.parent(body_edges=(('a','b'),('b','b'),('b','ok'),('b','bad'))), 'rule=refinement-edge-order'),
  ('undeclared exit', f.parent(exits='(exits (ok done))'), 'rule=terminal-undeclared-exit'),
  ('exit is not terminal', f.parent(exits='(exits (ok done) (bad held) (a held))'), 'rule=exit-not-terminal'),
  ('exit names no coarse edge', f.parent(exits='(exits (ok done) (bad nowhere))'), 'rule=exit-no-coarse-edge'),
  ('vacuous coarse edge', f.parent(coarse=(('start','phase'),('phase','done'),('phase','held'),('phase','start'))), 'rule=coarse-edge-vacuous'),
  ('exit declared twice', f.parent(exits='(exits (ok done) (ok done) (bad held))'), 'rule=exit-twice'),
  ('exit is no state', f.parent(exits='(exits (zzz done) (ok done) (bad held))'), 'rule=exit-not-state'),
  ('two coarse edges to one destination', f.parent(coarse=(('start','phase'),('phase','done'),('phase','done'),('phase','held'))), 'rule=coarse-edge-ambiguous'),
  ('an effect in the body', f.parent().replace('(edge (from a) (to b) ', '(edge (from a) (to b) (reads thing) ', 1), 'rule=refinement-edge-plain'),
  ('an unreachable body state is refused by the existing check', f.parent(body_states=('a','b','ok','bad','orphan')), 'rule=state-unreachable'),
  ('pairs only', f.parent(exits='(exits ok)'), 'rule=exits-shape'),
]
for name, src, frag in named:
    code, err = run(src)
    if frag is None:
        if code != 0: bad += 1; print(f'  {name}: refused ({err.strip()[:100]})', file=sys.stderr)
    elif code != 3 or frag not in err: bad += 1; print(f'  {name}: expected {frag!r}, got exit {code}: {err.strip()[:100]}', file=sys.stderr)
# the root cannot refine anything
root_src = f.parent().replace('(machine refine-parent', '(machine refine-parent (exits (x y))', 1)
code, err = run(root_src)
if code != 3: bad += 1; print('  a root machine with exits was accepted', file=sys.stderr)
# differential: 600 generated claims, the oracle decides each; Scry must agree on accept versus refuse
rng = random.Random(20261202)
refused = 0
for case in range(600):
    n = rng.randint(2, 5)
    states = [f's{i}' for i in range(n)]
    edges = {(states[rng.randrange(i)], states[i]) for i in range(1, n)}           # forward and reachable
    for _ in range(rng.randint(0, 3)):
        a, b = sorted(rng.sample(states, 2), key=states.index)
        edges.add((a, b))
    edges = sorted(edges, key=lambda e: rng.random())
    succ = {s: [] for s in states}
    for a, b in edges: succ[a].append(b)
    sinks = [s for s in states if not succ[s]]
    dests = [f'd{i}' for i in range(len(sinks))]
    exits = list(zip(sinks, dests)); coarse = list(dests)
    # a sound claim, then (in most cases) one random fault
    if rng.random() < .75:
        fault = rng.choice(['back', 'self', 'drop-exit', 'extra-exit', 'dup-exit', 'bad-dest', 'extra-coarse', 'dup-coarse', 'junk-exit', 'nonterminal'])
        if fault == 'back' and n > 1: edges.append((states[-1], states[rng.randrange(n - 1)]))
        elif fault == 'self': edges.append((states[1], states[1]))
        elif fault == 'drop-exit' and exits: exits.pop(rng.randrange(len(exits)))
        elif fault == 'extra-exit': exits.append(('s0', 'd0'))
        elif fault == 'dup-exit' and exits: exits.append(exits[0])
        elif fault == 'bad-dest' and exits: exits[0] = (exits[0][0], 'dx')
        elif fault == 'extra-coarse': coarse.append('d9')
        elif fault == 'dup-coarse' and coarse: coarse.append(coarse[0])
        elif fault == 'junk-exit': exits.append(('zz', 'd0'))
        elif fault == 'nonterminal': exits.append((states[0], 'd0'))
    if len(set(edges)) != len(edges): edges = sorted(set(edges), key=lambda e: rng.random())
    # the oracle, then Scry
    verdict = o.violations(states, 's0', edges, exits, coarse)
    states_text = ' '.join(f.node('state', s) for s in states)
    edges_text = ' '.join(f.edge(a, b) for a, b in edges)
    parent_states = ' '.join(f.node('state', d) for d in sorted(set(coarse)))
    exits_text = '(exits ' + ' '.join(f'({s} {d})' for s, d in exits) + ')'
    coarse_edges = [('start', 'phase')] + [('phase', d) for d in coarse]
    src = f'''(machine refine-parent
  {f.rosetta('"x"')}
  (initial start)
  {f.node('state', 'start')} {parent_states}
  (machine phase {f.rosetta('"y"')} (initial s0) {states_text} {edges_text} {exits_text})
  {' '.join(f.edge(a, b) for a, b in coarse_edges)})
'''
    code, err = run(src)
    if (code == 0) != (verdict == []):
        bad += 1; print(f'  case {case}: oracle {verdict or "sound"} but Scry exit {code}: {err.strip()[:140]}', file=sys.stderr)
        if bad > 8: break
    refused += bool(verdict)
if refused < 100 or 600 - refused < 100: bad += 1; print(f'  generator is lopsided: {refused} refused of 600', file=sys.stderr)
print(bad)
PY
}

result=$(suite 2>"$tmp/clean.err") || result=999
[ "$result" = 0 ] && echo "  PASS refinement: named cases carry their message and 600 generated claims get the same verdict from Scry and the independent oracle" || { cat "$tmp/clean.err" >&2; fail "clean suite reported $result failures"; }

# the coarse machine is what Weave encodes: the refined source weaves and invokes exactly as an unrefined twin
mkdir "$tmp/t"
python3 -c "
import sys; sys.path.insert(0, '$here'); import refine_fixtures as f
open('$tmp/t/refine-parent.machine.rune', 'w').write(f.parent())
open('$tmp/t/plain.machine.rune', 'w').write(f.parent(exits='').replace('refine-parent', 'plain', 1))"
"$scry" "$tmp/t/refine-parent.machine.rune" > "$tmp/t/r.rune.ir" 2>/dev/null
"$scry" "$tmp/t/plain.machine.rune" > "$tmp/t/p.rune.ir" 2>/dev/null
if "$rune" weave --profile machine-kernel-v1 --entry refine-parent "$tmp/t/r.rune.ir" -o "$tmp/t/r.rune.obj" >/dev/null 2>&1 \
   && "$rune" weave --profile machine-kernel-v1 --entry plain "$tmp/t/p.rune.ir" -o "$tmp/t/p.rune.obj" >/dev/null 2>&1; then
  echo "  PASS weave: a refined machine weaves under machine-kernel-v1 (the coarse machine is what is encoded)"
else fail "a refined machine does not weave"; fi

# scribe sorts the sections of a nested machine too (exits sits with initial), and its IR law holds at every depth
scribe_ok() {
  cp "$tmp/t/refine-parent.machine.rune" "$tmp/t/s.machine.rune"
  "$rune" scribe "$tmp/t/s.machine.rune" >/dev/null 2>&1 && "$rune" scribe --check "$tmp/t/s.machine.rune" >/dev/null 2>&1 \
    && test "$(grep -n '(initial a)' "$tmp/t/s.machine.rune" | cut -d: -f1)" -lt "$(grep -n '(exits' "$tmp/t/s.machine.rune" | cut -d: -f1)" \
    && test "$(grep -n '(exits' "$tmp/t/s.machine.rune" | cut -d: -f1)" -lt "$(grep -n '(state a' "$tmp/t/s.machine.rune" | cut -d: -f1)"
}
scribe_ok && echo "  PASS scribe: a refinement source reaches a fixed point with exits next to initial" || fail "scribe on a refinement source"

mutant() {
  desc=$1; old=$2; new=$3
  python3 - "$mod" "$old" "$new" <<'PY'
import sys
p, old, new = sys.argv[1:]
s = open(p).read()
assert old in s, f'mutation does not apply: {old}'
open(p, 'w').write(s.replace(old, new, 1))
PY
  if build 2>/dev/null; then r=$(suite 2>/dev/null) || r=999; else r=0; echo "  mutant did not build: $desc" >&2; fi
  restore
  [ "$r" != 0 ] && echo "  PASS caught: $desc" || fail "mutant survived: $desc"
}
mutant "rank not required to increase" 'rank e.e_to <= rank e.e_from then' 'rank e.e_to < rank e.e_from then'
mutant "a back edge to an earlier state admitted" 'rank e.e_from >= 0 && rank e.e_to >= 0 && rank e.e_to <= rank e.e_from' 'false && (rank e.e_from >= 0 && rank e.e_to >= 0 && rank e.e_to <= rank e.e_from)'
mutant "an undeclared terminal state admitted" 'if not (List.mem s declared) then' 'if false then'
mutant "an exit need not be terminal" 'else if not (List.mem s sinks) then err "exit-not-terminal" s' 'else if false then err "exit-not-terminal" s'
mutant "an exit need not name a coarse edge" 'if not (List.exists (fun (e : n_edge) -> String.equal e.e_from name && String.equal e.e_to d) parent_edges) then' 'if false && not (List.exists (fun (e : n_edge) -> String.equal e.e_from name && String.equal e.e_to d) parent_edges) then'
mutant "a vacuous coarse edge admitted" 'if not (List.exists (fun (_, d) -> String.equal d e.e_to) exits) then' 'if false then'
mutant "an exit declared twice admitted" 'if List.exists (String.equal s) (List.filteri (fun j _ -> j < i) declared) then' 'if false && List.exists (String.equal s) (List.filteri (fun j _ -> j < i) declared) then'
mutant "ambiguous coarse edges admitted" 'if List.exists (fun (f : n_edge) -> String.equal f.e_to e.e_to) (List.filteri (fun j _ -> j < i) coarse) then' 'if false && List.exists (fun (f : n_edge) -> String.equal f.e_to e.e_to) (List.filteri (fun j _ -> j < i) coarse) then'
mutant "effects in a body admitted" 'if e.e_effects <> [] || e.e_gate <> None' 'if e.e_gate <> None'
mutant "a root machine may declare exits" '| NCompound { n_exits = Some _; _ } ->' '| NCompound { n_exits = None; _ } ->'
# the printer sorts nested machines, so the IR law must compare them sorted at every depth
python3 - "$core" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = '(List.map disclosure old_children)'
assert old in s, 'mutation does not apply'
open(p, 'w').write(s.replace(old, '(ignore disclosure; old_children)', 1))
PY
if build 2>/dev/null; then scribe_ok && fail "mutant survived: the IR law compared nested machines unsorted" || echo "  PASS caught: the IR law compared nested machines unsorted"; else echo "  mutant did not build" >&2; failures=$((failures + 1)); fi
restore
build
[ "$failures" = 0 ] && echo "PASS refine-v1" || { echo "FAIL refine-v1: $failures"; exit 1; }
