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
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./frontdoor/machine_data_oracle.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }   # a mutant child builds only in its own clone
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

# Scry owns the language rules of machine-data-v1 (fsm/rune-scry-data-admission-v1), so the public Scry refuses almost every faulty machine of this corpus before Weave sees it.
# Weave and the inspector keep those checks (an object is untrusted bytes), and they are tested here with the old corpus: the IR of a faulty machine is made by a private clone of
# the tree whose Scry does not run the admission of data machines. It is a fixture of this suite, not a mode of the product; run_scry_admission_v1_tests.sh holds the public Scry.
lenient_scry() {
  [ -x "$tmp/lenient/src/ocaml/_build/default/frontdoor/rune.exe" ] && return 0
  cp -cR "$root" "$tmp/lenient" 2>/dev/null || cp -R "$root" "$tmp/lenient"
  python3 - "$tmp/lenient/src/ocaml/scry.ml" <<'PY2'
import sys
p = sys.argv[1]; s = open(p).read()
old = 'if !seen_errors = 0 then data_admission n n.n_body add'
assert s.count(old) == 1, 'the admission call of Scry is not where the lenient fixture expects it'
s = s.replace(old, 'if false then data_admission n n.n_body add')
# nor does it check the atoms of an edge against the catalogue: those faults reach Weave, which must refuse them as Scry would
old2 = 'Data_admission.atoms_all ~comps:(lower_comps comps) ~symbol_width:lsym ~edges:ledges\n      @ '
assert s.count(old2) == 1, 'the atom check of Scry is not where the lenient fixture expects it'
open(p, 'w').write(s.replace(old2, ''))
PY2
  (cd "$tmp/lenient/src/ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null) || { echo "FAIL the lenient Scry fixture did not build" >&2; return 1; }
}
suite() { # QUIET
  lenient_scry || exit 5
  python3 - "$rune" "$tool" "$tmp/w" "$here" "$1" "$tmp/lenient/src/ocaml/_build/default/frontdoor/rune.exe" <<'PY'
import sys, os, random, subprocess, shutil
rune, tool, work, here, quiet, lenient = sys.argv[1:]
sys.path.insert(0, here)
import data_fixtures as f, weave_data_gen as g, weave_data_oracle as o
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
log = (lambda m: None) if quiet == '1' else print
bad = 0
def note(m):
    global bad; bad += 1; print('  ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
def scry(spec, tag='m'):
    src = os.path.join(work, tag + '.rune'); ir = src + '.ir'
    open(src, 'w').write(f.source(spec))
    if os.path.exists(ir): os.remove(ir)
    p = subprocess.run([lenient, 'scry', src, '-o', ir], capture_output=True, text=True)
    return ir if p.returncode == 0 else None
# the catalogue and receipts every weave of this suite names (Scry IR), read by the independent readers too
def config_ir(name):
    src = os.path.join(here, '..', '..', '..', 'fsm', name); out = os.path.join(work, name + '.ir')
    if os.path.exists(out): os.remove(out)
    subprocess.run([rune, 'scry', src, '-o', out], check=True, capture_output=True)
    return out
CAT, REC = config_ir('rune-lowering-catalogue-v1.config.rune'), config_ir('rune-atom-receipts-v1.config.rune')
o.configure(open(CAT).read(), open(REC).read())
def admit(ir): return subprocess.run([tool, 'admit', 'data-demo', ir, CAT, REC, 'vm'], capture_output=True, text=True)
def weave(ir, obj):
    if os.path.exists(obj): os.remove(obj)
    return subprocess.run([rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'data-demo', '--catalogue', CAT, '--receipts', REC, ir, '-o', obj], capture_output=True)
def admission_record(text):
    """the rule and the subject of a refusal, from Scry (front door) or from Weave (the oracle tool): one record at every phase"""
    import re
    m = re.search(r'rule=([a-z-]+);([a-z]+)=(\d+)', text)
    return m.groups() if m else None
def same_at_both(spec, tag):
    """closure across phases (fsm/rune-data-admission-shared-v1): Scry on the source and Weave on the object name the same rule and subject"""
    ir = scry(spec, tag)
    weave_says = admission_record(admit(ir).stdout) if ir else None
    ran = subprocess.run([rune, 'scry', os.path.join(work, tag + '.rune')], capture_output=True, text=True)
    scry_says = admission_record(ran.stdout + ran.stderr)
    if weave_says is None or weave_says != scry_says: note(f'{tag}: Scry says {scry_says}, Weave says {weave_says}')
rng = random.Random(20261204)
lawful = refused = scry_refused = stepped = word_machines = view_machines = 0
only_output = quiet == '2'      # mode 2: only the machines that declare output, with every check live, for the mutants of fsm/rune-data-emit-v1
if only_output: quiet = '1'
full = quiet == '0' and not os.environ.get('MUTANT_SKIP')
CASES = 0 if only_output else 900 if full else 450   # a mutant run, and a MUTANT_SKIP run (make test-fast), is half the corpus: the faults are caught by the structure of the cases
EXTRA = 160 if (only_output or quiet == '0') else 0   # machines that declare output bytes (fsm/rune-data-emit-v1), on their own stream so the cases above never move
for case in range(CASES + EXTRA):
    extra = case >= CASES
    if case == CASES: rng = random.Random(20261207)
    small = True if extra else case % 3 != 0
    spec = g.lawful(rng, small=small)
    if extra:
        if case % 2 == 1: spec = g.with_atoms(rng, spec)
        spec = f.with_output(rng, spec)
        if case % 2 == 0: spec = f.with_bytes(random.Random(case + 13), spec)     # byte selections (fsm/rune-data-byte-output-v1), on a stream of their own
    else:
        if case % 3 == 1 and small: spec = g.with_atoms(rng, spec)
        if case % 3 == 2 and small: spec = g.with_words(rng, spec)
    fault = None
    if (extra and case % 3 == 0) or (not extra and case >= (CASES // 2 if quiet == '0' else CASES // 3)):
        if extra and case % 15 == 0:      # the output bound, by name: an edge that declares 33 bytes is refused by Weave
            spec = __import__('copy').deepcopy(spec); spec['edges'][0]['output'] = [('lit', '7')] * 33; fault = 'output-bound'
        else: spec, fault = g.with_fault(rng, spec)
        if fault is None: continue
    ir = scry(spec)
    if ir is None: scry_refused += 1; continue
    why = o.refusal(spec)
    a = admit(ir)
    if why is None:
        lawful += 1
        if any(ex[0] == 'atom' and ('32' in ex[1]) for e in spec['edges'] for _, ex in e['nexts']): word_machines += 1
        if any(o[0] == 'view' for e in spec['edges'] for _, ex in e['nexts'] if ex[0] == 'atom' for o in ex[2]): view_machines += 1
        want = o.plan(spec)
        if a.stdout != want: note(f'case {case}: the plan differs\n--- oracle\n{want}--- weave\n{a.stdout}'); continue
        obj = os.path.join(work, 'm.rune.obj')
        if weave(ir, obj).returncode != 0 or not os.path.exists(obj): note(f'case {case}: a lawful machine was not woven'); continue
        shown = subprocess.run([tool, 'plan', obj], capture_output=True, text=True).stdout
        if shown != want: note(f'case {case}: the inspector shows another plan than the oracle'); continue
        obj2 = os.path.join(work, 'm2.rune.obj'); weave(ir, obj2)
        if open(obj, 'rb').read() != open(obj2, 'rb').read(): note(f'case {case}: the object is not deterministic')
        # the denotation: the step of sampled instances equals the step law of the object
        if o.denotation_size(spec) <= 70000:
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
# the corpus-size thresholds guard the clean run; a mutant child must not be 'caught' by them (that made every mutant pass vacuously)
if only_output or os.environ.get('MUTANT_CHILD'): pass
elif word_machines < (30 if full else 15): note(f'too few machines use the 32 bit word atoms: {word_machines}')
if only_output or os.environ.get('MUTANT_CHILD'): pass
elif view_machines < (10 if full else 5): note(f'too few machines read a view: {view_machines}')
log(f'  {word_machines} of them use 32 bit word atoms, {view_machines} read a view of four bytes; {lawful} lawful machines woven and equal to the independent plan, {stepped} steps equal to the denotation; {refused} faulty machines refused; {scry_refused} refused earlier by Scry')
if (lawful < (300 if full else 150) or refused < (100 if full else 50)) and not only_output and not os.environ.get('MUTANT_CHILD'): note(f'too few cases: {lawful} lawful, {refused} refused')

# named cases for the checks the generated corpus never reaches (the mutants below were once caught only by a corpus threshold)
if not only_output:
    def named(spec, tag):
        ir = scry(spec)
        if ir is None: note(f'named {tag}: Scry refused it'); return None, None
        return ir, o.refusal(spec)
    def named_steps(spec, tag, tuples):
        ir, why = named(spec, tag)
        if ir is None: return
        obj = os.path.join(work, f'n-{tag}.rune.obj')
        if why is not None or weave(ir, obj).returncode != 0: note(f'named {tag}: a lawful machine was not woven'); return
        shown = subprocess.run([tool, 'plan', obj], capture_output=True, text=True).stdout
        if shown != o.plan(spec): note(f'named {tag}: the plan differs from the oracle')
        reqs = [f'0 {o.pack(spec, tp)}' for tp in tuples]
        got = subprocess.run([tool, 'steps', obj], input='\n'.join(reqs) + '\n', capture_output=True, text=True).stdout.splitlines()
        want = [o.step(spec, 0, tp, None) for tp in tuples]
        if got != want: note(f'named {tag}: the step law differs from the denotation: {got[:1]} against {want[:1]}')
    # a swap: each component is written from the OTHER component's old value, so a write that reads a half-updated tuple is wrong
    sw = dict(input=None, comps=[('a', ('u', 2)), ('b', ('u', 2))], states=['s0', 's1'],
              edges=[dict(frm='s0', to='s1', nexts=[('a', ('old', 'b')), ('b', ('old', 'a'))], onvalue=None, label=None)])
    named_steps(sw, 'swap', [(x, y) for x in range(4) for y in range(4)])
    # a view in reverse component order: the first component of the view is the most significant byte
    vw = dict(input=None, comps=[('vb0', ('u', 8)), ('vb1', ('u', 8)), ('vb2', ('u', 8)), ('vb3', ('u', 8)), ('w', ('u', 32))], states=['s0', 's1'],
              edges=[dict(frm='s0', to='s1', nexts=[('w', ('atom', 'add32', [('view', ['vb3', 'vb2', 'vb1', 'vb0']), ('lit', '1')]))], onvalue=None, label=None)])
    vr = random.Random(7)
    named_steps(vw, 'view-order', [tuple(vr.randrange(256) for _ in range(4)) + (vr.randrange(2 ** 32),) for _ in range(40)])
    # two edges whose cases overlap, and a view read by an atom that is not 32 bits wide, are refused and no object is written
    ov = dict(input=None, comps=[('c', ('u', 2))], states=['s0', 's1'],
              edges=[dict(frm='s0', to='s1', nexts=[], onvalue=('c', ('set', ['0', '1'])), label=None),
                     dict(frm='s0', to='s1', nexts=[], onvalue=('c', ('set', ['1', '2', '3'])), label=None)])
    nr = dict(input=None, comps=[('vb0', ('u', 8)), ('vb1', ('u', 8)), ('vb2', ('u', 8)), ('vb3', ('u', 8)), ('x', ('u', 1))], states=['s0', 's1'],
              edges=[dict(frm='s0', to='s1', nexts=[('x', ('atom', 'xor1', [('view', ['vb0', 'vb1', 'vb2', 'vb3']), ('old', 'x')]))], onvalue=None, label=None)])
    for tag, sp in (('overlap', ov), ('narrow-view', nr)):
        ir = scry(sp)
        if ir is None: note(f'named {tag}: Scry refused it'); continue
        obj = os.path.join(work, f'n-{tag}.rune.obj')
        if os.path.exists(obj): os.remove(obj)
        if not admit(ir).stdout.startswith('refused') or weave(ir, obj).returncode == 0 or os.path.exists(obj): note(f'named {tag}: Weave admitted it')
    # the language rules on the use of an atom, at Weave on an IR that Scry (the lenient fixture here) let through: the same rule, subject and facts as Scry names
    vb4 = [(f'vb{i}', ('u', 8)) for i in range(4)]
    def one(comps, ex, tgt, inp=None):
        return dict(input=inp, comps=comps, states=['s0', 's1'], edges=[dict(frm='s0', to='s1', nexts=[(tgt, ex)], onvalue=None, label=None)])
    wx = [('x', ('u', 8)), ('w', ('u', 32))]
    for tag, sp, frag in (
        ('atom-unknown', one(wx, ('atom', 'nosuch', [('lit', '1')]), 'w'), 'rule=atom-unknown;edge=1'),
        ('atom-no-fixed', one([('x', ('u', 8)), ('w', ('u', 16))], ('atom', 'add16c', [('lit', '1'), ('lit', '2'), ('lit', '0')]), 'w'), 'rule=atom-no-fixed-signature;edge=1;facts=2'),
        ('atom-arity', one(wx, ('atom', 'add32', [('lit', '1')]), 'w'), 'rule=atom-arity;edge=1;facts=1,2'),
        ('atom-result', one(wx, ('atom', 'add32', [('lit', '1'), ('lit', '1')]), 'x'), 'rule=atom-result-width;edge=1;facts=32,8'),
        ('atom-literal', one(wx, ('atom', 'add32', [('lit', '4294967296'), ('lit', '1')]), 'w'), 'rule=atom-operand-width;edge=1;facts=1,32'),
        ('atom-copy', one(wx, ('atom', 'add32', [('old', 'x'), ('lit', '1')]), 'w'), 'rule=atom-operand-width;edge=1;facts=1,32'),
        ('atom-copy-only', one([('x', ('u', 8)), ('b', ('u', 1))], ('atom', 'xor1', [('old', 'x'), ('lit', '1')]), 'b'), 'rule=atom-operand-width;edge=1;facts=1,1'),
        ('atom-symbol-width', one(wx, ('atom', 'add32', [('symbol',), ('lit', '1')]), 'w', 1), 'rule=atom-operand-width;edge=1;facts=1,32'),
        ('atom-symbol-none', one(wx, ('atom', 'add32', [('symbol',), ('lit', '1')]), 'w'), 'rule=symbol-no-input;edge=1'),
        ('atom-view-width', one(vb4 + [('b', ('u', 1))], ('atom', 'and1', [('view', ['vb0', 'vb1', 'vb2', 'vb3']), ('lit', '1')]), 'b'), 'rule=atom-operand-width;edge=1;facts=1,1'),
    ):
        sp = dict(sp)
        if sp['input'] == 1:
            sp['edges'] = [dict(sp['edges'][0], label=('any',)), dict(frm='s0', to='s1', nexts=[], onvalue=None, label=('end',))]
        ir = scry(sp)
        if ir is None: note(f'named {tag}: the lenient Scry refused it'); continue
        out = admit(ir).stdout
        if not out.startswith('refused') or frag not in out: note(f'named {tag}: expected a refusal naming {frag!r}, got {out.strip()[:160]!r}')
    # the catalogue is the toolchain's: a catalogue of the caller whose entry for a used atom differs (here its schema, with a receipt forged to match the new
    # digest, so that nothing else refuses it) is refused, because a signature that Scry did not read cannot reach an object
    import atom_receipts as ar
    fs = os.path.join(here, '..', '..', '..', 'fsm')
    cat_text = open(os.path.join(fs, 'rune-lowering-catalogue-v1.config.rune')).read()
    k0 = cat_text.index('(atom rotr32-07'); k1 = cat_text.index('(what "', k0) + len('(what "')
    alt_text = cat_text[:k1] + 'X' + cat_text[k1:]
    def config_from(text, name):
        src = os.path.join(work, name + '.config.rune'); out = os.path.join(work, name + '.rune.ir')
        open(src, 'w').write(text)
        if os.path.exists(out): os.remove(out)
        subprocess.run([rune, 'scry', src, '-o', out], check=True, capture_output=True)
        return out
    alt_cat = config_from(alt_text, 'alt-cat')
    rec_text = open(os.path.join(fs, 'rune-atom-receipts-v1.config.rune')).read()
    old_d, new_d = ar.entry_digest(open(CAT).read(), 'rotr32-07'), ar.entry_digest(open(alt_cat).read(), 'rotr32-07')
    r0 = rec_text.index('(receipt corpus-rotr32-07-vm'); r1 = rec_text.index(old_d, r0)
    alt_rec = config_from(rec_text[:r1] + new_d + rec_text[r1 + len(old_d):], 'alt-rec')
    rot = dict(input=None, comps=[('w', ('u', 32)), ('v', ('u', 32))], states=['s0', 's1'],
               edges=[dict(frm='s0', to='s1', nexts=[('w', ('atom', 'rotr32-07', [('old', 'v')]))], onvalue=None, label=None)])
    rir = scry(rot)
    if rir is None: note('named rotr: the lenient Scry refused a lawful machine')
    else:
        good = subprocess.run([tool, 'admit', 'data-demo', rir, CAT, REC, 'vm'], capture_output=True, text=True).stdout
        if not good.startswith('machine-data-v1'): note(f'named rotr: the shipped catalogue was refused: {good.strip()[:120]}')
        alt = subprocess.run([tool, 'admit', 'data-demo', rir, alt_cat, alt_rec, 'vm'], capture_output=True, text=True).stdout
        if 'is not the entry of the catalogue this toolchain carries' not in alt: note(f'named rotr: a catalogue entry that differs from the pinned one was not refused: {alt.strip()[:160]!r}')
    # a selected byte outside its component, in an IR that Scry never wrote: Weave refuses it (Scry refuses the source, so only a forged IR reaches this check)
    bp = dict(input=None, comps=[('od', ('u', 32)), ('c', ('u', 1))], states=['s0', 's1'],
              edges=[dict(frm='s0', to='s1', nexts=[('c', ('lit', '1'))], onvalue=None, label=None, output=[('byte', 0, 'od')])])
    bir = scry(bp)
    if bir is None: note('named byte-position: Scry refused a lawful selection')
    else:
        btext = open(bir).read()
        if '(byte 0 od)' not in btext: note('named byte-position: the IR does not carry the selection')
        else:
            for pos in ('4', '9'):
                forged_ir = os.path.join(work, f'bp{pos}.rune.ir'); open(forged_ir, 'w').write(btext.replace('(byte 0 od)', f'(byte {pos} od)'))
                obj = os.path.join(work, f'bp{pos}.rune.obj')
                if os.path.exists(obj): os.remove(obj)
                if not admit(forged_ir).stdout.startswith('refused') or weave(forged_ir, obj).returncode == 0 or os.path.exists(obj): note(f'named byte-position {pos}: Weave admitted a selection outside its component')
    # an object whose certificate lies about the run bound, with a right payload digest and a right plan seal, is refused by the inspector alone
    sir = scry(sw)
    if sir is not None:
        fr = os.path.join(work, 'n-run.rune.obj')
        subprocess.run([tool, 'forge', 'run', 'data-demo', sir, fr], check=True)
        if not subprocess.run([tool, 'plan', fr], capture_output=True, text=True).stdout.startswith('refused'): note('the inspector accepted a certificate with a wrong run bound')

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
# atoms, by name: resolution, the certificate, the stale built-ins, and the cases that must refuse
at = dict(input=None, comps=[('a', ('u', 1)), ('b', ('u', 1)), ('c', ('u', 1)), ('d', ('u', 8))], states=['s0', 's1'],
          edges=[dict(frm='s0', to='s1', nexts=[('c', ('atom', 'xor1', [('old', 'a'), ('old', 'b')])), ('b', ('atom', 'not1', [('old', 'b')]))], onvalue=None, label=None)])
air = scry(at, 'atoms'); aobj = os.path.join(work, 'atoms.rune.obj')
if air is None or weave(air, aobj).returncode != 0: note('the atom machine was not woven')
else:
    shown = subprocess.run([tool, 'plan', aobj], capture_output=True, text=True).stdout
    if 'cost_bound=4' not in shown or 'atom 0 not1 ' not in shown or 'atom 1 xor1 ' not in shown or 'receipt=exhaustive-xor1-vm' not in shown:
        note('the atom plan: ' + shown)
    # two writes (1 each) plus the costs of not1 and xor1 (1 each) is a cost bound of 4, the same as the independent plan
    if shown != o.plan(at): note('the atom plan differs from the independent plan')
    # a step: c = a xor b, b = not b, both read from the pre-step tuple (a=1, b=1, c=0, d=0: c=0, b=0)
    out = subprocess.run([tool, 'step', aobj, '0', o.pack(at, (1, 1, 0, 0))], capture_output=True, text=True).stdout.strip()
    if out != o.step(at, 0, (1, 1, 0, 0), None) or 'advanced' not in out: note(f'the atom step: {out}')
    # a no-catalogue weave refuses: an atom is a catalogue entry only
    out = subprocess.run([tool, 'admit', 'data-demo', air], capture_output=True, text=True).stdout
    if 'UnknownAtom' not in out: note(f'an atom with no catalogue: {out.strip()[:120]}')
    # every flipped byte of the object is refused
    good = open(aobj, 'rb').read(); accepted = 0
    src_at = good.index(b'data-demo') + len(b'data-demo')   # the source digest is bound by the header, not by the payload digest
    for pos in range(good.index(b'machine-data-table') + 30, len(good)):
        if src_at <= pos < src_at + 32: continue
        flipped = bytearray(good); flipped[pos] ^= 1
        path = os.path.join(work, 'aflip.rune.obj'); open(path, 'wb').write(flipped)
        if not subprocess.run([tool, 'plan', path], capture_output=True, text=True).stdout.startswith('refused'): accepted += 1
    if accepted: note(f'{accepted} flipped bytes of an atom object were accepted by the inspector')
    no_receipt_path = os.path.join(work, 'noreceipt.ir'); _t = open(REC).read(); _c = _t.index('(receipt exhaustive-not1-vm'); open(no_receipt_path, 'w').write(_t[:_c] + _t[_t.index('(receipt ', _c + 1):])
    for kind, frag in (('stale', None), ('cost', None), ('seal', None), ('clauses', None)):
        forged_path = os.path.join(work, f'a-{kind}.rune.obj')
        subprocess.run([tool, 'forge', kind, 'data-demo', air, forged_path, CAT, REC, 'vm'], check=True)
        out = subprocess.run([tool, 'plan', forged_path, CAT, REC], capture_output=True, text=True).stdout
        if not out.startswith('refused'): note(f'the inspector accepted a forged atom object ({kind})')
    # the object is read without the catalogue: clauses that do not hash to the entry digest, and stale built-ins, refuse alone
    for kind in ('clauses', 'stale'):
        out = subprocess.run([tool, 'plan', os.path.join(work, f'a-{kind}.rune.obj')], capture_output=True, text=True).stdout
        if not out.startswith('refused'): note(f'the inspector alone accepted a forged atom object ({kind})')
    if b'(atom xor1 (kind generator)' not in good: note('the object does not carry the clauses of its atoms')
    # the second reading of the inspector accepts the real object and refuses it against another receipts text
    if not subprocess.run([tool, 'plan', aobj, CAT, REC], capture_output=True, text=True).stdout.startswith('machine-data-v1'): note('the inspector refused the real atom object against its catalogue')
    if not subprocess.run([tool, 'plan', aobj, CAT, no_receipt_path], capture_output=True, text=True).stdout.startswith('refused'): note('the inspector accepted an atom object against other receipts')
    # a catalogue without the receipt of an atom: the weave refuses MissingLoweringImplementation
    no_receipt = os.path.join(work, 'noreceipt.ir')
    text = open(REC).read()
    cut = text.index('(receipt exhaustive-not1-vm'); end = text.index('(receipt ', cut + 1)
    open(no_receipt, 'w').write(text[:cut] + text[end:])
    out = subprocess.run([tool, 'admit', 'data-demo', air, CAT, no_receipt, 'vm'], capture_output=True, text=True).stdout
    if 'MissingLoweringImplementation' not in out: note(f'an atom without a receipt: {out.strip()[:140]}')
    out = subprocess.run([tool, 'admit', 'data-demo', air, CAT, REC, 'aarch64'], capture_output=True, text=True).stdout
    if 'MissingLoweringImplementation' in out or not out.strip(): note(f'an atom with an aarch64 receipt (xor1, not1) must resolve there: {out.strip()[:140]}')
    at_or = dict(at, edges=[dict(frm='s0', to='s1', nexts=[('c', ('atom', 'or1', [('old', 'a'), ('old', 'b')]))], onvalue=None, label=None)])
    air_or = scry(at_or, 'atoms-or')
    out = subprocess.run([tool, 'admit', 'data-demo', air_or, CAT, REC, 'aarch64'], capture_output=True, text=True).stdout
    if 'MissingLoweringImplementation' not in out: note(f'an atom with no aarch64 receipt (or1): {out.strip()[:140]}')
# a gap in the middle of a range (the value 2 is covered by no edge) refuses, with its reason
gapm = dict(input=None, comps=[('a', ('u', 3))], states=['s0', 's1', 's2'],
            edges=[dict(frm='s0', to='s1', nexts=[], onvalue=('a', ('set', ['0', '1'])), label=None),
                   dict(frm='s0', to='s2', nexts=[], onvalue=('a', ('set', ['3', '4', '5', '6', '7'])), label=None)])
gir = scry(gapm, 'gapm')
out = admit(gir).stdout if gir else ''
same_at_both(gapm, 'gapm')
if 'rule=tiling-gap;state=1;facts=2,3' not in out: note(f'a gap in the middle of a tiling: {out.strip()[:140]}')
# the run bound (fsm/rune-data-run-bound-v1), by name: a loop that reads a symbol is lawful and a loop that reads none is a ComputeCycle
def plain(a, b): return dict(frm=a, to=b, nexts=[], onvalue=None, label=None)
reads = dict(input=1, comps=[('a', ('u', 2))], states=['s0', 's1', 's2', 's3'],
             edges=[dict(frm='s0', to='s1', nexts=[], onvalue=None, label=('any',)), plain('s1', 's2'), plain('s2', 's3'), plain('s3', 's0')])
rir = scry(reads, 'reads'); robj = os.path.join(work, 'reads.rune.obj')
if rir is None or weave(rir, robj).returncode != 0: note('a cycle through a reading state was not woven')
else:
    shown = subprocess.run([tool, 'plan', robj], capture_output=True, text=True).stdout
    # the longest chain of edges that read nothing is 3 (s1 to s2 to s3 to s0), so 4 steps per symbol, and 9 symbols and ends each follow a chain, one chain follows the last
    if 'steps_per_symbol=4 run_bound=39' not in shown: note('the run bound of the reading loop: ' + shown.splitlines()[1])
    if shown != o.plan(reads): note('the run-bound plan differs from the independent plan')
    # each control state names the longest chain of compute edges that starts there (a reading state starts none)
    for want in ('state 0 s0 initial scrutinee=symbol chain=0', 'state 1 s1 scrutinee=none chain=3', 'state 2 s2 scrutinee=none chain=2', 'state 3 s3 scrutinee=none chain=1'):
        if want not in shown: note(f'the plan lacks {want!r}')
for label, spec in (('a self loop that reads nothing', dict(input=None, comps=[('a', ('u', 2))], states=['s0'], edges=[plain('s0', 's0')])),
                    ('two states that cycle without reading', dict(input=None, comps=[('a', ('u', 2))], states=['s0', 's1'], edges=[plain('s0', 's1'), plain('s1', 's0')])),
                    ('a cycle of compute edges beside a reading state', dict(input=1, comps=[('a', ('u', 2))], states=['s0', 's1', 's2'],
                     edges=[dict(frm='s0', to='s1', nexts=[], onvalue=None, label=('any',)), plain('s1', 's2'), plain('s2', 's1')]))):
    cir = scry(spec, 'cyc')
    same_at_both(spec, 'cyc')
    out = admit(cir).stdout if cir else ''
    if 'rule=compute-cycle;state=' not in out: note(f'{label}: expected compute-cycle, got {out.strip()[:140]}')
free = dict(input=None, comps=[('a', ('u', 2))], states=['s0', 's1', 's2'], edges=[plain('s0', 's1'), plain('s1', 's2')])
fir = scry(free, 'free'); fobj = os.path.join(work, 'free.rune.obj')
if fir is None or weave(fir, fobj).returncode != 0: note('a chain without input was not woven')
elif 'steps_per_symbol=2 run_bound=2' not in subprocess.run([tool, 'plan', fobj], capture_output=True, text=True).stdout: note('the run bound of a chain without input')
# crafted IR (not from Scry): each unlawful edit of a lawful IR is refused with its reason
ir_text = open(ir).read()
crafted = [
  ('a copy between types', ir_text.replace('(next a 5)', '(next a (old e))'), 'rule=copy-type-mismatch;edge=1'),
  ('an explicit keep', ir_text.replace('(next a 5)', '(next a (old a))'), 'rule=explicit-keep;edge=1'),
  ('a gate', ir_text.replace('(transitions', '(guards (guard g)) (transitions', 1), 'outside the closed vocabulary'),
  ('a precondition', ir_text.replace('(data ', '(precondition "p") (data ', 1), 'not carried by this profile'),
  ('a bears', ir_text.replace('(data ', '(bears e) (data ', 1), 'not carried by this profile'),
  ('a literal out of range', ir_text.replace('(next a 5)', '(next a 9)'), 'rule=literal-out-of-range;edge=1'),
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

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./frontdoor/machine_data_oracle.exe"; modrel=src/ocaml/frontdoor/machine_data.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS machine-data-v1 Weave: the independent plan, the denotation step, the inspector, the canonical instance and the refusals agree"; else fail "the machine-data-v1 Weave suite"; fi; fi

mutant "an entry that differs from the pinned catalogue is accepted" 'if Some a.Atom_catalogue.entry_digest <> Atom_pinned.entry_digest a.Atom_catalogue.atom then' 'if false && Some a.Atom_catalogue.entry_digest <> Atom_pinned.entry_digest a.Atom_catalogue.atom then'
mutant "a gap in a tiling is accepted" 'else if ucmp lo e > 0 then Some {' 'else if false then Some {' 1 src/ocaml/admission/data_admission.ml
mutant "an overlap in a tiling is accepted" 'if ucmp lo e < 0 then Some { rule = "tiling-overlap"' 'if false then Some { rule = "tiling-overlap"' 1 src/ocaml/admission/data_admission.ml
mutant "an uncovered tail is accepted" '| Some e -> Some { rule = "tiling-gap"; kind = "state"; ix = state; facts = [ u e; string_of_int bits ] })' '| Some _ -> None)' 1 src/ocaml/admission/data_admission.ml
mutant "writes are not sorted by component" 'let writes = List.sort (fun a b -> compare a.wcomp b.wcomp) nexts in' 'let writes = List.rev nexts in'
mutant "adjacent intervals are not merged" 'ucmp phi (-1L) <> 0 && ucmp (Int64.add phi 1L) lo >= 0 ->' 'ucmp phi (-1L) <> 0 && ucmp (Int64.add phi 1L) lo > 0 ->'
mutant "the cost bound is not computed" 'c_cost_bound = Array.fold_left (fun m e -> max m (edge_cost table e)) 0 table.edges;' 'c_cost_bound = Array.fold_left (fun m _ -> m) 0 table.edges;'
mutant "the packed instance is least significant bit first" 'let bit = Int64.to_int (Int64.logand (Int64.shift_right_logical v (widths.(i) - 1 - k)) 1L) in' 'let bit = Int64.to_int (Int64.logand (Int64.shift_right_logical v k) 1L) in'
mutant "a set padding bit is accepted" 'if not !padding_clear then Error "a padding bit is set"' 'if false && not !padding_clear then Error "a padding bit is set"'
mutant "an index at its state count is accepted" 'if ucmp !v (max_value table.comps.(i).cty) > 0 then bad := Some' 'if false && ucmp !v (max_value table.comps.(i).cty) > 0 then bad := Some'
mutant "a write reads a half-updated tuple" '| Copy c -> tuple.(c)' '| Copy c -> next.(c)'
mutant "the sealed plan digest is not checked" 'else if seal <> plan_digest table then Error ord_digest' 'else if false && seal <> plan_digest table then Error ord_digest'
mutant "a state with several unscrutinised edges is admitted" 'if List.length outs > 1 then
            refuse ord_ir "a state with several edges and no scrutinee is not compelled (no choose rung on the data rail)";' 'if false && List.length outs > 1 then
            refuse ord_ir "a state with several edges and no scrutinee is not compelled (no choose rung on the data rail)";'
mutant "an atom is admitted without a catalogue" 'refuse ord_atom "UnknownAtom: an atom is used and the weave names no catalogue and no receipts"' '{ catalogue = ""; receipts = ""; lowering = "vm" }'
mutant "the cost of an atom is not counted" '(fun total w -> total + 1 + (match w.source with Atom (ai, _) -> table.atoms.(ai).Atom_catalogue.cost | _ -> 0))' '(fun total w -> total + 1 + (match w.source with Atom (ai, _) -> ignore (table, ai); 0 | _ -> 0))'
mutant "stale built-ins are accepted" 'if builtins <> Atom_bindings.builtin_digest then refuse' 'if false && builtins <> Atom_bindings.builtin_digest then refuse'
mutant "an operand of the wrong width is accepted" 'Op_copy c -> if comps.(c) <> U width then bad ()' 'Op_copy c -> if false && comps.(c) <> U width then bad ()' 1 src/ocaml/admission/data_admission.ml
mutant "a result of the wrong type is accepted" 'if comps.(w) <> U out then fail' 'if false && comps.(w) <> U out then fail' 1 src/ocaml/admission/data_admission.ml
mutant "an operand count mismatch is accepted" 'if given <> want then fail "atom-arity"' 'if false && given <> want then fail "atom-arity"' 1 src/ocaml/admission/data_admission.ml
mutant "the clauses of an atom need not hash to its entry digest" 'if not (Atom_catalogue.clauses_ok a) then refuse' 'if false && not (Atom_catalogue.clauses_ok a) then refuse'
mutant "the inspector does not compare the atoms with the catalogue" 'if rs = Array.to_list table.atoms then Ok () else Error ord_atom' '(ignore rs; Ok ())'
mutant "an atom reads the post-step tuple" '| Op_copy c -> Int64.to_int tuple.(c)' '| Op_copy c -> Int64.to_int next.(c)'
mutant "the output bound is not checked" 'if !bad = None && nbytes e > max_output then' 'if false && !bad = None && nbytes e > max_output then' 2 src/ocaml/admission/data_admission.ml
mutant "the emit bound of the certificate is zero" 'c_emit_bound = Array.fold_left (fun m e -> max m (List.length e.output)) 0 table.edges }' 'c_emit_bound = 0 }' 2
mutant "the output bytes are not sealed in the object" 'Weave_core.add_u8 b (List.length e.output);' 'Weave_core.add_u8 b 0;' 2
mutant "Weave locates a tiling one state early" 'Data_admission.tiling ~state:(s + 1) ~bits:(bits_of table.comps.(c).cty)' 'Data_admission.tiling ~state:s ~bits:(bits_of table.comps.(c).cty)'
mutant "a cycle of compute edges is admitted" 'if settled = n then Ok (List.rev !order)' 'if true then Ok (List.rev !order)' 1 src/ocaml/admission/data_admission.ml
mutant "a state that reads is counted as a compute state" 'let compute e = table.scruts.(e.src) <> Symbol_scrut in' 'let compute _ = true in'
mutant "steps per symbol omits the consuming step" '| Some _ -> Ok (l + 1, ' '| Some _ -> Ok (l, '
mutant "the run bound forgets the chain after the last symbol" '((table.stream_max + 1) * (l + 1)) + l)' '((table.stream_max + 1) * (l + 1)))'
mutant "the run bound ignores the stream bound" '((table.stream_max + 1) * (l + 1)) + l)' '(l + 1) + l)'
mutant "a state chain ignores the chain after its successor" 'max m (w + chain.(t))' 'max m (w + (0 * chain.(t)))'
mutant "the inspector does not compare the run bound" '|| c.c_steps_per_symbol <> steps || c.c_run_bound <> run then' '|| (ignore (steps, run); false) then'
mutant "a view reads its bytes least significant first" 'Array.fold_left (fun acc c -> (acc lsl 8) lor Int64.to_int tuple.(c)) 0 cs)' 'Array.fold_right (fun c acc -> (acc lsl 8) lor Int64.to_int tuple.(c)) cs 0)'
mutant "a view over a component that is not u8 is admitted" 'Array.exists (fun c -> comps.(c) <> U 8) cs' 'false && Array.exists (fun c -> comps.(c) <> U 8) cs' 1 src/ocaml/admission/data_admission.ml
mutant "a view that repeats a component is admitted" 'if List.length (List.sort_uniq compare (Array.to_list cs)) <> Array.length cs then' 'if false && List.length (List.sort_uniq compare (Array.to_list cs)) <> Array.length cs then' 1 src/ocaml/admission/data_admission.ml
mutant "a view is admitted where the atom reads fewer than 32 bits" 'else if width <> 32 then bad ())' 'else if false then bad ())' 1 src/ocaml/admission/data_admission.ml
mutant "the object forgets the order of a view" 'Op_view cs -> Weave_core.add_u8 b 3; Array.iter (fun c -> Weave_core.add_u16 b c) cs)' 'Op_view cs -> Weave_core.add_u8 b 3; Array.iter (fun c -> Weave_core.add_u16 b c) (let r = Array.copy cs in Array.sort compare r; r))'
mutant "a symbol wider than 8 bytes is admitted" '| Some w when w > max_symbol_bytes ->' '| Some w when false && w > max_symbol_bytes ->' 1 src/ocaml/admission/data_admission.ml
mutant "the position of a selected byte is not sealed in the object" '| Out_byte (c, k) -> Weave_core.add_u8 b 3; Weave_core.add_u16 b c; Weave_core.add_u8 b k)' '| Out_byte (c, k) -> Weave_core.add_u8 b 3; Weave_core.add_u16 b c; Weave_core.add_u8 b (k land 0))' 2
mutant "a selected byte outside its component is admitted" '| U n when n >= 8 && n <= 64 && n mod 8 = 0 -> if k < 0 || k >= n / 8 then fail' '| U n when n >= 8 && n <= 64 && n mod 8 = 0 -> if k < 0 || k >= n then fail' 1 src/ocaml/admission/data_admission.ml
run_mutants
[ "$failures" = 0 ] && echo "PASS machine-data-weave-v1" || { echo "FAIL machine-data-weave-v1: $failures"; exit 1; }
