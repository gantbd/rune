#!/bin/sh
# machine-data-v1, slice 3a: its Weave, object, inspector and reference step law (fsm/rune-weave-machine-data-v1,
# fsm/rune-product-step-v1). An independent oracle (weave_data_oracle.py: layout, canonical interval lists, certificate and the
# denotation step by brute force) is compared with the Weave on generated machines whose scrutinees tile exactly, and on machines
# with one fault that Scry accepts and Weave must refuse; the object is deterministic and the inspector recomputes it; the
# packed instance refuses every non-canonical form; each check in the module, removed, is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tool="$ocaml/_build/default/frontdoor/machine_data_oracle.exe"
mod="$ocaml/frontdoor/machine_data.ml"
tmp=$(mktemp -d)
cp "$mod" "$tmp/md.orig"
restore() { cp "$tmp/md.orig" "$mod"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./frontdoor/machine_data_oracle.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET
  python3 - "$rune" "$tool" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, random, subprocess, shutil
rune, tool, work, here, quiet = sys.argv[1:]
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
def admit(ir): return subprocess.run([tool, 'admit', 'data-demo', ir], capture_output=True, text=True)
def weave(ir, obj):
    if os.path.exists(obj): os.remove(obj)
    return subprocess.run([rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'data-demo', ir, '-o', obj], capture_output=True)
rng = random.Random(20261204)
lawful = refused = scry_refused = stepped = 0
for case in range(900):
    small = case % 3 != 0
    spec = g.lawful(rng, small=small)
    fault = None
    if case >= 450:
        spec, fault = g.with_fault(rng, spec)
        if fault is None: continue
    ir = scry(spec)
    if ir is None: scry_refused += 1; continue
    why = o.refusal(spec)
    a = admit(ir)
    if why is None:
        lawful += 1
        want = o.plan(spec)
        if a.stdout != want: note(f'case {case}: the plan differs\n--- oracle\n{want}--- weave\n{a.stdout}'); continue
        obj = os.path.join(work, 'm.rune.obj')
        if weave(ir, obj).returncode != 0 or not os.path.exists(obj): note(f'case {case}: a lawful machine was not woven'); continue
        shown = subprocess.run([tool, 'plan', obj], capture_output=True, text=True).stdout
        if shown != want: note(f'case {case}: the inspector shows another plan than the oracle'); continue
        obj2 = os.path.join(work, 'm2.rune.obj'); weave(ir, obj2)
        if open(obj, 'rb').read() != open(obj2, 'rb').read(): note(f'case {case}: the object is not deterministic')
        # the denotation: the step of sampled instances equals the step law of the object
        if o.denotation_size(spec) <= 4096:
            reqs, expect = [], []
            comps = spec['comps']; W = spec.get('input')
            tuples = list(__import__('itertools').product(*[range(o.states_of(t)) for _, t in comps]))
            rng.shuffle(tuples)
            for si in range(len(spec['states'])):
                sc = o.scrutinee(spec, spec['states'][si])
                inputs = [None]
                if sc == ('symbol',):
                    top = 256 ** W - 1 if W else 0
                    inputs = [None, 'end', 0, top, rng.randrange(top + 1), rng.randrange(top + 1)]
                for tp in tuples[:25]:
                    for inp in inputs:
                        req = f'{si} {o.pack(spec, tp)}' + ('' if inp is None else ' end' if inp == 'end' else f' S {inp}')
                        reqs.append(req); expect.append(o.step(spec, si, tp, inp))
            p = subprocess.run([tool, 'steps', obj], input='\n'.join(reqs) + '\n', capture_output=True, text=True)
            got = p.stdout.splitlines()
            if len(got) != len(expect): note(f'case {case}: {len(got)} answers for {len(expect)} steps: {p.stderr[:100]}')
            else:
                for r, e, x in zip(reqs, expect, got):
                    if e != x: note(f'case {case}: step "{r}": denotation {e!r} against the step law {x!r}'); break
                stepped += len(reqs)
    else:
        refused += 1
        if not a.stdout.startswith('refused'):
            note(f'case {case} fault {fault}: the oracle refuses ({why}) but Weave admitted'); continue
        obj = os.path.join(work, 'r.rune.obj')
        if weave(ir, obj).returncode == 0 or os.path.exists(obj): note(f'case {case} fault {fault}: rune weave produced an object for a refused machine')
log(f'  {lawful} lawful machines woven and equal to the independent plan, {stepped} steps equal to the denotation; {refused} faulty machines refused; {scry_refused} refused earlier by Scry')
if lawful < 300 or refused < 100: note(f'too few cases: {lawful} lawful, {refused} refused')

# the profile digest the Weave binds is the digest of the profile FSM it implements
import re, hashlib
want = hashlib.sha256(open(os.path.join(here, '..', '..', '..', 'fsm', 'rune-weave-machine-data-v1.machine.rune'), 'rb').read()).hexdigest()
have = re.search(r'let profile_digest_hex = "([0-9a-f]{64})"', open(os.path.join(here, '..', 'frontdoor', 'machine_data.ml')).read()).group(1)
if want != have: note(f'the profile digest in machine_data.ml ({have}) is not the digest of the profile FSM ({want})')
# named: a woven object, its inspector, and the canonical instance
base = dict(input=None, comps=[('a', ('u', 3)), ('e', ('enum', ['x', 'y', 'z'])), ('t', ('u', 0))], states=['s0', 's1'],
            edges=[dict(frm='s0', to='s1', nexts=[('a', ('lit', '5')), ('e', ('lit', 'z'))], onvalue=('e', ('set', ['x', 'y', 'z'])), label=None)])
ir = scry(base, 'base'); obj = os.path.join(work, 'base.rune.obj')
if ir is None or weave(ir, obj).returncode != 0: note('the base machine was not woven')
else:
    good = open(obj, 'rb').read()
    # any change to the payload is refused by the inspector (the digest covers the payload and its seal)
    head = good.index(b'machine-data-table') + 20
    refused_flips = 0
    for pos in range(len(good) - 140, len(good)):
        flipped = bytearray(good); flipped[pos] ^= 1
        path = os.path.join(work, 'flip.rune.obj'); open(path, 'wb').write(flipped)
        out = subprocess.run([tool, 'plan', path], capture_output=True, text=True).stdout
        if out.startswith('refused'): refused_flips += 1
        else: note(f'a flipped byte at {pos} was accepted by the inspector')
    # a sealed certificate that lies, with a payload digest that is right
    forged = os.path.join(work, 'forged.rune.obj')
    subprocess.run([tool, 'forge', 'seal', 'data-demo', ir, forged], check=True)
    out = subprocess.run([tool, 'plan', forged], capture_output=True, text=True).stdout
    if not out.startswith('refused'): note('the inspector accepted an object whose sealed plan digest is wrong')
    # the canonical instance: a=3 bits '101', e=2 bits '10', t=0 bits: the 5 bits 10110, then 3 padding bits: 0xb0
    packed = subprocess.run([tool, 'pack', obj, '5', '2', '0'], capture_output=True, text=True).stdout.strip()
    if packed != o.pack(base, (5, 2, 0)) or packed != 'b0': note(f'the packed instance is {packed}, not b0')
    for label, bits_, frag in (('a set padding bit', 'b1', 'a padding bit is set'), ('an enum index at its count', '18', 'at or above its state count'), ('a wrong length', 'b000', 'wrong length')):
        out = subprocess.run([tool, 'step', obj, '0', bits_], capture_output=True, text=True).stdout
        if frag not in out: note(f'{label}: expected {frag!r}, got {out.strip()!r}')
    out = subprocess.run([tool, 'step', obj, '0', 'b0'], capture_output=True, text=True).stdout
    if 'advanced edge=0 dest=1' not in out: note(f'the step of the base machine: {out.strip()}')
# crafted IR (not from Scry): each unlawful edit of a lawful IR is refused with its reason
ir_text = open(ir).read()
crafted = [
  ('a copy between types', ir_text.replace('(next a 5)', '(next a (old e))'), 'identical type'),
  ('an explicit keep', ir_text.replace('(next a 5)', '(next a (old a))'), 'explicit keep'),
  ('a gate', ir_text.replace('(transitions', '(guards (guard g)) (transitions', 1), 'outside the closed vocabulary'),
  ('a precondition', ir_text.replace('(data ', '(precondition "p") (data ', 1), 'not carried by this profile'),
  ('a bears', ir_text.replace('(data ', '(bears e) (data ', 1), 'not carried by this profile'),
  ('a literal out of range', ir_text.replace('(next a 5)', '(next a 9)'), 'outside the range'),
  ('an enum value not in the enum', ir_text.replace('(next e z)', '(next e q)'), 'not a value of the enum'),
  ('a component declared twice', ir_text.replace('(component t (u 0))', '(component t (u 0)) (component t (u 1))'), 'declared twice'),
  ('a u 65', ir_text.replace('(component t (u 0))', '(component t (u 65))'), 'N from 0 to 64'),
]
for name, text, frag in crafted:
    if text == ir_text: note(f'{name}: the edit did not apply'); continue
    p = os.path.join(work, 'crafted.rune.ir'); open(p, 'w').write(text)
    out = subprocess.run([tool, 'admit', 'data-demo', p], capture_output=True, text=True).stdout
    if not out.startswith('refused') or frag not in out: note(f'{name}: expected a refusal naming {frag!r}, got {out.strip()[:140]!r}')
sys.exit(1 if bad else 0)
PY
}

