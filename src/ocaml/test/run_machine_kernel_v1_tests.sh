#!/bin/sh
# Qualify the machine-kernel-v1 Weave profile (fsm/rune-weave-machine-kernel-v1):
# canonical machine IR becomes one deterministic RUNEFAB1 table object, every populated
# semantic field is carried or refused, refusals leave zero artifact bytes, and L16
# records the FSM edges. Invoke and Engrave over this object stay Held.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
command -v python3 >/dev/null || { echo 'FAIL python3 required' >&2; exit 1; }

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe ./frontdoor/machine_kernel_test.exe)
"$ocaml/_build/default/frontdoor/machine_kernel_test.exe"

failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

# the pinned profile digest is the sha256 of the profile FSM
pinned=$(sed -n 's/^  "\([0-9a-f]\{64\}\)"$/\1/p' "$ocaml/frontdoor/machine_kernel.ml" | head -1)
actual=$(shasum -a 256 "$root/fsm/rune-weave-machine-kernel-v1.machine.rune" | cut -d' ' -f1)
[ "$pinned" = "$actual" ] || fail "profile digest pin $pinned differs from FSM $actual"

r='(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
mkdir "$tmp/a" "$tmp/b"
door() { printf '(machine door %s (initial closed) (state closed %s) (state open %s) (edge (from closed) (to open) %s) (edge (from open) (to closed) %s))\n' "$r" "$r" "$r" "$r" "$r"; }
door >"$tmp/a/door.machine.rune"; door >"$tmp/b/door.machine.rune"

weave() { "$rune" weave --profile machine-kernel-v1 --entry "$@"; }

# success from source (Scry runs once) and determinism across directories
weave door "$tmp/a/door.machine.rune" 2>"$tmp/a.err" || fail "weave door refused: $(head -c 200 "$tmp/a.err")"
weave door "$tmp/b/door.machine.rune" 2>/dev/null || fail "weave door (b) refused"
[ -f "$tmp/a/door.machine.rune.obj" ] || fail "object not published at the derived path"
cmp -s "$tmp/a/door.machine.rune.obj" "$tmp/b/door.machine.rune.obj" || fail "object bytes differ across directories"
[ "$(head -c 8 "$tmp/a/door.machine.rune.obj")" = RUNEFAB1 ] || fail "object magic"
grep -aq machine-kernel-v1 "$tmp/a/door.machine.rune.obj" || fail "profile id missing from object"
# the receipt is the unchanged 407-byte RUNEWR01 record
[ "$(wc -c <"$tmp/a.err" | tr -d ' ')" = 407 ] && [ "$(head -c 8 "$tmp/a.err")" = RUNEWR01 ] || fail "receipt is not the unchanged RUNEWR01 record"
# exact reuse is idempotent; a differing output refuses without overwrite
weave door "$tmp/a/door.machine.rune" 2>/dev/null || fail "exact reuse refused"
cp "$tmp/a/door.machine.rune.obj" "$tmp/keep.obj"
printf 'x' >>"$tmp/a/door.machine.rune.obj"
if weave door "$tmp/a/door.machine.rune" 2>/dev/null; then fail "differing output was accepted"; fi
tail -c 1 "$tmp/a/door.machine.rune.obj" | grep -q x || fail "differing output was overwritten"

# refusals: no object, typed record (the frozen binary receipt) on stderr
# refuse_case LABEL SOURCE ENTRY ORDINAL: the refusal must be Weave's own RUNEWR01 record
# with the expected frozen ordinal, never a Scry refusal of a malformed fixture.
refuse_case() {
  label=$1 source=$2 entry=$3 ordinal=$4
  mkdir "$tmp/$label"; printf '%s\n' "$source" >"$tmp/$label/m.machine.rune"
  if weave "$entry" "$tmp/$label/m.machine.rune" >"$tmp/$label.out" 2>"$tmp/$label.err"; then
    fail "$label: accepted"; return
  fi
  [ ! -e "$tmp/$label/m.machine.rune.obj" ] || fail "$label: object bytes exist after refusal"
  [ ! -s "$tmp/$label.out" ] || fail "$label: stdout not empty"
  python3 - "$tmp/$label.err" "$ordinal" <<'PY' || fail "$label: not a Weave refusal with ordinal $ordinal"
import sys
d = open(sys.argv[1], 'rb').read()
assert len(d) == 407 and d[:8] == b'RUNEWR01', 'not a RUNEWR01 record'
assert int.from_bytes(d[331:333], 'big') == int(sys.argv[2]), int.from_bytes(d[331:333], 'big')
PY
}
st="(state a $r) (state b $r)"
refuse_case entry "(machine m $r (initial a) $st (edge (from a) (to b) $r))" other 7
refuse_case invoke "(machine m $r (initial a) $st (edge (from a) (to b) (invoke child) $r))" m 5
refuse_case gate "(machine m $r (initial a) $st (gate g $r) (edge (from a) (to b) (gate g) $r))" m 5

# weave --target is not this profile's route and stays refused here
if "$rune" weave --profile machine-kernel-v1 --entry door --target rust "$tmp/a/door.machine.rune" 2>/dev/null; then fail "--target accepted with --profile"; fi

# Invoke and Engrave over this object stay Held
if "$rune" invoke "$tmp/b/door.machine.rune.obj" >/dev/null 2>&1; then fail "invoke accepted a kernel object"; fi
if "$rune" engrave "$tmp/b/door.machine.rune.obj" >/dev/null 2>&1; then fail "engrave accepted a kernel object"; fi

# L16: the FSM edges are observed, a refusal ends at held, and the sink never changes the result
mkdir "$tmp/o"; door >"$tmp/o/door.machine.rune"
RUNE_OBSERVATIONS="$tmp/obs.jsonl" weave door "$tmp/o/door.machine.rune" 2>/dev/null
python3 - "$tmp/obs.jsonl" <<'PY' || failures=$((failures + 1))
import json, sys
rec = [json.loads(l) for l in open(sys.argv[1])]
assert len(rec) == 1, rec
r = rec[0]
edges = [e["edge"] for e in r["edges"]]
want = ["request-received__profile-resolved", "profile-resolved__machine-admitted",
        "machine-admitted__table-built", "table-built__object-emitted",
        "object-emitted__object-settled"]
assert edges == want, edges
assert r["route"] == "profile-machine-kernel-v1" and r["outcome"] == "success", r
assert {u["name"] for u in r["use"]["resources"]} >= {"states", "edges"}, r["use"]
assert r.get("typed_ir_sha256"), r
PY
RUNE_OBSERVATIONS="$tmp/obs2.jsonl" weave other "$tmp/entry/m.machine.rune" 2>/dev/null || true
python3 - "$tmp/obs2.jsonl" <<'PY' || failures=$((failures + 1))
import json, sys
r = [json.loads(l) for l in open(sys.argv[1])][0]
assert r["outcome"] == "refused" and r["edges"][-1]["edge"].endswith("__held"), r
PY

if [ "$failures" -ne 0 ]; then echo "FAIL machine-kernel-v1: $failures failure(s)" >&2; exit 1; fi
echo 'PASS machine-kernel-v1 Weave profile is deterministic, closed, observed, and Held downstream'
