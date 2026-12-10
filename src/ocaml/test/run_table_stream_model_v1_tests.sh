#!/bin/sh
# The table stream (req/machine-compose-v1.md slice 4e): the transcription of the serialiser (table_stream_gen.serialise) equals the table of the fixed shape that
# Engrave writes. For every real machine of fsm/ that Engrave takes in the fixed shape, the table is cut out of the image, the stream is made from it by leaving
# out the fields the serialiser computes, and the transcription of the serialiser gives the table back byte for byte. Each fault of the stream (a computed field not
# zero, an atom position of nineteen, a short or long stream, a flag, a count above its cap, a sum that is not the count, the wrong tag) is refused.
# The stream is made from the table of the oracle here, so this checks the arithmetic of the layout; the inspector, when it exists, replaces the builder.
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
import sys, os, re, glob, subprocess
rune, root, tmp, here = sys.argv[1:]
sys.path.insert(0, here)
import table_stream_gen as g
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def sh(*a):
    try: return subprocess.run(list(a), capture_output=True, timeout=120)
    except subprocess.TimeoutExpired: return subprocess.CompletedProcess(list(a), -9, b'', b'timeout')
def config(name):
    out = os.path.join(tmp, name + '.rune.ir')
    assert sh(rune, 'scry', os.path.join(root, 'fsm', name), '-o', out).returncode == 0, name
    return out
CAT, REC = config('rune-lowering-catalogue-v1.config.rune'), config('rune-atom-receipts-v1.config.rune')
FIXED = 'aarch64-apple-darwin-machine-data-fixed-v1'
done = 0; faults = 0; kinds = set()
for f in sorted(glob.glob(os.path.join(root, 'fsm', '*.machine.rune'))):
    m = re.search(r'\(machine\s+(\S+)', open(f).read()); name = m.group(1)
    d = os.path.join(tmp, name); os.makedirs(d)
    ir, ob, ex = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
    if sh(rune, 'scry', f, '-o', ir).returncode != 0: continue
    if sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', name, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', ob).returncode != 0: continue
    if sh(rune, 'engrave', '--target', FIXED, '--catalogue', CAT, '--receipts', REC, ob, '-o', ex).returncode != 0: continue
    t = g.table_of_image(open(ex, 'rb').read())
    if t is None: note(f'{name}: the table was not found in the image'); continue
    s = g.stream_of_table(t)
    got = g.serialise(s)
    if got != t: note(f'{name}: the transcription of the serialiser differs from the table of the image' + (f' (refused: {got})' if isinstance(got, str) else '')); continue
    done += 1; c = g.parse(t); kinds.add(('atoms' if c['atoms'] else 'plain', 'emits' if c['outs'] else 'silent'))
    for fault in g.FAULTS:
        fs = g.stream_of_table(t, fault)
        if fs is None: continue
        faults += 1
        r = g.serialise(fs)
        if not isinstance(r, str): note(f'{name}: the fault {fault} was not refused')
if done < 8: note(f'only {done} real tables were held')
if len(kinds) < 3: note(f'the tables cover too few shapes: {sorted(kinds)}')
print(f'  PASS {done} real tables of the fixed shape equal the transcription of the serialiser byte for byte ({", ".join(sorted("+".join(k) for k in kinds))}); {faults} faulty streams refused')
sys.exit(1 if bad else 0)
PY
echo "PASS table-stream-model-v1"
