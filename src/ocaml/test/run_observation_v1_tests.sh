#!/bin/sh
# Qualify Oracle L16 (fsm/rune-observation-v1): one content-free terminal record per
# phase for success and refusal, RED/USE/golden signals, per-edge timing for the
# Weave rust projection, and the law that telemetry never changes a result.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
command -v python3 >/dev/null || { echo 'FAIL python3 required to parse records' >&2; exit 1; }

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

rosetta='(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
mkdir "$tmp/w"
printf '(machine door %s (initial closed) (state closed %s) (state open %s) (edge (from closed) (to open) %s) (edge (from open) (to closed) %s))\n' \
  "$rosetta" "$rosetta" "$rosetta" "$rosetta" "$rosetta" >"$tmp/w/door.machine.rune"

# run LABEL SINK ARGS... : run rune capturing stdout, stderr, status
run() {
  label=$1 sink=$2; shift 2
  set +e
  if [ -n "$sink" ]; then RUNE_OBSERVATIONS=$sink "$rune" "$@" >"$tmp/$label.out" 2>"$tmp/$label.err"
  else env -u RUNE_OBSERVATIONS "$rune" "$@" >"$tmp/$label.out" 2>"$tmp/$label.err"; fi
  echo $? >"$tmp/$label.status"
  set -e
}
field() { python3 -c 'import json,sys; r=json.loads(open(sys.argv[1]).readline()); v=r
for k in sys.argv[2].split("."): v=v[int(k)] if k.isdigit() else v[k]
print(v)' "$1" "$2"; }

# --- success: one line, closed schema, edges, RED/USE/golden, no content
run ok "$tmp/obs.jsonl" weave --target rust --out-dir "$tmp/out" "$tmp/w/door.machine.rune"
test "$(cat "$tmp/ok.status")" = 0
test "$(wc -l <"$tmp/obs.jsonl" | tr -d ' ')" -eq 1
test "$(field "$tmp/obs.jsonl" schema_version)" = 1
test "$(field "$tmp/obs.jsonl" phase)" = weave
test "$(field "$tmp/obs.jsonl" route)" = target-rust
test "$(field "$tmp/obs.jsonl" outcome)" = success
test "$(field "$tmp/obs.jsonl" stage)" = projected
test "$(field "$tmp/obs.jsonl" red.requests)" = 1
test "$(field "$tmp/obs.jsonl" red.errors)" = 0
test "$(field "$tmp/obs.jsonl" golden.traffic)" = 1
test "$(field "$tmp/obs.jsonl" golden.saturation)" = 0
test "$(field "$tmp/obs.jsonl" use.resources.0.name)" = input_bytes
test "$(field "$tmp/obs.jsonl" edges.0.edge)" = request-received__target-resolved
test "$(field "$tmp/obs.jsonl" edges.2.edge)" = emitted__projected
if grep -q "$tmp" "$tmp/obs.jsonl"; then echo 'FAIL record leaks a path' >&2; exit 1; fi
if grep -q 'door' "$tmp/obs.jsonl"; then echo 'FAIL record leaks authored content' >&2; exit 1; fi

# --- the sink never changes the result: stdout, stderr, status, and artifacts are identical
run nosink "" weave --target rust --out-dir "$tmp/out2" "$tmp/w/door.machine.rune"
cmp "$tmp/ok.out" "$tmp/nosink.out"; cmp "$tmp/ok.err" "$tmp/nosink.err"; cmp "$tmp/ok.status" "$tmp/nosink.status"
cmp "$tmp/out/door.rs" "$tmp/out2/door.rs"
cmp "$tmp/out/door.projection.receipt" "$tmp/out2/door.projection.receipt"

# --- refusal is evidence: record present, category and held edge, artifact untouched
printf '// tampered\n' >"$tmp/out/door.rs"
run refused "$tmp/obs.jsonl" weave --target rust --out-dir "$tmp/out" "$tmp/w/door.machine.rune.ir"
test "$(cat "$tmp/refused.status")" = 2
test "$(wc -l <"$tmp/obs.jsonl" | tr -d ' ')" -eq 2
last="$tmp/last.jsonl"; tail -n 1 "$tmp/obs.jsonl" >"$last"
test "$(field "$last" outcome)" = refused
test "$(field "$last" category)" = OutputConflict
test "$(field "$last" exit_code)" = 2
test "$(field "$last" stage)" = held
test "$(field "$last" red.errors)" = 1
test "$(field "$last" golden.errors)" = 1
python3 - "$last" <<'PY'
import json,sys
r=json.loads(open(sys.argv[1]).readline())
assert r["edges"][-1]["edge"].endswith("__held"), r["edges"]
PY
test "$(cat "$tmp/out/door.rs")" = '// tampered'

# --- saturation: an oversized input is USE saturation and a typed refusal
head -c 300000 /dev/zero | tr '\0' 'a' >"$tmp/w/big.rune.ir"
run big "$tmp/obs.jsonl" weave --target rust --out-dir "$tmp/outbig" "$tmp/w/big.rune.ir"
test "$(cat "$tmp/big.status")" = 2
tail -n 1 "$tmp/obs.jsonl" >"$last"
test "$(field "$last" category)" = InputUnavailableOrBound
test "$(field "$last" golden.saturation)" = 1
test "$(field "$last" use.resources.0.utilization_permille)" = 1000

# --- other phases observe too (phase level)
run scryfail "$tmp/obs.jsonl" scry "$tmp/w/missing.rune"
tail -n 1 "$tmp/obs.jsonl" >"$last"
test "$(field "$last" phase)" = scry
test "$(field "$last" outcome)" = refused
run engravefail "$tmp/obs.jsonl" engrave "$tmp/w/missing.rune.obj"
tail -n 1 "$tmp/obs.jsonl" >"$last"
test "$(field "$last" phase)" = engrave
test "$(field "$last" route)" = untargeted
run invokefail "$tmp/obs.jsonl" invoke "$tmp/w/missing.rune.obj"
tail -n 1 "$tmp/obs.jsonl" >"$last"
test "$(field "$last" phase)" = invoke

# --- delegated Invoke routes are run and awaited, observed once, and keep their status
run childfail "$tmp/obs.jsonl" invoke actor "$tmp/w/missing.machine.rune" --transcript "$tmp/w/none"
tail -n 1 "$tmp/obs.jsonl" >"$last"
test "$(field "$last" phase)" = invoke
test "$(field "$last" route)" = actor
test "$(field "$last" exit_code)" = "$(cat "$tmp/childfail.status")"
test "$(cat "$tmp/childfail.status")" != 0

# --- a hostile or failing sink changes nothing
ln -s "$tmp/target.txt" "$tmp/link.jsonl"
run symlink "$tmp/link.jsonl" weave --target rust --out-dir "$tmp/out3" "$tmp/w/door.machine.rune"
test ! -e "$tmp/target.txt"
cmp "$tmp/symlink.out" "$tmp/nosink.out"; test "$(cat "$tmp/symlink.status")" = 0
mkdir "$tmp/dirsink"
run dirsink "$tmp/dirsink" weave --target rust --out-dir "$tmp/out4" "$tmp/w/door.machine.rune"
test "$(cat "$tmp/dirsink.status")" = 0
run nodir "$tmp/absent-dir/obs.jsonl" weave --target rust --out-dir "$tmp/out5" "$tmp/w/door.machine.rune"
test "$(cat "$tmp/nodir.status")" = 0; cmp "$tmp/nodir.err" "$tmp/nosink.err"

# --- operation id: valid one is honored, invalid one is replaced
RUNE_OPERATION_ID=op-123 RUNE_OBSERVATIONS="$tmp/id.jsonl" "$rune" weave --target rust --out-dir "$tmp/out6" "$tmp/w/door.machine.rune"
test "$(field "$tmp/id.jsonl" operation_id)" = op-123
RUNE_OPERATION_ID='bad id/../x' RUNE_OBSERVATIONS="$tmp/id2.jsonl" "$rune" weave --target rust --out-dir "$tmp/out7" "$tmp/w/door.machine.rune"
case "$(field "$tmp/id2.jsonl" operation_id)" in rune-*) ;; *) echo 'FAIL invalid operation id was not replaced' >&2; exit 1;; esac

echo 'PASS observation: one content-free terminal record per phase with RED, USE, golden signals, per-edge timing, refusals as evidence, and sink failures inert'
