#!/bin/sh
# Categorical completeness and bounded lattice closure (req/machine-data-completeness-audit-v1.md).
#   1. the reference definitions of every lattice and of the packed finite product satisfy their laws, exhaustively
#      over small carriers (idempotent, commutative, associative, absorption, bounds, closure, distributivity, Boolean
#      complement where claimed; the encoding is a bijection, a monoid homomorphism and refuses every non-canonical form);
#   2. each law check can fail: a mutated reference is caught;
#   3. the one lattice the toolchain implements today, the capability fold of (permits ...) across nested scopes, agrees
#      with the reference on generated machines, and an unknown, repeated or non-atom verb is a refusal, never dropped;
#   4. each injected fault in Scry's capability fold is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
ocaml="$root/src/ocaml"
scry="$ocaml/_build/default/scry.exe"
spec="$here/completeness_spec.py"
mod="$ocaml/scry.ml"
tmp=$(mktemp -d)
cp "$mod" "$tmp/scry.ml.orig"; cp "$spec" "$tmp/spec.orig"
restore() { cp "$tmp/scry.ml.orig" "$mod"; cp "$tmp/spec.orig" "$spec"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./scry.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

# 1. the laws
out=$(cd "$here" && python3 completeness_check.py) && echo "$out" && echo "  PASS laws: six structures are sound, exhaustively" || { echo "$out" >&2; fail "a law is violated in the reference"; }

# 2. each law check can fail
spec_mutant() {
  desc=$1; old=$2; new=$3
  python3 - "$spec" "$old" "$new" <<'PY'
import sys
p, old, new = sys.argv[1:]
s = open(p).read()
assert old in s, f'mutation does not apply: {old}'
open(p, 'w').write(s.replace(old, new, 1))
PY
  if (cd "$here" && python3 completeness_check.py >/dev/null 2>&1); then fail "spec mutant survived: $desc"; else echo "  PASS caught: $desc"; fi
  cp "$tmp/spec.orig" "$spec"
}
spec_mutant "capability meet taken as a union" 'return frozenset(a) & frozenset(b)' 'return frozenset(a) | frozenset(b)'
spec_mutant "the capability top does not absorb a join" 'if a is TOP or b is TOP: return TOP' 'if a is TOP: return b'
spec_mutant "the tier join takes the minimum" 'return TIERS[max(TIERS.index(a), TIERS.index(b))]' 'return TIERS[min(TIERS.index(a), TIERS.index(b))]'
spec_mutant "an ungrounded entry is the top" "if not grounds: return 'quantum'" "if not grounds: return 'axiom'"
spec_mutant "the evidence meet takes the maximum" 'return PHASES[min(PHASES.index(a), PHASES.index(b))]' 'return PHASES[max(PHASES.index(a), PHASES.index(b))]'
spec_mutant "a sequence of costs does not saturate" 'return min(a + b, CAP)' 'return a + b'
spec_mutant "adjacent intervals are not merged" 'if out and lo <= out[-1][1] + 1:' 'if out and lo <= out[-1][1]:'
spec_mutant "the complement loses the last segment" 'if nxt <= top: out.append((nxt, top))' 'pass'
spec_mutant "a set padding bit is accepted" "if any(ch == '1' for ch in bits[total:]): return None" "pass"
spec_mutant "an index at its state count is accepted" 'if v >= count: return None' 'pass'
spec_mutant "a component is wider than ceil(log2 states)" 'return max(0, (states - 1).bit_length())' 'return max(0, states.bit_length())'
spec_mutant "a wrong length is accepted" 'if len(data) != (total + 7) // 8: return None' 'pass'

# 3. the implemented lattice against the reference, on generated machines
suite() {
  python3 - "$scry" "$tmp/w" "$here" <<'PY'
import sys, os, random, shutil, subprocess, itertools
scry, work, here = sys.argv[1:]
sys.path.insert(0, here)
import completeness_spec as c, expand_fixtures as f
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
path = os.path.join(work, 'permits-machine.machine.rune')
KIND = {'reads': 'read', 'writes': 'write', 'creates': 'create', 'destroys': 'destroy'}
def permits(p): return '' if p is c.TOP else '(permits ' + ' '.join(sorted(p)) + ') '
def node(name, p): return f'(state {name} {permits(p)}{f.rosetta(chr(34) + name + chr(34))})'
def edge(a, b, verb): return f'(edge (from {a}) (to {b}) ({verb} thing) {f.rosetta(chr(34) + a + " to " + b + chr(34))})'
def run(src):
    open(path, 'w').write(src)
    p = subprocess.run([scry, path], capture_output=True, text=True)
    return p.returncode, p.stderr
bad = 0
rng = random.Random(20261202)
elements = c.p_elements()
for case in range(400):
    R, S, N, A = (rng.choice(elements) for _ in range(4))
    v1, v2 = rng.choice(list(KIND)), rng.choice(list(KIND))
    src = f"""(machine permits-machine {permits(R)}{f.rosetta('"x"')} (initial start)
  {node('start', S)} {node('done', c.TOP)}
  (machine phase {permits(N)}{f.rosetta('"y"')} (initial a) {node('a', A)} {node('b', c.TOP)} {edge('a', 'b', v2)})
  {edge('start', 'phase', v1)} (edge (from phase) (to done) {f.rosetta('"z"')}))
"""
    ok_root = KIND[v1] in c.norm(c.p_meet(R, S))
    ok_body = KIND[v2] in c.norm(c.p_meet(c.p_meet(R, N), A))
    code, err = run(src)
    if (code == 0) != (ok_root and ok_body):
        bad += 1; print(f'  case {case}: R={R} S={S} N={N} A={A} {v1} {v2}: expected {"accept" if ok_root and ok_body else "refuse"}, Scry exit {code}: {err.strip()[:120]}', file=sys.stderr)
        if bad > 6: break
# a verb that is unknown, repeated or not an atom is a refusal and never dropped
base = f"""(machine permits-machine {{P}}{f.rosetta('"x"')} (initial start) {node('start', c.TOP)} {node('done', c.TOP)} (edge (from start) (to done) {f.rosetta('"z"')}))
"""
for label, p, frag in [('unknown verb', '(permits frobnicate) ', 'rule=permits-verb-unknown'), ('unknown among known', '(permits read frobnicate) ', 'rule=permits-verb-unknown'),
                       ('repeated verb', '(permits read read) ', 'rule=permits-verb-twice'), ('a list', '(permits (read)) ', 'rule=permits-not-atom'),
                       ('an empty set is the bottom, not an error', '(permits) ', None)]:
    code, err = run(base.replace('{P}', p))
    if frag is None:
        if code != 0: bad += 1; print(f'  {label}: refused', file=sys.stderr)
    elif code != 3 or frag not in err: bad += 1; print(f'  {label}: expected {frag!r}, exit {code}: {err.strip()[:100]}', file=sys.stderr)
print(bad)
PY
}
result=$(suite 2>"$tmp/clean.err") || result=999
[ "$result" = 0 ] && echo "  PASS capability fold: Scry agrees with the reference on 400 generated nested machines; unknown, repeated and non-atom verbs refuse" || { cat "$tmp/clean.err" >&2; fail "differential reported $result failures"; }

# 4. each fault in the implementation is caught
scry_mutant() {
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
scry_mutant "the capability meet admits everything" 'Some (List.filter (fun v -> List.mem v ys) xs)' 'Some (List.filter (fun v -> List.mem v ys || true) xs)'
scry_mutant "the capability meet drops the identity of the top" '| None, x | x, None -> x' '| None, x | x, None -> ignore x; Some []'
scry_mutant "an unknown verb is silently dropped again" '| None -> Error (Rule_error ("permits-verb-unknown", "clause", i, [], v))' '| None -> go (i + 1) acc tl'
scry_mutant "a repeated verb is admitted" 'if List.mem k acc then' 'if false && List.mem k acc then'
build
[ "$failures" = 0 ] && echo "PASS completeness-v1" || { echo "FAIL completeness-v1: $failures"; exit 1; }
