#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
production="$root/src/ocaml/frontdoor/composition_core.ml"
baseline=$(shasum -a 256 "$production" | awk '{print $1}')

run_file_mutant() {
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
  RUNE_ROOT="$case_root" sh "$case_root/src/ocaml/test/run_bcm4_object_invoke_v1_tests.sh" \
    >"$tmp/$label.out" 2>"$tmp/$label.err"
  mutant_status=$?
  set -e
  if [ "$mutant_status" -eq 0 ]; then
    echo "SURVIVED ObjectInvoke mutant: $label" >&2
    exit 1
  fi
  test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
  printf 'KILLED %s\n' "$label"
}

run_mutant() {
  run_file_mutant "$1" src/ocaml/frontdoor/composition_core.ml "$2"
}

run_mutant bypass-object-inspector \
  's/| Error ordinal -> refuse ~object_sha 8 ordinal/| Error _ -> ("literal_one", "")/'
run_mutant bypass-rq4-derivation \
  's/let rq4 = Byte_chunk_materialize_v4\.encode_request typed_ir in/let rq4 = ir4 in/'
run_mutant duplicate-k-call \
  's/let result = Byte_chunk_materialize_v4\.invoke ~request:rq4 ~binding in/let _ = Byte_chunk_materialize_v4.invoke ~request:rq4 ~binding in let result = Byte_chunk_materialize_v4.invoke ~request:rq4 ~binding in/'
run_mutant admit-surplus-literal-binding \
  's/\(Byte_chunk_materialize_v4\.Literal _\), Some _/\(Byte_chunk_materialize_v4.Literal _\), None/'
run_mutant bypass-private-receipt-seal \
  's/^  seal_private_receipt receipt$/  receipt/m'
run_file_mutant duplicate-ir4-decode src/ocaml/frontdoor/weave_core.ml \
  's/\| Ok typed_ir -> Ok \(decoded_entry, payload, typed_ir\)/| Ok typed_ir -> ignore (Byte_chunk_materialize_v4.decode_ir4 payload); Ok (decoded_entry, payload, typed_ir)/'
run_file_mutant legacy-catch-all src/ocaml/frontdoor/rune.ml \
  's/\| _ ->\n          exit\n            \(Composition_core\.run_invoke\n               ~scry_path:\(Filename\.concat build_root "scry\.exe"\) arguments\)/| _ -> exec (Filename.concat build_root "p1\/invoke.exe") "invoke" arguments/'

test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
sh "$root/src/ocaml/test/run_bcm4_object_invoke_v1_tests.sh" >/dev/null
test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
echo 'PASS ObjectInvoke high-value mutants killed and exact source restored'
