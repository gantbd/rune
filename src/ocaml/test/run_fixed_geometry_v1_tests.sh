#!/bin/sh
# fsm/rune-fixed-geometry-v1 (design fsm/rune-engrave-fixed-geometry-v1, req/machine-compose-v1.md 4c): the record of fourteen u64 that heads the constant of a
# fixed-shape image, computed by a Rune machine from the numbers of the sealed plan. Three oracles. The record of every fixed-shape image that Engrave writes (the
# machines of the container cascade and generated machines that differ in width, components, symbol width and flags) is the record the machine computes from the plan
# that `rune invoke --plan` prints for the same object (the independent oracle: the OCaml engine). A transcription of the arithmetic (fixed_geometry_gen.model) is held to
# those images and to the machine on random plans, on the edge of every rounding and on every number just above its maximum, which the machine refuses with no output.
# The committed machine is the canonical layout of the output of fixed_geometry_gen.py, its certificate is constant, and each fault of the generator changes the answer.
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
import sys, os, re, random, struct, subprocess
from concurrent.futures import ThreadPoolExecutor
rune, root, tmp, here = sys.argv[1:]
sys.path.insert(0, here)
import fixed_geometry_gen as gen
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def sh(*a, **k): return subprocess.run(list(a), capture_output=True, timeout=60, **k)
def config(name):
    out = os.path.join(tmp, name + '.rune.ir')
    assert sh(rune, 'scry', os.path.join(root, 'fsm', name), '-o', out).returncode == 0, name
    return out
CAT, REC = config('rune-lowering-catalogue-v1.config.rune'), config('rune-atom-receipts-v1.config.rune')
FIXED = 'aarch64-apple-darwin-machine-data-fixed-v1'
def weave(text, base, entry, tag):
    d = os.path.join(tmp, tag); os.makedirs(d)
    s = os.path.join(d, base + '.machine.rune'); open(s, 'w').write(text)
    ir, obj = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj')
    if sh(rune, 'scry', s, '-o', ir).returncode != 0: return None
    if sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', entry, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', obj).returncode != 0: return None
    return obj
def engrave(obj, *extra):
    exe = obj[:-len('.rune.obj')] + ('.fixed.exe' if extra else '.exe')
    return exe if sh(rune, 'engrave', *extra, '--catalogue', CAT, '--receipts', REC, obj, '-o', exe).returncode == 0 else None
committed = open(os.path.join(root, 'fsm', 'rune-fixed-geometry-v1.machine.rune')).read()
g = os.path.join(tmp, 'gen.rune'); open(g, 'w').write(gen.build())
if sh(rune, 'scribe', '-o', os.path.join(tmp, 'gen-canonical.rune'), g).returncode != 0 or open(os.path.join(tmp, 'gen-canonical.rune')).read() != committed:
    note('fsm/rune-fixed-geometry-v1.machine.rune is not the canonical layout of the output of fixed_geometry_gen.py')
obj = weave(committed, 'fixed-geometry-v1', 'fixed-geometry-v1', 'good'); exe = obj and engrave(obj)
if exe is None: note('the geometry machine was refused'); sys.exit(1)
plan = sh(rune, 'invoke', obj, '--plan').stdout.decode().split('\n')[1]
WB = (int(re.search(r'width_bits=(\d+)', plan).group(1)) + 7) // 8
steps = int(re.search(r'run_bound=(\d+)', plan).group(1))
def run(exe_, vals):
    inst = b''.join(v.to_bytes(4, 'big') for v in vals) + bytes(WB - 4 * len(vals)); state, out = 0, b''
    for _ in range(steps + 20):
        p = sh(exe_, input=state.to_bytes(2, 'big') + bytes([0, 0]) + inst)
        o = p.stdout
        if p.returncode != 0: return out if p.returncode == 1 else None
        state = int.from_bytes(o[3:5], 'big'); inst = o[5:5 + WB]; n = o[5 + WB]; out += o[6 + WB:6 + WB + n]
    return None
def want(vals):
    m = gen.model(*vals); return gen.record(m) if m else b''
def many(exe_, cases):
    with ThreadPoolExecutor(6) as ex: return list(ex.map(lambda c: run(exe_, c), cases))
print(f'  the certificate of the machine is {steps} steps for every instance ({WB} bytes of instance)')
rng = random.Random(20261209)
cases = [(1, 8, 0, 0, 2, 0, 0), (2, 11, 1, 4096, 3, 2, 1), (1, 40000, 0, 0, 1, 0, 0), (0, 0, 0, 0, 0, 0, 0), (1024, 32768, 8, 4096, 524287, 65535, 1)]
for ncomp in (1, 2, 3, 1023, 1024, 1025): cases.append((ncomp, 100, 0, 0, 1, 0, 0))                                  # the edge of the components and of the rounding of eight bytes each
for bits in (1, 7, 8, 9, 15, 16, 17, 32767, 32768, 32769): cases.append((3, bits, 1, 100, 2, 1, 0))                    # the edge of the bytes of an instance
for sw in (0, 1, 7, 8, 9): cases.append((2, 20, sw, 4096, 3, 2, 1))
for smax in (1, 4095, 4096, 4097, 10**6): cases.append((2, 20, 2, smax, 3, 2, 0))                                    # the chunk law
for steps_ in (0, 1, 524287, 524288): cases.append((2, 20, 2, 4096, steps_, 2, 0))
for eps in (0, 1, 255, 256, 65535, 65536): cases.append((2, 20, 1, 4096, 3, eps, 0))                                   # the most emitted: refused above one mebibyte
for emits in (0, 1, 2): cases.append((2, 20, 1, 100, 3, 2, emits))
cases += [(rng.randrange(0, 1100), rng.randrange(0, 33000), rng.choice([0, 0, 1, 2, 3, 8]), rng.choice([0, 1, 7, 64, 4096, 5000]), rng.randrange(0, 600000), rng.choice([0, 1, 2, 32, 300, 1000]), rng.randrange(0, 2)) for _ in range(60)]
got = many(exe, cases)
agree = refused = 0
for c, r in zip(cases, got):
    if r != want(c): note(f'the record of {c} is {None if r is None else r.hex()}, the transcription says {want(c).hex()}')
    else:
        agree += 1; refused += (r == b'')
