#!/bin/sh
# machine-compose-v1, slice 2 (req/machine-compose-v1.md): Scry accepts the form `(composition ...)` (suffix `.composition.rune`) and refuses what the source alone decides:
# a name used before it is defined, a name defined twice, a stage that is not declared, a cut or a maximum that is not a positive constant, a statement after the output,
# no output or two, a product without its cut, maximum and stream, a byte outside 0..255, an unknown clause, a missing rosetta, a name that is not one. What needs the plans of
# the stages (an instance wider than a stage, a stream of a run over its cut times its maximum, a symbol that is not one byte) is Weave's, and
# Scry accepts it; a slice past an input, a literal or the declared bound of a run, and a stream of inputs and literals over its cut times its maximum, the source alone decides. The verdicts are the oracle's (compose_ref.py parses the typed IR and the source to the same tree; its own refusals agree on the shared cases), and each
# mutant of the validator is caught by a source it must refuse.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET
  python3 - "$rune" "$root" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, subprocess, shutil
rune, root, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import compose_ref as cr
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
log = (lambda m: None) if quiet == '1' else print
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
src = open(os.path.join(here, 'fixtures', 'compose', 'container-cascade-v1.composition.rune')).read()
n = [0]
def scry(text, suffix='composition'):
    n[0] += 1; d = os.path.join(work, str(n[0])); os.makedirs(d)
    p = os.path.join(d, f'c.{suffix}.rune'); open(p, 'w').write(text); out = os.path.join(d, 'c.rune.ir')
    r = subprocess.run([rune, 'scry', p, '-o', out], capture_output=True)
    return r.returncode == 0, (open(out).read() if r.returncode == 0 else None)
ok, ir = scry(src)
if not ok: note('the cascade composition is refused by Scry'); sys.exit(1)
if cr.parse(ir) != cr.parse(src): note('the typed IR of a composition is not its source')
else: log('  PASS Scry accepts the cascade composition, and its typed IR parses to the tree of its source')
def mut(old, new, text=src):
    assert text.count(old) == 1, old
    return text.replace(old, new)
refuse = [
 ('a name used before it is defined', mut('(let body0 (run body (instance (cat bnum (zeros 16))) (stream tags) (bound 524288)))', '(let body0 (run body (instance (cat bnum (zeros 16))) (stream later) (bound 524288)))\n  (let later (run body (stream tags)))')),
 ('a name defined twice', mut('(let digest', '(let tags (run hash (stream pump)))\n  (let digest')),
 ('an input named like a stage', mut('(input snum (bytes 24))', '(input sig (bytes 24))')),
 ('a stage that is not declared', mut('(stage hash sha256-stream-v1)', '')),
 ('a product with a maximum of zero', mut('(max 32)', '(max 0)')),
 ('a cut that is not a constant', mut('(cut 16384)', '(cut n)')),
 ('a product without its maximum', mut('(max 32) ', '')),
 ('a statement after the output', mut('(output (cat body1 sigout))', '(output (cat body1 sigout))\n  (let late (run hash (stream pump)))')),
 ('no output', mut('(output (cat body1 sigout))', '')),
 ('two outputs', mut('(output (cat body1 sigout))', '(output body1)\n  (output (cat body1 sigout))')),
 ('a byte of 256', mut('(bytes 0 0 0 1 0 2 0 3 7)', '(bytes 0 0 0 1 0 2 0 3 256)')),
 ('an unknown clause', mut('(input snum (bytes 24))', '(input snum (bytes 24))\n  (frob x)')),
 ('a clause that does not belong to a run', mut('(let digest (run hash (stream body0) (bound 32)))', '(let digest (run hash (stream body0) (bound 32) (cut 4)))')),
 ('a slice of a non constant', mut('(slice digest 0 16)', '(slice digest n 16)')),
 ('a name that is not one', mut('(input snum (bytes 24))', '(input 1snum (bytes 24))')),
 ('an input without its bytes', mut('(input snum (bytes 24))', '(input snum 24)')),
 ('a value statement that uses a name before it is defined', mut('(let digest', '(let early (cat later pump))\n  (let later (slice pump 0 4))\n  (let digest')),
 ('a value statement that defines a name twice', mut('(let digest', '(let tags (slice pump 0 4))\n  (let digest')),
 ('a slice that ends beyond the declared bound of a run', mut('(slice digest 0 16)', '(slice digest 16 32)')),
 ('a slice that ends beyond an input', mut('(slice digest 0 16)', '(slice pump 399990 16)')),
 ('a product over a stream that its cut and maximum do not hold', mut('(let digest', '(let early (product hash (cut 4) (max 4) (stream (slice pump 0 20))))\n  (let digest')),
 ('a product over an input that its cut and maximum do not hold', mut('(let digest', '(let early (product hash (cut 4) (max 4) (stream identity)))\n  (let digest')),
 ('a missing rosetta', src[:src.index('  (rosetta')] + src[src.index('  (stage frame'):]),
]
for why, text in refuse:
    ok, _ = scry(text)
    if ok: note(f'Scry accepts {why}')
    else: log(f'  PASS Scry refuses {why}')
