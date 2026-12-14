#!/bin/sh
# Qualify the lifecycle driver (fsm/rune-lifecycle-driver-v1): the canonical lifecycle as a
# machine that runs Rune. The driver decides every step; the host only answers its named
# questions from a closed table, performs the declared effect of the edge taken with the real
# tools, and reports the verdict. Checked here:
#   - every route runs the real phases and produces exactly what the tools produce directly;
#   - the driver, built and engraved by Rune, drives the toolchain over its own source and the
#     executable it yields is byte identical to the one built directly (a control-layer fixed point);
#   - every refusal holds with no later phase run, and the host cannot choose or skip a phase;
#   - the engraved image and the reference VM run the same object with the same trace;
#   - faults injected into the host are caught.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
host="$ocaml/_build/default/frontdoor/lifecycle_host.exe"
target=aarch64-apple-darwin-machine-kernel-v1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then echo 'SKIP lifecycle driver: needs arm64 macOS'; exit 0; fi
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe ./frontdoor/lifecycle_host.exe); }
build

failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

# the driver itself, built directly: stage one
mkdir "$tmp/stage1"; cp "$root/fsm/rune-lifecycle-driver-v1.machine.rune" "$tmp/stage1/driver.machine.rune"
"$rune" weave --profile machine-kernel-v1 --entry RuneLifecycleDriverV1 "$tmp/stage1/driver.machine.rune" 2>/dev/null || fail "weave the driver"
"$rune" engrave --target $target "$tmp/stage1/driver.machine.rune.obj" -o "$tmp/stage1/driver" 2>/dev/null || fail "engrave the driver"
obj="$tmp/stage1/driver.machine.rune.obj"; ir="$tmp/stage1/driver.machine.rune.ir"; image="$tmp/stage1/driver"

# a small machine to drive, and a domain to project
r='(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
mkdir "$tmp/src"
printf '(machine door %s (initial closed) (state closed %s) (state open %s) (edge (from closed) (to open) %s) (edge (from open) (to closed) %s))\n' "$r" "$r" "$r" "$r" "$r" >"$tmp/src/door.machine.rune"
printf '(machine broken (initial nowhere))\n' >"$tmp/src/broken.machine.rune"
cp "$here/fixtures/domain/scalars.domain.rune" "$tmp/src/"

# drive NAME VM SOURCE ROUTE [extra host arguments]: run the host, keep its trace and work directory
drive() {
  name=$1 vm=$2 source=$3 route=$4; shift 4
  mkdir -p "$tmp/$name"
  vmargs=""; [ "$vm" = image ] && vmargs="--image $image"
  set +e
  "$host" --rune "$rune" --object "$obj" --ir "$ir" $vmargs --source "$source" --work "$tmp/$name" --route "$route" "$@" >"$tmp/$name.trace" 2>"$tmp/$name.err"
  echo $? >"$tmp/$name.status"
  set -e
}
status() { cat "$tmp/$1.status"; }
sequence() { grep '^advanced' "$tmp/$1.trace" | tr '\n' ';'; }
performed() { grep '^performed' "$tmp/$1.trace" | sed 's/ verdict=.*//' | tr '\n' ';'; }
final() { grep '^final' "$tmp/$1.trace"; }
same_trace() { # the engraved image and the reference VM take the same steps
  grep -v '^driver ' "$tmp/$1.trace" >"$tmp/a.cmp"; grep -v '^driver ' "$tmp/$2.trace" >"$tmp/b.cmp"
  cmp -s "$tmp/a.cmp" "$tmp/b.cmp"
}

neutral="--profile machine-kernel-v1 --entry door --engrave-target $target"

# ---- route: neutral Weave then Engrave
for vm in image reference; do drive "engrave-$vm" $vm "$tmp/src/door.machine.rune" engrave $neutral; done
for vm in image reference; do
  [ "$(status engrave-$vm)" = 0 ] || fail "engrave route ($vm): $(final engrave-$vm)"
  [ "$(sequence engrave-$vm)" = 'advanced authority-unbound -> authority-bound;advanced authority-bound -> ir-branch;advanced ir-branch -> object-settled;advanced object-settled -> engraved;' ] || fail "engrave route ($vm) states: $(sequence engrave-$vm)"
  [ "$(performed engrave-$vm)" = 'performed read-oracle;performed create-ir;performed create-object;performed create-executable;' ] || fail "engrave route ($vm) effects: $(performed engrave-$vm)"
