#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd -P)
scry="$root/bin/scry"
fixture="$root/src/ocaml/test/fixtures/scry-stdin/one.machine.rune"
scratch=$(mktemp -d /private/tmp/rune-scry-stdin.XXXXXX)
trap 'rm -rf "$scratch"' EXIT HUP INT TERM

"$scry" "$fixture" >"$scratch/file.ir"
cat "$fixture" | "$scry" - >"$scratch/stdin.ir"
cmp "$scratch/file.ir" "$scratch/stdin.ir"

set +e
printf '%s' '(machine incomplete' | "$scry" - >"$scratch/invalid.out" 2>"$scratch/invalid.err"
status=$?
set -e
test "$status" -ne 0
test ! -s "$scratch/invalid.out"
grep -q 'parse failed in -' "$scratch/invalid.err"
if grep -q 'Illegal seek' "$scratch/invalid.err"; then
  echo 'FAIL: stdin validation still assumes a seekable input' >&2
  exit 1
fi

echo 'PASS: regular-file and non-seekable stdin Scry validation are byte-identical; malformed stdin refuses'
