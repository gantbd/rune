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

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe ./frontdoor/kernel_native_vectors.exe)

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
printf '(machine gated %s (initial a) (condition ready %s) (state a %s) (state b %s) (state c %s) (gate human-ok %s (criteria (all (human) (may approve)))) (gate pick %s (criteria (any (ready) (all (agent) (not (distinct)))))) (gate ask %s (criteria (all (claim x y) (approved)))) (edge (from a) (to b) (gate human-ok) %s) (edge (from a) (to c) (gate pick) %s) (edge (from b) (to c) (gate ask) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/m/gated.machine.rune"
printf '(machine effectful %s (initial a) (permits read write) (condition ready %s) (state a %s) (state b (permits read) %s) (state c %s) (gate pick %s (criteria (any (ready) (all (agent) (not (distinct)))))) (edge (from a) (to b) (reads notes) (writes log) %s) (edge (from b) (to c) (reads notes) %s) (edge (from a) (to c) (gate pick) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/m/effectful.machine.rune"
for name in door gate ring gated effectful; do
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

# hand-authored canonical IR for the rungs Scry does not emit for several edges: a compelled
# state with three edges, and a choose state with parallel edges and several outcomes
mkdir "$tmp/h"
cat >"$tmp/h/fan.raw" <<'IR'
(actor fan (states s x y z) (initial s) (events (event e1) (event e2) (event e3))
 (rungs (rung s compelled))
 (postconditions (postcondition (state x) ("x1")) (postcondition (state y) ()) (postcondition (state z) ("z1" "z2")))
 (transitions (transition (from s) (to x) (on e1) (precondition "p1")) (transition (from s) (to y) (on e2))
  (transition (from s) (to z) (on e3) (precondition "p3"))))
IR
cat >"$tmp/h/pick.raw" <<'IR'
(actor pick (states s x y) (initial s) (events (event e1) (event e2))
 (rungs (rung s choose))
 (postconditions (postcondition (state x) ("x1" "x2")) (postcondition (state y) ("y1")))
 (transitions (transition (from s) (to x) (on e1) (precondition "p1")) (transition (from s) (to x) (on e1) (precondition "p1b"))
  (transition (from s) (to y) (on e2)) (transition (from s) (to y) (on e2) (precondition "p2"))))
IR
cat >"$tmp/h/nest.raw" <<'IR'
(actor nest (states s x y z) (initial s) (events (event a) (event b) (event c))
 (rungs (rung s choose))
 (postconditions (postcondition (state y) ("y1" "y2")) (postcondition (state z) ("z1")))
 (transitions (transition (from s) (to x) (on a) (precondition "pa") (invoke ca)) (transition (from s) (to y) (on b) (invoke cb))
  (transition (from s) (to z) (on c) (precondition "pc"))))
IR
cat >"$tmp/h/lock.raw" <<'IR'
(actor lock (states s a b c d) (initial s) (events (event e1) (event e2) (event e3) (event e4))
 (guards (guard g1) (guard g2) (guard g3) (guard open) (guard shut))
 (criteria
  (gate g1 (clause (tier bool) (pred human) (pred may x)) (clause (tier bool) (pred agent) (not (pred distinct))))
  (gate g2 (clause (tier maybe) (pred claim p q)) (clause (tier bool) (pred ready)) (clause (tier bool) (not (pred human))))
  (gate g3 (clause (tier mu) (pred approved) (pred human)))
  (gate shut))
 (conditions (condition ready))
 (rungs (rung s choose))
 (postconditions (postcondition (state a) ("a1")))
 (transitions (transition (from s) (to a) (on e1) (precondition "p") (when g1) (invoke k))
  (transition (from s) (to b) (on e2) (when g2))
  (transition (from s) (to c) (on e3) (when g3))
  (transition (from s) (to d) (on e4) (when open))
  (transition (from s) (to d) (on e4) (when shut))))
