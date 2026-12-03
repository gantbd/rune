#!/bin/sh
# machine-data-v1, Invoke: rune invoke OBJ --plan | --state N --instance HEX [--symbol HEX | --end]. The object names its own
# profile in its header, so no profile word is given. The reply is the closed encoding of the attempt law, and its exit status is
# its class. Generated machines (with atoms) are woven, and every sampled attempt equals the independent denotation
# (weave_data_oracle.py) turned into reply bytes; the named cases check the faults of a request; each check, removed, is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
mod="$ocaml/frontdoor/machine_data.ml"
tmp=$(mktemp -d)
cp "$mod" "$tmp/md.orig"
restore() { cp "$tmp/md.orig" "$mod"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET
  python3 - "$rune" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, random, subprocess, shutil
rune, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import data_fixtures as f, weave_data_gen as g, weave_data_oracle as o
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
log = (lambda m: None) if quiet == '1' else print
bad = 0
def note(m):
    global bad; bad += 1; print('  ' + m, file=sys.stderr)
def scry(spec, tag='m'):
    src = os.path.join(work, tag + '.rune'); ir = src + '.ir'
    open(src, 'w').write(f.source(spec))
    if os.path.exists(ir): os.remove(ir)
    p = subprocess.run([rune, 'scry', src, '-o', ir], capture_output=True, text=True)
    return ir if p.returncode == 0 else None
def config_ir(name):
    src = os.path.join(here, '..', '..', '..', 'fsm', name); out = os.path.join(work, name + '.ir')
    if os.path.exists(out): os.remove(out)
    subprocess.run([rune, 'scry', src, '-o', out], check=True, capture_output=True)
    return out
CAT, REC = config_ir('rune-lowering-catalogue-v1.config.rune'), config_ir('rune-atom-receipts-v1.config.rune')
o.configure(open(CAT).read(), open(REC).read())
def weave(ir, obj):
    if os.path.exists(obj): os.remove(obj)
    return subprocess.run([rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'data-demo', '--catalogue', CAT, '--receipts', REC, ir, '-o', obj], capture_output=True)
def invoke(obj, *args):
    p = subprocess.run([rune, 'invoke', obj, *args], capture_output=True)
    out, err = p.stdout.decode('utf-8', 'replace'), p.stderr.decode('utf-8', 'replace')
    return p.returncode, out.split('\n')[0] if out else '', out, err
def reply_of(answer):
    """the independent denotation (a line of weave_data_oracle.step) as reply bytes"""
    if answer == 'no-edge': return '0100'
    if answer == 'missing-symbol': return '020006000000'
    w = dict(x.split('=') for x in answer.split()[1:])
    inst = '' if w['tuple'] == '-' else w['tuple']
    return '00%04x%04x%s' % (int(w['edge']), int(w['dest']), inst)

rng = random.Random(20261205)
machines = attempts = 0
for case in range(150):
    spec = g.lawful(rng, small=True)
    if case % 2 == 1: spec = g.with_atoms(rng, spec)
    ir = scry(spec)
    if ir is None or o.refusal(spec) is not None: continue
    obj = os.path.join(work, 'm.rune.obj')
    if weave(ir, obj).returncode != 0: note(f'case {case}: a lawful machine was not woven'); continue
    machines += 1
    code, first, out, err = invoke(obj, '--plan')
    if out != o.plan(spec) or code != 0: note(f'case {case}: --plan differs from the independent plan')
    comps = spec['comps']; W = spec.get('input')
    for si in range(len(spec['states'])):
        sc = o.scrutinee(spec, spec['states'][si])
        inputs = [None]
        if sc == ('symbol',):
            top = 256 ** W - 1 if W else 0
            inputs = [None, 'end', 0, top, rng.randrange(top + 1)]
        for _ in range(3):
            tp = tuple(rng.randrange(o.states_of(t)) for _, t in comps)
            for inp in inputs:
                args = ['--state', str(si), '--instance', '' if o.pack(spec, tp) == '-' else o.pack(spec, tp)]
                if inp == 'end': args += ['--end']
                elif inp is not None: args += ['--symbol', ('%0*x' % (2 * W, inp)) if W else '']
                want = reply_of(o.step(spec, si, tp, inp))
                code, first, out, err = invoke(obj, *args)
                attempts += 1
                if first != want: note(f'case {case}: {args}: reply {first!r}, the denotation says {want!r}'); break
                if code != int(want[:2], 16): note(f'case {case}: exit status {code} is not the class {want[:2]}')
log(f'  {machines} machines woven and invoked, {attempts} attempts equal to the independent denotation')
if machines < 50: note(f'too few machines: {machines}')

# named: the faults of a request, on a machine that reads one byte
rd = dict(input=1, comps=[('a', ('u', 3)), ('sym', ('u', 8))], states=['s0', 's1'],
          edges=[dict(frm='s0', to='s1', nexts=[('sym', ('symbol',))], onvalue=None, label=('any',)),
                 dict(frm='s0', to='s1', nexts=[], onvalue=None, label=('end',))])
ir = scry(rd, 'rd'); obj = os.path.join(work, 'rd.rune.obj')
if ir is None or weave(ir, obj).returncode != 0: note('the reading machine was not woven')
else:
    def case(name, want, *args):
        code, first, out, err = invoke(obj, *args)
        if first != want: note(f'{name}: reply {first!r}, expected {want!r} ({err.strip()[:80]})')
    inst = o.pack(rd, (2, 0))
    case('a symbol is read', '0000000001' + o.pack(rd, (2, 7)), '--state', '0', '--instance', inst, '--symbol', '07')
    case('the question is the symbol', '020006000000', '--state', '0', '--instance', inst)
    case('the end of the stream', '00%04x%04x%s' % (1, 1, inst), '--state', '0', '--instance', inst, '--end')
    case('a state outside the table', '0205', '--state', '9', '--instance', inst, '--symbol', '07')
    case('an instance of the wrong length', '0205', '--state', '0', '--instance', inst + '00', '--symbol', '07')
    case('a set padding bit', '0205', '--state', '0', '--instance', inst[:2] + '%02x' % (int(inst[2:4], 16) | 1), '--symbol', '07')
    case('a symbol of the wrong width', '0205', '--state', '0', '--instance', inst, '--symbol', '0707')
    case('a symbol of no bytes', '0205', '--state', '0', '--instance', inst, '--symbol', '')
    case('a terminal state has no transition', '0100', '--state', '1', '--instance', inst)
    case('an input given to a state that does not read', '0201', '--state', '1', '--instance', inst, '--symbol', '07')
    for name, args in (('a state that is not a number', ['--state', 'x', '--instance', inst]), ('odd hex', ['--state', '0', '--instance', inst + '0']),
                       ('two inputs', ['--state', '0', '--instance', inst, '--end', '--symbol', '07']), ('no mode', [])):
        code, first, out, err = invoke(obj, *args)
        if code == 0 or first: note(f'{name} must refuse before any reply')
    # no profile word: the profile belongs to the object
    code, first, out, err = invoke('machine-data-v1', obj, '--plan')
    if code == 0: note('a profile word before the object must not be accepted')
    # an object that is not a machine-data object is not served by this route
    junk = os.path.join(work, 'junk.rune.obj'); open(junk, 'wb').write(b'RUNEWR01' + b'\x00' * 40)
    code, first, out, err = invoke(junk, '--plan')
    if code == 0: note('a foreign object was served')
sys.exit(1 if bad else 0)
PY
}