if suite 0; then echo "  PASS machine-data-v1 Weave: the independent plan, the denotation step, the inspector, the canonical instance and the refusals agree"; else fail "the machine-data-v1 Weave suite"; fi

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
mutant2() { # DESCRIPTION OLD1 NEW1 OLD2 NEW2: a check that is made twice is removed in both places
  python3 - "$mod" "$2" "$3" "$4" "$5" <<'PY'
import sys
p, o1, n1, o2, n2 = sys.argv[1:]
s = open(p).read()
for old, new in ((o1, n1), (o2, n2)):
    assert s.count(old) == 1, f'mutation does not apply exactly once ({s.count(old)}): {old}'
    s = s.replace(old, new, 1)
open(p, 'w').write(s)
PY
  if build; then if suite 1 >/dev/null 2>&1; then r=0; else r=1; fi; else r=build; fi
  restore
  if [ "$r" = 1 ]; then echo "  PASS caught: $1"; else fail "mutant not caught: $1 ($r)"; fi
}
mutant "a gap in a tiling is accepted" 'else if ucmp lo e > 0 then refuse ord_ir (what ^ Printf.sprintf ": the edges leave a gap at %Lu" e)' 'else if false && ucmp lo e > 0 then refuse ord_ir (what ^ Printf.sprintf ": the edges leave a gap at %Lu" e)'
mutant "an overlap in a tiling is accepted" 'if ucmp lo e < 0 then refuse ord_ir (what ^ ": two edges overlap")' 'if false && ucmp lo e < 0 then refuse ord_ir (what ^ ": two edges overlap")'
mutant "an uncovered tail is accepted" '| Some e -> refuse ord_ir (what ^ Printf.sprintf ": the edges do not cover the range (the value %Lu is uncovered)" e))' '| Some _ -> ())'
mutant "writes are not sorted by component" 'let writes = List.sort (fun a b -> compare a.wcomp b.wcomp) nexts in' 'let writes = List.rev nexts in'
mutant "adjacent intervals are not merged" 'ucmp phi (-1L) <> 0 && ucmp (Int64.add phi 1L) lo >= 0 ->' 'ucmp phi (-1L) <> 0 && ucmp (Int64.add phi 1L) lo > 0 ->'
mutant "the cost bound is not computed" 'c_cost_bound = Array.fold_left (fun m e -> max m (List.length e.writes)) 0 table.edges;' 'c_cost_bound = Array.fold_left (fun m _ -> m) 0 table.edges;'
mutant "the packed instance is least significant bit first" 'let bit = Int64.to_int (Int64.logand (Int64.shift_right_logical v (widths.(i) - 1 - k)) 1L) in' 'let bit = Int64.to_int (Int64.logand (Int64.shift_right_logical v k) 1L) in'
mutant "a set padding bit is accepted" 'if not !padding_clear then Error "a padding bit is set"' 'if false && not !padding_clear then Error "a padding bit is set"'
mutant "an index at its state count is accepted" 'if ucmp !v (max_value table.comps.(i).cty) > 0 then bad := Some' 'if false && ucmp !v (max_value table.comps.(i).cty) > 0 then bad := Some'
mutant "a write reads a half-updated tuple" '| Copy c -> tuple.(c)' '| Copy c -> next.(c)'
mutant "the sealed plan digest is not checked" 'else if seal <> plan_digest table then Error ord_digest' 'else if false && seal <> plan_digest table then Error ord_digest'
mutant "a state with several unscrutinised edges is admitted" 'if List.length outs > 1 then
            refuse ord_ir "a state with several edges and no scrutinee is not compelled (no choose rung on the data rail)";' 'if false && List.length outs > 1 then
            refuse ord_ir "a state with several edges and no scrutinee is not compelled (no choose rung on the data rail)";'
mutant "an atom is admitted unresolved" 'refuse ord_kind "UnknownAtom: resolving an atom against the closed catalogue is the next slice, so no atom is admitted yet"' 'Lit 0L'
mutant2 "a symbol wider than 8 bytes is admitted" '| Some _ -> refuse ord_bound "a data machine reads a symbol of at most 8 bytes"' '| Some w -> (ty, w)' '| Some w when w < 0 || w > max_symbol_bytes -> refuse ord_bound "a data machine reads a symbol of at most 8 bytes"' '| Some w when false && (w < 0 || w > max_symbol_bytes) -> refuse ord_bound "a data machine reads a symbol of at most 8 bytes"'
build
[ "$failures" = 0 ] && echo "PASS machine-data-weave-v1" || { echo "FAIL machine-data-weave-v1: $failures"; exit 1; }
