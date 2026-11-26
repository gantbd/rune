#!/bin/sh
# Prove that canonical Invoke/Engrave product names preserve the exact
# qualified Scry/finite_input_p1/Smith behavior and historical identities.

set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
invoke="$root/bin/invoke"
scry="$ocaml/_build/default/scry.exe"
p1="$ocaml/_build/default/p1/finite_input_p1.exe"
engrave="$root/bin/engrave"
smith="$root/src/rust/target/debug/smith"
law="$root/req/finite-input-design-v1.md"
wrong_law="$root/req/finite-input-code-v1.md"
ir="$root/src/ocaml/test/fixtures/finite-input-p0/expected/rune-finite-input-code-v1.semantic-ir.sexp"
valid="$root/fsm/toolchain-hardening.machine.rune"
invalid="$root/src/ocaml/test/fixtures/finite-input-p0/hostile/missing-input-cost.semantic-ir.sexp"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./scry.exe ./p1/finite_input_p1.exe ./p1/invoke.exe)
(cd "$root/src/rust" && cargo build -p smith --bin smith)
(cd "$root" && make link)

compare_input() {
  label=$1
  input=$2
  shift 2
  mode=$1
  shift
  set +e
  printf '%s\n' "$input" | "$invoke" "$mode" "$@" >"$tmp/$label.invoke.out" 2>"$tmp/$label.invoke.err"
  invoke_status=$?
  printf '%s\n' "$input" | "$p1" "$mode" "$@" >"$tmp/$label.p1.out" 2>"$tmp/$label.p1.err"
  p1_status=$?
  set -e
  test "$invoke_status" -eq "$p1_status"
  cmp "$tmp/$label.invoke.out" "$tmp/$label.p1.out"
  cmp "$tmp/$label.invoke.err" "$tmp/$label.p1.err"
}

# Invoke test and Scry receive different argv shapes but must produce exact
# bytes, diagnostics, and status for both accepted and refused sources.
for case_name in ok refused; do
  if [ "$case_name" = ok ]; then source=$valid; else source=$invalid; fi
  set +e
  "$invoke" test "$source" >"$tmp/test-$case_name.invoke.out" 2>"$tmp/test-$case_name.invoke.err"
  invoke_status=$?
  "$scry" "$source" >"$tmp/test-$case_name.scry.out" 2>"$tmp/test-$case_name.scry.err"
  scry_status=$?
  set -e
  test "$invoke_status" -eq "$scry_status"
  cmp "$tmp/test-$case_name.invoke.out" "$tmp/test-$case_name.scry.out"
  cmp "$tmp/test-$case_name.invoke.err" "$tmp/test-$case_name.scry.err"
done

# All five interpreter modes compare success and typed-refusal/hostile cases.
compare_input decode-ok '{"width":0,"bound":1,"inputBytesHex":"08010000000600000000"}' \
  decode --stage0-law "$law"
compare_input decode-refused '{"width":0,"bound":0,"inputBytesHex":"08010000000600000000"}' \
  decode --stage0-law "$law"
compare_input run-ok '{"inputBytesHex":"08010000000600000000","initialBudget":5}' \
  run-word --stage0-law "$law" --ir "$ir"
compare_input run-refused '{"inputBytesHex":"0800000000","initialBudget":5}' \
  run-word --stage0-law "$law" --ir "$ir"
compare_input step-ok '{"snapshot":{"state":"awaiting-symbol","phase":"Running","refusal":null,"cursor":0,"streamHex":[""],"outputs":[],"cost":0,"budget":5},"event":{"kind":"OnSymbol","type":"finite-input-symbol-v1","payloadHex":""}}' \
  step --stage0-law "$law" --ir "$ir"
compare_input step-refused '{"snapshot":{"state":"awaiting-symbol","phase":"Running","refusal":null,"cursor":-1,"streamHex":[""],"outputs":[],"cost":0,"budget":5},"event":{"kind":"OnSymbol","type":"finite-input-symbol-v1","payloadHex":""}}' \
  step --stage0-law "$law" --ir "$ir"
compare_input result-ok '{"bytesHex":"400b"}' decode-result-class --stage0-law "$law"
compare_input result-refused '{"bytesHex":"00"}' decode-result-class --stage0-law "$law"
compare_input phase-ok '{"bytesHex":"01"}' decode-phase --stage0-law "$law"
compare_input phase-refused '{"bytesHex":"00"}' decode-phase --stage0-law "$law"

# Transport/law refusal remains byte-identical after exec replacement.
compare_input wrong-law '{}' decode --stage0-law "$wrong_law"

# Engrave is an exact filesystem alias to the unchanged Smith executable.
test "$(readlink "$engrave")" = "../src/rust/target/debug/smith"
"$engrave" fmt "$valid" --stdout >"$tmp/engrave.out" 2>"$tmp/engrave.err"
"$smith" fmt "$valid" --stdout >"$tmp/smith.out" 2>"$tmp/smith.err"
cmp "$tmp/engrave.out" "$tmp/smith.out"
cmp "$tmp/engrave.err" "$tmp/smith.err"
git -C "$root" diff --quiet f54eb371 -- src/rust/smith

"$engrave" --help >"$tmp/engrave-help.out"
grep -q '^Usage: engrave ' "$tmp/engrave-help.out"

set +e
"$invoke" unsupported >"$tmp/unsupported.out" 2>"$tmp/unsupported.err"
status=$?
set -e
test "$status" -eq 2
test ! -s "$tmp/unsupported.out"
grep -q 'general Rune interpretation is not admitted' "$tmp/unsupported.err"

echo "PASS canonical Invoke/Engrave and Scry/Smith compatibility entrypoints"
