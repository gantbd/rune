#!/bin/sh
# The first reader slice (fsm/rune-flat-print-v1): fsm/rune-flat-v1.machine.rune prints a Rune source on its flat layout, one byte at a time, with no
# stack and no memory of the source. It is scried, woven, engraved, and driven through the stream mode of the engraved image in chunks of 4096 over
# every .rune file of the repository (the Scry-accepted ones and the others alike). The output must equal an independent printer (a tokenizer and a join
# rule, sharing no code with the machine), and, for every source that Scry accepts, Scry must accept the output and give the very same IR. The machine
# is the generator's output (flat_gen.py) in canonical layout, and each of eight faults injected by the generator changes some output or is refused.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null) || { echo "FAIL build" >&2; exit 1; }
python3 - "$rune" "$root" "$tmp" "$here" <<'PY'
import sys, os, subprocess, random
rune, root, tmp, here = sys.argv[1:]
sys.path.insert(0, here)
import flat_gen
from scribe_check import tree
bad = 0
def fail(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def sh(*a, **k): return subprocess.run(list(a), capture_output=True, **k)
def config(name):
    out = os.path.join(tmp, name + '.ir')
    assert sh(rune, 'scry', os.path.join(root, 'fsm', name), '-o', out).returncode == 0, name
    return out
CAT, REC = config('rune-lowering-catalogue-v1.config.rune'), config('rune-atom-receipts-v1.config.rune')
def pipeline(text, tag):
    d = os.path.join(tmp, tag); os.makedirs(d)
    s = os.path.join(d, 'flat-v1.machine.rune'); open(s, 'w').write(text)
    ir, obj, exe = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
    if sh(rune, 'scry', s, '-o', ir).returncode != 0: return None, 'scry'
    if sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'flat-v1', '--catalogue', CAT, '--receipts', REC, ir, '-o', obj).returncode != 0: return None, 'weave'
    if sh(rune, 'engrave', obj, '-o', exe).returncode != 0: return None, 'engrave'
    return (obj, exe), None
# ---- the independent printer: a tokenizer, then a join rule
def flat(data):
    toks, i, n, ws = [], 0, len(data), b' \t\r\n'
    while i < n:
        c = data[i:i + 1]
        if c in (b' ', b'\t', b'\r', b'\n'): i += 1
        elif c in (b'(', b')'): toks.append(c); i += 1
        elif c == b'"':
            j = i + 1
            while j < n and data[j:j + 1] != b'"': j += 2 if data[j:j + 1] == b'\\' else 1
            toks.append(data[i:j + 1]); i = j + 1
        else:
            j = i
            while j < n and data[j:j + 1] not in (b' ', b'\t', b'\r', b'\n', b'(', b')', b'"'): j += 1
            toks.append(data[i:j]); i = j
    out = bytearray()
    for k, x in enumerate(toks):
        if k and toks[k - 1] != b'(' and x != b')': out += b' '
        out += x
    return bytes(out) + b'\n'
CHUNK = 4096
def run_image(exe, data):
    """the stream mode of the image, in chunks; returns the output bytes or None with the reason"""
    inst, state, out = '0000', 0, bytearray()
    pieces = [data[k:k + CHUNK] for k in range(0, len(data), CHUNK)] or [b'']
    for k, piece in enumerate(pieces):
        last = k == len(pieces) - 1
        req = state.to_bytes(2, 'big') + b'\x03\x00' + len(piece).to_bytes(2, 'big') + bytes([1 if last else 0]) + bytes.fromhex(inst) + piece
        p = subprocess.run([exe], input=req, capture_output=True)
        r = p.stdout
        if len(r) < 9 or r[0] > 1 or (r[0] == 1 and not last) or int.from_bytes(r[3:5], 'big') != len(piece): return None, f'chunk {k}: reply {r[:12].hex()} exit {p.returncode}'
        state = int.from_bytes(r[1:3], 'big'); inst = r[5:7].hex()
        n = int.from_bytes(r[7:11], 'big'); out += r[11:11 + n]
    return bytes(out), None
