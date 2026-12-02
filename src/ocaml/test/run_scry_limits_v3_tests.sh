#!/bin/sh
# The limits of Scry, version 3 (fsm/rune-scry-limits-v3): one derived table, checked before the work it bounds. Tests: each
# limit accepts exactly itself and refuses itself plus one (source 8 MiB, decoded string 512 KiB, atom transport 512 KiB plus
# two, lists and atoms 2 Mi, depth 32); a real machine padded to exactly the source cap is accepted and its time and memory are
# printed; a source that is small but expands to more than the IR cap is refused with the IR message and a smaller one is
# accepted; each constant moved by one, or put back to its v1 value, is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
scry="$ocaml/_build/default/scry.exe"
mod="$ocaml/scry.ml"
facade="$ocaml/frontdoor/composition_core.ml"
tmp=$(mktemp -d)
cp "$mod" "$tmp/scry.ml.orig"; cp "$facade" "$tmp/facade.ml.orig"
restore() { cp "$tmp/scry.ml.orig" "$mod"; cp "$tmp/facade.ml.orig" "$facade"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./scry.exe ./frontdoor/rune.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # MODE: full | edges
  python3 - "$scry" "$tmp/w" "$here" "$1" "$facade" "$mod" <<'PY'
import sys, os, re, subprocess, shutil, time
scry, work, here, mode, facade, modsrc = sys.argv[1:]
sys.path.insert(0, here)
from expand_fixtures import rosetta
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
SOURCE, IR, STRING, ATOM, LISTS, ATOMS, DEPTH = 8_388_608, 16_777_216, 524_288, 524_290, 2_097_152, 2_097_152, 32
bad = 0
def note(m):
    global bad; bad += 1; print('  ' + m, file=sys.stderr)
def run(text, name='t.rune'):
    path = os.path.join(work, name)
    with open(path, 'w') as f: f.write(text)
    p = subprocess.run([scry, path], capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr
def edge(label, make, at, over, frag):
    """make(n) builds a source whose measured quantity is n; at the limit the refusal fragment is absent, one over it is present"""
    c1, _, e1 = run(make(at))
    if frag in e1: note(f'{label}: refused at the limit ({at}): {e1.strip()[:120]}')
    c2, _, e2 = run(make(over))
    if c2 == 0 or frag not in e2: note(f'{label}: not refused with {frag!r} one over the limit ({over}): exit {c2} {e2.strip()[:120]}')
# the front door carries Scry's own input and output, so its caps are Scry's
fc = open(facade).read(); sc = open(modsrc).read()
num = lambda text, name: int(re.search(r'let ' + name + r' = ([0-9_]+)', text).group(1).replace('_', ''))
if num(fc, 'scry_source_limit') != num(sc, 'limit_source') or num(fc, 'scry_ir_limit') != num(sc, 'limit_ir'):
    note('the front door caps differ from the limits of Scry')
base = '(config c (value ok))'
edge('source bytes', lambda n: base + ' ' * (n - len(base)), SOURCE, SOURCE + 1, 'source bound exceeded')
# the accepted source is a whole valid config, not just a lexical pass
c, ir, e = run(base + ' ' * (SOURCE - len(base)))
if c != 0 or not ir.strip(): note(f'a valid source of exactly the cap was refused: {e.strip()[:120]}')
edge('decoded string', lambda n: '(config c (scope "' + 'q' * n + '"))', STRING, STRING + 1, 'decoded string bound exceeded')
c, ir, e = run('(config c (scope "' + 'q' * STRING + '"))')
if c != 0: note(f'a semantic string of exactly the limit was refused: {e.strip()[:120]}')
edge('atom transport', lambda n: '(config c ' + 'a' * n + ')', ATOM, ATOM + 1, 'atom transport bound exceeded')
edge('atoms', lambda n: '(config c' + ' b' * (n - 2) + ')', ATOMS, ATOMS + 1, 'syntax cardinality bound exceeded')
edge('lists', lambda n: '(config c' + ' ()' * (n - 1) + ')', LISTS, LISTS + 1, 'syntax cardinality bound exceeded')
edge('depth', lambda n: '(config c ' + '(' * (n - 1) + ')' * (n - 1) + ')', DEPTH, DEPTH + 1, 'nesting bound exceeded')
if mode == 'full':
    # a real machine, padded with trailing whitespace to exactly the source cap
    def machine(n, intent='"state"', edges=True):
        out = ['(machine big', '  ' + rosetta('"big"'), '  (initial s0)']
        out += [f'  (state s{i} {rosetta(chr(34) + "state " + str(i) + chr(34))})' for i in range(n)]
        if edges: out += [f'  (edge (from s{i}) (to s{i + 1}) {rosetta(chr(34) + "e" + str(i) + chr(34))})' for i in range(n - 1)]
        return '\n'.join(out) + ')\n'
    n = 13_800
    text = machine(n)
    if len(text) > SOURCE: note('the cap machine is already over the cap'); text = machine(12_000)
    text += ' ' * (SOURCE - len(text))
    capfile = os.path.join(work, 'cap.rune'); open(capfile, 'w').write(text)
    t = time.time()
    p = subprocess.run(['/usr/bin/time', '-l', scry, capfile], capture_output=True, text=True)
    dt = time.time() - t
    c, ir, e = p.returncode, p.stdout, p.stderr
    rss = next((int(l.split()[0]) for l in e.splitlines() if 'maximum resident' in l), 0) / (1 << 20)
    if c != 0: note(f'a machine of exactly the source cap was refused: {e.strip()[:160]}')
    elif len(ir) > IR: note('the IR of the cap machine exceeds the IR cap')
    else: print(f'  a machine of {SOURCE} bytes ({n} states): accepted in {dt:.1f} s, IR {len(ir)} bytes, peak {rss:.0f} MB')
    if dt > 120: note(f'the cap machine took {dt:.0f} s, which is not within reason on the reference machine')
    # the same machine through the front door: rune scry captures the IR (11 MB) through its own caps
    rune = os.path.join(os.path.dirname(scry), 'frontdoor', 'rune.exe')
    out = os.path.join(work, 'cap.rune.ir')
    if os.path.exists(out): os.remove(out)
    p = subprocess.run([rune, 'scry', capfile, '-o', out], capture_output=True, text=True)
    if p.returncode != 0 or not os.path.exists(out) or os.path.getsize(out) <= 131_072:
        note(f'rune scry of the cap machine failed or published too little: {p.returncode} {p.stderr.strip()[:140]}')
    # a small source that expands past the IR cap is refused with the IR message; a small one is accepted
    def expanding(n_states, intent_bytes):
        long = '"' + 'x' * intent_bytes + '"'
        return ('(machine boom\\n  ' + rosetta('"boom"') + '\\n  (initial s0)\\n'
                f'  (for ((i (range 0 {n_states})))\\n    (state (name s (val i)) ' + rosetta(long) + '))\\n'
                f'  (for ((i (range 0 {n_states - 1})))\\n    (edge (from (name s (val i))) (to (name s (add (val i) 1))) ' + rosetta('"e"') + ')))\\n').replace('\\\\n', '\\n').replace('\\n', '\n')
    c, ir, e = run(expanding(1500, 2000), 'expand-small.rune')
    if c != 0: note(f'a source expanding to about 10 MB of IR was refused: {e.strip()[:160]}')
    c, ir, e = run(expanding(1500, 4700), 'expand-big.rune')
    if c == 0 or 'canonical IR bound exceeded' not in e: note(f'a source expanding to about 24 MB of IR, past the 16 MiB cap, was not refused with the IR message: exit {c} {e.strip()[:160]}')
sys.exit(1 if bad else 0)
PY
}

if suite full; then echo "  PASS limits v3: every limit accepts itself and refuses itself plus one; a machine of exactly 8 MiB is accepted within reason; the IR cap refuses an expansion past it"; else fail "the limits suite"; fi

mutant() { # DESCRIPTION OLD NEW MODE [FILE]
  target=${5:-$mod}
  python3 - "$target" "$2" "$3" <<'PY'
import sys
p, old, new = sys.argv[1:]
s = open(p).read()
assert s.count(old) == 1, f'mutation does not apply exactly once ({s.count(old)}): {old}'
open(p, 'w').write(s.replace(old, new, 1))
PY
  if build; then if suite "$4" >/dev/null 2>&1; then r=0; else r=1; fi; else r=build; fi
  restore
  if [ "$r" = 1 ]; then echo "  PASS caught: $1"; else fail "mutant not caught: $1 ($r)"; fi
}
mutant "the source cap is one low" 'let limit_source = 8_388_608' 'let limit_source = 8_388_607' edges
mutant "the source cap is one high" 'let limit_source = 8_388_608' 'let limit_source = 8_388_609' edges
mutant "the source cap is back at its v1 value" 'let limit_source = 8_388_608' 'let limit_source = 131_072' edges
mutant "the string cap is one low" 'let limit_string = 524_288' 'let limit_string = 524_287' edges
mutant "the string cap is back at its v1 value" 'let limit_string = 524_288' 'let limit_string = 8_192' edges
mutant "the atom transport cap is one low" 'let limit_atom_transport = limit_string + 2' 'let limit_atom_transport = limit_string + 1' edges
mutant "the atom transport cap is one high" 'let limit_atom_transport = limit_string + 2' 'let limit_atom_transport = limit_string + 3' edges
mutant "the list cap is one low" 'let limit_lists = 2_097_152' 'let limit_lists = 2_097_151' edges
mutant "the list cap is one high" 'let limit_lists = 2_097_152' 'let limit_lists = 2_097_153' edges
mutant "the atom cap is one low" 'let limit_atoms = 2_097_152' 'let limit_atoms = 2_097_151' edges
mutant "the atom cap is one high" 'let limit_atoms = 2_097_152' 'let limit_atoms = 2_097_153' edges
mutant "the depth cap is one low" 'let limit_depth = 32' 'let limit_depth = 31' edges
mutant "the depth cap is one high" 'let limit_depth = 32' 'let limit_depth = 33' edges
mutant "the IR cap is back at its v1 value" 'let limit_ir = 16_777_216' 'let limit_ir = 131_072' full
mutant "the IR cap is halved" 'let limit_ir = 16_777_216' 'let limit_ir = 8_388_608' full
mutant "the IR cap is doubled" 'let limit_ir = 16_777_216' 'let limit_ir = 33_554_432' full
mutant "the IR bound is not checked" 'if String.length bytes > public_ir_limit then begin' 'if false && String.length bytes > public_ir_limit then begin' full
mutant "the front door captures only the v1 IR size" 'let scry_ir_limit = 16_777_216' 'let scry_ir_limit = 131_072' full "$facade"
mutant "the front door differs from Scry on the source cap" 'let scry_source_limit = 8_388_608' 'let scry_source_limit = 1_048_576' edges "$facade"
build
[ "$failures" = 0 ] && echo "PASS scry-limits-v3" || { echo "FAIL scry-limits-v3: $failures"; exit 1; }
