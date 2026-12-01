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
# the Oracle grounding binds this exact profile FSM and the Engrave cell FSM
grep -q "$actual" "$root/fsm/rune-oracle-core-v7.grounding.rune" || fail "Oracle grounding does not bind the profile FSM digest"
grep -q "$(shasum -a 256 "$root/fsm/rune-engrave-machine-kernel-v1.machine.rune" | cut -d' ' -f1)" "$root/fsm/rune-oracle-core-v7.grounding.rune" || fail "Oracle grounding does not bind the Engrave FSM digest"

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

# weave --target is not this profile's route and stays refused here
if "$rune" weave --profile machine-kernel-v1 --entry door --target rust "$tmp/a/door.machine.rune" 2>/dev/null; then fail "--target accepted with --profile"; fi

# Invoke runs one atomic attempt of the Actor Profile v1 law; the Maybe answers are a
# stream of Evaluate bytes and Choose words in the order the law consults them
mkdir "$tmp/g"
printf '(machine gate %s (initial a) (state a %s) (state b %s) (edge (from a) (to b) %s (precondition "a is ready")))\n' "$r" "$r" "$r" "$r" >"$tmp/g/gate.machine.rune"
weave gate "$tmp/g/gate.machine.rune" 2>/dev/null || fail "weave gate refused"
obj="$tmp/g/gate.machine.rune.obj"
# expect STATE ANSWERS STATUS REPLY_HEX TEXT: gate has one edge a->b with a precondition and one outcome on b
expect() {
  state=$1 answers=$2 want_status=$3 want_hex=$4 want_text=$5
  set +e; out=$("$rune" invoke machine-kernel-v1 "$obj" --state "$state" --answers "$answers" 2>"$tmp/inv.err"); status=$?; set -e
  [ "$status" = "$want_status" ] || fail "invoke $state '$answers': status $status, wanted $want_status"
  [ "$(printf '%s\n' "$out" | sed -n 1p)" = "$want_hex" ] || fail "invoke $state '$answers': reply $(printf '%s\n' "$out" | sed -n 1p), wanted $want_hex"
  [ "$(printf '%s\n' "$out" | sed -n 2p)" = "$want_text" ] || fail "invoke $state '$answers': text $(printf '%s\n' "$out" | sed -n 2p)"
}
expect 0 0101 0 00000000010000 'advanced edge=0 state=1 name=b signal=a__b'
expect 0 00 1 01010000 'refused PreconditionDenied edge=0'
expect 0 0100 1 0104000000 'refused PostconditionDenied edge=0 outcome=0'
expect 0 01 2 020004000000 'transcript-refused MissingExchange needs=outcome id=0 index=0'
expect 0 010100 2 0201 'transcript-refused SurplusExchange'
expect 0 0201 2 0205 'transcript-refused MalformedCodec'
expect 1 '' 1 0100 'refused NoEligibleTransition'
expect 2 '' 2 0209 'transcript-refused LineageMismatch'
# invoke: a one-level read-only settlement answer, consulted after the precondition
mkdir "$tmp/k"
printf '(machine kid %s (initial a) (state a %s) (state b %s) (edge (from a) (to b) (invoke child) %s))\n' "$r" "$r" "$r" "$r" >"$tmp/k/kid.machine.rune"
weave kid "$tmp/k/kid.machine.rune" 2>/dev/null || fail "weave kid (invoke) refused"
kobj="$tmp/k/kid.machine.rune.obj"
kexpect() {
  answers=$1 want_status=$2 want_hex=$3 want_text=$4
  set +e; out=$("$rune" invoke machine-kernel-v1 "$kobj" --state 0 --answers "$answers" 2>/dev/null); status=$?; set -e
  [ "$status" = "$want_status" ] || fail "kid '$answers': status $status, wanted $want_status"
  [ "$(printf '%s\n' "$out" | sed -n 1p)" = "$want_hex" ] || fail "kid '$answers': reply $(printf '%s\n' "$out" | sed -n 1p), wanted $want_hex"
  [ "$(printf '%s\n' "$out" | sed -n 2p)" = "$want_text" ] || fail "kid '$answers': text $(printf '%s\n' "$out" | sed -n 2p)"
}
kexpect 0001 0 00000000010000 'advanced edge=0 state=1 name=b signal=a__b'
kexpect 01 1 01020000 'refused InvokedMachineRefused edge=0'
kexpect 02 1 01030000 'refused InvokedMachineUnknown edge=0'
kexpect 03 2 0205 'transcript-refused MalformedCodec'
kexpect '' 2 020003000000 'transcript-refused MissingExchange needs=settlement id=0 index=0'
# effects and the sealed plan: the reply names the edge, the edge's effects are pre-known, the plan is readable
mkdir "$tmp/f"
printf '(machine eff %s (initial a) (permits read write) (condition ready %s) (state a %s) (state b (permits read) %s) (state c %s) (gate pick %s (criteria (any (ready) (all (agent) (not (distinct)))))) (edge (from a) (to b) (reads notes) (writes log) %s) (edge (from b) (to c) (reads notes) %s) (edge (from a) (to c) (gate pick) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/f/eff.machine.rune"
weave eff "$tmp/f/eff.machine.rune" 2>/dev/null || fail "weave effectful machine refused"
fobj="$tmp/f/eff.machine.rune.obj"
"$rune" invoke machine-kernel-v1 "$fobj" --plan >"$tmp/f/plan.txt" || fail "invoke --plan"
"$rune" invoke machine-kernel-v1 "$fobj" --plan >"$tmp/f/plan2.txt"; cmp -s "$tmp/f/plan.txt" "$tmp/f/plan2.txt" || fail "the plan is not deterministic"
grep -q '^bound exchanges=5 answer-bytes=6 work=10 out-edges=2 effects-per-step=2$' "$tmp/f/plan.txt" || fail "plan certificate bounds: $(sed -n 3p "$tmp/f/plan.txt")"
grep -q '^  bears write-log$' "$tmp/f/plan.txt" || fail "plan does not name the effects of an edge"
grep -q '^choose a among 0,2$' "$tmp/f/plan.txt" || fail "plan does not name the chooser set"
out=$("$rune" invoke machine-kernel-v1 "$fobj" --state 0 --answers 000001 2>/dev/null) || fail "effectful attempt"
[ "$(printf '%s\n' "$out" | sed -n 2p)" = 'advanced edge=0 state=1 name=b signal=a__b effects=read-notes,write-log' ] || fail "reply does not name the edge's effects: $out"
# L16: the observation measures the answer bytes against the certificate's pre-known bound
RUNE_OBSERVATIONS="$tmp/f/obs.jsonl" "$rune" invoke machine-kernel-v1 "$fobj" --state 0 --answers 000001 >/dev/null 2>&1
python3 - "$tmp/f/obs.jsonl" <<'PY' || failures=$((failures + 1))
import json, sys
r = json.loads(open(sys.argv[1]).read())
use = {u["name"]: u for u in r["use"]["resources"]}
assert use["answer_bytes"]["used"] == 3 and use["answer_bytes"]["maximum"] == 6 and use["answer_bytes"]["utilization_permille"] == 500, use
PY
# a plan the object does not match refuses: flip a byte of the sealed plan at the end of the payload
cp "$fobj" "$tmp/f/forged.rune.obj"; python3 - "$tmp/f/forged.rune.obj" <<'PY'
import sys
p = sys.argv[1]; d = bytearray(open(p, 'rb').read()); d[-1] ^= 1; open(p, 'wb').write(d)
PY
if "$rune" invoke machine-kernel-v1 "$tmp/f/forged.rune.obj" --plan >/dev/null 2>&1; then fail "a forged object was inspected"; fi

