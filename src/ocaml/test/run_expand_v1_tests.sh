#!/bin/sh
# Level 0 of the machine-data surface (req/machine-data-surface-v1.md): the finite generator in Scry.
# Scry's IR for a source written with `for` equals Scry's IR for the same machine expanded by an independent oracle
# (expand_oracle.py); every refusal case is refused by Scry (exit 3, no IR) and, unless it is caught later by Scry's
# own checks, by the oracle; and each injected fault in the expander is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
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
for n in (1, 2, 3, 5, 8):
    src = f.schemas(n)
    a = run(src, 'expand-schemas.machine.rune', f'{work}/sfor{n}')
    b = run(o.expand(src), 'expand-schemas.machine.rune', f'{work}/sflat{n}')
    if a[0] != 0 or a[0] != b[0] or a[1] != b[1]: bad += 1; print(f'  schemas {n}: IR differs from the oracle expansion ({a[2].strip()[:100]})', file=sys.stderr)
# alpha invariance: renaming every binder and parameter consistently, even to words the source uses as literals, changes nothing
for n in (2, 5):
    a = run(f.chain(n), 'expand-chain.machine.rune', f'{work}/alpha-a{n}')
    b = run(f.chain(n, i='cell', k='state'), 'expand-chain.machine.rune', f'{work}/alpha-b{n}')
    if a[0] != 0 or a[0] != b[0] or a[1] != b[1]: bad += 1; print(f'  alpha chain {n}: renaming the binders changed the IR ({b[2].strip()[:100]})', file=sys.stderr)
    a = run(f.schemas(n), 'expand-schemas.machine.rune', f'{work}/alpha-sa{n}')
    b = run(f.schemas(n, p='left', r='state', c='edge', ks='q', frm='b', i='cell', k='a'), 'expand-schemas.machine.rune', f'{work}/alpha-sb{n}')
    if a[0] != 0 or a[0] != b[0] or a[1] != b[1]: bad += 1; print(f'  alpha schemas {n}: renaming the binders changed the IR ({b[2].strip()[:100]})', file=sys.stderr)
cases = [(name, make, frag, f.chain()) for name, (make, frag) in f.REFUSALS.items()] + \
        [(name, make, frag, f.schemas()) for name, (make, frag) in f.SCHEMA_REFUSALS.items()]
for name, make, fragment, base in cases:
    src = make(base)
    assert src != base, name
    code, out, err = run(src, 'expand-chain.machine.rune' if base == f.chain() else 'expand-schemas.machine.rune', f'{work}/r-{name}')
    after = fragment.startswith('AFTER:')
    if code != 3 or out != '': bad += 1; print(f'  {name}: Scry did not refuse (exit {code})', file=sys.stderr)
    elif not after and fragment not in err: bad += 1; print(f'  {name}: Scry refused for another reason: {err.strip()[:120]}', file=sys.stderr)
    elif after and fragment[6:] not in err: bad += 1; print(f'  {name}: expected a later refusal naming {fragment[6:]}: {err.strip()[:120]}', file=sys.stderr)
    try:
        o.expand(src); refused = False
    except o.Refused: refused = True
    if refused == after: bad += 1; print(f'  {name}: oracle verdict differs ({refused})', file=sys.stderr)
print(bad)
PY
}

result=$(suite 2>"$tmp/clean.err") || result=999
[ "$result" = 0 ] && echo "  PASS generator: Scry IR equals the independent oracle's expansion on ten sizes (generators and schemas), and every refusal case is refused" || { cat "$tmp/clean.err" >&2; fail "clean suite reported $result failures"; }

# the words schema and use are generator forms of a machine source only: a config that uses `schema` as a data clause is untouched
suite_config() { "$scry" "$root/fsm/rune-lowering-catalogue-v1.config.rune" >/dev/null 2>&1; }
suite_config && echo "  PASS config: a source that uses the word schema as data is not a generator source" || fail "the catalogue config is refused"

