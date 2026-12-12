#!/bin/sh
# The closure of Scry admission over the atoms (fsm/rune-data-admission-shared-v1, state atoms-signed; req/machine-compose-v1.md, slice 8).
#
# The law: once Scry admits a machine there is nothing left to refuse on the language side. For the use of an atom that is a theorem
# over a finite domain, so it is checked on the whole domain of small shape and not on a sample:
#   - every use of an atom of the closed catalogue (or of a name outside it) of every operand count from one less to one more than its
#     signature, with every operand of a small set (literals, the old value of a component of each width, the symbol of a machine with
#     none, one byte or four, a view), written into a component of each width, is decided by Scry exactly as the independent oracle
#     (weave_data_oracle.py, which reads the catalogue with its own reader) decides it;
#   - every one that Scry admits is admitted by Weave, with the catalogue and receipts (soundness);
#   - every refusal names a rule of the closed list of atom rules and the edge;
#   - the verdict is a function of the source alone: Scry run again in other environments (locale, time zone, working directory, an
#     empty environment) writes the same bytes and the same refusal.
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
[ "${1:-}" = "--mutant" ] || [ "${1:-}" = "--suite" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET: 1 is the fail-fast run of the mutants (the first fault ends it)
  python3 - "$rune" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, re, itertools, subprocess, shutil
rune, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import data_fixtures as f, weave_data_oracle as o
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
def run(*a, **k): return subprocess.run(list(a), capture_output=True, timeout=120, **k)
def cfg(name):
    out = os.path.join(work, name + '.ir')
    run(rune, 'scry', os.path.join(here, '..', '..', '..', 'fsm', name), '-o', out)
    return out
CAT, REC = cfg('rune-lowering-catalogue-v1.config.rune'), cfg('rune-atom-receipts-v1.config.rune')
o.configure(open(CAT).read(), open(REC).read())
RULES = {'atom-no-operand', 'atom-unknown', 'atom-no-fixed-signature', 'atom-arity', 'atom-result-width', 'atom-operand-width', 'view-distinct', 'view-width', 'symbol-no-input'}
def edge(frm, to, **k): d = dict(frm=frm, to=to, nexts=[], onvalue=None, label=None); d.update(k); return d
COMPS = [('x', ('u', 8)), ('b', ('u', 1)), ('w', ('u', 32)), ('vb0', ('u', 8)), ('vb1', ('u', 8)), ('vb2', ('u', 8)), ('vb3', ('u', 8))]
def machine(target, ex, inp):
    if inp is None:
        return dict(input=None, comps=COMPS, states=['s0', 's1'], edges=[edge('s0', 's1', nexts=[(target, ex)])])
    return dict(input=inp, comps=COMPS, states=['s0', 's1', 's2'], edges=[
        edge('s0', 's1', nexts=[(target, ex)], label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))])
OPS = [('lit', '1'), ('lit', '4294967296'), ('old', 'x'), ('old', 'b'), ('old', 'w'), ('view', ['vb0', 'vb1', 'vb2', 'vb3']), ('symbol',)]
ATOMS = [('add32', 2), ('and1', 2), ('eq8', 2), ('not1', 1), ('add16c', 3), ('nosuch', 1)]
cases = []
for name, n in ATOMS:
    for k in sorted({max(n - 1, 0), n, n + 1}):
        # the whole product of the small operand set at the signature's own arity; one operand of each kind, repeated, at the others
        prods = itertools.product(OPS, repeat=k) if (k == n and k <= 2) or (k == n and name == 'add16c') else ([tuple([op] * k) for op in OPS] if k else [()])
        for ops in prods:
            has_sym = any(op == ('symbol',) for op in ops)
            for tgt in ('x', 'b', 'w'):
                for inp in ((None, 1, 4) if has_sym else (None,)):
                    cases.append((name, list(ops), tgt, inp))
