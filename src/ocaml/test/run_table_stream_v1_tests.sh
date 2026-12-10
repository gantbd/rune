#!/bin/sh
# fsm/rune-table-stream-v1 (design fsm/rune-engrave-table-stream-v1, layout req/machine-compose-v1.md slice 4e): the table serialiser. The machine reads a table stream
# (the header of counts, then the sections in table order) and writes the table of the fixed shape that `Native_data_image.table_bytes ~fixed:true` writes, or ends in
# `over`. Oracles: the table that Engrave wrote into the fixed-shape image of every real machine of fsm/ (the stream is made from it by leaving out the computed fields),
# byte for byte, in the engraved image; the transcription (table_stream_gen.serialise) on every fault of a stream and on random single byte changes and cuts of small
# streams (an accepted stream gives the transcription's table in `done`, a refused one ends in `over`, whatever it wrote before); the same output for every cut of the
# stream; the image answers what Invoke answers. The committed machine is the canonical layout of the generator and each fault of the generator changes an answer.
# The caps and the wrap of a count are held by run_table_stream_header_v1_tests.sh, which tests the header slice of the same generator.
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
import sys, os, re, glob, random, subprocess
from concurrent.futures import ThreadPoolExecutor
rune, root, tmp, here = sys.argv[1:]
sys.path.insert(0, here)
import table_stream_gen as g
import table_stream_machine_gen as mg
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def sh(*a, inp=None):
    try: return subprocess.run(list(a), input=inp, capture_output=True, timeout=300)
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
def machine(text, tag):
    o = weave(text, 'table-stream-v1', 'table-stream-v1', tag)
    if o is None: return None
    e = engrave(o)
    if e is None: return None
    plan = sh(rune, 'invoke', o, '--plan').stdout.decode().split('\n')
    names = [l.split()[2] for l in plan if l.startswith('state ')]
    wb = (int(re.search(r'width_bits=(\d+)', plan[1]).group(1)) + 7) // 8
    return dict(obj=o, exe=e, names=names, wb=wb, init=[i for i, l in enumerate([l for l in plan if l.startswith('state ')]) if ' initial' in l][0], plan=plan[1])
def drive(m, data, chunk=4096, image=True):
    """the class, the output and the name of the last state of a stream cut into requests of CHUNK symbols"""
    wb = m['wb']; state, inst, out, pos = m['init'], bytes(wb), b'', 0
    for _ in range(2 * len(data) // max(chunk, 1) + 8):
        part = data[pos:pos + chunk]; end = 1 if pos + len(part) >= len(data) else 0
        if image:
            o = sh(m['exe'], inp=state.to_bytes(2, 'big') + b'\x03\x00' + len(part).to_bytes(2, 'big') + bytes([end]) + inst + part).stdout
        else:
            p = sh(rune, 'invoke', m['obj'], '--stream', inp=state.to_bytes(2, 'big') + len(part).to_bytes(2, 'big') + bytes([end]) + inst + part)
            o = bytes.fromhex(p.stdout.decode().split('\n')[0].strip()) if p.stdout else b''
        if len(o) < 9 + wb: return 'short', out, '?'
        cls, state, used, inst, n = o[0], int.from_bytes(o[1:3], 'big'), int.from_bytes(o[3:5], 'big'), o[5:5 + wb], int.from_bytes(o[5 + wb:9 + wb], 'big')
        out += o[9 + wb:9 + wb + n]; pos += used
        if cls != 0: return cls, out, m['names'][state]
    return 'loop', out, '?'
def verdict(m, s, chunk=4096, image=True):
    """None when the machine does what the transcription does on the stream, else what it did"""
    cls, out, last = drive(m, s, chunk, image); w = g.serialise(s)
    if isinstance(w, str): return None if last == 'over' else f'ended in {last} on a stream refused for {w}'
    return None if (last == 'done' and out == w) else f'ended in {last}, {len(out)} bytes against {len(w)}'
def many(m, items, chunk=4096, image=True):
    bad_ = []
    with ThreadPoolExecutor(max_workers=6) as ex_:
        for (name, s), r in zip(items, ex_.map(lambda it: verdict(m, it[1], chunk, image), items)):
            if r: bad_.append((name, r))
    return bad_

# ---- the committed machine is the canonical layout of the generator
committed = open(os.path.join(root, 'fsm', 'rune-table-stream-v1.machine.rune')).read()
gp = os.path.join(tmp, 'gen.rune'); open(gp, 'w').write(mg.build())
if sh(rune, 'scribe', '-o', os.path.join(tmp, 'gen-canonical.rune'), gp).returncode != 0 or open(os.path.join(tmp, 'gen-canonical.rune')).read() != committed:
    note('fsm/rune-table-stream-v1.machine.rune is not the canonical layout of the output of table_stream_machine_gen.py')
M = machine(committed, 'good')
if M is None: note('the table serialiser was refused'); sys.exit(1)
# ---- the real tables
tables = []
for f in sorted(glob.glob(os.path.join(root, 'fsm', '*.machine.rune'))):
    name = re.search(r'\(machine\s+(\S+)', open(f).read()).group(1)
    d = os.path.join(tmp, 'r-' + name); os.makedirs(d)
    ir, ob, ex = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
    if sh(rune, 'scry', f, '-o', ir).returncode or sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', name, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', ob).returncode: continue
    if sh(rune, 'engrave', '--target', FIXED, '--catalogue', CAT, '--receipts', REC, ob, '-o', ex).returncode: continue
    t = g.table_of_image(open(ex, 'rb').read())
    if t is None: note(f'{name}: no table in the image'); continue
    tables.append((len(t), name, t))
