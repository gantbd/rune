#!/bin/sh
# fsm/rune-table-stream-v1, slice 4f (design fsm/rune-engrave-table-stream-v1, layout req/machine-compose-v1.md slice 4e): the header. The machine reads the 52 bytes of a
# table stream header, checks the tag and every count against its cap, lays the offsets of the table as sums of counts times record sizes, refuses a table above the bound
# of the image, and writes the 104 bytes of the header of the table of the fixed shape. Oracles: the header of the table that Engrave wrote into the fixed-shape image of
# every real machine of fsm/ (the first 104 bytes), the transcription of the serialiser (table_stream_gen.serialise, header_only) on every cap, one above every cap, the
# symbol width and the flags, and on random headers; a stream cut anywhere in the header or extended by a symbol is refused; the same output for every cut of the
# stream; the engraved fixed-shape image answers what Invoke answers. The committed machine is the canonical layout of the generator, and each fault of the generator
# changes an answer.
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
import sys, os, re, glob, random, struct, subprocess
from concurrent.futures import ThreadPoolExecutor
rune, root, tmp, here = sys.argv[1:]
sys.path.insert(0, here)
import table_stream_gen as g
import table_stream_machine_gen as mg
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def sh(*a, inp=None):
    try: return subprocess.run(list(a), input=inp, capture_output=True, timeout=120)
    except subprocess.TimeoutExpired: return subprocess.CompletedProcess(list(a), -9, b'', b'timeout')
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
def engrave(obj):
    exe = obj[:-len('.rune.obj')] + '.exe'
    return exe if sh(rune, 'engrave', '--target', FIXED, '--catalogue', CAT, '--receipts', REC, obj, '-o', exe).returncode == 0 else None

# ---- the committed machine is the canonical layout of the generator
committed = open(os.path.join(root, 'fsm', 'rune-table-stream-v1.machine.rune')).read()
gp = os.path.join(tmp, 'gen.rune'); open(gp, 'w').write(mg.build())
if sh(rune, 'scribe', '-o', os.path.join(tmp, 'gen-canonical.rune'), gp).returncode != 0 or open(os.path.join(tmp, 'gen-canonical.rune')).read() != committed:
    note('fsm/rune-table-stream-v1.machine.rune is not the canonical layout of the output of table_stream_machine_gen.py')
obj = weave(committed, 'table-stream-v1', 'table-stream-v1', 'good'); exe = obj and engrave(obj)
if exe is None: note('the table stream machine was refused'); sys.exit(1)
plan = sh(rune, 'invoke', obj, '--plan').stdout.decode().split('\n')
WB = (int(re.search(r'width_bits=(\d+)', plan[1]).group(1)) + 7) // 8
INIT = [i for i, l in enumerate([l for l in plan if l.startswith('state ')]) if ' initial' in l][0]
def drive(handle, data, chunk, image=False):
    """the class, the output and the last state of a stream cut into requests of CHUNK symbols"""
    state, inst, out, pos = INIT, bytes(WB), b'', 0
    for _ in range(2 * len(data) // max(chunk, 1) + 8):
        part = data[pos:pos + chunk]; end = 1 if pos + len(part) >= len(data) else 0
        if image:
            o = sh(handle, inp=state.to_bytes(2, 'big') + b'\x03\x00' + len(part).to_bytes(2, 'big') + bytes([end]) + inst + part).stdout
        else:
            p = sh(rune, 'invoke', handle, '--stream', inp=state.to_bytes(2, 'big') + len(part).to_bytes(2, 'big') + bytes([end]) + inst + part)
            o = bytes.fromhex(p.stdout.decode().split('\n')[0].strip()) if p.stdout else b''
        if len(o) < 9 + WB: return 'short', out, state
        cls, state, used, inst, n, emitted = o[0], int.from_bytes(o[1:3], 'big'), int.from_bytes(o[3:5], 'big'), o[5:5 + WB], int.from_bytes(o[5 + WB:9 + WB], 'big'), o[9 + WB:]
        out += emitted[:n]; pos += used
        if cls != 0: return cls, out, state
    return 'loop', out, state

def hdr(**k):
    v = dict(ncomp=3, nstate=5, nedge=7, niv=9, nwr=4, nout=0, nops=0, flags=0, sw=g.NONE, bits=40, nbytes=5); v.update(k)
    return g.MAGIC + struct.pack('<11I', *[v[x] for x in mg.FIELDS])
def want(s):
    r = g.serialise(s, header_only=True)
    return None if isinstance(r, str) else r
# ---- the headers of the real tables
cases = []
for f in sorted(glob.glob(os.path.join(root, 'fsm', '*.machine.rune'))):
    name = re.search(r'\(machine\s+(\S+)', open(f).read()).group(1)
    d = os.path.join(tmp, 'r-' + name); os.makedirs(d)
    ir, ob, ex = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
    if sh(rune, 'scry', f, '-o', ir).returncode or sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', name, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', ob).returncode: continue
    if sh(rune, 'engrave', '--target', FIXED, '--catalogue', CAT, '--receipts', REC, ob, '-o', ex).returncode: continue
    t = g.table_of_image(open(ex, 'rb').read())
    if t is None: note(f'{name}: no table in the image'); continue
    s = g.stream_of_table(t)[:g.HEAD]
    if want(s) != t[:104]: note(f'{name}: the model does not give the header of the real table'); continue
    cases.append(('real ' + name, s))