# what needs the plans of the stages is Weave's: Scry accepts it, and the reference refuses it with the plans
weave_level = [
 ('an instance wider than the stage', mut('(instance (cat bnum (zeros 16)))', '(instance (cat bnum (zeros 400)))')),
 ('a stream of a run over its cut times its maximum (a run is as long as its plan says, below what it declares)', mut('(cut 16384)', '(cut 256)')),
]
for why, text in weave_level:
    ok, _ = scry(text)
    if not ok: note(f'Scry refuses {why}, which needs the plans of the stages')
    else: log(f'  PASS Scry accepts {why} (Weave refuses it with the plans)')
# a value statement (let NAME BYTES) is a statement of the form, and its name is defined for the statements after it
okv, _ = scry(mut('(let digest', '(let first4 (slice pump 0 4))\n  (let digest').replace('(output (cat body1 sigout))', '(output (cat body1 sigout first4))'))
if not okv: note('Scry refuses a value statement and the use of its name')
else: log('  PASS Scry accepts a value statement and the use of its name')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/scry.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS Scry composition: the form is accepted and every refusal of the source alone is made"; else fail "the Scry composition suite"; fi; fi

mutant "a name used before it is defined is accepted" 'if not (List.mem n defined) then (add "composition-used-before-defined"; (None, None))' 'if false && not (List.mem n defined) then (add "composition-used-before-defined"; (None, None))'
mutant "a name defined twice is accepted" 'if List.mem n !defined || List.mem n !stages then add "composition-defined-twice"' 'if false && (List.mem n !defined || List.mem n !stages) then add "composition-defined-twice"'
mutant "a stage that is not declared is accepted" 'if not (List.mem st !stages) then add "composition-stage-undeclared"' 'if false && not (List.mem st !stages) then add "composition-stage-undeclared"'
mutant "a cut or a maximum of zero is accepted" 'if x = 0 then add "composition-option-positive"' 'if x < 0 then add "composition-option-positive"'
mutant "a statement after the output is accepted" 'when !after_output ->' 'when false ->'
# (a second output is also a statement after the first, so the count of outputs is decided for none; the check of two is not a separate mutant)
mutant "no output is accepted" 'if !outputs <> 1 then' 'if !outputs > 1 then'
mutant "a product without its clauses is accepted" 'if k = "product" && not (List.mem "cut" !seen' 'if false && not (List.mem "cut" !seen'
mutant "a byte of 256 is accepted" 'number b && int_of_string b < 256' 'number b'
mutant "an unknown clause is accepted" '~allowed:[ "rosetta"; "stage"; "input"; "let"; "output" ] body with' '~allowed:[ "rosetta"; "stage"; "input"; "let"; "output"; "frob" ] body with'
mutant "the name of a value statement is not defined" 'benv := (n, expr !defined e) :: !benv; define n' 'benv := (n, expr !defined e) :: !benv; ignore n'
mutant "a slice past its source is accepted" 'Some u when o + l > u -> addf' 'Some u when false && o + l > u -> addf'
mutant "a product stream over its cut and maximum is accepted" 'Some st when k = "product" && !cutv > 0' 'Some st when false && k = "product" && !cutv > 0'
mutant "the declared bound of a run is not an upper bound" 'benv := (n, (!boundv, None)) :: !benv;' 'benv := (n, (None, None)) :: !benv;'
mutant "a run is as long as it declares" 'benv := (n, (!boundv, None)) :: !benv;' 'benv := (n, (!boundv, !boundv)) :: !benv;'
mutant "a slice is as long as its source" 'let (ub, _) = expr defined e1 in' 'let (_, ub) = expr defined e1 in'
run_mutants
[ "$failures" = 0 ] && echo "PASS scry-composition-v1" || { echo "FAIL scry-composition-v1: $failures"; exit 1; }
