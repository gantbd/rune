#!/bin/sh
# The entry lattice of the fixed-shape geometry (fsm/rune-fixed-geometry-v1) holds every product under 2^32 with two maxima: one symbol writes at most 65,535 bytes
# and costs at most 524,287 steps. The steps are implied by the kernel (a chain visits each state once, at most 65,535; an assertion in native_data_image.ml fails to
# load if that stops being true). The bytes are enforced by Engrave: a stream machine whose longest chain writes 65,536 bytes is refused `BoundExceeded
# symbol-exceeds-the-compiled-maximum` by both targets, and one that writes 65,535 is refused only by the bound of the image (the edges that write them do not fit it),
# so the maximum is the edge of what a machine of the image bound can reach. A machine of 255 bytes per symbol is not touched (run_sha256_stream_v1_tests.sh).
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || [ "${1:-}" = "--suite" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() {
  python3 - "$rune" "$tmp/w" "$1" <<'PY'
import sys, os, subprocess
rune, work, quiet = sys.argv[1:4]; os.makedirs(work, exist_ok=True)
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def log(m):
    if quiet != '1': print(m)
def sh(*a):
    try: return subprocess.run(list(a), capture_output=True, timeout=120)
    except subprocess.TimeoutExpired: return subprocess.CompletedProcess(list(a), -9, b'', b'timeout')
def ros(t): return f'(rosetta (intent "{t}") (values exact-input) (outcomes "{t}") (who "the bound test") (what "{t}") (when "on the path") (where "boundary") (why "bound") (how "generated") (extent "one") (examples "{t}"))'
def chain(first, n):
    """a reading edge that writes FIRST bytes, then N compute edges of 32 bytes each: FIRST + 32 N bytes per symbol, a stream of one symbol per request"""
    e = ['(machine emit-big', '  ' + ros('big chain'), '  (initial rd)', '  (input-symbol word (bytes 1))', '  (input-stream (vector 1 word))',
         '  (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))', '  (component c (u 8))']
    for x in ['rd'] + [f'k{i}' for i in range(n)] + ['kz', 'done']: e.append(f'  (state {x} {ros(x)})')
    def edge(a, b, body): e.append(f'  (edge (from {a}) (to {b}) {ros(a + b)}{body})')
    edge('rd', 'k0', ' (on-symbol word any) (output ' + ' '.join(['7'] * first) + ')')
    edge('rd', 'done', ' (on-end)')
    for i in range(n): edge(f'k{i}', f'k{i + 1}' if i < n - 1 else 'kz', ' (output ' + ' '.join(['9'] * 32) + ')')
    edge('kz', 'rd', '')
    return '\n'.join(e) + ')\n'
FIXED = 'aarch64-apple-darwin-machine-data-fixed-v1'
for first, want in ((32, b'symbol-exceeds-the-compiled-maximum'), (31, b'image-exceeds-the-bound')):
    d = os.path.join(work, f'c{first}'); os.makedirs(d, exist_ok=True)
    s = os.path.join(d, 'emit-big.machine.rune'); open(s, 'w').write(chain(first, 2047))
    ir, ob = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj')
    if sh(rune, 'scry', s, '-o', ir).returncode != 0 or sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'emit-big', ir, '-o', ob).returncode != 0:
        note(f'the chain of {first + 32 * 2047} bytes per symbol was refused before Engrave'); continue
    for tgt in ((), ('--target', FIXED)):
        ex = os.path.join(d, 'm' + ('f' if tgt else '') + '.exe')
        r = sh(rune, 'engrave', *tgt, ob, '-o', ex)
        if r.returncode == 0 or os.path.exists(ex) or want not in r.stderr:
            note(f'{first + 32 * 2047} bytes per symbol{" (fixed)" if tgt else ""} was not refused with {want.decode()}: rc {r.returncode} {r.stderr[-120:]}')
log('  PASS a symbol that writes 65,536 bytes is refused by both targets for the maximum, 65,535 for the bound of the image')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/native_data_image.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then :; else fail "the symbol bounds suite"; fi; fi

mutant "the bytes per symbol are not bounded" 'M.emit_per_symbol t > max_emit_per_symbol' 'false'
mutant "the maximum is one byte too high" 'let max_emit_per_symbol = 65_535' 'let max_emit_per_symbol = 65_536'
mutant "the maximum is one byte too low" 'let max_emit_per_symbol = 65_535' 'let max_emit_per_symbol = 65_534'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS symbol-bounds-v1"
