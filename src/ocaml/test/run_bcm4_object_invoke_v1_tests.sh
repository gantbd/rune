#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

make_literal() {
  path=$1 entry=$2 hex=$3
  if [ -z "$hex" ]; then hex='""'; fi
  {
    printf '%s\n' "(domain InvokeSample" "(version 1)" "(module InvokeSample)" \
      "(types)" "(ports)" "(functions"
    printf '  (function %s (args) (returns ByteChunkMaterializeResultV4)\n' "$entry"
    printf '    (body (byte-chunk-materialize-v4 (literal (hex %s)))))\n' "$hex"
    printf '%s\n' ")" "(codecs)" ")"
  } >"$path"
}

one_hex=01
make_literal "$tmp/literal.rune" literal_one "$one_hex"

"$rune" invoke --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/literal.rune" >"$tmp/source.obs" 2>"$tmp/source.evidence"
test -s "$tmp/literal.rune.ir"
test -s "$tmp/literal.rune.obj"
test "$(wc -c <"$tmp/source.evidence" | tr -d ' ')" -eq 713
test "$(dd if="$tmp/source.obs" bs=1 count=8 2>/dev/null)" = RUNEBO01
test "$(dd if="$tmp/source.obs" bs=1 skip=197 count=1 2>/dev/null | xxd -p)" = 00
test "$(dd if="$tmp/source.evidence" bs=1 count=8 2>/dev/null)" = RUNEWR01
test "$(tail -c 306 "$tmp/source.evidence" | dd bs=1 count=8 2>/dev/null)" = RUNEIV02

"$rune" invoke --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/literal.rune.ir" >"$tmp/ir.obs" 2>"$tmp/ir.evidence"
"$rune" invoke "$tmp/literal.rune.obj" \
  >"$tmp/object.obs" 2>"$tmp/object.evidence"
cmp "$tmp/source.obs" "$tmp/ir.obs"
cmp "$tmp/source.obs" "$tmp/object.obs"
test "$(wc -c <"$tmp/ir.evidence" | tr -d ' ')" -eq 713
test "$(wc -c <"$tmp/object.evidence" | tr -d ' ')" -eq 306
test "$(dd if="$tmp/object.evidence" bs=1 count=8 2>/dev/null)" = RUNEIV02

zero_hex=''
# The admitted zero literal is the existing quoted empty atom `(hex "")`.
make_literal "$tmp/zero.rune" literal_zero "$zero_hex"
"$rune" invoke --profile byte-chunk-materialize-v4 --entry literal_zero \
  "$tmp/zero.rune" >"$tmp/zero.obs" 2>"$tmp/zero.evidence"
test -s "$tmp/zero.obs"

max_hex=$(dd if=/dev/zero bs=4096 count=1 2>/dev/null | xxd -p -c 4096 | tr -d '\n')
make_literal "$tmp/max.rune" literal_max "$max_hex"
"$rune" invoke --profile byte-chunk-materialize-v4 --entry literal_max \
  "$tmp/max.rune" >"$tmp/max.obs" 2>"$tmp/max.evidence"
test "$(wc -c <"$tmp/max.obs" | tr -d ' ')" -eq 4359

over_hex=$(dd if=/dev/zero bs=4097 count=1 2>/dev/null | xxd -p -c 4097 | tr -d '\n')
make_literal "$tmp/over.rune" literal_over "$over_hex"
"$rune" invoke --profile byte-chunk-materialize-v4 --entry literal_over \
  "$tmp/over.rune" >"$tmp/over.obs" 2>"$tmp/over.evidence"
test -s "$tmp/over.obs"
test "$(wc -c <"$tmp/over.evidence" | tr -d ' ')" -eq 713

observed_hex=aa
slice_digest=$(printf '\252' | shasum -a 256 | awk '{print $1}')
cat >"$tmp/resource.rune" <<EOF
(domain InvokeResource
(version 1)
(module InvokeResource)
(types)
(ports)
(functions
  (function resource_one (args) (returns ByteChunkMaterializeResultV4)
    (body (byte-chunk-materialize-v4
      (resource-slice
        (identity (sha256 $slice_digest))
        (resource-length (u64 1))
        (offset (u64 0))
        (length (u64 1))))))
)
(codecs)
)
EOF
"$rune" invoke --profile byte-chunk-materialize-v4 --entry resource_one \
  "$tmp/resource.rune" >"$tmp/resource-missing.obs" 2>"$tmp/resource-missing.evidence"
