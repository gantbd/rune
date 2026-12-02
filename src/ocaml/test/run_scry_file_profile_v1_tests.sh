#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

"$rune" scry --help >"$tmp/help.out" 2>"$tmp/help.err"
test ! -s "$tmp/help.err"
grep -q '^usage: rune scry SOURCE.rune \[-o OUTPUT.rune.ir\]$' "$tmp/help.out"
grep -q 'regular-file input and output only' "$tmp/help.out"

cp "$root/fsm/rune-parent-lifecycle-v1.machine.rune" "$tmp/parent.rune"
"$rune" scry "$tmp/parent.rune"
test -s "$tmp/parent.rune.ir"
test "$(wc -c <"$tmp/parent.rune.ir" | tr -d ' ')" -eq 107231
parent_ir_sha=$(shasum -a 256 "$tmp/parent.rune.ir" | awk '{print $1}')
test "$parent_ir_sha" = a3d486113117b64a5cfdc4867a18bb259be4eb4fe5f2dad213c7dad721df526b

cp "$tmp/parent.rune.ir" "$tmp/before.ir"
"$rune" scry "$tmp/parent.rune"
cmp "$tmp/before.ir" "$tmp/parent.rune.ir"

"$rune" scry "$tmp/parent.rune" -o "$tmp/explicit.rune.ir"
cmp "$tmp/parent.rune.ir" "$tmp/explicit.rune.ir"

printf 'conflict' >"$tmp/conflict.rune.ir"
set +e
"$rune" scry "$tmp/parent.rune" -o "$tmp/conflict.rune.ir" \
  >"$tmp/conflict.out" 2>"$tmp/conflict.err"
conflict_rc=$?
set -e
test "$conflict_rc" -eq 2
test ! -s "$tmp/conflict.out"
test "$(cat "$tmp/conflict.rune.ir")" = conflict

for invocation in stdin stdout; do
  set +e
  if test "$invocation" = stdin; then
    "$rune" scry - >"$tmp/$invocation.out" 2>"$tmp/$invocation.err"
  else
    "$rune" scry "$tmp/parent.rune" -o - \
      >"$tmp/$invocation.out" 2>"$tmp/$invocation.err"
  fi
  rc=$?
  set -e
  test "$rc" -eq 2
  test ! -s "$tmp/$invocation.out"
done

ln -s parent.rune "$tmp/link.rune"
mkdir "$tmp/directory.rune"
mkfifo "$tmp/fifo.rune"
for input in "$tmp/link.rune" "$tmp/directory.rune" "$tmp/fifo.rune"; do
  set +e
  "$rune" scry "$input" >"$tmp/nonregular.out" 2>"$tmp/nonregular.err"
  rc=$?
  set -e
  test "$rc" -eq 2
  test ! -s "$tmp/nonregular.out"
  test ! -e "$input.ir"
done

printf '(config overbound (value ok))' >"$tmp/over.rune"
over_prefix=$(wc -c <"$tmp/over.rune" | tr -d ' ')
head -c $((8388609 - over_prefix)) /dev/zero | \
  tr '\000' ' ' >>"$tmp/over.rune"
set +e
"$rune" scry "$tmp/over.rune" >"$tmp/over.out" 2>"$tmp/over.err"
over_rc=$?
set -e
test "$over_rc" -eq 2
test ! -s "$tmp/over.out"
test ! -e "$tmp/over.rune.ir"

: >"$tmp/deep.rune"
depth=0
while test "$depth" -lt 33; do printf '(' >>"$tmp/deep.rune"; depth=$((depth + 1)); done
printf x >>"$tmp/deep.rune"
while test "$depth" -gt 0; do printf ')' >>"$tmp/deep.rune"; depth=$((depth - 1)); done
set +e
"$rune" scry "$tmp/deep.rune" >"$tmp/deep.out" 2>"$tmp/deep.err"
deep_rc=$?
set -e
test "$deep_rc" -eq 2
test ! -s "$tmp/deep.out"
test ! -e "$tmp/deep.rune.ir"

