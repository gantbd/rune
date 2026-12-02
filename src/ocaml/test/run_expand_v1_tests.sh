#!/bin/sh
# Level 0 of the machine-data surface (req/machine-data-surface-v1.md): the finite generator in Scry.
# Scry's IR for a source written with `for` equals Scry's IR for the same machine expanded by an independent oracle
# (expand_oracle.py); every refusal case is refused by Scry (exit 3, no IR) and, unless it is caught later by Scry's
# own checks, by the oracle; and each injected fault in the expander is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
scry="$ocaml/_build/default/scry.exe"
mod="$ocaml/rune_expand.ml"
tmp=$(mktemp -d)
cp "$mod" "$tmp/rune_expand.ml.orig"
restore() { cp "$tmp/rune_expand.ml.orig" "$mod"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./scry.exe ./frontdoor/rune.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

# one pass of the suite: prints the number of failed checks
suite() {
  python3 - "$scry" "$tmp/w" "$here" <<'PY'
import sys, os, subprocess, shutil
scry, work, here = sys.argv[1:]
sys.path.insert(0, here)
import expand_fixtures as f, expand_oracle as o
shutil.rmtree(work, ignore_errors=True)
bad = 0
def run(src, name, d):
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, name)
    open(p, 'w').write(src)
    r = subprocess.run([scry, p], capture_output=True, text=True)
    return r.returncode, r.stdout, r.stderr
for n in (1, 2, 3, 5, 8):
    src = f.chain(n)
    a = run(src, 'expand-chain.machine.rune', f'{work}/for{n}')
    b = run(o.expand(src), 'expand-chain.machine.rune', f'{work}/flat{n}')
    if a[0] != 0 or a[0] != b[0] or a[1] != b[1]: bad += 1; print(f'  chain {n}: IR differs from the oracle expansion', file=sys.stderr)
base = f.chain()
for name, (make, fragment) in f.REFUSALS.items():
    src = make(base)
    assert src != base, name
    code, out, err = run(src, 'expand-chain.machine.rune', f'{work}/r-{name}')
    after = fragment == 'AFTER'
    if code != 3 or out != '': bad += 1; print(f'  {name}: Scry did not refuse (exit {code})', file=sys.stderr)
    elif not after and fragment not in err: bad += 1; print(f'  {name}: Scry refused for another reason: {err.strip()[:120]}', file=sys.stderr)
    elif after and 'pair1' not in err: bad += 1; print(f'  {name}: expected a later refusal about the generated names: {err.strip()[:120]}', file=sys.stderr)
    try:
        o.expand(src); refused = False
    except o.Refused: refused = True
    if refused == after: bad += 1; print(f'  {name}: oracle verdict differs ({refused})', file=sys.stderr)
print(bad)
PY
}

result=$(suite 2>"$tmp/clean.err") || result=999
[ "$result" = 0 ] && echo "  PASS generator: Scry IR equals the independent oracle's expansion on five sizes, and every refusal case is refused" || { cat "$tmp/clean.err" >&2; fail "clean suite reported $result failures"; }

# scribe keeps a generator where the forms it splices belong: scrambling the layout and the section order of a source
# written with `for`, then scribing, gives the same bytes as scribing the source itself, and the verdict is idempotent
rune="$ocaml/_build/default/frontdoor/rune.exe"
mkdir "$tmp/s1" "$tmp/s2"
python3 -c "import sys; sys.path.insert(0, '$here'); import expand_fixtures as f; open('$tmp/s1/expand-chain.machine.rune', 'w').write(f.chain())"
python3 "$here/uglify.py" "$tmp/s1/expand-chain.machine.rune" "$tmp/s2/expand-chain.machine.rune"
"$rune" scribe "$tmp/s1/expand-chain.machine.rune" >/dev/null 2>&1 && "$rune" scribe "$tmp/s2/expand-chain.machine.rune" >/dev/null 2>&1 \
  && cmp -s "$tmp/s1/expand-chain.machine.rune" "$tmp/s2/expand-chain.machine.rune" \
  && "$rune" scribe --check "$tmp/s1/expand-chain.machine.rune" >/dev/null 2>&1 \
  && echo "  PASS scribe: a source written with for reaches the same canonical bytes from a scrambled layout" \
  || fail "scribe does not canonicalize a source written with for"

mutant() {
  desc=$1; old=$2; new=$3
  python3 - "$mod" "$old" "$new" <<'PY'
import sys
p, old, new = sys.argv[1:]
s = open(p).read()
assert old in s, f'mutation does not apply: {old}'
open(p, 'w').write(s.replace(old, new))
PY
  if build 2>/dev/null; then r=$(suite 2>/dev/null) || r=999; else r=0; echo "  mutant did not build: $desc" >&2; fi
  restore
  [ "$r" != 0 ] && echo "  PASS caught: $desc" || fail "mutant survived: $desc"
}
mutant "range upper bound off by one" 'List.init (h - l + 1)' 'List.init (h - l)'
mutant "zip sizes not compared" 'if List.length xs <> List.length ys then' 'if false then'
mutant "variable shadowing admitted" 'if List.mem_assoc v env then refuse' 'if false then refuse'
mutant "subtraction below zero admitted" 'if r < 0 || r > max_generated' 'if r > max_generated'
mutant "nesting depth unbounded" 'depth + 1 > max_depth' 'depth + 1 > 99'
mutant "expansion bound not enforced" 'if total > max_generated then' 'if false then'
mutant "unbound variable passes through" '| None -> refuse a "unbound loop variable %s" a' '| None -> Sexp.Atom a'
mutant "mixed-kind generator admitted" '(List.concat_map heads body) with' '(List.concat_map heads body) |> List.filteri (fun i _ -> i = 0) with'
mutant "reversed range admitted" 'if l > h then refuse' 'if false then refuse'
mutant "builder result not checked" 'then refuse b "(name ...): parts must be non-empty plain atoms"' 'then ()'
build
[ "$failures" = 0 ] && echo "PASS expand-v1" || { echo "FAIL expand-v1: $failures"; exit 1; }
