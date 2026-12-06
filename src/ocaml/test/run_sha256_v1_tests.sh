#!/bin/sh
# The first closed loop of the word layer: fsm/rune-sha256-block-v1.machine.rune, one SHA-256 compression written as a machine of
# 107 components (sixty four message words, eight chaining words, thirty five temporaries) and 737 compute edges, unrolled by two
# generators from literal offsets. It is scried, woven on the aarch64 lowering, run by Invoke and engraved to a native image;
# the digest of a one block message must equal an independent SHA-256 (Python hashlib) in Invoke on three messages and in the
# engraved image on twenty-four (the empty message, "abc", the longest one block message and random ones). The measurements the
# design asked for are checked as facts: the expansion fits the 4095 generated-form bound, the certificate has 738 states, 737
# edges and run bound 737, and the image fits the derived image bound. Each of ten injected faults in the source (a constant, a
# rotate amount, an offset, a boolean function, a register move, the chaining value, a wrong atom) changes the digest or is refused.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null) || { echo "FAIL build" >&2; exit 1; }
python3 - "$rune" "$root" "$tmp" <<'PY'
import sys, os, struct, hashlib, random, subprocess
rune, root, tmp = sys.argv[1:]
src = os.path.join(root, 'fsm', 'rune-sha256-block-v1.machine.rune')
IV = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
bad = 0
def fail(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def sh(*a):
    return subprocess.run(list(a), capture_output=True)
def config(name):
    out = os.path.join(tmp, name + '.rune.ir')
    assert sh(rune, 'scry', os.path.join(root, 'fsm', name), '-o', out).returncode == 0, name
    return out
CAT, REC = config('rune-lowering-catalogue-v1.config.rune'), config('rune-atom-receipts-v1.config.rune')
def pipeline(source_path, tag):
    """scry, weave on aarch64 and engrave; returns (obj, exe) or None with the refusing phase"""
    d = os.path.join(tmp, tag); os.makedirs(d)
    s = os.path.join(d, 'sha256-block-v1.machine.rune'); open(s, 'w').write(open(source_path).read())
    ir, obj, exe = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
    if sh(rune, 'scry', s, '-o', ir).returncode != 0: return None, 'scry'
    if sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'sha256-block-v1', '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', obj).returncode != 0: return None, 'weave'
    if sh(rune, 'engrave', '--catalogue', CAT, '--receipts', REC, obj, '-o', exe).returncode != 0: return None, 'engrave'
    return (obj, exe, ir), None
def block(msg):
    b = bytearray(msg + b'\x80'); b += b'\x00' * ((56 - len(b)) % 64); b += (8 * len(msg)).to_bytes(8, 'big'); assert len(b) == 64
    return bytes(b)
def start(msg):
    w = struct.unpack('>16I', block(msg))
    return b''.join(struct.pack('>I', v) for v in list(w) + [0] * 48 + IV + [0] * 35)
def digest_exe(exe, msg):
    inst, state, steps = start(msg), 0, 0
    while True:
        p = subprocess.run([exe], input=state.to_bytes(2, 'big') + bytes([0, 0]) + inst, capture_output=True)
        if p.returncode != 0 or len(p.stdout) != 5 + len(inst): return inst[256:288], steps
        state = int.from_bytes(p.stdout[3:5], 'big'); inst = p.stdout[5:]; steps += 1
def digest_invoke(obj, msg):
    inst, state, steps = start(msg).hex(), 0, 0
    while True:
        p = subprocess.run([rune, 'invoke', obj, '--state', str(state), '--instance', inst], capture_output=True, text=True)
        lines = p.stdout.split('\n')
        if p.returncode != 0 or len(lines) < 2 or not lines[1].startswith('advanced'): return bytes.fromhex(inst)[256:288], steps
        inst = lines[0][-len(inst):]
        state = int(lines[1].split('state=')[1].split()[0]); steps += 1
built, why = pipeline(src, 'good')
if built is None: fail(f'the SHA-256 machine was refused at {why}'); sys.exit(1)
obj, exe, ir = built
plan = subprocess.run([rune, 'invoke', obj, '--plan'], capture_output=True, text=True).stdout.split('\n')[1]
want = 'width_bits=3424 components=107 states=738 edges=737'
if want not in plan or 'run_bound=737' not in plan: fail(f'certificate is {plan!r}')
if os.path.getsize(exe) > 524288: fail('the image is above the derived image bound')
rng = random.Random(20261204)
msgs = [b'', b'abc', b'a' * 55] + [bytes(rng.randrange(256) for _ in range(rng.randrange(56))) for _ in range(21)]
agree = 0
for m in msgs:
    d, steps = digest_exe(exe, m)
    if d != hashlib.sha256(m).digest() or steps != 737: fail(f'engraved image: {m[:8].hex()}.. gives {d.hex()} in {steps} steps')
    else: agree += 1
