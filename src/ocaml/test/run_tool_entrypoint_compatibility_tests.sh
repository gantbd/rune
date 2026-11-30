#!/bin/sh
# Prove that the canonical Rune front door preserves exact qualified
# Scry/finite_input_p1 behavior and historical direct entrypoints. Smith stays
# directly callable and is not a canonical lifecycle route.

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
cp "$invalid" "$tmp/invalid.rune"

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

# `rune scry` is file-to-file: on acceptance it writes canonical .rune.ir whose
# bytes equal direct Scry's stdout and emits nothing; on refusal it exits 2 with
# a typed refusal and writes no file, while direct Scry exits nonzero.
cp "$valid" "$tmp/accepted.rune"
"$rune" scry "$tmp/accepted.rune" -o "$tmp/accepted.rune.ir" \
  >"$tmp/scry-ok.rune.out" 2>"$tmp/scry-ok.rune.err"
"$scry" "$tmp/accepted.rune" >"$tmp/test-ok.scry.out" 2>"$tmp/test-ok.scry.err"
cmp "$tmp/accepted.rune.ir" "$tmp/test-ok.scry.out"
test ! -s "$tmp/scry-ok.rune.out"
test ! -s "$tmp/scry-ok.rune.err"
test ! -s "$tmp/test-ok.scry.err"

set +e
"$rune" scry "$tmp/invalid.rune" -o "$tmp/invalid.rune.ir" \
  >"$tmp/scry-refused.rune.out" 2>"$tmp/scry-refused.rune.err"
rune_refused_status=$?
"$scry" "$tmp/invalid.rune" >"$tmp/test-refused.scry.out" 2>"$tmp/test-refused.scry.err"
scry_refused_status=$?
set -e
test "$rune_refused_status" -eq 2
test "$scry_refused_status" -ne 0
test ! -e "$tmp/invalid.rune.ir"
test ! -s "$tmp/scry-refused.rune.out"
grep -q '^rune scry refused:' "$tmp/scry-refused.rune.err"

# The front door documents canonical suffix forms; direct invoke documents its
# compatibility modes. Help is intentionally not byte-identical.
"$rune" invoke --help >"$tmp/invoke-help.rune.out" 2>"$tmp/invoke-help.rune.err"
grep -q 'rune invoke INPUT.rune.obj' "$tmp/invoke-help.rune.out"
test ! -s "$tmp/invoke-help.rune.err"
"$invoke" --help >"$tmp/invoke-help.direct.out" 2>"$tmp/invoke-help.direct.err"
grep -q 'invoke actor SOURCE' "$tmp/invoke-help.direct.out"
# Malformed canonical invocations refuse with the front door's typed RUNEIV02
# record; direct invoke refuses with text. Both fail closed with status 2.
for case in missing unsupported; do
  set +e
  if [ "$case" = missing ]; then
    "$rune" invoke >"$tmp/invoke-$case.rune.out" 2>"$tmp/invoke-$case.rune.err"
  else
    "$rune" invoke unsupported >"$tmp/invoke-$case.rune.out" 2>"$tmp/invoke-$case.rune.err"
  fi
  rune_status=$?
  set -e
  test "$rune_status" -eq 2
  test ! -s "$tmp/invoke-$case.rune.out"
  test "$(dd if="$tmp/invoke-$case.rune.err" bs=1 count=8 2>/dev/null)" = RUNEIV02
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

# The direct Engrave compatibility entrypoint remains an exact filesystem alias
# to the unchanged Smith executable; canonical Rune Engrave no longer aliases it.
test "$(readlink "$engrave")" = "../src/rust/target/debug/smith"
set +e
"$smith" fmt "$smith_fmt_input" --stdout >"$tmp/smith.out" 2>"$tmp/smith.err"
smith_status=$?
"$engrave" fmt "$smith_fmt_input" --stdout >"$tmp/engrave.out" 2>"$tmp/engrave.err"
engrave_status=$?
set -e
test "$smith_status" -eq 0
cmp "$tmp/smith.out" "$smith_fmt_stdout"
cmp "$tmp/smith.err" "$smith_fmt_stderr"
test "$engrave_status" -eq "$smith_status"
cmp "$tmp/engrave.out" "$tmp/smith.out"
cmp "$tmp/engrave.err" "$tmp/smith.err"

"$rune" --help >"$tmp/rune-help.out"
grep -q '^  rune scry SOURCE \[-o OUTPUT\]$' "$tmp/rune-help.out"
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

echo "PASS canonical Rune scry/invoke routing and direct compatibility entrypoints"