# scribe keeps a generator where the forms it splices belong: scrambling the layout and the section order of a source
# written with `for`, then scribing, gives the same bytes as scribing the source itself, and the verdict is idempotent
rune="$ocaml/_build/default/frontdoor/rune.exe"
for fixture in chain schemas; do
  name=expand-$fixture
  mkdir "$tmp/s1$fixture" "$tmp/s2$fixture"
  python3 -c "import sys; sys.path.insert(0, '$here'); import expand_fixtures as f; open('$tmp/s1$fixture/$name.machine.rune', 'w').write(f.$fixture())"
  python3 "$here/uglify.py" "$tmp/s1$fixture/$name.machine.rune" "$tmp/s2$fixture/$name.machine.rune"
  "$rune" scribe "$tmp/s1$fixture/$name.machine.rune" >/dev/null 2>&1 && "$rune" scribe "$tmp/s2$fixture/$name.machine.rune" >/dev/null 2>&1 \
    && cmp -s "$tmp/s1$fixture/$name.machine.rune" "$tmp/s2$fixture/$name.machine.rune" \
    && "$rune" scribe --check "$tmp/s1$fixture/$name.machine.rune" >/dev/null 2>&1 \
    && echo "  PASS scribe: the $fixture source reaches the same canonical bytes from a scrambled layout" \
    || fail "scribe does not canonicalize the $fixture source"
done

mutant() {
  desc=$1; old=$2; new=$3
  python3 - "$mod" "$old" "$new" <<'PY'
import sys
p, old, new = sys.argv[1:]
s = open(p).read()
assert old in s, f'mutation does not apply: {old}'
open(p, 'w').write(s.replace(old, new))
PY
  if build 2>/dev/null; then r=$(suite 2>/dev/null) || r=999; suite_config || r=config-refused; else r=0; echo "  mutant did not build: $desc" >&2; fi
  restore
  [ "$r" != 0 ] && echo "  PASS caught: $desc" || fail "mutant survived: $desc"
}
mutant "range upper bound off by one" 'List.init (h - l + 1)' 'List.init (h - l)'
mutant "range ignores its lower bound" "(fun k -> string_of_int (l + k))" "(fun k -> string_of_int k)"
mutant "a use may state any kind" 'if schema.kind <> kind then' 'if false then'
mutant "lockstep sizes not compared" 'if List.exists (fun c -> List.length c <> n) columns then' 'if false then'
mutant "variable shadowing admitted" 'if List.mem_assoc v env then refuse' 'if false then refuse'
mutant "subtraction below zero admitted" 'if r < 0 || r > max_generated' 'if r > max_generated'
mutant "nesting depth unbounded" 'depth + 1 > max_depth' 'depth + 1 > 99'
mutant "forms bound not enforced" 'if st.generated + n > max_generated then' 'if false then'
mutant "iteration bound not enforced" 'if st.iterations + n > max_iterations then' 'if false then'
mutant "unbound variable passes through" '| Some (Dom _) -> refuse a "%s is a range or a set: it can only be iterated or passed on" a
      | None -> refuse a "unbound variable %s" a)' '| Some (Dom _) -> refuse a "%s is a range or a set: it can only be iterated or passed on" a
      | None -> Sexp.Atom a)'
mutant "a bare atom is read as a variable" '| Sexp.Atom _ -> form' '| Sexp.Atom a -> (match List.assoc_opt a env with Some (Scalar v) -> Sexp.Atom v | _ -> form)'
mutant "mixed-kind generator admitted" '(List.concat_map (kinds st) body) with
       | [ _ ] -> ()' '(List.concat_map (kinds st) body) |> List.filteri (fun i _ -> i = 0) with
       | [ _ ] -> ()'
mutant "reversed range admitted" 'if l > h then refuse' 'if false then refuse'
mutant "builder result not checked" 'then refuse b "(name ...): parts must be non-empty plain atoms"' 'then ()'
mutant "a schema may use a later schema" 'if not (List.mem_assoc n st.defs) then refuse' 'if false then refuse'
mutant "use arity not checked" 'if List.length args <> List.length schema.params then' 'if false then'
mutant "schema kind not checked" '| [ k ] when k = kind -> ()' '| _ when true -> ()'
mutant "instantiation depth unbounded" 'ud + 1 > max_use_depth' 'ud + 1 > 99'
mutant "a scalar is accepted as a range" '| Some (Scalar _) -> refuse a "%s is a scalar, not a range or a set" a' '| Some (Scalar _) -> Sexp.List [ Sexp.Atom "set" ]'
mutant "schema is reserved in every source" 'else if st.machine && is_schema item then begin' 'else if is_schema item then begin'
mutant "a schema defined twice" 'if List.mem_assoc name st.defs then refuse' 'if false then refuse'
build
[ "$failures" = 0 ] && echo "PASS expand-v1" || { echo "FAIL expand-v1: $failures"; exit 1; }
