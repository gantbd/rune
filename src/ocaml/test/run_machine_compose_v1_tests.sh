#!/bin/sh
# machine-compose-v1, slice 1 (req/machine-compose-v1.md): the reference of the composition form, compose_ref.py, executes the container cascade written as a
# composition (fixtures/compose/container-cascade-v1.composition.rune) over the stage objects through Invoke, and the file it yields must equal, byte for byte, the image the
# OCaml builder wrote (the independent oracle). The refusals of the form are each exercised by a source that must be refused; the observed steps and bytes of every
# statement must stay within the certificate, and each faulty certificate is exceeded by the run; a fault of the composition itself changes the file.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe 2>/dev/null) || { echo "FAIL build" >&2; exit 1; }
python3 - "$rune" "$root" "$tmp" "$here" <<'PY'
import sys, os, subprocess
rune, root, tmp, here = sys.argv[1:]
sys.path.insert(0, here)
import compose_ref as cr
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def sh(*a, **k): return subprocess.run(list(a), capture_output=True, **k)
def config(name):
    out = os.path.join(tmp, name + '.rune.ir')
    assert sh(rune, 'scry', os.path.join(root, 'fsm', name), '-o', out).returncode == 0, name
    return out
CAT, REC = config('rune-lowering-catalogue-v1.config.rune'), config('rune-atom-receipts-v1.config.rune')
def build(base, entry, tag, engrave=False):
    d = os.path.join(tmp, tag); os.makedirs(d)
    s = os.path.join(d, base.replace('rune-', '') + '.machine.rune'); open(s, 'w').write(open(os.path.join(root, 'fsm', base + '.machine.rune')).read())
    ir, obj, exe = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
    assert sh(rune, 'scry', s, '-o', ir).returncode == 0 and sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', entry, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', obj).returncode == 0, base
    if engrave: assert sh(rune, 'engrave', '--catalogue', CAT, '--receipts', REC, obj, '-o', exe).returncode == 0, base
    return obj, exe
stages = {n: cr.Stage(rune, build(b, e, n)[0]) for n, b, e in (('frame', 'rune-container-frame-v1', 'container-frame-v1'), ('body', 'rune-container-body-v1', 'container-body-v1'),
          ('hash', 'rune-sha256-stream-v1', 'sha256-stream-v1'), ('sig', 'rune-container-sig-v1', 'container-sig-v1'))}
src = open(os.path.join(here, 'fixtures', 'compose', 'container-cascade-v1.composition.rune')).read()
def layout_numbers(image_obj, nw, cl, il):
    st = cr.Stage(rune, image_obj)
    return None
# the numbers of the layout, from the layout machine (a machine without a stream: its attempts walked by Invoke --state)
lay_obj = build('rune-container-layout-v1', 'container-layout-v1', 'layout')[0]
lay = cr.Stage(rune, lay_obj)
def layout(nw, cl, il):
    inst = nw.to_bytes(4, 'big') + cl.to_bytes(4, 'big') + il.to_bytes(4, 'big'); inst += bytes(lay.WB - len(inst)); state, out = lay.initial, b''
    for _ in range(200):
        p = sh(rune, 'invoke', lay_obj, '--state', str(state), '--instance', inst.hex())
        o = bytes.fromhex(p.stdout.decode().split('\n')[0])
        if o[0] != 0: break
        state = int.from_bytes(o[3:5], 'big'); inst = o[5:5 + lay.WB]; k = o[5 + lay.WB]; out += o[6 + lay.WB:6 + lay.WB + k]
    return [int.from_bytes(out[4 * i:4 * i + 4], 'big') for i in range(10)]
