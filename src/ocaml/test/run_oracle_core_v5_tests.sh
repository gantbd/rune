#!/bin/sh
# Qualify the minimal host bootstrap against the exact Rune Oracle v5 authority.

set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
scry="$ocaml/_build/default/scry.exe"
authority="$root/fsm/rune-oracle-core-v5.grounding.rune"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

authority_sha=11fcb3c0a80748e542b2a41430dda26caf802be7b35f293914b9dd8a42977ea9
tool_authority=b3a6d5b63a762f545a5b70731b14f26b0b8df7ec
scry_source_sha=cb4b508bc474fa28f508b0682723fee62be28a0e1a1a14a643515d0408dede19

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

"$rune" oracle --format rune >"$tmp/rune.out" 2>"$tmp/rune.err"
"$rune" oracle --format rune >"$tmp/rune-repeat.out" 2>"$tmp/rune-repeat.err"
cmp "$tmp/rune.out" "$authority"
cmp "$tmp/rune.out" "$tmp/rune-repeat.out"
cmp "$tmp/rune.err" "$tmp/rune-repeat.err"
test "$(shasum -a 256 "$tmp/rune.out" | awk '{print $1}')" = "$authority_sha"

rune_length=$(wc -c <"$tmp/rune.out" | tr -d ' ')
rune_work=$((15 + rune_length + rune_length + 16))
rune_memory=$((15 + rune_length + rune_length + 4096))
printf 'rune-oracle-receipt-v5|5|%s|%s|%s|17|rune|%s|%s|%s|success\n' \
  "$authority_sha" "$tool_authority" "$scry_source_sha" \
  "$rune_length" "$rune_work" "$rune_memory" >"$tmp/rune.expected.err"
cmp "$tmp/rune.err" "$tmp/rune.expected.err"

"$rune" oracle >"$tmp/human.out" 2>"$tmp/human.err"
"$rune" oracle core >"$tmp/human-core.out" 2>"$tmp/human-core.err"
cmp "$tmp/human.out" "$tmp/human-core.out"
grep -q '^Rune Oracle Core v5$' "$tmp/human.out"
grep -q "^Authority source sha256: $authority_sha$" "$tmp/human.out"
test "$(grep -c '^L[0-9][0-9] ' "$tmp/human.out")" -eq 17
grep -q '^L03 Scry owns source parsing' "$tmp/human.out"
grep -q '^L04 Weave owns execution-profile admission' "$tmp/human.out"
grep -q '^L07 Invoke accepts only one validated NeutralFabricObject' "$tmp/human.out"
grep -q '^L08 Engrave accepts only one validated NeutralFabricObject' "$tmp/human.out"
grep -q 'MissingWeaveNeutralObjectImplementation' "$tmp/human.out"

human_length=$(wc -c <"$tmp/human.out" | tr -d ' ')
human_work=$((1 + human_length + rune_length + 16))
human_memory=$((1 + human_length + rune_length + 4096))
printf 'rune-oracle-receipt-v5|5|%s|%s|%s|17|human|%s|%s|%s|success\n' \
  "$authority_sha" "$tool_authority" "$scry_source_sha" \
  "$human_length" "$human_work" "$human_memory" >"$tmp/human.expected.err"
cmp "$tmp/human.err" "$tmp/human.expected.err"

"$scry" "$authority" >"$tmp/oracle.ir" 2>"$tmp/oracle.scry.err"
test ! -s "$tmp/oracle.scry.err"
test "$(shasum -a 256 "$tmp/oracle.ir" | awk '{print $1}')" = \
  4710c2d006eca53cae24772568c276badd920acaff38afcf371a0660c5d8bfeb

set +e
"$rune" oracle --format json >"$tmp/unsupported.out" 2>"$tmp/unsupported.err"
unsupported_status=$?
"$rune" oracle 123456789012345678901234567890123 >"$tmp/overbound.out" 2>"$tmp/overbound.err"
overbound_status=$?
set -e
test "$unsupported_status" -eq 2
test ! -s "$tmp/unsupported.out"
test "$(cat "$tmp/unsupported.err")" = \
  'rune: oracle: UnsupportedFormat: use-rune-oracle-or-format-rune'
test "$overbound_status" -eq 2
test ! -s "$tmp/overbound.out"
test "$(cat "$tmp/overbound.err")" = \
  'rune: oracle: InvocationMalformed: reduce-command-bytes'

"$rune" --help >"$tmp/help.out"
grep -q '^  rune oracle$' "$tmp/help.out"
grep -q '^  rune oracle --format rune$' "$tmp/help.out"
grep -q '^  rune weave --profile byte-chunk-materialize-v4 --entry ENTRY SOURCE$' \
  "$tmp/help.out"
grep -q '^  rune weave --profile byte-chunk-materialize-v4 --entry ENTRY -o OBJECT SOURCE$' \
  "$tmp/help.out"

"$rune" oracle --help >"$tmp/oracle-help.out" 2>"$tmp/oracle-help.err"
"$rune" oracle --help >"$tmp/oracle-help-repeat.out" 2>"$tmp/oracle-help-repeat.err"
cmp "$tmp/oracle-help.out" "$tmp/oracle-help-repeat.out"
cmp "$tmp/oracle-help.err" "$tmp/oracle-help-repeat.err"
test ! -s "$tmp/oracle-help.err"
grep -q '^  rune oracle core$' "$tmp/oracle-help.out"
grep -q '^  rune oracle core --format rune$' "$tmp/oracle-help.out"
grep -q '^core is the only admitted selector' "$tmp/oracle-help.out"
grep -q '^Unsupported selectors, formats, duplicates, reordering, and trailing arguments refuse.$' \
  "$tmp/oracle-help.out"

set +e
"$rune" weave "$authority" -o "$tmp/refused.runeo" \
  >"$tmp/weave.out" 2>"$tmp/weave.err"
weave_status=$?
set -e
test "$weave_status" -eq 2
test ! -s "$tmp/weave.out"
test ! -e "$tmp/refused.runeo"
test "$(wc -c <"$tmp/weave.err" | tr -d ' ')" -eq 407
test "$(dd if="$tmp/weave.err" bs=1 count=8 2>/dev/null)" = RUNEWR01
test "$(dd if="$tmp/weave.err" bs=1 skip=330 count=5 2>/dev/null | xxd -p -c 64)" = \
  0100010002

echo 'PASS Rune Oracle Core v5 exact authority, views, receipts, refusals, and discovery'