done
same_trace engrave-image engrave-reference || fail "the engraved driver and the reference VM took different steps"
# what the driver produced is what the tools produce directly
mkdir "$tmp/direct"; cp "$tmp/src/door.machine.rune" "$tmp/direct/"
"$rune" weave --profile machine-kernel-v1 --entry door "$tmp/direct/door.machine.rune" 2>/dev/null
"$rune" engrave --target $target "$tmp/direct/door.machine.rune.obj" -o "$tmp/direct/door.exe" 2>/dev/null
cmp -s "$tmp/direct/door.machine.rune.ir" "$tmp/engrave-image/door.machine.rune.ir" || fail "driven IR differs from the direct IR"
cmp -s "$tmp/direct/door.machine.rune.obj" "$tmp/engrave-image/door.machine.rune.obj" || fail "driven object differs from the direct object"
cmp -s "$tmp/direct/door.exe" "$tmp/engrave-image/door.machine.exe" 2>/dev/null || cmp -s "$tmp/direct/door.exe" "$tmp/engrave-image/door.exe" || fail "driven executable differs from the direct executable"

# ---- the fixed point: the driver, driving Rune over its own source
drive self image "$tmp/stage1/driver.machine.rune" engrave --profile machine-kernel-v1 --entry RuneLifecycleDriverV1 --engrave-target $target
[ "$(status self)" = 0 ] || fail "self drive: $(final self)"
cmp -s "$image" "$tmp/self/driver.machine.exe" || fail "stage two executable differs from stage one: the control layer is not a fixed point"

# ---- route: neutral Weave then Invoke
for vm in image reference; do drive "invoke-$vm" $vm "$tmp/src/door.machine.rune" invoke $neutral; done
[ "$(status invoke-image)" = 0 ] || fail "invoke route: $(final invoke-image)"
[ "$(sequence invoke-image)" = 'advanced authority-unbound -> authority-bound;advanced authority-bound -> ir-branch;advanced ir-branch -> object-settled;advanced object-settled -> operation-complete;' ] || fail "invoke route states: $(sequence invoke-image)"
same_trace invoke-image invoke-reference || fail "invoke route: image and reference differ"
"$rune" invoke machine-kernel-v1 "$tmp/direct/door.machine.rune.obj" --plan >"$tmp/direct/plan.txt"
cmp -s "$tmp/direct/plan.txt" "$tmp/invoke-image/effect-read-object.out" || fail "the driven Invoke output differs from the direct Invoke output"

# ---- route: language projection
for vm in image reference; do drive "project-$vm" $vm "$tmp/src/scalars.domain.rune" project; done
[ "$(status project-image)" = 0 ] || fail "project route: $(final project-image)"
[ "$(sequence project-image)" = 'advanced authority-unbound -> authority-bound;advanced authority-bound -> ir-branch;advanced ir-branch -> projected;' ] || fail "project route states: $(sequence project-image)"
same_trace project-image project-reference || fail "project route: image and reference differ"
mkdir "$tmp/direct-project"; cp "$tmp/src/scalars.domain.rune" "$tmp/direct-project/"
"$rune" weave --target rust --out-dir "$tmp/direct-project/out" "$tmp/direct-project/scalars.domain.rune" 2>/dev/null
diff -r "$tmp/direct-project/out" "$tmp/project-image/projection" >/dev/null || fail "the driven projection differs from the direct projection"

# ---- refusals hold: no later phase runs
drive scry-fails image "$tmp/src/broken.machine.rune" engrave $neutral
[ "$(status scry-fails)" = 1 ] || fail "a Scry refusal must fail the operation"
[ "$(sequence scry-fails)" = 'advanced authority-unbound -> authority-bound;advanced authority-bound -> ir-branch;advanced ir-branch -> held;' ] || fail "a Scry refusal must hold: $(sequence scry-fails)"
[ "$(performed scry-fails)" = 'performed read-oracle;performed create-ir;' ] || fail "no phase may follow a Scry refusal: $(performed scry-fails)"
[ ! -e "$tmp/scry-fails/broken.machine.rune.obj" ] || fail "an object exists after a Scry refusal"

