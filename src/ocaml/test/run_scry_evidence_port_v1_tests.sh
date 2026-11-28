#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
scry="$root/src/ocaml/_build/default/scry.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$root/src/ocaml" && opam exec -- dune build ./scry.exe)

invoke_private() {
  label=$1
  source=$2
  destination=$3
  form=${4:-default}
  frame="$tmp/$label.invocation"
  if test "$form" = default; then
    public_argv_bytes=$(printf %s "$source" | wc -c | tr -d ' ')
    {
      printf RUNESPI1
      printf 0001010100010000 | xxd -r -p
      printf '%04x' "$public_argv_bytes" | xxd -r -p
      printf %s "$source"
    } >"$frame"
  else
    source_length=$(printf %s "$source" | wc -c | tr -d ' ')
    destination_length=$(printf %s "$destination" | wc -c | tr -d ' ')
    public_argv_bytes=$((source_length + 2 + destination_length))
    {
      printf RUNESPI1
      printf 0001010200030000 | xxd -r -p
      printf '%04x' "$source_length" | xxd -r -p
      printf %s "$source"
      printf 0002 | xxd -r -p
      printf %s -o
      printf '%04x' "$destination_length" | xxd -r -p
      printf %s "$destination"
    } >"$frame"
  fi
  invocation_sha=$(shasum -a 256 "$frame" | cut -d' ' -f1)
  evidence="$tmp/$label.evidence"
  : >"$evidence"
  exec 9<>"$evidence"
  rm "$evidence"
  set +e
  "$scry" --kernel-v2 --evidence-fd 9 \
    --public-argv-bytes "$public_argv_bytes" \
    --public-invocation-sha256 "$invocation_sha" --form "$form" --source "$source" \
    --destination "$destination" >"$tmp/$label.out" 2>"$tmp/$label.err"
  status=$?
  set -e
  dd bs=284 count=1 <&9 >"$tmp/$label.receipt" 2>/dev/null
  exec 9>&-
  test "$(wc -c <"$tmp/$label.receipt" | tr -d ' ')" -eq 284
  test "$(dd if="$tmp/$label.receipt" bs=1 count=8 2>/dev/null)" = RUNESR03
  test ! -s "$tmp/$label.out"
  printf '%s' "$status"
}

printf '(config evidence (value ok))\n' >"$tmp/success.rune"
test "$(invoke_private success "$tmp/success.rune" "$tmp/success.rune.ir")" -eq 0
test -s "$tmp/success.rune.ir"
test ! -s "$tmp/success.err"
test "$(dd if="$tmp/success.receipt" bs=1 skip=8 count=10 2>/dev/null | xxd -p)" = 00030000000000000801
test "$(dd if="$tmp/success.receipt" bs=1 skip=84 count=32 2>/dev/null | xxd -p -c 32)" = \
  "$(shasum -a 256 "$tmp/success.rune" | cut -d' ' -f1)"
test "$(dd if="$tmp/success.receipt" bs=1 skip=116 count=32 2>/dev/null | xxd -p -c 32)" = \
  "$(shasum -a 256 "$tmp/success.rune.ir" | cut -d' ' -f1)"

# The same SOURCE and derived DEST through explicit -o is a distinct public
# invocation authority.  Only A/work changes; semantic evidence stays equal.
test "$(invoke_private explicit "$tmp/success.rune" "$tmp/success.rune.ir" explicit-output)" -eq 0
test "$(shasum -a 256 "$tmp/success.invocation" | cut -d' ' -f1)" != \
  "$(shasum -a 256 "$tmp/explicit.invocation" | cut -d' ' -f1)"
default_work_hex=$(dd if="$tmp/success.receipt" bs=1 skip=36 count=8 2>/dev/null | xxd -p)
explicit_work_hex=$(dd if="$tmp/explicit.receipt" bs=1 skip=36 count=8 2>/dev/null | xxd -p)
default_work=$(printf '%d' "0x$default_work_hex")
explicit_work=$(printf '%d' "0x$explicit_work_hex")
destination_length=$(printf %s "$tmp/success.rune.ir" | wc -c | tr -d ' ')
test "$((explicit_work - default_work))" -eq "$((2 + destination_length))"
dd if="$tmp/success.receipt" bs=1 count=36 2>/dev/null >"$tmp/default-prefix"
dd if="$tmp/explicit.receipt" bs=1 count=36 2>/dev/null >"$tmp/explicit-prefix"
cmp "$tmp/default-prefix" "$tmp/explicit-prefix"
dd if="$tmp/success.receipt" bs=1 skip=44 2>/dev/null >"$tmp/default-suffix"
dd if="$tmp/explicit.receipt" bs=1 skip=44 2>/dev/null >"$tmp/explicit-suffix"
cmp "$tmp/default-suffix" "$tmp/explicit-suffix"

