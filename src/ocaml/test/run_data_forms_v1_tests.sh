#!/bin/sh
# Level 3, step 2: the Scry grammar of the data forms (fsm/rune-scry-data-forms-v1): (component NAME (u N)|(enum ...)),
# (next C EXPR) with (old C) and (atom NAME OPERAND ...), and the scrutinee (on-value C SET). Scry types them locally, with no
# catalogue and no table. Tests: an independent oracle (data_oracle.py, on Python integers) and Scry agree on the law set of
# 400 lawful and 1200 faulted generated machines; named cases carry the stated message; Scribe keeps the layout and the IR;
# the kernel Weave and the Rust projection refuse a machine that carries data and weave the same machine without it; the IR of
# a source without the forms has none of it; each check in Scry, removed, is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
scry="$ocaml/_build/default/scry.exe"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./scry.exe ./frontdoor/rune.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # quiet = 1 for mutant runs
  python3 - "$scry" "$rune" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, random, subprocess, shutil, collections
scry, rune, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import data_fixtures as f, data_oracle as o
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
path = os.path.join(work, 'data-demo.machine.rune')
def run(src, name=None):
    open(path, 'w').write(src)
    p = subprocess.run([scry, path], capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr
bad = 0
def note(msg):
    global bad; bad += 1; print('  ' + msg, file=sys.stderr)
    if __import__('os').environ.get('MUTANT_CHILD'): sys.exit(1)   # a mutant run ends at the first difference
log = (lambda m: None) if quiet == '1' else print
# 1. the generated machines: the oracle decides the law set, Scry must name exactly those laws
rng = random.Random(20261203)
seen = collections.Counter(); lawful = 0
for case in range(1600):
    sp = f.lawful(rng)
    fault = None
    if case >= 400:
        sp, fault = f.with_fault(rng, sp)
    orng = random.Random(case)
    if case % 3 == 0 and fault is None: sp = f.with_output(orng, sp)
    if case % 5 == 0 and fault is None:
        sp, fault = f.with_output_fault(orng, sp)
    brng = random.Random(case + 7000000)
    if case % 4 == 1 and fault is None: sp = f.with_bytes(brng, sp)
    if case % 9 == 4 and fault is None: sp, fault = f.with_byte_fault(brng, sp)
    want = o.violations(sp)
    code, out, err = run(f.source(sp))
    if not want:
        lawful += 1
        if code != 0: note(f'case {case}: a lawful machine was refused: {err.strip()[:160]}')
    else:
        if code != 3: note(f'case {case}: fault {fault} was accepted (the oracle names {sorted(want)})'); continue
        got, unknown = o.categories(err)
        if got != want or unknown: note(f'case {case} fault {fault}: oracle {sorted(want)} against Scry {sorted(got)} {unknown[:1]}')
        seen.update(want)
need = set(o.FRAGMENTS) - {'scrut-form'}
missing = sorted(need - set(seen))
if missing: note(f'the generator never produced these laws: {missing}')
log(f'  {lawful} lawful machines accepted, {sum(seen.values())} violations over {len(seen)} laws named by the oracle and by Scry alike')
# 2. named cases
base = f.lawful(random.Random(7))
sound = dict(input=None, comps=[('a', ('u', 8)), ('b', ('u', 8)), ('phase', ('enum', ['load', 'mix', 'done']))], states=['s0', 's1', 's2'],
             edges=[dict(frm='s0', to='s1', nexts=[('a', ('lit', '200')), ('phase', ('lit', 'mix'))], onvalue=None),
                    dict(frm='s1', to='s2', nexts=[('b', ('atom', 'add8', [('old', 'a'), ('lit', '3')])), ('phase', ('lit', 'done'))], onvalue=('phase', ('set', ['mix']))),
                    dict(frm='s1', to='s2', nexts=[], onvalue=('phase', ('set', ['load', 'done'])))])
src = f.source(sound)
code, ir, err = run(src)
if code != 0: note(f'the sound machine was refused: {err.strip()[:160]}')
else:
    for must in ['(components (component a (u 8)) (component b (u 8)) (component phase (enum load mix done)))',
                 '(data (next a 200) (next phase mix))', '(data (on-value phase (set mix)) (next b (atom add8 (old a) 3)) (next phase done))']:
        if ' '.join(ir.split()).find(must) < 0: note(f'the IR lacks {must}')
code2, ir2, _ = run(src)
if ir != ir2: note('the IR is not deterministic')
# writes sort by component in the IR whatever their authored order
swapped = src.replace('(next a 200) (next phase mix)', '(next phase mix) (next a 200)')
if run(swapped)[1] != ir and ' '.join(run(swapped)[1].split()).find('(data (next a 200) (next phase mix))') < 0: note('the writes of an edge are not sorted by component in the IR')
named = [
  ('a component in a state', src.replace('(state s0 (rosetta', '(state s0 (component z (u 1)) (rosetta', 1), 'immobile'),
  ('a component with no type', src.replace('(component b (u 8))', '(component b)'), 'a component is (component NAME TYPE)'),
  ('an outer on-value of the wrong shape', src.replace('(on-value phase (set mix))', '(on-value phase)'), 'rule=scrutinee-shape'),
  ('a write of the wrong shape', src.replace('(next b (atom', '(next (atom', 1), 'rule=write-shape'),
  ('a component on a nested machine', src.replace('(initial s0)', '(initial s0)\n  (machine inner (rosetta (intent "x") (values exact-input) (outcomes "x") (who "w") (what "w") (when "w") (where "w") (why "w") (how "w") (extent "w") (examples "w")) (initial i0) (component z (u 1)) (state i0 (rosetta (intent "x") (values exact-input) (outcomes "x") (who "w") (what "w") (when "w") (where "w") (why "w") (how "w") (extent "w") (examples "w"))))', 1), 'belong to the root machine'),
]
for name, text, frag in named:
    code, _, err = run(text)
    if code != 3 or frag not in err: note(f'{name}: expected {frag!r}, got exit {code}: {err.strip()[:140]}')
# a plain machine has none of it in its IR
plain = f.source(dict(input=None, comps=[], states=['s0', 's1'], edges=[dict(frm='s0', to='s1', nexts=[], onvalue=None)]))
code, ir, err = run(plain)
if code != 0 or 'component' in ir or '(data' in ir: note(f'a machine without data forms carries data in its IR ({code} {err.strip()[:100]})')
# 3. scribe: canonical layout puts the components with the declarations, and Scry proves the IR is unchanged
open(path, 'w').write(src)
subprocess.run([rune, 'scribe', path], check=True)
formatted = open(path).read()
if subprocess.run([rune, 'scribe', '--check', path], capture_output=True).returncode != 0: note('scribe is not idempotent on a data machine')
lines = formatted.split('\n')
first_state = next(i for i, l in enumerate(lines) if l.startswith('  (state '))
if not all(any(l.startswith(f'  (component {c} ') for l in lines[:first_state]) for c in ('a', 'b', 'phase')): note('scribe does not place the components before the states')
# 4. the kernel Weave and the Rust projection refuse a machine that carries data; the same machine without it weaves
def tool(*argv):
    p = subprocess.run(list(argv), capture_output=True); return p.returncode
shutil.copy(path, os.path.join(work, 'x.rune'))
word = dict(input=4, comps=[('acc', ('u', 32)), ('w', ('u', 32))], states=['read', 'add', 'fin'],
            edges=[dict(frm='read', to='add', nexts=[('w', ('symbol',))], onvalue=None, label=('any',)),
                   dict(frm='read', to='fin', nexts=[], onvalue=None, label=('end',)),
                   dict(frm='add', to='read', nexts=[('acc', ('atom', 'add32', [('old', 'acc'), ('old', 'w')]))], onvalue=None, label=None)])
code, wir, werr = run(f.source(word))
if code != 0: note(f'the word-folding machine with an any label and (symbol) was refused: {werr.strip()[:160]}')
elif '(input (symbol word any))' not in ' '.join(wir.split()) or '(data (next w (symbol)))' not in ' '.join(wir.split()): note('the IR of the word-folding machine lacks its any label or its symbol read')
for label, text in (('data', src), ('input', f.source(word)), ('control', plain)):
    nm = 'data-demo'
    open(os.path.join(work, 'm.rune'), 'w').write(text)
    if os.path.exists(os.path.join(work, 'm.rune.ir')): os.remove(os.path.join(work, 'm.rune.ir'))
    subprocess.run([rune, 'scry', os.path.join(work, 'm.rune'), '-o', os.path.join(work, 'm.rune.ir')], check=True)
    obj = os.path.join(work, f'{label}.rune.obj')
    if os.path.exists(obj): os.remove(obj)
    rc = tool(rune, 'weave', '--profile', 'machine-kernel-v1', '--entry', nm, os.path.join(work, 'm.rune.ir'), '-o', obj)
    if label != 'control' and (rc == 0 or os.path.exists(obj)): note(f'the kernel Weave admitted a machine that carries data ({label})')
    if label == 'control' and (rc != 0 or not os.path.exists(obj)): note('the kernel Weave refused the same machine without data')
    rs = os.path.join(work, 'rs-' + label)
    rc = tool(rune, 'weave', '--target', 'rust', '--out-dir', rs, os.path.join(work, 'm.rune.ir'))
    if label != 'control' and rc == 0: note(f'the Rust projection admitted a machine that carries data ({label})')
print(f'  {bad} problems' if bad and quiet != '1' else '', end='')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./scry.exe ./frontdoor/rune.exe"; modrel=src/ocaml/scry.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS data forms: Scry and the independent oracle name the same laws on 1600 generated machines; named cases, Scribe and the closed Weave refusals hold"; else fail "the data forms suite"; fi; fi

mutant "an output byte is not range checked" 'int_of_string l <= 255' 'int_of_string l <= 99999'
mutant "an output may read a component of any type" 'Out_copy c -> if comps.(c) <> U 8 then fail' 'Out_copy c -> if false && comps.(c) <> U 8 then fail' 1 src/ocaml/admission/data_admission.ml
mutant "a second output clause is admitted" '| _ -> Error (Node_error_at (Printf.sprintf "edge %s→%s has more than one (output …)" e_from e_to, e_from))' '| _ -> Ok []'
mutant "an output of one byte symbols checks no width" 'if sw <= max_symbol_bytes && sw <> 1 then fail "output-symbol-width"' 'if false && sw <= max_symbol_bytes && sw <> 1 then fail "output-symbol-width"' 1 src/ocaml/admission/data_admission.ml
mutant "a selected byte position is not range checked" 'if k < 0 || k >= n / 8 then fail "output-byte-outside"' 'if k < 0 || k >= 99 then fail "output-byte-outside"' 1 src/ocaml/admission/data_admission.ml
mutant "a byte of a component of any width is selected" '| U n when n >= 8 && n <= 64 && n mod 8 = 0 -> if k < 0' '| U n when n >= 8 && n <= 64 -> if k < 0' 1 src/ocaml/admission/data_admission.ml
mutant "N may be 100" 'int_of_string n <= 64 then' 'int_of_string n <= 100 then'
mutant "the range of a u N is off by one" 'let r = List.rev (dec1 digits) in' 'let r = List.rev (ignore dec1; digits) in'
mutant "no literal is range checked" 'match ty with CU n -> is_dec s && dec_le s (pow2m1_dec n) | CEnum names -> List.mem s names' 'match ty with CU _ -> is_dec s && (ignore pow2m1_dec; true) | CEnum names -> List.mem s names'
mutant "a component may be written twice" 'if List.mem w !seen then fail "component-written-twice"' 'if false && List.mem w !seen then fail "component-written-twice"' 1 src/ocaml/admission/data_admission.ml
mutant "an explicit keep is allowed" 'if c = w then fail "explicit-keep"' 'if false then fail "explicit-keep"' 1 src/ocaml/admission/data_admission.ml
mutant "a copy between types is allowed" 'else if comps.(c) <> ty then fail "copy-type-mismatch"' 'else if false && comps.(c) <> ty then fail "copy-type-mismatch"' 1 src/ocaml/admission/data_admission.ml
mutant "an atom may nest" '| Sexp.List (Sexp.Atom "atom" :: _) -> err "operand-nested-atom" "edge" (edge_ix e) [] at' '| Sexp.List (Sexp.Atom "atom" :: _) -> ()'
mutant "an empty enum is allowed" 'if names = [] then bad "component' 'if false && names = [] then bad "component'
mutant "an integer enum value is allowed" 'if List.exists is_dec names then bad' 'if false && List.exists is_dec names then bad'
mutant "a scrutinee may mix edges with and without" 'if has_v && has_n then err "state-mixed-value"' 'if false && has_v && has_n then err "state-mixed-value"'
mutant "a scrutinee may name two components" 'else if has_v && List.length (List.sort_uniq compare scrut) > 1 then err' 'else if false && has_v && List.length (List.sort_uniq compare scrut) > 1 then err'
mutant "a state may be scrutinised by the symbol and a component" 'else if has_v && has_s then err' 'else if false && has_v && has_s then err'
mutant "a reading state may leave an edge unlabelled" 'if comps <> [] && has_s && has_n then err' 'if false && comps <> [] && has_s && has_n then err'
mutant "an any edge may sit beside another symbol edge" '&& List.length symbol_edges > 1 then' '&& List.length symbol_edges > 99 then'
mutant "(symbol) is read with no input declared" '| Symbol ->
              (match symbol_width with
               | None -> fail "symbol-no-input" ix []' '| Symbol ->
              (match symbol_width with
               | None -> ()' 1 src/ocaml/admission/data_admission.ml
mutant "(symbol) is read on an unlabelled edge" '| Some _, (None | Some FEnd) -> err "symbol-unlabelled" "edge" (edge_ix e) [] at; None' '| Some input, (None | Some FEnd) -> Some (8 * input.fi_width)'
mutant "a symbol of more than 8 bytes is read as one value" 'if input.fi_width > 8 then (err "symbol-read-wide"' 'if false && input.fi_width > 8 then (err "symbol-read-wide"'
mutant "a symbol is copied into a component of any type" 'if sw <= max_symbol_bytes && ty <> U (8 * sw) then fail "symbol-write-width"' 'if false && sw <= max_symbol_bytes && ty <> U (8 * sw) then fail "symbol-write-width"' 1 src/ocaml/admission/data_admission.ml
mutant "an enum may take a range" '| Sexp.List (Sexp.Atom "range" :: _), CEnum _ -> err "enum-range"' '| Sexp.List (Sexp.Atom "range" :: _), CEnum _ when false -> err "enum-range"'
mutant "(symbol) is never accepted" '| Some _, Sexp.List [ Sexp.Atom "symbol" ] -> ignore (symbol_ok ())' '| Some _, Sexp.List [ Sexp.Atom "symbol" ] when false -> ignore (symbol_ok ())'
mutant "a nested machine may carry components" 'NCompound cb when cb.n_components <> [] ||' 'NCompound cb when false && cb.n_components <> [] ||'
mutant "a component may take a state name" 'if List.mem name state_names || List.mem name other_names then err "component-name-clash"' 'if false && (List.mem name state_names || List.mem name other_names) then err "component-name-clash"'
run_mutants
[ "$failures" = 0 ] && echo "PASS data-forms-v1" || { echo "FAIL data-forms-v1: $failures"; exit 1; }
