#!/bin/sh
# Kernel unification (Oracle L10: one kernel). The machine kernel's attempt law, through its
# transcript adapter, must agree exactly with the independent Actor Profile v1 reference on
# every machine both admit: handcrafted machines plus every Scry-valid machine under fsm/.
# Outcome, refusal identities, transcript faults, and all six counters are compared on every
# answer assignment and on mutated transcripts. The suite also proves it can fail: injected
# faults in the kernel are each caught.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe ./actor/kernel_unification_test.exe); }
build

mkdir "$tmp/ir" "$tmp/w"
count=0
for f in "$root"/fsm/*.machine.rune; do
  b=$(basename "$f" .machine.rune)
  mkdir "$tmp/w/$b"; cp "$f" "$tmp/w/$b/m.machine.rune"
  if "$rune" scry "$tmp/w/$b/m.machine.rune" 2>/dev/null; then
    cp "$tmp/w/$b/m.machine.rune.ir" "$tmp/ir/$b.ir"; count=$((count + 1))
  fi
done
[ "$count" -gt 50 ] || { echo "FAIL corpus too small: $count" >&2; exit 1; }

run() { (cd "$ocaml/_build/default/actor" && KERNEL_CORPUS_DIR="$tmp/ir" ./kernel_unification_test.exe); }
run

# the suite must be able to fail: each injected kernel fault is caught
src="$ocaml/frontdoor/machine_kernel.ml"
cp "$src" "$tmp/machine_kernel.ml.orig"
restore() { cp "$tmp/machine_kernel.ml.orig" "$src"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
mutate() {
  label=$1 from=$2 to=$3
  restore
  python3 - "$src" "$from" "$to" <<'PY'
import sys
p, a, b = sys.argv[1:4]
s = open(p).read()
assert s.count(a) == 1, a
open(p, 'w').write(s.replace(a, b))
PY
  if (build >/dev/null 2>&1 && run >/dev/null 2>&1); then restore; build >/dev/null 2>&1; echo "FAIL mutant survived: $label" >&2; exit 1; fi
  echo "  caught: $label"
}
mutate "post answers not short-circuited" \
  "          List.find_mapi
            (fun i digest ->" \
  "          (fun f l -> List.find_map Fun.id (List.mapi f l))
            (fun i digest ->"
mutate "invoke consulted after a false precondition" \
  "          if not ok then false
          else
            match e.invoke with" \
  "          if false then false
          else
            match e.invoke with"
mutate "an Unknown child is eligible" \
  "                 | Settled_unknown ->
                     if !first = None then first := Some (Child_unknown (index, digest));
                     false" \
  "                 | Settled_unknown ->
                     if !first = None then first := Some (Child_unknown (index, digest));
                     true"
mutate "compelled rung ignored" \
  "| Compelled -> Refused (Compelled (List.length many))" \
  "| Compelled -> Advanced (List.hd many)"
mutate "chooser offered a singleton" \
  "| [ edge ] -> Advanced edge" \
  "| [ edge ] when false -> Advanced edge"
mutate "first denial not recorded" \
  "if (not yes) && !first = None then first := Some (Pre_denied (index, digest));" \
  ""
restore; build
echo 'PASS kernel unification: one attempt law, equal to Actor Profile v1 on every admitted machine and transcript'