# ---- the machine is the generator's output, in canonical layout
src = os.path.join(root, 'fsm', 'rune-flat-v1.machine.rune')
committed = open(src).read()
gen = flat_gen.build()
if sorted(map(repr, tree(committed)[1:])) != sorted(map(repr, tree(gen)[1:])) or tree(committed)[0] != tree(gen)[0]: fail('fsm/rune-flat-v1.machine.rune is not the output of flat_gen.py')
built, why = pipeline(committed, 'good')
if built is None: fail(f'the flat printer was refused at {why}'); sys.exit(1)
obj, exe = built
plan = subprocess.run([rune, 'invoke', obj, '--plan'], capture_output=True, text=True).stdout.split('\n')[1]
for want in ('stream_max=4096', 'steps_per_symbol=3', 'emit_bound=2'):
    if want not in plan: fail(f'certificate lacks {want}: {plan!r}')
# ---- the corpus: every .rune file of the repository
files = []
for dirpath, dirs, names in os.walk(root):
    dirs[:] = [d for d in dirs if d not in ('_build', '.git', 'target', 'node_modules')]
    files += [os.path.join(dirpath, n) for n in names if n.endswith('.rune')]
files.sort()
STRESS = [b'', b'   \n', b'()', b'(a)(b)', b'( a   b\n\t(c "d  e\nf" ) )\r\n', b'(x "a\\"b" y"z"w)', b'(a"b""c"d)', b'"\\\\" "\\"" ("q")', b'a\tb\rc\nd', b'((((a))))', b'(a ( b ) c)', b'x"y', b'(unterminated "str']
rng = random.Random(20261205)
for i in range(60): STRESS.append(bytes(rng.choice(b'()" \n\\ab;1\t') for _ in range(rng.randrange(1, 40))))
agree = scryok = scrysame = refused = total = 0
for k, data in enumerate(STRESS):
    got, why = run_image(exe, data)
    if got != flat(data): fail(f'stress {k} {data[:30]!r}: the image gives {got!r} ({why}), the printer {flat(data)!r}')
    else: agree += 1
for path in files:
    data = open(path, 'rb').read(); total += len(data)
    got, why = run_image(exe, data)
    if got is None or got != flat(data): fail(f'{os.path.relpath(path, root)}: the image differs from the printer ({why})'); continue
    agree += 1
    da, db = os.path.join(tmp, 'orig'), os.path.join(tmp, 'flat'); os.makedirs(da, exist_ok=True); os.makedirs(db, exist_ok=True)
    a = os.path.join(da, os.path.basename(path)); open(a, 'wb').write(data)             # the name is part of what Scry reads
    b = os.path.join(db, os.path.basename(path)); open(b, 'wb').write(got)
    ra = sh(rune, 'scry', a, '-o', a + '.ir'); rb = sh(rune, 'scry', b, '-o', b + '.ir')
    if (ra.returncode == 0) != (rb.returncode == 0): fail(f'{os.path.relpath(path, root)}: Scry accepts one of the source and its flat print and refuses the other'); continue
    if ra.returncode != 0: refused += 1; continue
    scryok += 1
    if open(a + '.ir', 'rb').read() != open(b + '.ir', 'rb').read(): fail(f'{os.path.relpath(path, root)}: the IR of the flat print differs from the IR of the source')
    else: scrysame += 1
if len(files) < 150: fail(f'too few sources: {len(files)}')
if scrysame < 100: fail(f'too few sources with the same IR: {scrysame}')
print(f'  PASS flat: {len(files)} sources ({total} bytes) and {len(STRESS)} stress strings print equal to the independent printer in chunks of {CHUNK}; {scrysame} of {scryok} accepted sources scry to the identical IR from their flat print ({refused} refused by Scry on both sides)')
# ---- the faults injected by the generator
for fault in ('no-space-before-atom', 'escaped-quote-ends-string', 'open-owes-space', 'string-whitespace-dropped', 'ws-without-tab', 'atom-whitespace-no-space-owed', 'close-not-owing', 'no-final-newline'):
    b, why = pipeline(flat_gen.build(fault), 'f-' + fault)
    if b is None: print(f'  PASS caught: {fault} (refused at {why})'); continue
    caught = any(run_image(b[1], s)[0] != flat(s) for s in STRESS)
    if not caught: fail(f'mutant survived: {fault}')
    else: print(f'  PASS caught: {fault}')
sys.exit(1 if bad else 0)
PY
echo "PASS flat-v1"