printf '(config' >"$tmp/parse.rune"
test "$(invoke_private parse "$tmp/parse.rune" "$tmp/parse.rune.ir")" -eq 2
test ! -e "$tmp/parse.rune.ir"
grep -q '^rune scry refused: ordinal=8;detail=1;phase=4$' "$tmp/parse.err"
test "$(dd if="$tmp/parse.receipt" bs=1 skip=10 count=8 2>/dev/null | xxd -p)" = \
  0001000800010401

printf conflict >"$tmp/conflict.rune.ir"
test "$(invoke_private conflict "$tmp/success.rune" "$tmp/conflict.rune.ir" explicit-output)" -eq 2
test "$(cat "$tmp/conflict.rune.ir")" = conflict
grep -q '^rune scry refused: ordinal=17;detail=1;phase=8$' "$tmp/conflict.err"

set +e
"$scry" --kernel-v2 --evidence-fd 99 --public-argv-bytes 1 \
  --public-invocation-sha256 0000000000000000000000000000000000000000000000000000000000000000 \
  --form default --source "$tmp/success.rune" \
  --destination "$tmp/missing.rune.ir" >"$tmp/missing.out" 2>"$tmp/missing.err"
missing_status=$?
set -e
test "$missing_status" -eq 70
test ! -e "$tmp/missing.rune.ir"
test ! -s "$tmp/missing.out"
test ! -s "$tmp/missing.err"

# A linked regular file, a read-only descriptor, and malformed private grammar
# are infrastructure failures and never become semantic refusals.
: >"$tmp/linked.evidence"
exec 8<>"$tmp/linked.evidence"
set +e
"$scry" --kernel-v2 --evidence-fd 8 --public-argv-bytes 1 \
  --public-invocation-sha256 0000000000000000000000000000000000000000000000000000000000000000 \
  --form default --source "$tmp/success.rune" \
  --destination "$tmp/linked.rune.ir" >"$tmp/linked.out" 2>"$tmp/linked.err"
linked_status=$?
set -e
exec 8>&-
test "$linked_status" -eq 70
test ! -e "$tmp/linked.rune.ir"
test ! -s "$tmp/linked.out"
test ! -s "$tmp/linked.err"

exec 7<"$tmp/linked.evidence"
set +e
"$scry" --kernel-v2 --evidence-fd 7 --public-argv-bytes 1 \
  --public-invocation-sha256 0000000000000000000000000000000000000000000000000000000000000000 \
  --form default --source "$tmp/success.rune" \
  --destination "$tmp/readonly.rune.ir" >"$tmp/readonly.out" 2>"$tmp/readonly.err"
readonly_status=$?
set -e
exec 7<&-
test "$readonly_status" -eq 70
test ! -e "$tmp/readonly.rune.ir"

set +e
"$scry" --kernel-v2 --evidence-fd 9 --evidence-fd 9 \
  --source "$tmp/success.rune" --destination "$tmp/duplicate.rune.ir" \
  >"$tmp/duplicate.out" 2>"$tmp/duplicate.err"
duplicate_status=$?
set -e
test "$duplicate_status" -eq 70
test ! -e "$tmp/duplicate.rune.ir"
test ! -s "$tmp/duplicate.out"
test ! -s "$tmp/duplicate.err"

expect_control_hold() {
  label=$1
  argv_bytes=$2
  invocation=$3
  form=$4
  destination=$5
  evidence="$tmp/$label.control"
  : >"$evidence"
  exec 6<>"$evidence"
  rm "$evidence"
  set +e
  "$scry" --kernel-v2 --evidence-fd 6 --public-argv-bytes "$argv_bytes" \
    --public-invocation-sha256 "$invocation" --form "$form" \
    --source "$tmp/success.rune" --destination "$destination" \
    >"$tmp/$label.out" 2>"$tmp/$label.err"
  hold_status=$?
  set -e
  evidence_size=$(dd bs=1 <&6 2>/dev/null | wc -c | tr -d ' ')
  exec 6>&-
  test "$hold_status" -eq 70
  test "$evidence_size" -eq 0
  test ! -s "$tmp/$label.out"
  test ! -s "$tmp/$label.err"
}

default_a=$(printf %s "$tmp/success.rune" | wc -c | tr -d ' ')
default_sha=$(shasum -a 256 "$tmp/success.invocation" | cut -d' ' -f1)
expect_control_hold wrong-a "$((default_a + 1))" "$default_sha" default "$tmp/success.rune.ir"
expect_control_hold wrong-digest "$default_a" \
  0000000000000000000000000000000000000000000000000000000000000000 \
  default "$tmp/success.rune.ir"
expect_control_hold wrong-form "$default_a" "$default_sha" explicit-output "$tmp/success.rune.ir"

echo "PASS Scry private evidence port success refusal conflict and missing-fd boundaries"