IR
vectors="$ocaml/_build/default/frontdoor/kernel_native_vectors.exe"
for name in fan pick nest lock; do
  "$vectors" --canonical "$tmp/h/$name.raw" "$tmp/h/$name.rune.ir" || fail "canonicalize $name"
  "$rune" weave --profile machine-kernel-v1 --entry "$name" "$tmp/h/$name.rune.ir" 2>/dev/null || fail "weave $name"
  "$rune" engrave --target $target "$tmp/h/$name.rune.obj" -o "$tmp/h/$name" 2>/dev/null || fail "engrave $name"
  cp "$tmp/h/$name.rune.obj" "$tmp/m/$name.machine.rune.obj"; cp "$tmp/h/$name" "$tmp/m/$name"
done

# the executable runs the Actor Profile v1 attempt law over the answer stream: for every
# answer assignment the kernel can be asked in every state, plus truncated, surplus,
# malformed, and invalid-state streams, the engraved reply bytes and exit class equal the
# reference reply, which Invoke also returns
for name in door gate ring gated effectful fan pick nest lock; do
  "$vectors" "$tmp/m/$name.machine.rune.obj" >"$tmp/m/$name.vectors" || fail "vectors $name"
done
python3 - "$rune" "$tmp/m" <<'PY' || failures=$((failures + 1))
import subprocess, sys
rune, d = sys.argv[1], sys.argv[2]
checked = 0
for name in ("door", "gate", "ring", "gated", "effectful", "fan", "pick", "nest", "lock"):
    obj = f"{d}/{name}.machine.rune.obj"
    for line in open(f"{d}/{name}.vectors").read().split("\n"):
        if not line:
            continue
        state, stream, expected = (line.split(" ") + ["", ""])[:3] if line.count(" ") == 2 else (line.split(" ")[0], "", line.split(" ")[-1])
        state = int(state)
        inv = subprocess.run([rune, "invoke", "machine-kernel-v1", obj, "--state", str(state), "--answers", stream],
                             capture_output=True, text=True)
        assert inv.stdout.split("\n")[0] == expected, (name, state, stream, inv.stdout, expected)
        assert inv.returncode == int(expected[:2], 16), (name, state, stream, inv.returncode)
        req = state.to_bytes(2, "big") + bytes.fromhex(stream)
        run = subprocess.run([f"{d}/{name}"], input=req, capture_output=True)
        assert run.stdout.hex() == expected, (name, state, stream, run.stdout.hex(), expected)
        assert run.returncode == int(expected[:2], 16), (name, state, stream, run.returncode)
        checked += 1
# a request too short to name a state exits 64 with no output
for req in (b"", b"\x00"):
    run = subprocess.run([f"{d}/door"], input=req, capture_output=True)
    assert run.returncode == 64 and run.stdout == b"", (req, run)
print(f"  equality: {checked} answer streams give identical replies in Invoke and the engraved image")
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
# a machine whose reach is not pre-known (a relation predicate) is refused at Weave, so Engrave never sees it
mkdir "$tmp/g"
printf '(machine m %s (initial a) (relation owner %s (walks parent) (bound well-founded)) (state a %s) (state b %s) (gate g %s (criteria (owner))) (edge (from a) (to b) (gate g) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/g/m.machine.rune"
refuse relational engrave --target $target --profile machine-kernel-v1 --entry m "$tmp/g/m.machine.rune" -o "$tmp/g/m.exe"
[ ! -e "$tmp/g/m.exe" ] || fail "a relational machine produced an executable"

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

