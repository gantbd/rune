#!/bin/sh
# Qualify the machine-kernel-v1 Engrave cell (fsm/rune-engrave-machine-kernel-v1): a
# signed aarch64 executable whose result equals `rune invoke machine-kernel-v1` for every
# state, edge, and obligation answer (including out of range numbers), deterministic
# bytes, closed refusals, custody, and L16 edges. Needs arm64 macOS to execute images.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
target=aarch64-apple-darwin-machine-kernel-v1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
command -v python3 >/dev/null || { echo 'FAIL python3 required' >&2; exit 1; }
if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then echo 'SKIP engrave machine-kernel-v1: needs arm64 macOS'; exit 0; fi

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

pinned=$(sed -n 's/^  "\([0-9a-f]\{64\}\)"$/\1/p' "$ocaml/frontdoor/native_machine_image.ml" | head -1)
actual=$(shasum -a 256 "$root/fsm/rune-engrave-machine-kernel-v1.machine.rune" | cut -d' ' -f1)
[ "$pinned" = "$actual" ] || fail "FSM digest pin $pinned differs from $actual"

r='(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
mkdir "$tmp/m"
# three machines: preconditions on some edges, every state carries a postcondition
printf '(machine door %s (initial closed) (state closed %s) (state open %s) (edge (from closed) (to open) %s) (edge (from open) (to closed) %s))\n' "$r" "$r" "$r" "$r" "$r" >"$tmp/m/door.machine.rune"
printf '(machine gate %s (initial a) (state a %s) (state b %s) (edge (from a) (to b) %s (precondition "a is ready")))\n' "$r" "$r" "$r" "$r" >"$tmp/m/gate.machine.rune"
printf '(machine ring %s (initial a) (state a %s) (state b %s) (state c %s) (edge (from a) (to b) %s (precondition "p1")) (edge (from b) (to c) %s) (edge (from c) (to a) %s (precondition "p3")) (edge (from a) (to c) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/m/ring.machine.rune"
for name in door gate ring; do
  "$rune" weave --profile machine-kernel-v1 --entry "$name" "$tmp/m/$name.machine.rune" 2>/dev/null || fail "weave $name"
  "$rune" engrave --target $target "$tmp/m/$name.machine.rune.obj" -o "$tmp/m/$name" 2>"$tmp/m/$name.err" \
    || fail "engrave $name: $(head -c 200 "$tmp/m/$name.err")"
done

# image properties
for name in door gate ring; do
  codesign --verify --strict "$tmp/m/$name" 2>/dev/null || fail "$name: codesign --verify --strict"
  [ "$(otool -L "$tmp/m/$name" | tail -n +2 | wc -l | tr -d ' ')" = 1 ] || fail "$name: more than libSystem"
  otool -L "$tmp/m/$name" | grep -q '/usr/lib/libSystem.B.dylib' || fail "$name: libSystem missing"
  [ -x "$tmp/m/$name" ] || fail "$name: not executable"
done

# exhaustive equality of the executable with Invoke
python3 - "$rune" "$tmp/m" <<'PY' || failures=$((failures + 1))
import subprocess, sys
rune, d = sys.argv[1], sys.argv[2]
codes = {"InvalidState": 1, "InvalidEdge": 2, "EdgeNotFromState": 3,
         "PreconditionFalse": 4, "PostconditionFalse": 5}
checked = 0
for name, states, edges in (("door", 2, 2), ("gate", 2, 1), ("ring", 3, 4)):
    obj = f"{d}/{name}.machine.rune.obj"
    for s in range(0, states + 2):
        for e in range(0, edges + 2):
            for pre in (0, 1):
                for post in (0, 1):
                    inv = subprocess.run(
                        [rune, "invoke", "machine-kernel-v1", obj, "--state", str(s), "--edge", str(e),
                         "--pre", "true" if pre else "false", "--post", "true" if post else "false"],
                        capture_output=True, text=True)
                    if inv.returncode == 0:
                        want = (0, int(inv.stdout.split()[1]))
                    else:
                        word = inv.stderr.split(":")[2].strip()
                        want = (codes[word], s)
                    req = bytes([s >> 8, s & 255, e >> 8, e & 255, pre, post])
                    run = subprocess.run([f"{d}/{name}"], input=req, capture_output=True)
                    assert len(run.stdout) == 3, (name, s, e, pre, post, run)
                    got = (run.stdout[0], (run.stdout[1] << 8) | run.stdout[2])
                    assert run.returncode == run.stdout[0], (name, s, e, pre, post, run.returncode)
                    assert got == want, (name, s, e, pre, post, got, want)
                    checked += 1
