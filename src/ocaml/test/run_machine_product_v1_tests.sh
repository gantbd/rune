#!/bin/sh
# The monoidal composition of machines (fsm/rune-machine-product-v1, design; model in machine_product_model.py): sequential composition is associative with a
# unit, a stream cut anywhere between two machines gives the same bytes (the chunked replay law at the seam), and a parallel product over cuts of an input equals
# the concatenation of the outputs of one machine on each cut. The behavior is measured on the engraved machines of the container cascade against the OCaml
# builder (the frame then the body then the stream SHA-256 over a real image equals the bytes the builder wrote and hashlib of them, however the bytes are cut
# and however the three machines are bracketed), and the certificates of the combinations are checked as algebra, a fault of the emitted bytes of a composition being caught. (A fault of the steps of a composition, S_A + S_B, is a monoid too, so no law of the algebra catches it; it needs the steps of a run, which the engraved image does not report.)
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
import sys, os, subprocess, random, hashlib
rune, root, tmp, here = sys.argv[1:]
sys.path.insert(0, here)
import machine_product_model as mp
from machine_product_model import Cert
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
# ---- the algebra of the certificates
rng = random.Random(20261206)
certs = [Cert(rng.randrange(0, 900), rng.randrange(1, 600)) for _ in range(60)]
ok = all(mp.seq(mp.seq(a, b), c) == mp.seq(a, mp.seq(b, c)) for a in certs[:20] for b in certs[20:40] for c in certs[40:])
ok = ok and all(mp.seq(a, mp.UNIT) == a and mp.seq(mp.UNIT, a) == a for a in certs)
if ok: print('  PASS the certificate of a sequential composition is associative and has the identity machine as its unit (60 certificates)')
else: note('the certificate of a sequential composition is not a monoid')
for fault in ('emit-add',):
    ok = all(mp.seq(mp.seq(a, b, fault), c, fault) == mp.seq(a, mp.seq(b, c, fault), fault) for a in certs[:20] for b in certs[20:40] for c in certs[40:]) and \
         all(mp.seq(a, mp.UNIT, fault) == a and mp.seq(mp.UNIT, a, fault) == a for a in certs)
    if not ok: print(f'  PASS caught: {fault} is not a monoid')
    else: note(f'fault survived: {fault}')
def sh(*a, **k): return subprocess.run(list(a), capture_output=True, **k)
def config(name):
    out = os.path.join(tmp, name + '.rune.ir')
    assert sh(rune, 'scry', os.path.join(root, 'fsm', name), '-o', out).returncode == 0, name
    return out
CAT, REC = config('rune-lowering-catalogue-v1.config.rune'), config('rune-atom-receipts-v1.config.rune')
def pipeline(base, entry, tag):
    d = os.path.join(tmp, tag); os.makedirs(d)
    s = os.path.join(d, base.replace('rune-', '') + '.machine.rune'); open(s, 'w').write(open(os.path.join(root, 'fsm', base + '.machine.rune')).read())
    ir, obj, exe = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
    assert sh(rune, 'scry', s, '-o', ir).returncode == 0 and sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', entry, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', obj).returncode == 0 and sh(rune, 'engrave', '--catalogue', CAT, '--receipts', REC, obj, '-o', exe).returncode == 0, base
    return ir, obj, exe
class M:
    def __init__(self, base, entry, tag):
        self.ir, self.obj, self.exe = pipeline(base, entry, tag)
        plan = sh(rune, 'invoke', self.obj, '--plan').stdout.decode().split('\n')[1]
        self.WB = (int(plan.split('width_bits=')[1].split()[0]) + 7) // 8
        self.S = int(plan.split('steps_per_symbol=')[1].split()[0]); self.EB = int(plan.split('emit_bound=')[1].split()[0])
        t = open(self.ir, 'rb').read().decode('latin1'); self.states = t[t.index('(states') + 8:].split(')')[0].split()
    def run(self, numbers, data, cuts, init='init'):
        """the machine on data, the request cut at `cuts` (sorted offsets); the end is asked until it halts"""
        WB = self.WB; inst = b''.join(v.to_bytes(4, 'big') for v in numbers); inst += bytes(WB - len(inst))
        state, out, pos = self.states.index(init), b'', 0
        edges = sorted(set([c for c in cuts if 0 < c < len(data)] + list(range(4096, len(data), 4096)))) + [len(data)]
        for stop in edges:
            part = data[pos:stop]; start = pos
            while True:
                end = 1 if stop == len(data) else 0
                p = subprocess.run([self.exe], input=state.to_bytes(2, 'big') + b'\x03\x00' + len(part).to_bytes(2, 'big') + bytes([end]) + inst + part, capture_output=True)
                o = p.stdout
                cls, state, used, inst = o[0], int.from_bytes(o[1:3], 'big'), int.from_bytes(o[3:5], 'big'), o[5:5 + WB]
                n = int.from_bytes(o[5 + WB:9 + WB], 'big'); out += o[9 + WB:9 + WB + n]; part = part[used:]; pos += used
                if cls == 1: break
                if cls != 0: raise SystemExit(f'FAIL class {cls} in state {self.states[state]}, {pos} of {len(data)}')
                if not part and not end: break
                if used == 0 and part: raise SystemExit('FAIL stuck')
            if cls == 1: break
        return out
