#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

run_mutant() {
  label=$1 relative=$2 expression=$3
  case_root="$tmp/$label"
  mkdir "$case_root"
  git -C "$root" archive HEAD | tar -x -C "$case_root"
  candidate="$case_root/$relative"
  before=$(shasum -a 256 "$candidate" | awk '{print $1}')
  perl -0pi -e "$expression" "$candidate"
  after=$(shasum -a 256 "$candidate" | awk '{print $1}')
  test "$before" != "$after"
  set +e
  (
    cd "$case_root/src/ocaml"
    opam exec -- dune exec test/bounded_transducer_v2_test.exe >/dev/null 2>&1 &&
      sh test/run_bcm4_literal_native_v1_tests.sh >/dev/null 2>&1
  )
  status=$?
  set -e
  if test "$status" -eq 0; then
    echo "SURVIVED bounded transducer mutant: $label" >&2
    exit 1
  fi
  printf 'KILLED %s\n' "$label"
}

run_mutant raw-capability-bypass src/ocaml/frontdoor/composition_core.ml \
  's/Program_resource_constructor\.instantiate program_resource ~plan ~object_sha\n        ~observation:evaluation\.observation ~entry/Obj.magic program_resource/'
run_mutant tuple-hole-substitution src/ocaml/frontdoor/program_resource_constructor.ml \
  's/\(222 \+ offset\)/offset/'
run_mutant bypass-family-admission src/ocaml/frontdoor/bounded_transducer_executor.ml \
  's/validate_total_admission view;/() ;/'
run_mutant refusal-map-drift src/ocaml/frontdoor/bounded_transducer_executor.ml \
  's/\|5 when within 5 detail->Some\(2,detail\+8\)/|5 when within 5 detail->Some(2,detail+7)/'
run_mutant execution-counter-drift src/ocaml/frontdoor/bounded_transducer_executor.ml \
  's/98657\+line\.input_length/98656+line.input_length/'
run_mutant evidence-digest-omitted src/ocaml/frontdoor/bounded_transducer_executor.ml \
  's/Bytes\.blit state sha_digest substrate 192 32/Bytes.fill substrate 192 32 '\''\\000'\''/'
run_mutant hosted-emitter-fallback src/ocaml/frontdoor/dune \
  's/bounded_transducer_executor native_literal_core/bounded_transducer_executor native_transducer_object native_literal_core/'

echo 'PASS bounded transducer opaque-capability mutants killed'
