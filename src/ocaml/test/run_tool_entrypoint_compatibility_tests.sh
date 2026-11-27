#!/bin/sh
# Prove that the canonical Rune front door preserves exact qualified
# Scry/finite_input_p1/Smith behavior and historical direct entrypoints.

set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$root/bin/rune"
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
smith_fmt_input="$root/src/ocaml/test/fixtures/tool-entrypoint/smith-fmt-v1.input.rune"
smith_fmt_stdout="$root/src/ocaml/test/fixtures/tool-entrypoint/smith-fmt-v1.stdout"
smith_fmt_stderr="$root/src/ocaml/test/fixtures/tool-entrypoint/smith-fmt-v1.stderr"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe ./p1/finite_input_p1.exe ./p1/invoke.exe)
(cd "$root/src/rust" && cargo build -p smith --bin smith)
(cd "$root" && make link)

compare_input() {
  label=$1
  input=$2
  shift 2
  mode=$1
  shift
  set +e
  printf '%s\n' "$input" | "$rune" invoke "$mode" "$@" >"$tmp/$label.rune.out" 2>"$tmp/$label.rune.err"
  rune_status=$?
  printf '%s\n' "$input" | "$p1" "$mode" "$@" >"$tmp/$label.p1.out" 2>"$tmp/$label.p1.err"
  p1_status=$?
  printf '%s\n' "$input" | "$invoke" "$mode" "$@" >"$tmp/$label.invoke.out" 2>"$tmp/$label.invoke.err"
  invoke_status=$?
  set -e
  test "$rune_status" -eq "$p1_status"
  test "$invoke_status" -eq "$p1_status"
  cmp "$tmp/$label.rune.out" "$tmp/$label.p1.out"
  cmp "$tmp/$label.rune.err" "$tmp/$label.p1.err"
  cmp "$tmp/$label.invoke.out" "$tmp/$label.p1.out"
  cmp "$tmp/$label.invoke.err" "$tmp/$label.p1.err"
}

compare_route() {
  label=$1
  subcommand=$2
  direct=$3
  shift 3
  set +e
  "$rune" "$subcommand" "$@" >"$tmp/$label.rune.out" 2>"$tmp/$label.rune.err"
  rune_status=$?
  "$direct" "$@" >"$tmp/$label.direct.out" 2>"$tmp/$label.direct.err"
  direct_status=$?
  set -e
  test "$rune_status" -eq "$direct_status"
  cmp "$tmp/$label.rune.out" "$tmp/$label.direct.out"
  cmp "$tmp/$label.rune.err" "$tmp/$label.direct.err"
}

# Rune Scry and direct Scry receive different argv shapes but must produce exact
# bytes, diagnostics, and status for both accepted and refused sources.
for case_name in ok refused; do
  if [ "$case_name" = ok ]; then source=$valid; else source=$invalid; fi
  set +e
  "$rune" scry "$source" >"$tmp/scry-$case_name.rune.out" 2>"$tmp/scry-$case_name.rune.err"
  rune_status=$?
  "$scry" "$source" >"$tmp/test-$case_name.scry.out" 2>"$tmp/test-$case_name.scry.err"
  scry_status=$?
  set -e
  test "$rune_status" -eq "$scry_status"
  cmp "$tmp/scry-$case_name.rune.out" "$tmp/test-$case_name.scry.out"
  cmp "$tmp/scry-$case_name.rune.err" "$tmp/test-$case_name.scry.err"
done

compare_route scry-missing scry "$scry"
compare_route invoke-help invoke "$invoke" --help
compare_route invoke-missing invoke "$invoke"
compare_route invoke-unsupported invoke "$invoke" unsupported
compare_route engrave-help engrave "$engrave" --help
compare_route engrave-missing engrave "$engrave"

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
set +e
"$smith" fmt "$smith_fmt_input" --stdout >"$tmp/smith.out" 2>"$tmp/smith.err"
smith_status=$?
"$rune" engrave fmt "$smith_fmt_input" --stdout >"$tmp/rune-engrave.out" 2>"$tmp/rune-engrave.err"
rune_engrave_status=$?
"$engrave" fmt "$smith_fmt_input" --stdout >"$tmp/engrave.out" 2>"$tmp/engrave.err"
engrave_status=$?
set -e
test "$smith_status" -eq 0
cmp "$tmp/smith.out" "$smith_fmt_stdout"
cmp "$tmp/smith.err" "$smith_fmt_stderr"
test "$rune_engrave_status" -eq "$smith_status"
test "$engrave_status" -eq "$smith_status"
cmp "$tmp/rune-engrave.out" "$tmp/smith.out"
cmp "$tmp/rune-engrave.err" "$tmp/smith.err"
cmp "$tmp/engrave.out" "$tmp/smith.out"
cmp "$tmp/engrave.err" "$tmp/smith.err"

"$rune" --help >"$tmp/rune-help.out"
grep -q '^  rune scry RUNE$' "$tmp/rune-help.out"
grep -q '^  rune invoke ' "$tmp/rune-help.out"
grep -q '^  rune engrave ' "$tmp/rune-help.out"

set +e
"$rune" >"$tmp/rune-bare.out" 2>"$tmp/rune-bare.err"
bare_status=$?
"$rune" --help >"$tmp/rune-explicit-help.out" 2>"$tmp/rune-explicit-help.err"
help_status=$?
set -e
test "$bare_status" -eq 0
test "$help_status" -eq 0
cmp "$tmp/rune-bare.out" "$tmp/rune-explicit-help.out"
cmp "$tmp/rune-bare.err" "$tmp/rune-explicit-help.err"

set +e
"$rune" unsupported >"$tmp/unsupported.out" 2>"$tmp/unsupported.err"
status=$?
set -e
test "$status" -eq 2
test ! -s "$tmp/unsupported.out"
grep -q 'unsupported subcommand' "$tmp/unsupported.err"

set +e
"$invoke" test "$valid" >"$tmp/invoke-test.out" 2>"$tmp/invoke-test.err"
status=$?
set -e
test "$status" -eq 2
test ! -s "$tmp/invoke-test.out"
grep -q 'unsupported mode "test"' "$tmp/invoke-test.err"

echo "PASS canonical Rune scry/invoke/engrave routing and direct compatibility entrypoints"