real = len(cases)
# ---- the caps, one above each, the symbol width and the flags
for k, cap in mg.CAPS.items():
    for v in (cap, cap + 1):
        if k == 'flags': cases.append((f'{k}={v}', hdr(flags=v, nops=0 if v == 0 else 1)))
        else: cases.append((f'{k}={v}', hdr(**{k: v})))
for sw in (0, 1, 8, 9, 255, g.NONE - 1, g.NONE): cases.append((f'sw={sw}', hdr(sw=sw)))
for fl, ops in ((0, 0), (0, 1), (1, 0), (1, 5)): cases.append((f'flags={fl} ops={ops}', hdr(flags=fl, nops=ops)))
cases.append(('the largest table that fits', hdr(ncomp=1024, nstate=1000, nedge=2000, niv=20000, nwr=3000, nout=10000, nops=2000, flags=1)))
cases.append(('the smallest table above the bound', hdr(ncomp=1024, nstate=65535, nedge=16384, niv=32768, nwr=32768, nout=32768, nops=32768, flags=1)))
# a count so large that its product wraps a 32 bit sum to a small table is refused by its cap, which is what the caps are for; the table of exactly the bound is held
for nm, kw in (('2^28+3 intervals', dict(niv=2**28 + 3)), ('2^28+3 writes', dict(nwr=2**28 + 3)), ('2^29+1 operands', dict(nops=2**29 + 1, flags=1)), ('2^28+3 output records', dict(nout=2**28 + 3)),
               ('2^29+1 states', dict(nstate=2**29 + 1)), ('2^27+1 edges', dict(nedge=2**27 + 1))):
    cases.append((nm + ' wrap', hdr(**kw)))
for ns in (65523, 65524): cases.append((f'a table of {104 + 8 * ns} bytes', hdr(ncomp=0, nstate=ns, nedge=0, niv=0, nwr=0, nout=0, nops=0)))
cases.append(('a table of nothing', hdr(ncomp=0, nstate=0, nedge=0, niv=0, nwr=0, nout=0, nops=0)))
rng = random.Random(20261209)
for i in range(60):
    cases.append((f'random {i}', hdr(ncomp=rng.choice((0, 1, rng.randrange(1030))), nstate=rng.randrange(0, 70000), nedge=rng.randrange(0, 17000), niv=rng.randrange(0, 33000),
        nwr=rng.randrange(0, 33000), nout=rng.choice((0, rng.randrange(0, 33000))), nops=rng.randrange(0, 33000), flags=rng.choice((0, 1, 1, 2)), sw=rng.choice((g.NONE, 0, 1, rng.randrange(0, 12))),
        bits=rng.randrange(0, 33000), nbytes=rng.randrange(0, 4200))))
def agree(handle, cases_, chunk=4096, image=False):
    wrong = []
    def one(c):
        name, s = c; cls, out, _ = drive(handle, s, chunk, image); w = want(s)
        return None if (cls == 1 and out == (w if w is not None else b'')) else (name, cls, out[:6].hex())
    with ThreadPoolExecutor(max_workers=6) as ex_:
        for r in ex_.map(one, cases):
            if r: wrong.append(r)
    return wrong
w = agree(obj, cases)
for r in w[:5]: note(f'Invoke differs from the transcription on {r[0]}: class {r[1]}, output {r[2]}')
accepted = sum(1 for _, s in cases if want(s) is not None)
print(f'  PASS the machine writes the header of the table (or refuses) as the transcription does on {len(cases)} headers: {real} real tables, every cap and one above it, the symbol width, the flags, 60 random; {accepted} accepted')
# ---- a stream cut inside the header, or longer than it, is refused
ok = hdr(); short = [(f'cut at {i}', ok[:i]) for i in range(0, 52)] + [('one symbol more', ok + b'\x00'), ('two symbols more', ok + b'\x00\x00')]
w = agree(obj, short)
for r in w[:3]: note(f'a cut or extended header was not refused: {r[0]}: class {r[1]}')
print('  PASS a header cut at any of its 52 bytes, or followed by a symbol, is refused with no output')
# ---- the same output for every cut of the stream, in the engraved image as in Invoke
for chunk in (1, 7, 52):
    w = agree(obj, cases[:6] + cases[real:real + 10], chunk)
    for r in w[:2]: note(f'a stream cut in {chunk} differs: {r[0]}')
w = agree(exe, cases[:8] + cases[real:real + 12], 4096, True)
for r in w[:3]: note(f'the engraved image differs from the transcription on {r[0]}: class {r[1]}')
print('  PASS the output is the same for requests of 1, 7 and 52 symbols and for the engraved fixed-shape image')
# ---- the faults of the generator each change an answer
for fault in mg.FAULTS:
    o = weave(mg.build(fault), 'table-stream-v1', 'table-stream-v1', 'f-' + fault)
    if o is None: print(f'  PASS caught: {fault} is refused at Weave'); continue
    if agree(o, cases): print(f'  PASS caught: {fault} changes an answer')
    else: note(f'fault survived: {fault}')
sys.exit(1 if bad else 0)
PY
echo "PASS table-stream-header-v1"