def inputs_of(b):
    le = lambda o, n: int.from_bytes(b[o:o + n], 'little')
    pb, cl = le(216, 8), le(296, 8); cdo = le(776, 4) + 20; il = int.from_bytes(b[cdo + 16:cdo + 20], 'big') - 88 - 1
    L = layout(pb // 4, cl, il)    # co ts bo so slots cd bl tot pb ids
    pump = b[784:784 + pb] + b[le(304, 4):le(304, 4) + cl] + bytes(L[2] - L[0] - cl) + b[L[2]:L[2] + 30]
    n32 = lambda *v: b''.join(x.to_bytes(4, 'big') for x in v)
    return dict(fnum=n32(L[0], L[2], L[3], pb, cl), bnum=n32(L[0], L[1], L[2], L[3], L[6], L[7], L[8], cl), snum=n32(L[6], L[5], L[9], L[4], L[3], L[1]),
                pump=pump, identity=b[cdo + 88:cdo + 88 + il + 1])
imgs = []
for label, base, entry in (('the flat printer', 'rune-flat-v1', 'flat-v1'), ('the layout machine', 'rune-container-layout-v1', 'container-layout-v1')):
    imgs.append((label, open(build(base, entry, 'img-' + base, engrave=True)[1], 'rb').read()))
comp = cr.Composition(src)
plans = {n: s.plan for n, s in stages.items()}
for label, b in imgs:
    ins = inputs_of(b)
    out, trace, (env_b, steps_b, out_b) = comp.run(stages, ins)
    if out != b: note(f'{label}: the composition yields {len(out)} bytes, the builder wrote {len(b)} (first difference at {next((i for i in range(min(len(out), len(b))) if out[i] != b[i]), "end")})')
    else: print(f'  PASS {label}: the cascade as a composition yields the {len(b)} byte file the OCaml builder wrote, within its certificate ({sum(s for _, s in trace.values())} steps of {sum(steps_b.values())})')
    first = (label, b, ins, trace, env_b, steps_b)
label, b, ins, trace, env_b, steps_b = first
# ---- the certificate holds on a run and each faulty certificate is exceeded. The bounds of the shipped source are declared for the largest image (a bound of 524,288
# bytes), so they are loose for a small one; the certificate is held against a source whose declared bounds are the lengths the run showed
import re
tight = src.replace('(bytes 400000)', f'(bytes {len(ins["pump"])})')
for name, (nbytes, _) in trace.items():
    tight = re.sub(r'(\(let ' + name + r' \(.*?\(bound )\d+(\)\)\))', lambda m: m.group(1) + str(nbytes) + m.group(2), tight)
tight = tight.replace('(max 32)', f'(max {-(-trace["body1"][0] // 16384)})')
tc = cr.Composition(tight)
try:
    tout, ttrace, (tenv, tsteps, _) = tc.run(stages, ins)
    ok = tout == b
except cr.Refusal as r: ok = False; print('   ', r)
if not ok: note('the composition with the declared bounds of the run does not hold its certificate')
else: print(f'  PASS the certificate holds on a run: {sum(s for _, s in ttrace.values())} steps of {sum(tsteps.values())} certified, with the bounds of the run declared')
# a product of N pieces of C bytes is certified at N runs of S_t (C + 2) steps and N E_t (C + 2) bytes: the formula held against its own arithmetic (the slack of the
# bounds is far above one run of a page, so the run cannot catch a product counted once)
S_h, E_h, _, _ = plans['hash']; N = -(-trace['body1'][0] // 16384)
if tsteps['hashes'] != N * S_h * (16384 + 2) or tenv['hashes'] != min(trace['hashes'][0], N * E_h * (16384 + 2)): note('the certificate of a product is not N runs of the bound of one piece')
else: print(f'  PASS the certificate of the product over {N} pages is {N} runs of {S_h} * (16384 + 2) steps, and its bytes the declared bound')
for fault in ('emit-add', 'steps-add', 'bound-ignored'):
    try: fe, fs, _ = tc.certificate(plans, fault)
    except cr.Refusal: print(f'  PASS caught: the faulty certificate {fault} is refused (its product stream is no longer within cut * max)'); continue
    over = [n for n, (by, st) in ttrace.items() if by > fe[n] or st > fs[n]]
    if over: print(f'  PASS caught: the faulty certificate {fault} is exceeded by the run at {", ".join(over)}')
    elif fault == 'bound-ignored':
        if sum(fs.values()) > sum(tsteps.values()) and fe != tenv: print('  PASS caught: a certificate that ignores the declared bounds differs from the one that uses them')
        else: note('faulty certificate survived: bound-ignored')
    else: note(f'faulty certificate survived: {fault}')
# ---- the refusals of the form
base = src
def refused(text, why, supplied=None):
    try:
        c = cr.Composition(text); c.certificate(plans)
        if supplied is not None: c.run(stages, supplied)
    except cr.Refusal as r: print(f'  PASS refused: {why}'); return
    note(f'not refused: {why}')
refused(base.replace('(let body0 (run body (instance (cat bnum (zeros 16))) (stream tags) (bound 524288)))', '(let body0 (run body (instance (cat bnum (zeros 16))) (stream later) (bound 524288)))\n  (let later (run body (stream tags)))'), 'a name used before it is defined (there is no cycle to write)')
refused(base.replace('(let digest', '(let tags (run hash (stream pump)))\n  (let digest'), 'a name defined twice')
refused(base.replace('(stage hash sha256-stream-v1)', ''), 'a stage that is not declared')
refused(base.replace('(max 32)', '(max 0)'), 'a product with a maximum that is not positive')
refused(base.replace('(input pump (bytes 400000))', '(input pump (bytes 400000))\n  (input huge (bytes 900000))').replace('(stream body1) (bound 1024)))', '(stream (cat body1 huge)) (bound 1024)))'), 'a product stream longer than cut * max')
refused(base.replace('(instance (cat bnum (zeros 16)))', '(instance (cat bnum (zeros 400)))'), 'an instance wider than the stage')
refused(base.replace('(slice digest 0 16)', '(slice digest 16 32)'), 'a slice outside its bytes')
refused(base.replace('(output (cat body1 sigout))', '(output (cat body1 sigout))\n  (let late (run hash (stream pump)))'), 'a statement after the output')
refused(base.replace('(cut 16384)', '(cut n)'), 'a cut that is not a constant')
refused(base, 'an input longer than its declaration', dict(ins, pump=bytes(400001)))
refused(base, 'an input that is missing', {k: v for k, v in ins.items() if k != 'identity'})
# ---- a fault of the composition itself changes the file
for why, old, new in (('the pages are cut at 8192', '(cut 16384)', '(cut 8192)'), ('the UUID is the wrong bytes of the digest', '(slice digest 0 16)', '(slice digest 16 16)'),
                      ('the body is hashed once with the UUID it already holds', '(let digest (run hash (stream body0) (bound 32)))', '(let digest (run hash (stream tags) (bound 32)))'),
                      ('the signature stream lacks the identity', '(cat (bytes 0 0 0 1 0 2 0 3 7) identity hashes)', '(cat (bytes 0 0 0 1 0 2 0 3 7) hashes)')):
    try:
        out = cr.Composition(base.replace(old, new)).run(stages, ins)[0]
    except cr.Refusal: print(f'  PASS caught: {why} is refused'); continue
    if out != b: print(f'  PASS caught: {why} changes the file')
    else: note(f'fault survived: {why}')
sys.exit(1 if bad else 0)
PY
echo "PASS machine-compose-v1"
