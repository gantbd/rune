#!/usr/bin/env bash
set -euo pipefail

: "${SCRY:?SCRY is required}"
: "${RUNE:?RUNE is required}"
: "${INVOKE:?INVOKE is required}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

write_domain() {
  local path="$1" literal_hex="$2"
  {
    printf '%s\n' '(domain BcmBridge' '(version 1)' '(module BcmBridge)' '(types)' '(ports)' '(functions'
    printf '  (function literal_one (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex 01)))))\n'
    printf '  (function resource_one (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (resource-slice (identity (sha256 4bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a)) (resource-length (u64 1)) (offset (u64 0)) (length (u64 1))))))\n'
    printf '  (function literal_over (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex %s)))))\n' "$literal_hex"
    printf '%s\n' ')' '(codecs)' ')'
  } >"$path"
}

zeros="$(printf '%08194d' 0)"
source="$tmp/bridge.domain.rune"
write_domain "$source" "$zeros"

expect_scry_refusal() {
  local file="$1" expected="$2"
  if "$SCRY" "$file" >"$tmp/out" 2>"$tmp/err"; then
    echo "FAIL: expected Scry refusal for $file" >&2; exit 1
  fi
  grep -q "$expected" "$tmp/err" || { echo "FAIL: wrong Scry refusal for $file" >&2; cat "$tmp/err" >&2; exit 1; }
}

typed="$tmp/typed.ir"
"$SCRY" "$source" >"$typed"
compact="$(tr -d '[:space:]' <"$typed")"
case "$compact" in
  *'000000145242434d49523034000442434d34000000000101'*'9a0e35dad85524cd807b8b647aec1c2a228d36dcdde05c62446ccbc53c236370'*) ;;
  *) echo 'FAIL: literal IR4/NodeIdentityV4' >&2; exit 1 ;;
esac
awk '{ print "  " $0; if (NR % 3 == 0) print "" }' "$source" >"$tmp/whitespace.domain.rune"
"$SCRY" "$tmp/whitespace.domain.rune" >"$tmp/whitespace.ir"
cmp -s "$typed" "$tmp/whitespace.ir" || { echo 'FAIL: whitespace changed typed semantic IR' >&2; exit 1; }

case "$compact" in
  *'000000475242434d49523034000442434d34014bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a000000000000000100000000000000000000000000000001'*) ;;
  *) echo 'FAIL: resource IR4/embedded length' >&2; exit 1 ;;
esac

literal_expected='5242434d5243303400043dc9d94e013c24182dbfc7f2372b93dcee08eced9df2c8ce74ba1e340c1593180000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000000001000000000000000000101'
literal_actual="$("$INVOKE" byte-chunk-materialize-v4 --source "$source" --entry literal_one)"
test "$literal_actual" = "$literal_expected" || { echo 'FAIL: literal source Invoke receipt' >&2; exit 1; }
rune_literal="$("$RUNE" invoke byte-chunk-materialize-v4 --source "$source" --entry literal_one)"
test "$rune_literal" = "$literal_expected" || { echo 'FAIL: canonical rune Invoke receipt' >&2; exit 1; }

binding='5242434d4249303400044bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a0000000000000001000000000000000000000000000000010000000101'
resource_expected='5242434d5243303400044ae8170e95ae8872313c6980afa7b1c83c345926a7aa71c68e9ef6458d0e7a511558ed75c1269a72b7c00f04f7e35e4249d76e0a47d7505015cfff06d6bc56e6000000000000000000010000000000001000000000000000000101'
resource_actual="$("$INVOKE" byte-chunk-materialize-v4 --source "$source" --entry resource_one --binding-hex "$binding")"
test "$resource_actual" = "$resource_expected" || { echo 'FAIL: resource source Invoke receipt' >&2; exit 1; }

over="$("$INVOKE" byte-chunk-materialize-v4 --source "$source" --entry literal_over)"
test "${#over}" -eq 200
test "${over:148:4}" = '0301'
test "${over:152:16}" = '0000000000001001'
test "${over:168:16}" = '0000000000001000'
test "${over:184:16}" = '0000000000000000'

if "$INVOKE" byte-chunk-materialize-v4 --source "$source" --entry literal_one --request-hex 00 >/dev/null 2>&1; then
  echo 'FAIL: source/request side channel admitted' >&2; exit 1
fi
if "$INVOKE" byte-chunk-materialize-v4 --source "$source" --entry resource_one >/dev/null 2>&1; then
  echo 'FAIL: missing resource binding admitted' >&2; exit 1
fi

printf '%s\n' '(byte-chunk-materialize-v4 (literal (hex 01)))' >"$tmp/top.rune"
if "$SCRY" "$tmp/top.rune" >/dev/null 2>&1; then
  echo 'FAIL: top-level BCM4 admitted' >&2; exit 1
fi

sed 's/(hex 01)/(hex AA)/' "$source" >"$tmp/uppercase.domain.rune"
expect_scry_refusal "$tmp/uppercase.domain.rune" 'BCM4 literal hex must be lowercase'
sed 's/(hex 01)/(hex 0)/' "$source" >"$tmp/odd.domain.rune"
expect_scry_refusal "$tmp/odd.domain.rune" 'BCM4 literal hex must be lowercase'
sed 's/(resource-length (u64 1)) (offset (u64 0))/(offset (u64 0)) (resource-length (u64 1))/' \
  "$source" >"$tmp/reordered.domain.rune"
expect_scry_refusal "$tmp/reordered.domain.rune" 'BCM4 resource fields are missing, unknown, duplicated, or out of order'
sed 's/(resource-length (u64 1))/(resource-length (u64 01))/' "$source" >"$tmp/decimal.domain.rune"
expect_scry_refusal "$tmp/decimal.domain.rune" 'BCM4 u64 fields must be canonical unsigned decimal'
sed 's/returns ByteChunkMaterializeResultV4/returns u64/g' "$source" >"$tmp/type.domain.rune"
expect_scry_refusal "$tmp/type.domain.rune" 'BCM4 expression requires return type ByteChunkMaterializeResultV4'
over_zeros="$(printf '%08196d' 0)"
write_domain "$tmp/over.domain.rune" "$over_zeros"
expect_scry_refusal "$tmp/over.domain.rune" 'BCM4 literal exceeds the 4097-byte source ceiling'

echo 'BCM4 Rune-native source bridge: PASS'
