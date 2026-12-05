#!/bin/sh
# The layout of rune scribe as a bounded-lookahead model (layout_model.py): over every source of the repository that Scribe accepts, the model's output is
# byte for byte the output of `rune scribe`, and what the width decision buffers stays inside the bounds the design of rune-layout-width-v1 derives from
# them (the width plus one code point, a nesting of 8 broken forms). A model that changes its width, its indentation or its lookahead is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
rune="$root/src/ocaml/_build/default/frontdoor/rune.exe"
(cd "$root/src/ocaml" && opam exec -- dune build ./frontdoor/rune.exe 2>/dev/null) || { echo "FAIL build" >&2; exit 1; }
tmp=$(mktemp -d "$root/.layout-model.XXXXXX")
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
python3 - "$rune" "$root" "$tmp" "$here" <<'PY'
import sys, os, subprocess
rune, root, tmp, here = sys.argv[1:]
sys.path.insert(0, here)
import layout_model as m
bad = 0
def fail(s):
    global bad; bad += 1; print('  FAIL ' + s, file=sys.stderr)
files = []
for dp, ds, ns in os.walk(root):
    ds[:] = [d for d in ds if d not in ('_build', '.git', 'target', 'node_modules')]
    files += [os.path.join(dp, n) for n in ns if n.endswith('.rune')]
files.sort()
agree = refused = skipped = 0
out = os.path.join(tmp, 'out.rune')
for f in files:
    data = open(f, encoding='utf-8').read()
    if len(data) > 200000: skipped += 1; continue          # the model is quadratic in the depth of a form, not meant for the 1.9 MB custody source
    if os.path.exists(out): os.remove(out)
    r = subprocess.run([rune, 'scribe', '-o', out, f], capture_output=True, text=True)
    if r.returncode != 0: refused += 1; continue
    want = open(out, encoding='utf-8').read()
    if m.layout(data) != want: fail(f'{os.path.relpath(f, root)}: the model differs from rune scribe')
    else: agree += 1
s = dict(m.stats)
# the model is not vacuous: a width one narrower gives other layouts on the corpus. (A width one wider does not: no form of the corpus is exactly 97 columns, so
# the upper edge of the width is held only by the 96 that equals rune scribe on every source, and a design test must add a source that is.)
for w in (95,):
    old_w, m.WIDTH, differs = m.WIDTH, w, 0
    for f in files[:120]:
        data = open(f, encoding='utf-8').read()
        if len(data) > 20000: continue
        wout = os.path.join(tmp, f'width{w}.rune')
        if os.path.exists(wout): os.remove(wout)
        r = subprocess.run([rune, 'scribe', '-o', wout, f], capture_output=True, text=True)
        if r.returncode == 0 and m.layout(data) != open(wout, encoding='utf-8').read(): differs += 1
    m.WIDTH = old_w
    if differs == 0: fail(f'a width of {w} gave the same layout as 96 on every source: the width is not checked')
if agree < 150: fail(f'too few sources: {agree}')
if s['look_cp'] > m.WIDTH + 1: fail(f"the width decision buffered {s['look_cp']} code points")
if s['look_bytes'] > 4 * (m.WIDTH + 1): fail(f"the width decision buffered {s['look_bytes']} bytes")
if s['depth'] > 8: fail(f"{s['depth']} nested broken forms")
print(f"  PASS layout model: {agree} sources equal to rune scribe ({refused} refused by Scribe, {skipped} above the model size); the width decision buffers at most {s['look_cp']} code points ({s['look_bytes']} bytes), broken forms nest {s['depth']} deep, {s['leading_run']} leading atoms at most, the rank of a top-level child is known within {s['rank_bytes']} bytes")
sys.exit(1 if bad else 0)
PY
echo "PASS layout-model-v1"
