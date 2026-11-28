#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
product="$root/src/ocaml/frontdoor/composition_core.ml"
codec="$root/src/ocaml/frontdoor/native_literal_core.ml"
product_sha=$(shasum -a 256 "$product" | awk '{print $1}')
codec_sha=$(shasum -a 256 "$codec" | awk '{print $1}')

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
  RUNE_ROOT="$case_root" sh \
    "$case_root/src/ocaml/test/run_bcm4_literal_native_v1_tests.sh" \
    >"$tmp/$label.out" 2>"$tmp/$label.err"
  mutant_status=$?
  set -e
  if [ "$mutant_status" -eq 0 ]; then
    echo "SURVIVED LiteralStatic native mutant: $label" >&2
    exit 1
  fi
  test "$(shasum -a 256 "$product" | awk '{print $1}')" = "$product_sha"
  test "$(shasum -a 256 "$codec" | awk '{print $1}')" = "$codec_sha"
  printf 'KILLED %s\n' "$label"
}

run_mutant second-k-call src/ocaml/frontdoor/composition_core.ml \
  's/let evaluation =\n    evaluate_typed_ir ~object_sha ~entry typed_ir ~binding:None/let _ = evaluate_typed_ir ~object_sha ~entry typed_ir ~binding:None in\n  let evaluation =\n    evaluate_typed_ir ~object_sha ~entry typed_ir ~binding:None/'
run_mutant plan-observation-substitution src/ocaml/frontdoor/native_literal_core.ml \
  's/Buffer\.add_string payload observation;/Buffer.add_string payload (String.make (String.length observation) '\''\\000'\'');/'
run_mutant embedded-observation-substitution src/ocaml/frontdoor/native_literal_core.ml \
  's/set_string image 944 observation;/set_string image 944 (String.make s '\''\\000'\'');/'
run_mutant arm64-word-drift src/ocaml/frontdoor/native_literal_core.ml \
  's/0x7100041fl/0x7100081fl/'
run_mutant target-layout-drift src/ocaml/frontdoor/native_literal_core.ml \
  's/~fileoff:0x8000L ~filesize:257L/~fileoff:0x8000L ~filesize:258L/'
run_mutant runtime-dependency-drift src/ocaml/frontdoor/native_literal_core.ml \
  's#/usr/lib/libSystem\.B\.dylib#/usr/lib/libSystem.C.dylib#'
run_mutant receipt-authority-drift src/ocaml/frontdoor/native_literal_core.ml \
  's/3b61bce27dff7e90c00ae580562ea848cec720cc0b2993846cb01415ddc32773/0b61bce27dff7e90c00ae580562ea848cec720cc0b2993846cb01415ddc32773/'
run_mutant fake-observation-equality src/ocaml/frontdoor/native_literal_core.ml \
  's/else if stdout <> expected_observation then/else if false then/'
run_mutant bypass-receipt-seal src/ocaml/frontdoor/native_literal_core.ml \
  's/Sealed \(seal_artifact_execution_receipt receipt\)/Sealed receipt/'
run_mutant one-buffer-peak src/ocaml/frontdoor/native_literal_core.ml \
  's/maximum_image \+ e \+ c \+ 4_096/maximum_image + e + 4_096/g'
run_mutant omit-stderr-work src/ocaml/frontdoor/native_literal_core.ml \
  's/maximum_image \+ e \+ c \+ d \+ 5/maximum_image + e + c + 5/g'
run_mutant fstat-only-output-bound src/ocaml/frontdoor/native_literal_core.ml \
  's/Capture_bound \(Bytes\.unsafe_to_string prefix, maximum \+ 1\)/Capture_bound ("", maximum + 1)/'
run_mutant publish-unsealed-receipt src/ocaml/frontdoor/native_literal_core.ml \
  's/with _ -> EvidenceUnavailable/with _ -> Sealed custody/'
run_mutant custody-mode-preparation-omitted src/ocaml/custody/custody_stubs.c \
  's/fchmod\(fd, 0700\) != 0/0 != 0/'
run_mutant custody-mode-preparation-fails src/ocaml/custody/custody_stubs.c \
  's/fchmod\(fd, 0700\) != 0/-1 != 0/'
run_mutant custody-reuse-mode-bypass src/ocaml/custody/custody_stubs.c \
  's/maximum, 1, &compared/maximum, 0, \&compared/g'

test "$(shasum -a 256 "$product" | awk '{print $1}')" = "$product_sha"
test "$(shasum -a 256 "$codec" | awk '{print $1}')" = "$codec_sha"
sh "$root/src/ocaml/test/run_bcm4_literal_native_v1_tests.sh" >/dev/null
echo 'PASS LiteralStatic native high-value mutants killed and exact sources restored'
