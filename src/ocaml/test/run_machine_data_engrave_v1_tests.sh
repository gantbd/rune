#!/bin/sh
# machine-data-v1, Engrave (fsm/rune-engrave-machine-data-v1): rune engrave OBJ -o EXE writes a signed aarch64 Mach-O whose reply to a
# request on stdin (u16be state, u8 mode, u8 symbol length, the symbol, the packed instance) equals `rune invoke` for the same
# attempt, byte for byte, and whose exit status is the same class. Generated machines are woven, engraved and run on sampled valid
# and malformed requests (a wrong length, a set padding bit, an index at its count, a state outside the table, a symbol of the wrong
# width, an input to a state that does not read); the image is deterministic; an object with atoms is engraved only when it was woven on aarch64 and the receipts still qualify the lowerings; each check, removed, is
# caught.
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

suite() { # QUIET
  python3 - "$rune" "$tmp/w" "$here" "$1" "$tool" <<'PY'
import sys, os, random, subprocess, shutil
rune, work, here, quiet, tool = sys.argv[1:]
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
def engrave(obj, exe):
    if os.path.exists(exe): os.remove(exe)
    return subprocess.run([rune, 'engrave', obj, '-o', exe], capture_output=True)
def invoke(obj, state, instance_hex, mode, symbol_hex):
    args = ['--state', str(state), '--instance', instance_hex]
    if mode == 1: args += ['--symbol', symbol_hex]
    if mode == 2: args += ['--end']
    p = subprocess.run([rune, 'invoke', obj, *args], capture_output=True)
    first = p.stdout.decode('utf-8', 'replace').split('\n')[0]
    return p.returncode, first
def image(exe, state, instance_hex, mode, symbol_hex, split=False):
    sym = bytes.fromhex(symbol_hex) if mode == 1 else b''
    req = state.to_bytes(2, 'big') + bytes([mode, len(sym)]) + sym + bytes.fromhex(instance_hex)
    p = subprocess.run([exe], input=req, capture_output=True)
    return p.returncode, p.stdout.hex()

rng = random.Random(20261206)
machines = compared = 0
CASES = 110 if quiet == '0' else 80
for case in range(CASES):
    spec = g.lawful(rng, small=(case % 4 != 0))
    ir = scry(spec)
    if ir is None or o.refusal(spec) is not None: continue
    obj = os.path.join(work, 'm.rune.obj'); exe = os.path.join(work, 'm.exe')
    if weave(ir, obj).returncode != 0: note(f'case {case}: a lawful machine was not woven'); continue
    if o.width_over(spec) if hasattr(o, 'width_over') else False: continue
    if engrave(obj, exe).returncode != 0 or not os.path.exists(exe): note(f'case {case}: an atom-free machine was not engraved'); continue
    machines += 1
    exe2 = os.path.join(work, 'm2.exe'); engrave(obj, exe2)
    if open(exe, 'rb').read() != open(exe2, 'rb').read(): note(f'case {case}: the image is not deterministic')
    comps = spec['comps']; W = spec.get('input')
    nstate = len(spec['states'])
    for si in list(range(nstate)) + [nstate, 200]:
        for _ in range(3):
            tp = tuple(rng.randrange(o.states_of(t)) for _, t in comps)
            inst = '' if o.pack(spec, tp) == '-' else o.pack(spec, tp)
            variants = [(0, ''), (2, '')]
            if W is not None and W > 0:
                variants += [(1, '%0*x' % (2 * W, rng.randrange(256 ** W))), (1, '%0*x' % (2 * W, 0)), (1, 'ff' * W), (1, '00' * (W + 1)), (1, '')]
            elif W == 0: variants += [(1, '')]
            for mode, sym in variants:
                a, b = invoke(obj, si, inst, mode, sym), image(exe, si, inst, mode, sym)
                compared += 1
                if a != b: note(f'case {case} state {si} mode {mode} symbol {sym!r}: Invoke {a}, the image {b}'); break
            # an instance that is not canonical: a wrong length, a set padding bit, an index at its count
            if inst:
                for bad_inst in (inst + '00', inst[:-2], inst[:-2] + '%02x' % (int(inst[-2:], 16) ^ 0xff), 'ff' * len(inst) // 1 if False else 'ff' * (len(inst) // 2)):
                    a, b = invoke(obj, si, bad_inst, 0, ''), image(exe, si, bad_inst, 0, '')
                    compared += 1
                    if a != b: note(f'case {case} state {si} instance {bad_inst}: Invoke {a}, the image {b}'); break
log(f'  {machines} machines woven and engraved, {compared} attempts equal between Invoke and the image')
if machines < (40 if quiet == '0' else 15): note(f'too few machines: {machines}')

# named: a malformed request, an atom, and the default target of an object
rd = dict(input=1, comps=[('a', ('u', 3)), ('sym', ('u', 8))], states=['s0', 's1'],
          edges=[dict(frm='s0', to='s1', nexts=[('sym', ('symbol',))], onvalue=None, label=('any',)),
                 dict(frm='s0', to='s1', nexts=[], onvalue=None, label=('end',))])
ir = scry(rd, 'rd'); obj = os.path.join(work, 'rd.rune.obj'); exe = os.path.join(work, 'rd.exe')
if ir is None or weave(ir, obj).returncode != 0 or engrave(obj, exe).returncode != 0: note('the reading machine was not engraved')
else:
    for name, raw in (('an empty request', b''), ('a short request', b'\x00\x00\x00'), ('a mode above 2', b'\x00\x00\x03\x00\x00\x00'),
                      ('a symbol length with no symbol mode', b'\x00\x00\x00\x01\x00\x00\x00'), ('a request with excess bytes', b'\x00\x00\x00\x00' + bytes.fromhex(o.pack(rd, (2, 0))) + b'\x00')):
        p = subprocess.run([exe], input=raw, capture_output=True)
        if p.stdout != b'\x02\x05' or p.returncode != 2: note(f'{name}: {p.stdout.hex()} exit {p.returncode}')
    # a request delivered in pieces equals the same request in one piece
    import time
    req = b'\x00\x00\x01\x01\x07' + bytes.fromhex(o.pack(rd, (2, 0)))
    whole = subprocess.run([exe], input=req, capture_output=True)
    pr = subprocess.Popen([exe], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    for piece in (req[:2], req[2:4], req[4:]):
        pr.stdin.write(piece); pr.stdin.flush(); time.sleep(0.05)
    pr.stdin.close(); out = pr.stdout.read(); pr.wait()
    if out != whole.stdout or pr.returncode != whole.returncode: note(f'a request in pieces: {out.hex()} against {whole.stdout.hex()}')
    if not whole.stdout: note('the image answered nothing')
# Engrave names the shared admission rule that refuses an object, as Scry and Weave do: an object with a table that leaves a value uncovered (sealed and
# digested correctly, so only the shared rule refuses it) is refused with the rule, the state and the integer facts, and nothing is written
gap = dict(input=None, comps=[('e', ('enum', ['x', 'y', 'z'])), ('t', ('u', 0))], states=['s0', 's1'],
           edges=[dict(frm='s0', to='s1', nexts=[], onvalue=('e', ('set', ['x'])), label=None),
                  dict(frm='s0', to='s1', nexts=[], onvalue=('e', ('set', ['y', 'z'])), label=None)])
gir = scry(gap, 'gap'); gobj = os.path.join(work, 'gap.rune.obj'); gexe = os.path.join(work, 'gap.exe')
if gir is None: note('the tiled machine was not admitted by Scry')
else:
    subprocess.run([tool, 'forge', 'gap', 'data-demo', gir, gobj], check=True)
    if os.path.exists(gexe): os.remove(gexe)
    p = subprocess.run([rune, 'engrave', gobj, '-o', gexe], capture_output=True, text=True)
    if p.returncode == 0 or os.path.exists(gexe): note('Engrave admitted an object whose table leaves a value uncovered')
    elif 'invalid-machine-data-object;rule=' not in p.stderr or 'state=1' not in p.stderr: note(f'Engrave did not name the shared rule and the state: {p.stderr!r}')
    q = subprocess.run([rune, 'invoke', gobj, '--plan'], capture_output=True, text=True)
    if q.returncode == 0 or 'invalid-machine-data-object;rule=' not in q.stderr or 'state=1' not in q.stderr: note(f'Invoke did not name the shared rule and the state: {q.stderr!r}')
# an object woven on the vm lowering, or engraved without the catalogue and receipts, is refused and nothing is written
at = dict(input=None, comps=[('a', ('u', 1)), ('b', ('u', 1)), ('c', ('u', 1))], states=['s0', 's1'],
          edges=[dict(frm='s0', to='s1', nexts=[('c', ('atom', 'xor1', [('old', 'a'), ('old', 'b')]))], onvalue=None, label=None)])
air = scry(at, 'atoms'); aobj = os.path.join(work, 'atoms.rune.obj'); aexe = os.path.join(work, 'atoms.exe')
if air is None or weave(air, aobj).returncode != 0: note('the atom machine was not woven')
else:
    p = engrave(aobj, aexe)
    if p.returncode == 0 or os.path.exists(aexe): note('an object with an atom was engraved')
    if b'MissingLoweringImplementation' not in p.stderr: note(f'the refusal of an atom: {p.stderr[:120]!r}')
# atoms (fsm/rune-engrave-atoms-v1): an object woven on the aarch64 lowering is engraved against the catalogue and receipts, and its image
# answers what Invoke answers. 32 bit word atoms and views are generated; a machine that uses an atom without an aarch64 receipt is refused at weave.
def weave_a(ir, obj, lowering):
    if os.path.exists(obj): os.remove(obj)
    return subprocess.run([rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'data-demo', '--catalogue', CAT, '--receipts', REC, '--lowering', lowering, ir, '-o', obj], capture_output=True)
def engrave_a(obj, exe, cat=CAT, rec=REC):
    if os.path.exists(exe): os.remove(exe)
    return subprocess.run([rune, 'engrave', '--catalogue', cat, '--receipts', rec, obj, '-o', exe], capture_output=True)
atom_machines = atom_compared = 0
ACASES = 60 if quiet == '0' else 30
for case in range(ACASES):
    spec = g.with_words(rng, g.lawful(rng, small=True))
    ir = scry(spec, 'am')
    if ir is None or o.refusal(spec) is not None: continue
    obj = os.path.join(work, 'am.rune.obj'); exe = os.path.join(work, 'am.exe')
    if weave_a(ir, obj, 'aarch64').returncode != 0: note(f'atom case {case}: a lawful machine was not woven on aarch64'); continue
    p = engrave_a(obj, exe)
    if p.returncode != 0 or not os.path.exists(exe): note(f'atom case {case}: an object with atoms was not engraved: {p.stderr[:160]!r}'); continue
    atom_machines += 1
    comps = spec['comps']; W = spec.get('input'); nstate = len(spec['states'])
    for si in range(nstate):
        for _ in range(4):
            tp = tuple(rng.randrange(o.states_of(t)) if t != ('u', 32) else rng.choice([0, 1, 0xFFFFFFFF, 0x80000000, rng.randrange(1 << 32)]) for _, t in comps)
            inst = '' if o.pack(spec, tp) == '-' else o.pack(spec, tp)
            variants = [(0, ''), (2, '')]
            if W is not None and W > 0: variants += [(1, '%0*x' % (2 * W, rng.randrange(256 ** W))), (1, 'ff' * W)]
            for mode, sym in variants:
                a, b = invoke(obj, si, inst, mode, sym), image(exe, si, inst, mode, sym)
                atom_compared += 1
                if a != b: note(f'atom case {case} state {si} mode {mode}: Invoke {a}, the image {b}'); break
log(f'  {atom_machines} machines with atoms woven on aarch64 and engraved, {atom_compared} attempts equal between Invoke and the image')
if atom_machines < (20 if quiet == '0' else 8): note(f'too few machines with atoms: {atom_machines}')
# the same, by name: 1 bit generators and a view, then the refusals
bt = dict(input=None, comps=[('a', ('u', 1)), ('b', ('u', 1)), ('c', ('u', 1)), ('d', ('u', 1))], states=['s0', 's1'],
          edges=[dict(frm='s0', to='s1', nexts=[('c', ('atom', 'xor1', [('old', 'a'), ('old', 'b')])), ('d', ('atom', 'not1', [('old', 'b')])), ('b', ('atom', 'and1', [('old', 'a'), ('old', 'b')]))], onvalue=None, label=None)])
bir = scry(bt, 'bt'); bobj = os.path.join(work, 'bt.rune.obj'); bexe = os.path.join(work, 'bt.exe')
if bir is None or weave_a(bir, bobj, 'aarch64').returncode != 0 or engrave_a(bobj, bexe).returncode != 0: note('the 1 bit atom machine was not woven and engraved')
else:
    for tp in [(x, y, z, w_) for x in (0, 1) for y in (0, 1) for z in (0, 1) for w_ in (0, 1)]:
        inst = o.pack(bt, tp); a, b = invoke(bobj, 0, inst, 0, ''), image(bexe, 0, inst, 0, '')
        if a != b: note(f'1 bit atoms {tp}: Invoke {a}, the image {b}')
# woven on the VM lowering: refused; engraved without the catalogue and receipts: refused; against receipts that lack the lowering: refused
if air is not None and weave(air, aobj).returncode == 0:
    if engrave_a(aobj, aexe).returncode == 0: note('an object woven on the vm lowering was engraved')
if bir is not None and weave_a(bir, bobj, 'aarch64').returncode == 0:
    p = engrave(bobj, bexe)
    if p.returncode == 0 or b'MissingLoweringImplementation' not in p.stderr: note(f'an object with atoms was engraved without the catalogue and receipts: {p.stderr[:120]!r}')
    text = open(REC).read(); cut = text.index('(receipt exhaustive-xor1-aarch64'); end = text.index('(receipt ', cut + 1)
    holed = os.path.join(work, 'holed.ir'); open(holed, 'w').write(text[:cut] + text[end:])
    p = engrave_a(bobj, bexe, rec=holed)
    if p.returncode == 0 or os.path.exists(bexe): note('an object was engraved against receipts without its aarch64 receipt')
# output (fsm/rune-engrave-data-emit-v1): an object that declares output bytes is engraved, and its image answers what Invoke answers,
# the count byte and the emitted bytes included. Generated machines carry output on their own random stream.
erng = random.Random(20261208)
emachines = ecompared = ebytes = 0
for case in range(60 if quiet == '0' else 30):
    spec = f.with_output(random.Random(case), g.lawful(erng, small=True))
    if case % 2 == 0: spec = f.with_bytes(random.Random(case + 17), spec)
    if not any(e.get('output') for e in spec['edges']): continue
    ir = scry(spec, 'e')
    if ir is None or o.refusal(spec) is not None: continue
    obj = os.path.join(work, 'e.rune.obj'); exe = os.path.join(work, 'e.exe')
    if weave(ir, obj).returncode != 0: note(f'emit case {case}: a lawful machine that emits was not woven'); continue
    if engrave(obj, exe).returncode != 0 or not os.path.exists(exe): note(f'emit case {case}: a machine that emits was not engraved'); continue
    emachines += 1
    comps = spec['comps']; W = spec.get('input')
    for si in range(len(spec['states'])):
        for _ in range(3):
            tp = tuple(erng.randrange(o.states_of(t)) for _, t in comps)
            inst = '' if o.pack(spec, tp) == '-' else o.pack(spec, tp)
            variants = [(0, ''), (2, '')]
            if W: variants += [(1, '%0*x' % (2 * W, erng.randrange(256 ** W))), (1, '%0*x' % (2 * W, 0)), (1, 'ff' * W)]
            for mode, sym in variants:
                a, b = invoke(obj, si, inst, mode, sym), image(exe, si, inst, mode, sym)
                ecompared += 1
                if a != b: note(f'emit case {case} state {si} mode {mode} symbol {sym!r}: Invoke {a}, the image {b}'); break
                if a[1].startswith('00') and len(a[1]) > 10 + len(inst) and a[1][10 + len(inst):12 + len(inst)] != '00': ebytes += 1
log(f'  {emachines} machines that emit were engraved, {ecompared} attempts equal between Invoke and the image, {ebytes} of them with output bytes')
if emachines < (15 if quiet == '0' else 6): note(f'too few machines that emit: {emachines}')
if ebytes < 20 and quiet == '0': note(f'too few attempts with output bytes: {ebytes}')
# named: an edge that emits and writes the same component reads the old value; an edge that emits the symbol; one that emits nothing
em = dict(input=1, comps=[('ob', ('u', 8)), ('c', ('u', 1))], states=['s0', 's1', 's2'],
          edges=[dict(frm='s0', to='s1', nexts=[('ob', ('lit', '7'))], onvalue=None, label=('any',), output=[('lit', '10'), ('old', 'ob'), ('symbol',)]),
                 dict(frm='s0', to='s2', nexts=[], onvalue=None, label=('end',)),
                 dict(frm='s1', to='s2', nexts=[('c', ('lit', '1'))], onvalue=None, label=None, output=[('old', 'ob')])])
eir = scry(em, 'emit'); eobj = os.path.join(work, 'emit.rune.obj'); eexe = os.path.join(work, 'emit.exe')
if eir is None or weave(eir, eobj).returncode != 0: note('the machine that declares output was not woven')
elif engrave(eobj, eexe).returncode != 0 or not os.path.exists(eexe): note('an object that declares output was not engraved')
else:
    inst = o.pack(em, (9, 0))
    a, b = invoke(eobj, 0, inst, 1, '41'), image(eexe, 0, inst, 1, '41')
    if a != b or not a[1].endswith('03' + '0a' + '09' + '41'): note(f'the emitting edge: Invoke {a}, the image {b}')
    a, b = invoke(eobj, 0, inst, 2, ''), image(eexe, 0, inst, 2, '')
    if a != b or not a[1].endswith('00'): note(f'an edge that emits nothing in an object that emits: Invoke {a}, the image {b}')
    a, b = invoke(eobj, 1, o.pack(em, (7, 0)), 0, ''), image(eexe, 1, o.pack(em, (7, 0)), 0, '')
    if a != b or not a[1].endswith('0107'): note(f'an old read after a write: Invoke {a}, the image {b}')
# stream (fsm/rune-engrave-data-stream-v1): the mode 3 of the image, a chunk of symbols per request. Its reply equals rune invoke --stream, and the
# same stream cut into chunks of 1, 7 and the whole reaches one final state, instance and output.
def stream_request(si, inst, syms, W, ended, mode3):
    body = len(syms).to_bytes(2, 'big') + bytes([1 if ended else 0]) + bytes.fromhex(inst) + b''.join(x.to_bytes(W, 'big') for x in syms)
    return (si.to_bytes(2, 'big') + b'\x03\x00' + body) if mode3 else (si.to_bytes(2, 'big') + body)
def stream_image(exe, si, inst, syms, W, ended):
    p = subprocess.run([exe], input=stream_request(si, inst, syms, W, ended, True), capture_output=True)
    return p.returncode, p.stdout
def stream_invoke(obj, si, inst, syms, W, ended):
    p = subprocess.run([rune, 'invoke', obj, '--stream'], input=stream_request(si, inst, syms, W, ended, False), capture_output=True)
    return p.returncode, bytes.fromhex(p.stdout.decode('utf-8', 'replace').split('\n')[0] or '')
srng = random.Random(20261209)
smachines = sstreams = sbytes = 0
for case in range(80 if quiet == '0' else 40):
    spec = g.lawful(srng, small=True)
    if case % 2 == 0: spec = f.with_output(random.Random(case), spec)
    if not spec.get('input'): continue
    ir = scry(spec, 's')
    if ir is None or o.refusal(spec) is not None: continue
    obj = os.path.join(work, 's.rune.obj'); exe = os.path.join(work, 's.exe')
    if weave(ir, obj).returncode != 0: continue
    if engrave(obj, exe).returncode != 0 or not os.path.exists(exe): note(f'stream case {case}: a machine that reads input was not engraved'); continue
    W = spec['input']; smachines += 1
    ilen = (sum(o.bits(t) for _, t in spec['comps']) + 7) // 8
    smax = spec.get('stream', 8)
    for _ in range(4):
        tp = tuple(srng.randrange(o.states_of(t)) for _, t in spec['comps'])
        inst = '' if o.pack(spec, tp) == '-' else o.pack(spec, tp)
        syms = [srng.randrange(256 ** W) for _ in range(srng.randrange(smax + 1))]
        ended = srng.random() < 0.5
        si = srng.randrange(len(spec['states']))
        a, b = stream_invoke(obj, si, inst, syms, W, ended), stream_image(exe, si, inst, syms, W, ended)
        sstreams += 1
        if a != b: note(f'stream case {case}: Invoke {a[0]} {a[1].hex()}, the image {b[0]} {b[1].hex()}'); continue
        sbytes += 1 if len(a[1]) > 9 + ilen else 0
        for size in (1, 7):
            cur, ci, used, out, cls = inst, si, 0, b'', None
            pieces = [syms[k:k + size] for k in range(0, len(syms), size)] or [[]]
            for k, piece in enumerate(pieces):
                rc, r = stream_image(exe, ci, cur, piece, W, ended and k == len(pieces) - 1)
                cls = r[0]; ci = int.from_bytes(r[1:3], 'big'); used += int.from_bytes(r[3:5], 'big'); cur = r[5:5 + ilen].hex()
                n = int.from_bytes(r[5 + ilen:9 + ilen], 'big'); out += r[9 + ilen:9 + ilen + n]
                if cls not in (0, 1): break
            ra = a[1]; wn = int.from_bytes(ra[5 + ilen:9 + ilen], 'big')
            if cls in (0, 1) and (ci != int.from_bytes(ra[1:3], 'big') or cur != ra[5:5 + ilen].hex() or out != ra[9 + ilen:9 + ilen + wn]):
                note(f'stream case {case}: chunks of {size} reach another state, instance or output than the whole stream')
log(f'  {smachines} machines, {sstreams} streams: the image reply equals Invoke and chunks of 1 and 7 equal the whole; {sbytes} streams emitted bytes')
if smachines < (20 if quiet == '0' else 8): note(f'too few machines in the stream corpus: {smachines}')
if sbytes < 15 and quiet == '0': note(f'too few streams with output bytes: {sbytes}')
# named: the faults of a stream request are the malformed codec; an object that reads no input has no mode 3
rd2 = dict(input=1, comps=[('a', ('u', 3)), ('sym', ('u', 8))], states=['s0', 's1'],
           edges=[dict(frm='s0', to='s0', nexts=[('sym', ('symbol',))], onvalue=None, label=('any',)),
                  dict(frm='s0', to='s1', nexts=[], onvalue=None, label=('end',))])
ir = scry(rd2, 'rs'); obj = os.path.join(work, 'rs.rune.obj'); exe = os.path.join(work, 'rs.exe')
if ir is None or weave(ir, obj).returncode != 0 or engrave(obj, exe).returncode != 0: note('the stream reading machine was not engraved')
else:
    inst = '0000'
    good = stream_request(0, inst, [5, 9], 1, True, True)
    for name, raw in (('a request shorter than its framing', good[:-1]), ('a request longer than its framing', good + b'\x00'),
                      ('an end flag of two', good[:6] + b'\x02' + good[7:]), ('a fourth byte that is not zero', good[:3] + b'\x01' + good[4:]),
                      ('a count above the stream bound with its symbols', stream_request(0, inst, [1] * 9, 1, False, True)),
                      ('a request shorter than the stream header', b'\x00\x00\x03\x00\x00')):
        p = subprocess.run([exe], input=raw, capture_output=True)
        if p.stdout != b'\x02\x05' or p.returncode != 2: note(f'{name}: {p.stdout.hex()} exit {p.returncode}')
    rc, r = stream_image(exe, 0, inst, [5, 9], 1, True)
    if r[0] != 1 or rc != 1 or int.from_bytes(r[3:5], 'big') != 2: note(f'a stream of two symbols and the end: {rc} {r.hex()}')
    rc, r = stream_image(exe, 0, inst, [5, 9], 1, False)
    if r[0] != 0 or rc != 0 or int.from_bytes(r[3:5], 'big') != 2: note(f'a stream cut before the end waits: {rc} {r.hex()}')
    rc, r = stream_image(exe, 7, inst, [], 1, False)
    if r[0] != 3: note(f'a state outside the table is the class 3: {r.hex()}')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe"; modrel=src/ocaml/frontdoor/native_data_image.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS machine-data-v1 Engrave: the image answers what Invoke answers, byte for byte and class for class"; else fail "the machine-data-v1 Engrave suite"; fi; fi

mutant "a set padding bit is accepted" 'w (A.and_ ~rd:14 ~rn:14 ~rm:11); emit (A.Cbnz (14, "malformed"));' 'w (A.and_ ~rd:14 ~rn:14 ~rm:11); emit (A.Cbnz (14, "pad_ok"));'
mutant "a value above its largest is accepted" 'w (A.cmp_reg ~rn:15 ~rm:14); emit (A.Bcond (A.hi, "malformed"));' 'w (A.cmp_reg ~rn:15 ~rm:15); emit (A.Bcond (A.hi, "malformed"));'
mutant "a state at the count is accepted" 'ldtab ~rt:6 ~off:8; w (A.cmp_reg ~rn:20 ~rm:6); emit (A.Bcond (A.hs, "malformed"));' 'ldtab ~rt:6 ~off:8; w (A.cmp_reg ~rn:20 ~rm:6); emit (A.Bcond (A.hi, "malformed"));'
mutant "an input to a state that does not read is accepted" 'w (A.cmp_imm ~rn:13 ~imm:2); emit (A.Bcond (A.ne, "surplus"));' 'w (A.cmp_imm ~rn:13 ~imm:2); emit (A.Bcond (A.ne, "input_ok"));'
mutant "a missing symbol is not a question" 'emit (A.Bcond (A.eq, "question")); emit (A.B "input_ok");' 'emit (A.Bcond (A.eq, "input_ok")); emit (A.B "input_ok");'
mutant "a symbol of the wrong width is accepted" 'w (A.cmp_reg ~rn:5 ~rm:6); emit (A.Bcond (A.ne, "malformed"));' 'w (A.cmp_reg ~rn:5 ~rm:6); emit (A.Bcond (A.ne, "scan"));'
mutant "a symbol is read little endian" 'w (A.orr_lsl ~rd:22 ~rn:10 ~rm:22 ~amount:8);' 'w (A.orr_lsl ~rd:22 ~rn:10 ~rm:22 ~amount:7);'
mutant "a copy reads the half-updated values" 'w (A.add_reg_lsl ~rd:14 ~rn:25 ~rm:14 ~amount:0); w (A.ldur ~rt:13 ~rn:14 ~imm:0); emit (A.B "w_value");' 'w (A.add_reg_lsl ~rd:14 ~rn:26 ~rm:14 ~amount:0); w (A.ldur ~rt:13 ~rn:14 ~imm:0); emit (A.B "w_value");'
mutant "the next values are packed from the wrong bit" 'w (A.sub_imm ~rd:5 ~rn:5 ~imm:1);   (* x5 = last bit position *)' 'w (A.sub_imm ~rd:5 ~rn:5 ~imm:0);   (* x5 = last bit position *)'
mutant "a state with no edge is malformed" 'w (A.cmp_imm ~rn:13 ~imm:0); emit (A.Bcond (A.eq, "no_transition"));' 'w (A.cmp_imm ~rn:13 ~imm:0); emit (A.Bcond (A.ne, "no_transition"));'
mutant "the upper bound of an interval is exclusive" 'w (A.cmp_reg ~rn:8 ~rm:16); emit (A.Bcond (A.lo, "inext"));' 'w (A.cmp_reg ~rn:8 ~rm:16); emit (A.Bcond (A.ls, "inext"));'
mutant "the largest value of a component is not carried" 'u64 (M.max_value c.M.cty); pad 8)' 'ignore c; u64 (-1L); pad 8)'
mutant "the end flag of an edge is not carried" 'u16 (if e.M.is_end then 1 else 0);' 'u16 0;'
mutant "the destination is not replied" 'w (A.ldrh_off ~rt:4 ~rn:1 ~imm:2); w (A.lsr_w ~rd:3 ~rn:4 ~amount:8);' 'w (A.ldrh_off ~rt:4 ~rn:1 ~imm:0); w (A.lsr_w ~rd:3 ~rn:4 ~amount:8);'
mutant "an atom reads the next values" 'w (A.add_reg_lsl ~rd:10 ~rn:25 ~rm:10 ~amount:0); w (A.ldur ~rt:rd ~rn:10 ~imm:0); emit (A.B (l "_d"));' 'w (A.add_reg_lsl ~rd:10 ~rn:26 ~rm:10 ~amount:0); w (A.ldur ~rt:rd ~rn:10 ~imm:0); emit (A.B (l "_d"));'
mutant "a view is read least significant first" 'w (A.ldrh_off ~rt:8 ~rn:6 ~imm:(2 + (2 * k)));' 'w (A.ldrh_off ~rt:8 ~rn:6 ~imm:(8 - (2 * k)));'
mutant "the second operand is not loaded" 'w (A.cmp_imm ~rn:10 ~imm:2); emit (A.Bcond (A.lo, "op_done"));' 'w (A.cmp_imm ~rn:10 ~imm:2); emit (A.Bcond (A.hs, "op_done"));'
mutant "the registers around an atom are not restored" 'w (A.mov ~rd:13 ~rm:3); w (A.mov ~rd:3 ~rm:16); w (A.mov ~rd:1 ~rm:17);' 'w (A.mov ~rd:13 ~rm:3);'
mutant "the second operand record is at the wrong offset" 'w (A.add_imm ~rd:6 ~rn:6 ~imm:24);' 'w (A.add_imm ~rd:6 ~rn:6 ~imm:16);'
mutant "a literal operand is not carried" 'M.Op_lit v -> (0, [| 0; 0; 0; 0 |], v)' 'M.Op_lit v -> ignore v; (0, [| 0; 0; 0; 0 |], 0L)'
mutant "an atom of the vm lowering is engraved" 'a.Atom_catalogue.lowering = "aarch64" && Atom_native.word_entry' '(a.Atom_catalogue.lowering = "aarch64" || true) && Atom_native.word_entry'
mutant "an output reads the next values" 'w (A.add_reg_lsl ~rd:15 ~rn:25 ~rm:15 ~amount:0); w (A.ldur ~rt:14 ~rn:15 ~imm:0); emit (A.B "out_val");' 'w (A.add_reg_lsl ~rd:15 ~rn:26 ~rm:15 ~amount:0); w (A.ldur ~rt:14 ~rn:15 ~imm:0); emit (A.B "out_val");'
mutant "the count byte of the output is not stored" 'w (A.sturb ~rt:7 ~rn:11 ~imm:0);' 'w (A.sturb ~rt:31 ~rn:11 ~imm:0);'
mutant "a literal output byte is not carried" 'M.Out_lit v -> u16 0; u16 0; pad 4; u64 (Int64.of_int v)' 'M.Out_lit v -> ignore v; u16 0; u16 0; pad 4; u64 0L'
mutant "the output bytes are not appended to the reply" 'lbl "app_done";
    w (A.add_reg_lsl ~rd:3 ~rn:3 ~rm:4 ~amount:0);' 'lbl "app_done";
    ignore (A.add_reg_lsl ~rd:3 ~rn:3 ~rm:4 ~amount:0);'
mutant "an output record is taken from the wrong index" 'w (A.add_reg_lsl ~rd:3 ~rn:8 ~rm:2 ~amount:0); times 4 ~rd:3 ~rn:3;' 'w (A.add_reg_lsl ~rd:3 ~rn:8 ~rm:8 ~amount:0); times 4 ~rd:3 ~rn:3;'
mutant "an output copy reads the wrong component" 'times 3 ~rd:15 ~rn:13; w (A.add_reg_lsl ~rd:15 ~rn:25 ~rm:15 ~amount:0); w (A.ldur ~rt:14 ~rn:15 ~imm:0); emit (A.B "out_val");' 'times 3 ~rd:15 ~rn:12; w (A.add_reg_lsl ~rd:15 ~rn:25 ~rm:15 ~amount:0); w (A.ldur ~rt:14 ~rn:15 ~imm:0); emit (A.B "out_val");'
mutant "the descriptor of another edge is used" 'times 4 ~rd:6 ~rn:9; w (A.add_reg_lsl ~rd:6 ~rn:5 ~rm:6 ~amount:0);' 'times 4 ~rd:6 ~rn:20; w (A.add_reg_lsl ~rd:6 ~rn:5 ~rm:6 ~amount:0);'
mutant "the end of the stream is never sent" 'ldslot ~rt:2 s_end; emit (A.Cbz (2, "s_wait"));' 'ldslot ~rt:2 s_end; emit (A.B "s_wait");'
mutant "a consumed symbol is not counted by the image" 'ldslot ~rt:0 s_used; w (A.add_imm ~rd:0 ~rn:0 ~imm:1); stslot ~rt:0 s_used;' 'ldslot ~rt:0 s_used; w (A.add_imm ~rd:0 ~rn:0 ~imm:0); stslot ~rt:0 s_used;'
mutant "the output of an attempt is not gathered" 'w (A.add_reg_lsl ~rd:5 ~rn:5 ~rm:4 ~amount:0); stslot ~rt:5 s_emitlen' 'stslot ~rt:5 s_emitlen'
mutant "the next instance is not carried by the image" 'w (A.add_imm ~rd:23 ~rn:27 ~imm:5);
    emit (A.B "s_iter");' 'w (A.add_imm ~rd:23 ~rn:28 ~imm:7);
    emit (A.B "s_iter");'
mutant "the stream count is not bounded" 'gld ~rt:9 "chunk" chunk; w (A.cmp_reg ~rn:7 ~rm:9); emit (A.Bcond (A.hi, "malformed"));' 'gld ~rt:9 "chunk" chunk; w (A.cmp_reg ~rn:7 ~rm:9); emit (A.Bcond (A.eq, "malformed"));'
mutant "a short stream request is accepted" 'w (A.cmp_reg ~rn:19 ~rm:10); emit (A.Bcond (A.ne, "malformed"));' 'w (A.cmp_reg ~rn:19 ~rm:10); emit (A.Bcond (A.hi, "malformed"));'
mutant "the state is not replied by the stream" 'w (A.sturb ~rt:20 ~rn:27 ~imm:2);
    ldslot' 'w (A.sturb ~rt:31 ~rn:27 ~imm:2);
    ldslot'
mutant "the destination is not taken" 'lbl "s_adv";
    w (A.ldurb ~rt:1 ~rn:27 ~imm:3); w (A.ldurb ~rt:2 ~rn:27 ~imm:4); w (A.orr_lsl ~rd:20 ~rn:2 ~rm:1 ~amount:8);' 'lbl "s_adv";
    w (A.ldurb ~rt:1 ~rn:27 ~imm:3); w (A.ldurb ~rt:2 ~rn:27 ~imm:4); w (A.orr_lsl ~rd:19 ~rn:2 ~rm:1 ~amount:8);'
mutant "an unmatched symbol is a halt in the stream" 'emit (A.Bcond (A.ne, "s_fin")); imm ~rd:0 2;' 'emit (A.Bcond (A.ne, "s_fin")); imm ~rd:0 1;'
mutant "a stream symbol is read little endian" 'w (A.ldurb ~rt:5 ~rn:4 ~imm:k); w (A.orr_lsl ~rd:22 ~rn:5 ~rm:22 ~amount:8)' 'w (A.ldurb ~rt:5 ~rn:4 ~imm:(sw - 1 - k)); w (A.orr_lsl ~rd:22 ~rn:5 ~rm:22 ~amount:8)'
mutant "the output bytes of the stream are put one byte early" 'gadd ~rd:6 ~rn:27 "inst" inst_bytes 9; w (A.add_reg_lsl ~rd:6 ~rn:6 ~rm:5 ~amount:0);' 'gadd ~rd:6 ~rn:27 "inst" inst_bytes 8; w (A.add_reg_lsl ~rd:6 ~rn:6 ~rm:5 ~amount:0);'
mutant "a selected byte reads the next values" 'times 3 ~rd:15 ~rn:13; w (A.add_reg_lsl ~rd:15 ~rn:25 ~rm:15 ~amount:0); w (A.ldur ~rt:14 ~rn:15 ~imm:0);
    lbl "out_shift"' 'times 3 ~rd:15 ~rn:13; w (A.add_reg_lsl ~rd:15 ~rn:26 ~rm:15 ~amount:0); w (A.ldur ~rt:14 ~rn:15 ~imm:0);
    lbl "out_shift"'
mutant "a selected byte is not shifted" 'w (lsr_x ~rd:14 ~rn:14 ~amount:8)' 'w (lsr_x ~rd:14 ~rn:14 ~amount:0)'
mutant "the position of a selected byte is not carried to the image" '-> 1) - 1 - k)))' '-> 1) - 1 - (k land 0))))'
run_mutants
[ "$failures" = 0 ] && echo "PASS machine-data-engrave-v1" || { echo "FAIL machine-data-engrave-v1: $failures"; exit 1; }