print(f'  {agree} of {len(cases)} plans give the record of the transcription ({refused} above a maximum, refused with no output)')
# the independent oracle: the record in the image that Engrave writes for the same object
def wide(width):
    ros = lambda t: f'(rosetta (intent "{t}") (values exact-input) (outcomes "{t}") (who "the geometry test") (what "{t}") (when "on the path") (where "boundary") (why "width") (how "generated") (extent "one") (examples "{t}"))'
    e = [f'(machine wide-{width}', '  ' + ros('wide'), '  (initial rd)', f'  (input-symbol word (bytes {width}))', '  (input-stream (vector 4096 word))', f'  (input-cost (on-symbol {width + 1}) (on-end 1) (transition 1) (emit 1))']
    for k in range(width + 1): e.append(f'  (component c{k} (u 8))')
    for n in ('rd', 'done'): e.append(f'  (state {n} {ros(n)})')
    e.append(f'  (edge (from rd) (to rd) {ros("rr")} (on-symbol word any) (output 7))'); e.append(f'  (edge (from rd) (to done) {ros("rd")} (on-end))')
    return '\n'.join(e) + ')\n'
real = [(b, e, open(os.path.join(root, 'fsm', b + '.machine.rune')).read()) for b, e in (('rune-flat-v1', 'flat-v1'), ('rune-container-body-v1', 'container-body-v1'), ('rune-container-frame-v1', 'container-frame-v1'),
        ('rune-container-tag-v1', 'container-tag-v1'), ('rune-container-sig-v1', 'container-sig-v1'), ('rune-sha256-stream-v1', 'sha256-stream-v1'), ('rune-container-layout-v1', 'container-layout-v1'),
        ('rune-container-sig-v1', 'container-sig-v1'))]
real += [(f'wide-{w}', f'wide-{w}', wide(w)) for w in (1, 2, 3, 5, 8)] + [('rune-fixed-geometry-v1', 'fixed-geometry-v1', committed)]
seen = set(); done = 0
for base, entry, text in real:
    if base in seen: continue
    seen.add(base)
    o = weave(text, base.replace('rune-', ''), entry, 'img-' + base)
    f = o and engrave(o, '--target', FIXED)
    if f is None: note(f'{base}: no fixed-shape image'); continue
    p = sh(rune, 'invoke', o, '--plan').stdout.decode().split('\n')
    c = [l for l in p if l.startswith('certificate ')][0]; num = lambda k: int(re.search(k + r'=(\d+)', c).group(1))
    sw = re.search(r'input symbol bytes=(\d+)', '\n'.join(p)); sw = int(sw.group(1)) if sw else 0
    vals = (num('components'), num('width_bits'), sw, num('stream_max'), num('steps_per_symbol'), num('emit_per_symbol'), 1 if num('emit_bound') > 0 else 0)
    b = open(f, 'rb').read(); od = sh('otool', '-l', f).stdout.decode(); i = od.index('sectname __const'); off = int(re.search(r'offset (\d+)', od[i:i + 400]).group(1))
    image = b[off:off + 112]; m = run(exe, vals)
    if m != image: note(f'{base}: the machine gives {None if m is None else m.hex()} from {vals}, the image Engrave wrote holds {image.hex()}')
    elif gen.record(gen.model(*vals)) != image: note(f'{base}: the transcription differs from the image for {vals}')
    else: done += 1; print(f'  PASS {base}: the record in its fixed-shape image ({vals[1]} bits, {vals[0]} components, symbol {vals[2]}, frame {struct.unpack("<Q", image[:8])[0]}) is the record the machine computes from its plan')
if done < 8: note(f'only {done} images were compared')
# the faults of the generator each change an answer
for fault in ('steps-max', 'inst-floor', 'chunk-law', 'round-req', 'reply-off'):
    o = weave(gen.build(fault), 'fixed-geometry-v1', 'fixed-geometry-v1', 'f-' + fault); e = o and engrave(o)
    if e is None: print(f'  PASS caught: {fault} is refused'); continue
    sub = cases[:40] + cases[-30:]
    wrong = [c for c, r in zip(sub, many(e, sub)) if r != want(c)]
    if wrong: print(f'  PASS caught: {fault} changes the record of {len(wrong)} of {len(sub)} plans')
    else: note(f'fault survived: {fault}')
sys.exit(1 if bad else 0)
PY
echo "PASS fixed-geometry-v1"
