#!/bin/sh
# Dogfood the machine-data-v1 design (req/machine-data-profile-v1.md, revision 4): the canonical
# Profile Rune and its TEST Rune are Rune FSMs, so Rune itself confirms them. Scry confirms each,
# Weave builds each as a machine-kernel-v1 object with a sealed certificate, Engrave makes each a
# native image, and the image is walked end to end: the whole forward path reaches its terminal
# state, and every state can be held with the first refusal. This is design qualification only.
# The profile itself stays design-only and Oracle admission stays Held until independent review.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
target=aarch64-apple-darwin-machine-kernel-v1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then echo 'SKIP machine-data-v1 design: needs arm64 macOS'; exit 0; fi
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe)

failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

check() { # FILE MACHINE STATES EDGES FINAL
  base=$1 name=$2 states=$3 edges=$4 final=$5
  mkdir "$tmp/$base"; cp "$root/fsm/$base.machine.rune" "$tmp/$base/"
  d="$tmp/$base"
  "$rune" scry "$d/$base.machine.rune" >"$d/scry.log" 2>&1 || { fail "$base: Scry refused: $(head -c 200 "$d/scry.log")"; return; }
  "$rune" weave --profile machine-kernel-v1 --entry "$name" "$d/$base.machine.rune.ir" >"$d/weave.log" 2>&1 || { fail "$base: Weave refused"; return; }
  "$rune" invoke machine-kernel-v1 "$d/$base.machine.rune.obj" --plan >"$d/plan.txt" 2>&1 || { fail "$base: plan refused"; return; }
  grep -q "certificate states=$states edges=$edges " "$d/plan.txt" || fail "$base: certificate is not $states states and $edges edges: $(sed -n 2p "$d/plan.txt")"
  "$rune" engrave --target $target "$d/$base.machine.rune.obj" -o "$d/image" >"$d/engrave.log" 2>&1 || { fail "$base: Engrave refused"; return; }
  python3 - "$d/image" "$d/$base.machine.rune.ir" "$final" "$base" <<'PY' || failures=$((failures + 1))
import subprocess, sys, re
image, ir_path, final, base = sys.argv[1:5]
ir = open(ir_path).read()
states = re.search(r'\(states ([^)]*)\)', ir).group(1).split()
assert states[-1] == final or final in states, (states, final)
edges = re.findall(r'\(edge[^()]*\(from ([^\s)]+)\)', ir)  # fallback; replaced below
def run(state, answers):
    req = bytes([state >> 8, state & 255]) + answers
    p = subprocess.run([image], input=req, capture_output=True)
    return p.returncode, p.stdout
def walk(forward):
    """Drive the image as a host would: answer each named question from the closed table.
    forward=True: forward preconditions true, hold preconditions false; forward=False at state
    `forward` is the index to hold: that state's forward precondition false, its hold true."""
    state, trace = 0, [0]
    hold_at = None if forward is True else forward
    while True:
        answers = b''
        for _ in range(64):
            code, out = run(state, answers)
            if code == 0:
                dst = (out[3] << 8) | out[4]; trace.append(dst); state = dst; break
            if code == 2 and out[1] == 0:
                kind, ident = out[2], (out[3] << 8) | out[4]
                if kind == 1:
                    is_hold = ident >= forward_count
                    want = (not is_hold) if hold_at != state else is_hold
                    answers += bytes([1 if want else 0])
                elif kind == 4:
                    answers += b'\x01'
                else:
                    raise SystemExit(f'{base}: unexpected question kind {kind}')
            else:
                raise SystemExit(f'{base}: unexpected reply {code} {out.hex()}')
        else:
            raise SystemExit(f'{base}: the image did not settle')
        name = states[state]
        if name in (final, 'held'):
            return trace, name
# the forward edges are the authored edges before the first edge into held
order = re.findall(r'\(edge[^\n]*?\(from ([^\s)]+)\)[^\n]*?\(to ([^\s)]+)\)', ir)
if not order:
    order = re.findall(r'\(from ([^\s)]+)\)\s*\(to ([^\s)]+)\)', ir)
forward_count = sum(1 for a, b in order if b != 'held')
trace, end = walk(True)
assert end == final, f'{base}: forward walk ended in {end}, not {final}'
assert len(trace) == forward_count + 1, f'{base}: forward walk visited {trace}'
for s in range(len(states)):
    if states[s] in (final, 'held'): continue
    t, e = walk(s)
    assert e == 'held' and t[-1] == states.index('held') and t[-2] == s, f'{base}: state {states[s]} did not hold: {t} {e}'
print(f'  {base}: forward path {len(trace)-1} edges to {final}; {sum(1 for x in states if x not in (final,"held"))} states each hold')
PY
}

# honest maturity: the profile is Deferred, so Weave refuses it and writes nothing, and the Oracle says so
mkdir "$tmp/deferred"; cp "$root/fsm/rune-weave-machine-data-v1.machine.rune" "$tmp/deferred/x.machine.rune"
"$rune" scry "$tmp/deferred/x.machine.rune" >/dev/null 2>&1 || fail "deferred probe: Scry refused"
if "$rune" weave --profile machine-data-v1 --entry RuneWeaveMachineDataV1 "$tmp/deferred/x.machine.rune.ir" >/dev/null 2>&1; then fail "Weave accepted the Deferred profile machine-data-v1"; fi
[ ! -e "$tmp/deferred/x.machine.rune.obj" ] || fail "Weave wrote an object for the Deferred profile"
"$rune" oracle >"$tmp/oracle.txt" 2>&1
grep -q 'machine-data-v1 (machines that carry bounded typed data' "$tmp/oracle.txt" || fail "the Oracle does not teach machine-data-v1"
grep -q 'DESIGN-ONLY' "$tmp/oracle.txt" || fail "the Oracle does not say machine-data-v1 is design-only"
grep -q 'Rune is not Turing complete and its halting is calculable' "$tmp/oracle.txt" || fail "the Oracle does not state calculable halting"

check rune-weave-machine-data-v1 RuneWeaveMachineDataV1 10 16 object-published
check rune-machine-data-v1-tests RuneMachineDataV1Tests 11 18 qualified

if [ "$failures" -ne 0 ]; then echo "FAIL machine-data-v1 design: $failures failure(s)" >&2; exit 1; fi
echo 'PASS machine-data-v1 design: the Profile and TEST Runes are confirmed by Scry, built by Weave, engraved, and walked end to end'