if suite 0; then echo "  PASS machine-data-v1 Invoke: header dispatch, the reply bytes and their classes equal the independent denotation"; else fail "the machine-data-v1 Invoke suite"; fi

mutant() { # DESCRIPTION OLD NEW
  python3 - "$mod" "$2" "$3" <<'PY'
import sys
p, old, new = sys.argv[1:]
s = open(p).read()
assert s.count(old) == 1, f'mutation does not apply exactly once ({s.count(old)}): {old}'
open(p, 'w').write(s.replace(old, new, 1))
PY
  if build; then if suite 1 >/dev/null 2>&1; then r=0; else r=1; fi; else r=build; fi
  restore
  if [ "$r" = 1 ]; then echo "  PASS caught: $1"; else fail "mutant not caught: $1 ($r)"; fi
}
mutant "an input is accepted by a state that does not read" '| (Symbol_bytes _ | End), false -> "\002\001"' '| (Symbol_bytes _ | End), false when false -> "\002\001"'
mutant "a symbol of the wrong width is accepted" 'Some w when String.length bytes = w ->' 'Some w when String.length bytes >= 0 && w >= 0 ->'
mutant "a symbol is read little endian" 'v := Int64.logor (Int64.shift_left !v 8) (Int64.of_int (Char.code c))) bytes;' 'v := Int64.logor !v (Int64.shift_left (Int64.of_int (Char.code c)) (8 * (String.length bytes - 1 - (Int64.to_int !v land 0)))) ) bytes;'
mutant "a missing symbol is a refusal" '| Nothing, true -> "\002\000\006\000\000\000"' '| Nothing, true -> "\001\000"'
mutant "the class of no transition is wrong" '| No_edge -> "\001\000"' '| No_edge -> "\001\001"'
mutant "the next instance is not packed" '| Advanced { edge; dest; tuple } -> reply_advanced ~edge ~dest (pack table tuple)' '| Advanced { edge; dest; tuple } -> ignore tuple; reply_advanced ~edge ~dest instance'
mutant "a state outside the table is stepped" 'if state < 0 || state >= Array.length table.states then malformed' 'if state < 0 then malformed'
build
[ "$failures" = 0 ] && echo "PASS machine-data-invoke-v1" || { echo "FAIL machine-data-invoke-v1: $failures"; exit 1; }