tables.sort()
for ln, name, t in tables:
    s = g.stream_of_table(t)
    if g.serialise(s) != t: note(f'{name}: the transcription does not give the table'); continue
    cls, out, last = drive(M, s)
    if last != 'done' or out != t: note(f'{name}: the machine ended in {last} with {len(out)} bytes, the table has {len(t)}')
print(f'  PASS the machine writes the table of the fixed shape byte for byte from its stream: {len(tables)} real machines, {min(t[0] for t in tables)} to {max(t[0] for t in tables)} bytes')
# ---- every fault of a stream is refused, in every table
items = []
for ln, name, t in tables:
    for fault in g.FAULTS:
        fs = g.stream_of_table(t, fault)
        if fs is not None: items.append((f'{name} {fault}', fs))
w = many(M, items)
for r in w[:5]: note(f'{r[0]}: {r[1]}')
print(f'  PASS {len(items)} faulty streams (a computed field not zero, a position of nineteen, a cut, an extra byte, a flag, a count, a sum, the tag) end in over')
# ---- random single byte changes and cuts of small streams: the machine and the transcription agree
rng = random.Random(20261209)
small = [(name, g.stream_of_table(t)) for ln, name, t in tables[:4]]
fuzz = []
for i in range(240):
    name, s = rng.choice(small); b = bytearray(s)
    kind = rng.choice(('flip', 'set', 'cut', 'grow'))
    if kind == 'flip': k = rng.randrange(len(b)); b[k] ^= 1 << rng.randrange(8)
    elif kind == 'set': k = rng.randrange(len(b)); b[k] = rng.choice((0, 1, 2, 3, 18, 19, 255))
    elif kind == 'cut': b = b[:rng.randrange(len(b))]
    else: b += bytes(rng.randrange(1, 4))
    fuzz.append((f'{name} {kind} {i}', bytes(b)))
w = many(M, fuzz)
for r in w[:5]: note(f'{r[0]}: {r[1]}')
acc = sum(1 for _, s in fuzz if not isinstance(g.serialise(s), str))
print(f'  PASS the machine and the transcription agree on {len(fuzz)} random changes and cuts of small streams ({acc} still tables)')
# ---- the same output for every cut of the stream; the image and Invoke
for ln, name, t in tables[:3]:
    s = g.stream_of_table(t)
    for chunk in ((1, 7, 52) if ln < 3000 else (7, 52)):
        r = verdict(M, s, chunk)
        if r: note(f'{name} in requests of {chunk}: {r}')
for ln, name, t in tables[:2]:
    r = verdict(M, g.stream_of_table(t), 4096, False)
    if r: note(f'{name} by Invoke: {r}')
print('  PASS the output is the same for requests of 1, 7 and 52 symbols and by Invoke as by the engraved image')
# ---- each fault of the generator changes an answer
probe = [(f'{name}', g.stream_of_table(t)) for ln, name, t in tables[:5]] + items[:40] + fuzz[:60]
for fault in mg.SECTION_FAULTS + ('tag', 'edge-times', 'ops-offset', 'swhi'):
    m = machine(mg.build(fault), 'f-' + fault)
    if m is None: print(f'  PASS caught: {fault} is refused at Weave or Engrave'); continue
    if many(m, probe): print(f'  PASS caught: {fault} changes an answer')
    else: note(f'fault survived: {fault}')
sys.exit(1 if bad else 0)
PY
echo "PASS table-stream-v1"