identifier=$(printf '%0129d' 0 | tr 0 a)
cat >"$tmp/identifier.rune" <<EOF
(domain $identifier
(version 1)
(module ValidModule)
(types)
(ports)
(functions)
(codecs))
EOF
set +e
"$rune" scry "$tmp/identifier.rune" \
  >"$tmp/identifier.out" 2>"$tmp/identifier.err"
identifier_rc=$?
set -e
test "$identifier_rc" -eq 2
test ! -s "$tmp/identifier.out"
test ! -e "$tmp/identifier.rune.ir"

transport=$(printf '%*s' 8195 '' | tr ' ' a)
cat >"$tmp/transport.rune" <<EOF
(config transport-bound (value $transport))
EOF
set +e
"$rune" scry "$tmp/transport.rune" \
  >"$tmp/transport.out" 2>"$tmp/transport.err"
transport_rc=$?
set -e
test "$transport_rc" -eq 2
test ! -s "$tmp/transport.out"
test ! -e "$tmp/transport.rune.ir"

generic=$(printf '%*s' 8194 '' | tr ' ' a)
cat >"$tmp/generic.rune" <<EOF
(config generic-bound (value $generic))
EOF
set +e
"$rune" scry "$tmp/generic.rune" \
  >"$tmp/generic.out" 2>"$tmp/generic.err"
generic_rc=$?
set -e
test "$generic_rc" -eq 2
test ! -s "$tmp/generic.out"
test ! -e "$tmp/generic.rune.ir"

expect_taxonomy_success() {
  label=$1
  body=$2
  printf '(config taxonomy (%s))\n' "$body" >"$tmp/$label.rune"
  "$rune" scry "$tmp/$label.rune"
  test -s "$tmp/$label.rune.ir"
}

expect_taxonomy_refusal() {
  label=$1
  body=$2
  printf '(config taxonomy (%s))\n' "$body" >"$tmp/$label.rune"
  set +e
  "$rune" scry "$tmp/$label.rune" >"$tmp/$label.out" 2>"$tmp/$label.err"
  rc=$?
  set -e
  test "$rc" -eq 2
  test ! -s "$tmp/$label.out"
  test ! -e "$tmp/$label.rune.ir"
}

digest64=$(printf '%064d' 0)
digest63=$(printf '%063d' 0)
digest65=$(printf '%065d' 0)
expect_taxonomy_success digest64 "source-sha256 $digest64"
expect_taxonomy_refusal digest63 "source-sha256 $digest63"
expect_taxonomy_refusal digest65 "source-sha256 $digest65"
expect_taxonomy_refusal digest_upper "source-sha256 A${digest63}"
expect_taxonomy_refusal digest_nonhex "source-sha256 g${digest63}"

expect_taxonomy_success decimal_zero 'version 0'
expect_taxonomy_success decimal_max 'version 18446744073709551615'
expect_taxonomy_refusal decimal_overflow 'version 18446744073709551616'
expect_taxonomy_refusal decimal_sign 'version +1'
expect_taxonomy_refusal decimal_leading_zero 'version 01'

# The exact field role, not value spelling, selects the validator.
expect_taxonomy_success spelling_collision "source-sha25 A${digest63}"
expect_taxonomy_refusal wrong_field "untyped-digest $(printf '%0129d' 0 | tr 0 a)"

quoted128=$(printf '%0128d' 0 | tr 0 q)
quoted8193=$(printf '%08193d' 0 | tr 0 q)
quoted_cap=$(printf '%0524288d' 0 | tr 0 q)
quoted_over=$(printf '%0524289d' 0 | tr 0 q)
expect_taxonomy_success quoted128 "scope \"$quoted128\""
expect_taxonomy_success quoted8193 "scope \"$quoted8193\""
expect_taxonomy_success quoted_cap "scope \"$quoted_cap\""
expect_taxonomy_refusal quoted_over "scope \"$quoted_over\""

echo "PASS bounded regular-file Scry custody, closed taxonomy, reuse, conflict, and refusals"