refused = admitted = 0
sources = []
for i, (name, ops, tgt, inp) in enumerate(cases):
    sp = machine(tgt, ('atom', name, [list(op) if isinstance(op, tuple) else op for op in ops]), inp)
    sp['edges'] = [dict(e, nexts=[(c, (ex[0], ex[1], [tuple(x) if isinstance(x, list) and x and x[0] != 'vb0' and not isinstance(x[0], list) else x for x in ex[2]]) if ex[0] == 'atom' else ex) for c, ex in e['nexts']]) for e in sp['edges']]
    src = os.path.join(work, 'c.rune'); ir = src + '.ir'
    open(src, 'w').write(f.source(sp))
    if os.path.exists(ir): os.remove(ir)
    p = run(rune, 'scry', src, '-o', ir)
    want = o.refusal(sp)
    if (p.returncode == 0) == (want is not None):
        note(f'{name} {ops} into {tgt} (input {inp}): Scry {"admitted" if p.returncode == 0 else "refused"} and the oracle says {want!r}'); continue
    if p.returncode == 0:
        admitted += 1
        obj = os.path.join(work, 'c.rune.obj')
        if os.path.exists(obj): os.remove(obj)
        w = run(rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'data-demo', '--catalogue', CAT, '--receipts', REC, ir, '-o', obj)
        if w.returncode != 0: note(f'{name} {ops} into {tgt} (input {inp}): Scry admitted it and Weave refused: {w.stderr.decode()[:160]}')
    else:
        refused += 1
        m = re.search(r'rule=([a-z-]+);edge=1', p.stderr.decode('utf-8', 'replace'))
        if not m or m.group(1) not in RULES: note(f'{name} {ops} into {tgt} (input {inp}): the refusal names no atom rule on edge 1: {p.stderr.decode()[:160]!r}')
    if i % 7 == 0: sources.append((src, open(src).read()))
# the verdict is a function of the source: other environments, other working directories, the same bytes
envs = [dict(LC_ALL='C', TZ='UTC'), dict(LC_ALL='en_US.UTF-8', TZ='Asia/Tokyo', LANG='en_US.UTF-8'), dict()]
def verdict(text, env, cwd, clean):
    d = os.path.join(work, 'e'); shutil.rmtree(d, ignore_errors=True); os.makedirs(os.path.join(d, cwd))
    s = os.path.join(d, 'm.rune'); open(s, 'w').write(text)
    p = subprocess.run([rune, 'scry', s, '-o', s + '.ir'], capture_output=True, cwd=os.path.join(d, cwd), env=({'PATH': os.environ['PATH'], **env} if not clean else {}))
    return p.returncode, p.stdout, p.stderr.replace(d.encode(), b'D'), open(s + '.ir', 'rb').read() if os.path.exists(s + '.ir') else b''
def differs(a, b): return a != b
assert differs((0, b'', b'', b'a'), (0, b'', b'', b'b')), 'the comparison cannot see a difference'
seen = 0
for src, text in sources[:40]:
    first = verdict(text, envs[0], 'one', False)
    for env, cwd, clean in ((envs[1], 'two', False), (envs[2], 'three', True)):
        if differs(first, verdict(text, env, cwd, clean)): note(f'the verdict on {text[:60]!r} depends on the environment')
    seen += 1
if quiet != '1': print(f'  {len(cases)} uses of an atom decided as the oracle decides them: {admitted} admitted by Scry and Weave, {refused} refused by a named atom rule; {seen} verdicts equal in three environments')
if (admitted < 20 or refused < 100) and not os.environ.get('MUTANT_CHILD'): note(f'too few cases: {admitted} admitted, {refused} refused')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/admission/data_admission.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS every use of an atom of small shape is decided by Scry as the independent oracle decides it, and Weave has nothing left to refuse"; else fail "the atom closure suite"; fi; fi

mutant "an unknown atom is admitted" '| Atom { sg = Unknown; _ } -> fail "atom-unknown" ix []' '| Atom { sg = Unknown; _ } -> ()'
mutant "an atom of two results is admitted" '| Atom { sg = No_fixed_signature n; _ } -> fail "atom-no-fixed-signature" ix [ si n ]' '| Atom { sg = No_fixed_signature _; _ } -> ()'
mutant "an operand count is not compared" 'if given <> want then fail "atom-arity"' 'if given > want + 1 then fail "atom-arity"'
mutant "the result width is not compared" 'if comps.(w) <> U out then fail' 'if false && comps.(w) <> U out then fail'
mutant "a literal above its operand is admitted" 'if ucmp v (max_value (U width)) > 0 then bad ()' 'if ucmp v (max_value (U width)) > 1 then bad ()'
mutant "a copy of the wrong width is admitted" 'Op_copy c -> if comps.(c) <> U width then bad ()' 'Op_copy c -> if false && comps.(c) <> U width then bad ()'
mutant "the symbol is read at any width" '| Some sw -> if 8 * sw <> width then bad ())' '| Some sw -> if false && 8 * sw <> width then bad ())'
mutant "a view is read at any width" 'else if width <> 32 then bad ())' 'else if false then bad ())'
mutant "the pinned catalogue gives an operand one bit too wide" '[ Some o ], true -> Data_admission.Sig (List.filter_map (fun w -> w) ins, o)' '[ Some o ], true -> Data_admission.Sig (List.map (fun w -> w + 1) (List.filter_map (fun w -> w) ins), o)' 1 src/ocaml/atoms/atom_pinned.ml
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS scry-atom-closure-v1"