# the suite must be able to fail: faults injected into the native program are each caught
if [ -z "${MUTANT_RUN:-}" ] && [ "$failures" -eq 0 ]; then
  img="$ocaml/frontdoor/native_machine_image.ml"
  cp "$img" "$tmp/image.orig"
  restore_image() { cp "$tmp/image.orig" "$img"; }
  trap 'restore_image; (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe >/dev/null 2>&1) || true; rm -rf "$tmp"' EXIT HUP INT TERM
  image_mutant() {
    label=$1 from=$2 to=$3
    restore_image
    python3 - "$img" "$from" "$to" <<'PY'
import sys
p, a, b = sys.argv[1:4]
s = open(p).read()
assert s.count(a) == 1, a
open(p, 'w').write(s.replace(a, b))
PY
    if MUTANT_RUN=1 sh "$0" >/dev/null 2>&1; then restore_image; echo "  FAIL image mutant survived: $label" >&2; failures=$((failures + 1)); else echo "  caught image fault: $label"; fi
  }
  image_mutant "compelled rung treated as choose" 'w (A.cmp_imm ~rn:13 ~imm:1); emit (A.Bcond (A.ne, "choose"));' 'w (A.cmp_imm ~rn:13 ~imm:9); emit (A.Bcond (A.ne, "choose"));'
  image_mutant "outcome loop off by one" 'w (A.cmp_reg ~rn:14 ~rm:15); emit (A.Bcond (A.hs, "advanced"));' 'w (A.cmp_reg ~rn:14 ~rm:15); emit (A.Bcond (A.hi, "advanced"));'
  image_mutant "surplus answers ignored" 'w (A.cmp_reg ~rn:20 ~rm:21); emit (A.Bcond (A.eq, "send"));' 'w (A.cmp_reg ~rn:20 ~rm:21); emit (A.Bcond (A.ne, "send"));'
  image_mutant "refused and unknown children swapped" 'imm ~rd:4 2; w (A.cmp_imm ~rn:0 ~imm:1); emit (A.Bcond (A.eq, "denied")); imm ~rd:4 3;' 'imm ~rd:4 3; w (A.cmp_imm ~rn:0 ~imm:1); emit (A.Bcond (A.eq, "denied")); imm ~rd:4 2;'
  image_mutant "invoke ignored" 'w (A.lsr_w ~rd:14 ~rn:13 ~amount:1); w (A.and_one ~rd:14 ~rn:14); emit (A.Cbz (14, "eligible"));' 'w (A.lsr_w ~rd:14 ~rn:13 ~amount:5); w (A.and_one ~rd:14 ~rn:14); emit (A.Cbz (14, "eligible"));'
  image_mutant "negated literal ignored" 'w (A.cmp_imm ~rn:0 ~imm:2); w (A.cset ~rd:0 ~cond:A.eq); w (A.eor_reg ~rd:0 ~rn:0 ~rm:14);' 'w (A.cmp_imm ~rn:0 ~imm:2); w (A.cset ~rd:0 ~cond:A.eq);'
  image_mutant "literal asked again instead of remembered" 'w (A.ldurb ~rt:0 ~rn:1 ~imm:0); emit (A.Cbnz (0, "ge_known"));' 'w (A.ldurb ~rt:0 ~rn:1 ~imm:0); imm ~rd:0 0; emit (A.Cbnz (0, "ge_known"));'
  image_mutant "gate denial reported as precondition denial" 'imm ~rd:4 9; emit (A.B "denied");' 'imm ~rd:4 1; emit (A.B "denied");'
  image_mutant "first false literal does not end the clause" 'emit (A.Cbz (0, "ge_next_clause"));' 'emit (A.Cbz (31, "ge_next_clause"));'
  image_mutant "a missing literal is reported as a precondition" 'ctx ~kind:2 ~id:4 ~extra:31;' 'ctx ~kind:1 ~id:4 ~extra:31;'
  image_mutant "the missing outcome index is not recorded" 'ctx ~kind:4 ~id:27 ~extra:14;' 'ctx ~kind:4 ~id:27 ~extra:31;'
  image_mutant "the question is recorded after a fault" 'emit (A.Cbnz (23, skip));' 'emit (A.Cbnz (31, skip));'
  image_mutant "first denied edge not recorded" 'w (A.mov ~rd:25 ~rm:10); w (A.mov ~rd:27 ~rm:4); emit (A.B "scan_next");' 'emit (A.B "scan_next");'
  restore_image
  (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe)
fi

if [ "$failures" -ne 0 ]; then echo "FAIL engrave machine-kernel-v1: $failures failure(s)" >&2; exit 1; fi
echo 'PASS engrave machine-kernel-v1: signed executable equals Invoke for every request, deterministic, closed, observed'