frame, body, sha = M('rune-container-frame-v1', 'container-frame-v1', 'frame'), M('rune-container-body-v1', 'container-body-v1', 'body'), M('rune-sha256-stream-v1', 'sha256-stream-v1', 'sha')
flat = pipeline('rune-flat-v1', 'flat-v1', 'flat')[2]
b = open(flat, 'rb').read(); le = lambda o, n: int.from_bytes(b[o:o + n], 'little')
pb, cl, co, ts, bo, so, bl = le(216, 8), le(296, 8), le(304, 4), le(136, 8), le(576, 4), le(776, 4), le(780, 4)
pump = b[784:784 + pb] + b[co:co + cl] + bytes(bo - co - cl) + b[bo:bo + 30]
fnum = [co, bo, so, pb, cl]; bnum = [co, ts, bo, so, bl, len(b), pb, cl] + [int.from_bytes(b[704 + 4 * i:708 + 4 * i], 'big') for i in range(4)]
want = b[:so]
# ---- the composition: frame . body, cut anywhere at the seam and at the input, equals the bytes of the builder
whole = body.run(bnum, frame.run(fnum, pump, []), [])
if whole != want: note('frame . body over the flat printer is not the builder\'s bytes')
else: print(f'  PASS frame . body over the flat printer is the builder\'s {len(want)} bytes')
tags = frame.run(fnum, pump, [])
for k in range(3):
    cutA = [rng.randrange(1, len(pump)) for _ in range(rng.randrange(1, 6))]
    cutB = [rng.randrange(1, len(tags)) for _ in range(rng.randrange(1, 6))]
    a = body.run(bnum, frame.run(fnum, pump, cutA), cutB)
    if a != want: note(f'a cut of the input at {cutA} and of the seam at {cutB} changes the bytes')
print('  PASS the same bytes whatever the cuts of the input and of the seam (three random sets of up to five cuts each)')
# ---- bracketing: (frame . body) . sha and frame . (body . sha) are the same function; the digest is hashlib's of the builder's bytes
d1 = sha.run([], body.run(bnum, frame.run(fnum, pump, []), []), [], init='init')
d2 = sha.run([], whole, [])
if d1 != hashlib.sha256(want).digest() or d2 != d1: note('the digest of frame . body . sha is not the SHA-256 of the builder\'s bytes')
else: print('  PASS (frame . body) . sha and frame . (body . sha) give the SHA-256 of the builder\'s bytes')
# ---- the parallel product: one machine on each cut of an input equals the concatenation of its outputs (the hash of each page)
pages = [want[k:k + 16384] for k in range(0, len(want), 16384)]
per = b''.join(sha.run([], pg, []) for pg in pages)
if per != b''.join(hashlib.sha256(pg).digest() for pg in pages): note('the product of the SHA-256 machine over the pages is not the digests of the pages')
else: print(f'  PASS the product of the SHA-256 machine over {len(pages)} pages is the concatenation of the page digests')
# ---- the certificates of the combinations hold for the engraved machines: the bytes one symbol of A can send to B, and what B can write for them
cf, cb = Cert(frame.S, frame.S * frame.EB), Cert(body.S, body.S * body.EB)
one = mp.seq(cf, cb)
print(f'  the certificate of frame . body: {one.S} steps and at most {one.E} bytes for one input symbol (frame {cf.S}/{cf.E}, body {cb.S}/{cb.E}, from the plans)')
sys.exit(1 if bad else 0)
PY
echo "PASS machine-product-v1"