# guards: a gate is Scry's proven DNF over literal answers, asked lazily and once each
mkdir "$tmp/q"
printf '(machine gated %s (initial a) (condition ready %s) (state a %s) (state b %s) (state c %s) (gate human-ok %s (criteria (all (human) (may approve)))) (gate pick %s (criteria (any (ready) (all (agent) (not (distinct)))))) (gate ask %s (criteria (all (claim x y) (approved)))) (edge (from a) (to b) (gate human-ok) %s) (edge (from a) (to c) (gate pick) %s) (edge (from b) (to c) (gate ask) %s))\n' "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" "$r" >"$tmp/q/gated.machine.rune"
weave gated "$tmp/q/gated.machine.rune" 2>/dev/null || fail "weave gated refused"
qobj="$tmp/q/gated.machine.rune.obj"
qexpect() {
  state=$1 answers=$2 want_status=$3 want_hex=$4 want_text=$5
  set +e; out=$("$rune" invoke machine-kernel-v1 "$qobj" --state "$state" --answers "$answers" 2>/dev/null); status=$?; set -e
  [ "$status" = "$want_status" ] || fail "gated $state '$answers': status $status, wanted $want_status"
  [ "$(printf '%s\n' "$out" | sed -n 1p)" = "$want_hex" ] || fail "gated $state '$answers': reply $(printf '%s\n' "$out" | sed -n 1p), wanted $want_hex"
  [ "$(printf '%s\n' "$out" | sed -n 2p)" = "$want_text" ] || fail "gated $state '$answers': text $(printf '%s\n' "$out" | sed -n 2p)"
}
# human, may approve true: edge 0 is eligible; pick asks ready, agent (both false); the outcome of b is true
qexpect 0 '0101000001' 0 00000000010000 'advanced edge=0 state=1 name=b signal=a__b'
# nothing holds: human false, ready false, agent false: the first denial is the first edge's gate
qexpect 0 '000000' 1 01090000 'refused GateDenied edge=0'
# a true clause ends the gate: ready alone satisfies pick
qexpect 0 '000101' 0 00000100020001 'advanced edge=1 state=2 name=c signal=a__c'
# Maybe and Mu literals are asked like any other
qexpect 1 '010101' 0 00000200020002 'advanced edge=2 state=2 name=c signal=b__c'
qexpect 0 '01' 2 020002000100 'transcript-refused MissingExchange needs=gate-literal id=1 index=0'
for bad in zz 0 ; do
  if "$rune" invoke machine-kernel-v1 "$obj" --state 0 --answers "$bad" >"$tmp/bad.out" 2>/dev/null; then fail "invoke accepted answers '$bad'"; fi
  [ ! -s "$tmp/bad.out" ] || fail "malformed answers wrote stdout"
done
if "$rune" invoke machine-kernel-v1 "$obj" --state x --answers 00 >/dev/null 2>&1; then fail "invoke accepted a non-numeric state"; fi
# BCM4 invoke over a kernel object stays Held; Engrave of a kernel object resolves to a native image only for an
# implemented (os, arch) pair, so a designed pair refuses and publishes nothing (run_engrave_targets_v1_tests.sh)
if "$rune" invoke "$obj" >/dev/null 2>&1; then fail "BCM4 invoke accepted a kernel object"; fi
if "$rune" engrave --os linux --arch amd64 "$obj" -o "$tmp/designed-pair" >/dev/null 2>&1; then fail "engrave accepted a designed target pair"; fi
[ ! -e "$tmp/designed-pair" ] || fail "a designed target pair published a file"
# a corrupted object never steps
cp "$obj" "$tmp/bad.rune.obj"; printf 'x' >>"$tmp/bad.rune.obj"
if "$rune" invoke machine-kernel-v1 "$tmp/bad.rune.obj" --state 0 --edge 0 --pre true --post true >/dev/null 2>&1; then fail "corrupted object stepped"; fi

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
echo 'PASS machine-kernel-v1 Weave profile is deterministic, closed, observed, and consumed downstream'