# malformed requests: exit 64, no output
for req in (b"", b"\0\0\0\0\1", b"\0\0\0\0\1\1\1", b"\0\0\0\0\2\1", b"\0\0\0\0\1\2"):
    run = subprocess.run([f"{d}/door"], input=req, capture_output=True)
    assert run.returncode == 64 and run.stdout == b"", (req, run)
print(f"  equality: {checked} requests agree with Invoke")
PY

# determinism across directories and routes (object, IR, and source with profile)
mkdir "$tmp/x"; cp "$tmp/m/gate.machine.rune" "$tmp/x/"
"$rune" engrave --target $target --profile machine-kernel-v1 --entry gate "$tmp/x/gate.machine.rune" -o "$tmp/x/gate.exe" 2>/dev/null || fail "engrave from source"
cmp -s "$tmp/x/gate.exe" "$tmp/m/gate" || fail "source route differs from object route"
"$rune" engrave --target $target --profile machine-kernel-v1 --entry gate "$tmp/x/gate.machine.rune.ir" -o "$tmp/x/gate.ir.exe" 2>/dev/null || fail "engrave from ir"
cmp -s "$tmp/x/gate.ir.exe" "$tmp/m/gate" || fail "IR route differs from object route"
# exact reuse; differing output refuses without overwrite
"$rune" engrave --target $target "$tmp/m/gate.machine.rune.obj" -o "$tmp/m/gate" 2>/dev/null || fail "exact reuse refused"
printf 'x' >"$tmp/m/other" ; chmod 700 "$tmp/m/other"
if "$rune" engrave --target $target "$tmp/m/gate.machine.rune.obj" -o "$tmp/m/other" 2>/dev/null; then fail "overwrote a differing file"; fi
[ "$(cat "$tmp/m/other")" = x ] || fail "differing file was modified"

# closed refusals leave no executable
refuse() {
  label=$1; shift
  if "$rune" "$@" >"$tmp/$label.out" 2>"$tmp/$label.err"; then fail "$label accepted"; fi
  [ ! -s "$tmp/$label.out" ] || fail "$label wrote stdout"
}
cp "$tmp/m/gate.machine.rune.obj" "$tmp/corrupt.rune.obj"; printf 'x' >>"$tmp/corrupt.rune.obj"
refuse corrupt engrave --target $target "$tmp/corrupt.rune.obj" -o "$tmp/corrupt.exe"
[ ! -e "$tmp/corrupt.exe" ] || fail "corrupt object produced an executable"
refuse wrongprofile engrave --target $target --profile byte-chunk-materialize-v4 --entry gate "$tmp/x/gate.machine.rune" -o "$tmp/wp.exe"
[ ! -e "$tmp/wp.exe" ] || fail "wrong profile produced an executable"
refuse badtarget engrave --target aarch64-apple-darwin-other "$tmp/m/gate.machine.rune.obj" -o "$tmp/bt.exe"
[ ! -e "$tmp/bt.exe" ] || fail "unknown target produced an executable"
# a guarded machine is refused at Weave, so Engrave never sees it
mkdir "$tmp/g"
printf '(machine m %s (initial a) (state a %s) (state b %s) (gate g %s) (edge (from a) (to b) (gate g) %s))\n' "$r" "$r" "$r" "$r" "$r" >"$tmp/g/m.machine.rune"
refuse guarded engrave --target $target --profile machine-kernel-v1 --entry m "$tmp/g/m.machine.rune" -o "$tmp/g/m.exe"
[ ! -e "$tmp/g/m.exe" ] || fail "guarded machine produced an executable"

# L16: the engrave edges are observed
RUNE_OBSERVATIONS="$tmp/obs.jsonl" "$rune" engrave --target $target "$tmp/m/door.machine.rune.obj" -o "$tmp/obs.exe" 2>/dev/null || fail "observed engrave"
python3 - "$tmp/obs.jsonl" <<'PY' || failures=$((failures + 1))
import json, sys
r = [json.loads(l) for l in open(sys.argv[1])][0]
edges = [e["edge"] for e in r["edges"]]
assert edges == ["request-received__object-verified", "object-verified__image-built",
                 "image-built__image-settled"], edges
assert r["route"] == "target-aarch64-apple-darwin-machine-kernel-v1" and r["outcome"] == "success", r
PY

if [ "$failures" -ne 0 ]; then echo "FAIL engrave machine-kernel-v1: $failures failure(s)" >&2; exit 1; fi
echo 'PASS engrave machine-kernel-v1: signed executable equals Invoke for every request, deterministic, closed, observed'