binding_hex="5242434d424930340004${slice_digest}00000000000000010000000000000000000000000000000100000001${observed_hex}"
"$rune" invoke "$tmp/resource.rune.obj" --binding-hex "$binding_hex" \
  >"$tmp/resource-valid.obs" 2>"$tmp/resource-valid.evidence"
test -s "$tmp/resource-missing.obs"
test -s "$tmp/resource-valid.obs"
test "$(wc -c <"$tmp/resource-valid.evidence" | tr -d ' ')" -eq 306

set +e
"$rune" invoke "$tmp/literal.rune.obj" --binding-hex "$binding_hex" \
  >"$tmp/surplus.out" 2>"$tmp/surplus.err"
surplus_status=$?
"$rune" invoke "$tmp/resource.rune.obj" --binding-hex 0 \
  >"$tmp/odd.out" 2>"$tmp/odd.err"
odd_status=$?
set -e
test "$surplus_status" -eq 2
test "$odd_status" -eq 2
test ! -s "$tmp/surplus.out"
test ! -s "$tmp/odd.out"
test "$(wc -c <"$tmp/surplus.err" | tr -d ' ')" -eq 306
test "$(wc -c <"$tmp/odd.err" | tr -d ' ')" -eq 306
test "$(dd if="$tmp/surplus.err" bs=1 skip=220 count=2 2>/dev/null | xxd -p)" = 000a
test "$(dd if="$tmp/odd.err" bs=1 skip=220 count=2 2>/dev/null | xxd -p)" = 0009

cp "$tmp/literal.rune.obj" "$tmp/malformed.rune.obj"
printf '58' | xxd -r -p | dd of="$tmp/malformed.rune.obj" bs=1 seek=0 conv=notrunc 2>/dev/null
set +e
"$rune" invoke "$tmp/malformed.rune.obj" >"$tmp/malformed.out" 2>"$tmp/malformed.err"
malformed_status=$?
set -e
test "$malformed_status" -eq 2
test ! -s "$tmp/malformed.out"
test "$(wc -c <"$tmp/malformed.err" | tr -d ' ')" -eq 306
test "$(dd if="$tmp/malformed.err" bs=1 skip=220 count=2 2>/dev/null | xxd -p)" = 0008

cp "$tmp/literal.rune" "$tmp/conflict.rune"
printf conflict >"$tmp/conflict.rune.obj"
conflict_before=$(shasum -a 256 "$tmp/conflict.rune.obj" | awk '{print $1}')
set +e
"$rune" invoke --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/conflict.rune" >"$tmp/conflict.out" 2>"$tmp/conflict.err"
conflict_status=$?
set -e
test "$conflict_status" -eq 2
test ! -s "$tmp/conflict.out"
test "$conflict_before" = "$(shasum -a 256 "$tmp/conflict.rune.obj" | awk '{print $1}')"

mkdir "$tmp/fresh"
(cd "$tmp/fresh" && "$rune" invoke "$tmp/literal.rune.obj" \
  >"$tmp/fresh.obs" 2>"$tmp/fresh.evidence")
cmp "$tmp/object.obs" "$tmp/fresh.obs"

# Structural non-vacuity: the canonical Invoke route has one shared inspector,
# one request derivation, and one K call.
source_file="$ocaml/frontdoor/composition_core.ml"
test "$(grep -c 'match Weave_core.inspect_object object_bytes with' "$source_file")" -eq 1
test "$(grep -c 'Byte_chunk_materialize_v4.request_of_ir4 ir4' "$source_file")" -eq 1
test "$(grep -o 'Byte_chunk_materialize_v4.invoke ~request:rq4 ~binding' "$source_file" | wc -l | tr -d ' ')" -eq 1
test "$(grep -c '^  seal_private_receipt receipt$' "$source_file")" -eq 1

echo 'PASS BCM4 ObjectInvoke source IR object equivalence, observations, receipts, bounds, refusals, custody, and one-K path'