drive malformed image "$tmp/src/missing.machine.rune" engrave $neutral
[ "$(status malformed)" = 1 ] || fail "a malformed request must fail"
[ "$(sequence malformed)" = 'advanced authority-unbound -> held;' ] || fail "a malformed request must hold at once: $(sequence malformed)"
[ -z "$(performed malformed)" ] || fail "a malformed request ran a phase: $(performed malformed)"

drive no-target image "$tmp/src/door.machine.rune" engrave --profile machine-kernel-v1 --entry door
[ "$(sequence no-target)" = 'advanced authority-unbound -> held;' ] || fail "an engrave request without a target must hold: $(sequence no-target)"

drive wrong-oracle image "$tmp/src/door.machine.rune" engrave $neutral --oracle-identity 0000000000000000000000000000000000000000000000000000000000000000
[ "$(status wrong-oracle)" = 1 ] || fail "an unbound Oracle identity must fail"
[ "$(performed wrong-oracle)" = 'performed read-oracle;' ] || fail "no phase may run under an unbound Oracle: $(performed wrong-oracle)"

# ---- the host cannot choose: two routes asserted at once are declined by the driver, never obeyed
drive conflict image "$tmp/src/door.machine.rune" invoke $neutral --inject two-routes
[ "$(status conflict)" = 1 ] || fail "conflicting routes must fail"
grep -q 'ChoiceDeclined' "$tmp/conflict.trace" || fail "conflicting routes must be a declined choice: $(tail -2 "$tmp/conflict.trace")"
[ "$(performed conflict)" = 'performed read-oracle;performed create-ir;performed create-object;' ] || fail "neither Invoke nor Engrave may run on a conflict: $(performed conflict)"
[ ! -e "$tmp/conflict/door.machine.exe" ] || fail "an executable was produced on a conflict"

# ---- faults injected into the host are caught by the scenarios above
if [ -z "${MUTANT_RUN:-}" ] && [ "$failures" -eq 0 ]; then
  src="$ocaml/frontdoor/lifecycle_host.ml"
  cp "$src" "$tmp/host.orig"
  restore() { cp "$tmp/host.orig" "$src"; }
  trap 'restore; (cd "$ocaml" && opam exec -- dune build ./frontdoor/lifecycle_host.exe >/dev/null 2>&1) || true; rm -rf "$tmp"' EXIT HUP INT TERM
  host_mutant() {
    label=$1 from=$2 to=$3
    restore
    python3 - "$src" "$from" "$to" <<'PY'
import sys
p, a, b = sys.argv[1:4]
s = open(p).read()
assert s.count(a) == 1, a
open(p, 'w').write(s.replace(a, b))
PY
    (cd "$ocaml" && opam exec -- dune build ./frontdoor/lifecycle_host.exe >/dev/null 2>&1) || { echo "  FAIL host mutant does not build: $label" >&2; failures=$((failures + 1)); return; }
    if MUTANT_RUN=1 sh "$0" >/dev/null 2>&1; then restore; echo "  FAIL host mutant survived: $label" >&2; failures=$((failures + 1)); else echo "  caught host fault: $label"; fi
  }
  host_mutant "a Scry failure reported as success" '| "create-ir" -> Hashtbl.replace facts "scry-ok" ok' '| "create-ir" -> Hashtbl.replace facts "scry-ok" true'
  host_mutant "the host chooses between two eligible edges" 'Buffer.add_string answers "\000\000"' 'Buffer.add_string answers "\000\001"'
  host_mutant "a malformed request treated as well formed" '  Sys.file_exists source
  && List.mem route' '  true
  && List.mem route'
  host_mutant "the Oracle identity is not checked" 'if code = 0 && ok_identity then 0 else 1' 'if code = 0 && (ok_identity || true) then 0 else 1'
  host_mutant "an effect is performed twice" "List.iter (fun k -> last_ok := perform table.K.effects.(k) && !last_ok) e.K.bears;" "List.iter (fun k -> ignore (perform table.K.effects.(k)); last_ok := perform table.K.effects.(k) && !last_ok) e.K.bears;"
  restore
  (cd "$ocaml" && opam exec -- dune build ./frontdoor/lifecycle_host.exe)
fi

if [ "$failures" -ne 0 ]; then echo "FAIL lifecycle driver: $failures failure(s)" >&2; exit 1; fi
echo 'PASS lifecycle driver: the lifecycle machine runs Rune on every route, refusals hold, and the driver reaches its own fixed point'