for m in msgs[:3]:
    d, steps = digest_invoke(obj, m)
    if d != hashlib.sha256(m).digest() or steps != 737: fail(f'Invoke: {m[:8].hex()}.. gives {d.hex()} in {steps} steps')
    else: agree += 1
print(f'  PASS sha256: {agree} digests equal hashlib (24 engraved, 3 Invoke), 737 steps each, certificate {want}')
MUT = [
    ('a round constant',               '1116352408', '1116352409'),
    ('a schedule rotate amount',       'atom rotr32-07', 'atom rotr32-06'),
    ('a schedule offset',              'sub (val t) 7', 'sub (val t) 6'),
    ('the choice function',            'atom and32 (old ne) (old g)', 'atom xor32 (old ne) (old g)'),
    ('the majority function',          'atom and32 (old b) (old c)', 'atom and32 (old b) (old b)'),
    ('the new e register',             'atom add32 (old d) (old tt)', 'atom add32 (old c) (old tt)'),
    ('the chaining value',             '1779033703', '1779033704'),
    ('a shift where a rotate belongs', 'atom shr32-03', 'atom rotr32-02'),
    ('a sigma xor',                    'atom xor32 (old mj) (old bc)', 'atom xor32 (old mj) (old ab)'),
    ('the round shift of the registers', '(next h (old g))', '(next h (old f))'),
]
text = open(src).read()
for i, (name, old, new) in enumerate(MUT):
    if text.count(old) != 1: fail(f'mutant {name}: the pattern is not unique in the source ({text.count(old)})'); continue
    p = os.path.join(tmp, f'mut{i}.rune'); open(p, 'w').write(text.replace(old, new))
    b, why = pipeline(p, f'mut{i}')
    if b is None: print(f'  PASS caught: {name} (refused at {why})'); continue
    d, steps = digest_exe(b[1], b'abc')
    if d == hashlib.sha256(b'abc').digest(): fail(f'mutant survived: {name}')
    else: print(f'  PASS caught: {name}')
# the image bound is a typed refusal, not a failed write: a machine of 2000 edges with four atoms each exceeds it
def ros(t): return f'(rosetta (intent "{t}") (values exact-input) (outcomes "{t}") (who "the bound test") (what "{t}") (when "on the path") (where "boundary") (why "bound") (how "generated") (extent "one") (examples "{t}"))'
big = ['(machine big-image', '  ' + ros('exceed the image bound'), '  (initial s0)'] + [f'  (component {c} (u 32))' for c in 'wa wb wc wd'.split()]
big += ['  (for ((i (range 0 2000))) (state (name s (val i)) ' + ros('state') + '))']
big += ['  (for ((i (range 0 1999))) (edge (from (name s (val i))) (to (name s (add (val i) 1))) ' + ros('edge') + ' ' +
        ' '.join(f'(next {c} (atom xor32 (old {a}) (old {b})))' for c, a, b in [('wa', 'wb', 'wc'), ('wb', 'wc', 'wd'), ('wc', 'wd', 'wa'), ('wd', 'wa', 'wb')]) + '))', ')']
d = os.path.join(tmp, 'big'); os.makedirs(d)
open(os.path.join(d, 'big-image.machine.rune'), 'w').write('\n'.join(big) + '\n')
r = [sh(rune, 'scry', os.path.join(d, 'big-image.machine.rune'), '-o', os.path.join(d, 'm.rune.ir'))]
r.append(sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'big-image', '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', os.path.join(d, 'm.rune.ir'), '-o', os.path.join(d, 'm.rune.obj')))
r.append(sh(rune, 'engrave', '--catalogue', CAT, '--receipts', REC, os.path.join(d, 'm.rune.obj'), '-o', os.path.join(d, 'm.exe')))
if [x.returncode for x in r[:2]] != [0, 0]: fail('the oversized machine was refused before Engrave: ' + (r[0].stderr + r[1].stderr).decode()[:200])
elif r[2].returncode == 0 or b'BoundExceeded' not in r[2].stderr or b'image-exceeds-the-bound' not in r[2].stderr or os.path.exists(os.path.join(d, 'm.exe')):
    fail('an image above the bound was not refused with BoundExceeded and zero output: ' + r[2].stderr.decode()[:200])
else: print('  PASS bound: an image above the derived bound is refused BoundExceeded image-exceeds-the-bound with no output')
sys.exit(1 if bad else 0)
PY
echo "PASS sha256-v1"
