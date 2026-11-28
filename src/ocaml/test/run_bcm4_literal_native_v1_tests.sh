#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
target=aarch64-apple-darwin-bcm4-literal-v1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe \
  ./test/artifact_execution_v1.exe)
artifact_qualifier="$ocaml/_build/default/test/artifact_execution_v1.exe"

make_literal() {
  path=$1 entry=$2 hex=$3
  if [ -z "$hex" ]; then hex='""'; fi
  {
    printf '%s\n' "(domain NativeLiteral" "(version 1)" "(module NativeLiteral)" \
      "(types)" "(ports)" "(functions"
    printf '  (function %s (args) (returns ByteChunkMaterializeResultV4)\n' "$entry"
    printf '    (body (byte-chunk-materialize-v4 (literal (hex %s)))))\n' "$hex"
    printf '%s\n' ")" "(codecs)" ")"
  } >"$path"
}

engrave_all_routes() {
  source=$1 entry=$2 stem=$3
  "$rune" engrave --target "$target" --profile byte-chunk-materialize-v4 \
    --entry "$entry" "$source" -o "$tmp/$stem-source" \
    >"$tmp/$stem-source.out" 2>"$tmp/$stem-source.evidence"
  "$rune" engrave --target "$target" --profile byte-chunk-materialize-v4 \
    --entry "$entry" "$source.ir" -o "$tmp/$stem-ir" \
    >"$tmp/$stem-ir.out" 2>"$tmp/$stem-ir.evidence"
  object=${source%.ir}.obj
  "$rune" engrave --target "$target" "$object" -o "$tmp/$stem-object" \
    >"$tmp/$stem-object.out" 2>"$tmp/$stem-object.evidence"
  cmp "$tmp/$stem-source" "$tmp/$stem-ir"
  cmp "$tmp/$stem-source" "$tmp/$stem-object"
  test "$(wc -c <"$tmp/$stem-source" | tr -d ' ')" -eq 33025
  test -x "$tmp/$stem-source"
  test ! -s "$tmp/$stem-source.out"
  test ! -s "$tmp/$stem-ir.out"
  test ! -s "$tmp/$stem-object.out"
  test "$(wc -c <"$tmp/$stem-source.evidence" | tr -d ' ')" -eq 697
  test "$(wc -c <"$tmp/$stem-ir.evidence" | tr -d ' ')" -eq 697
  test "$(wc -c <"$tmp/$stem-object.evidence" | tr -d ' ')" -eq 290
  test "$(tail -c 290 "$tmp/$stem-source.evidence" | dd bs=1 count=8 2>/dev/null)" = RUNERP01
  test "$(tail -c 129 "$tmp/$stem-source.evidence" | dd bs=1 count=8 2>/dev/null)" = RUNETC01
  "$tmp/$stem-source" >"$tmp/$stem-runtime.obs" 2>"$tmp/$stem-runtime.err"
  test ! -s "$tmp/$stem-runtime.err"
  "$rune" invoke "$object" >"$tmp/$stem-direct.obs" 2>"$tmp/$stem-direct.evidence"
  cmp "$tmp/$stem-runtime.obs" "$tmp/$stem-direct.obs"
  "$artifact_qualifier" "$tmp/$stem-source" "$tmp/$stem-direct.obs" \
    >"$tmp/$stem-artifact-execution.receipt"
  test "$(wc -c <"$tmp/$stem-artifact-execution.receipt" | tr -d ' ')" -eq 211
  test "$(dd if="$tmp/$stem-artifact-execution.receipt" bs=1 count=8 2>/dev/null)" = RUNEAE01
  test "$(dd if="$tmp/$stem-artifact-execution.receipt" bs=1 skip=10 count=5 2>/dev/null | xxd -p)" = 0000000000
  test "$(dd if="$tmp/$stem-artifact-execution.receipt" bs=1 skip=17 count=32 2>/dev/null | xxd -p -c 32)" = \
    908c42dd9b71a33351d32bebdaf9feeb828a474f7622cf206ed1c8f79d71b488
  artifact_sha=$(shasum -a 256 "$tmp/$stem-source" | awk '{print $1}')
  observation_sha=$(shasum -a 256 "$tmp/$stem-direct.obs" | awk '{print $1}')
  test "$(dd if="$tmp/$stem-artifact-execution.receipt" bs=1 skip=49 count=32 2>/dev/null | xxd -p -c 32)" = "$artifact_sha"
  test "$(dd if="$tmp/$stem-artifact-execution.receipt" bs=1 skip=81 count=32 2>/dev/null | xxd -p -c 32)" = "$observation_sha"
  codesign --verify --strict "$tmp/$stem-source"
  test "$(otool -L "$tmp/$stem-source" | tail -n +2 | wc -l | tr -d ' ')" -eq 1
  otool -L "$tmp/$stem-source" | grep -q '/usr/lib/libSystem.B.dylib'
}

make_literal "$tmp/zero.rune" literal_zero ''
engrave_all_routes "$tmp/zero.rune" literal_zero zero

make_literal "$tmp/one.rune" literal_one 01
engrave_all_routes "$tmp/one.rune" literal_one one

cp "$tmp/one.rune" "$tmp/default-source.rune"
"$rune" engrave --target "$target" --profile byte-chunk-materialize-v4 \
  --entry literal_one "$tmp/default-source.rune" 2>"$tmp/default-source.evidence"
test -x "$tmp/default-source"
cp "$tmp/one.rune.ir" "$tmp/default-ir.rune.ir"
"$rune" engrave --target "$target" --profile byte-chunk-materialize-v4 \
  --entry literal_one "$tmp/default-ir.rune.ir" 2>"$tmp/default-ir.evidence"
test -x "$tmp/default-ir"
cp "$tmp/one.rune.obj" "$tmp/default-object.rune.obj"
"$rune" engrave --target "$target" "$tmp/default-object.rune.obj" \
  2>"$tmp/default-object.evidence"
test -x "$tmp/default-object"
cmp "$tmp/one-source" "$tmp/default-source"
cmp "$tmp/one-source" "$tmp/default-ir"
cmp "$tmp/one-source" "$tmp/default-object"

cp "$tmp/one-source" "$tmp/nonexec"
chmod 0600 "$tmp/nonexec"
nonexec_before=$(shasum -a 256 "$tmp/nonexec" | awk '{print $1}')
set +e
"$rune" engrave --target "$target" "$tmp/one.rune.obj" -o "$tmp/nonexec" \
  >"$tmp/nonexec.out" 2>"$tmp/nonexec.err"
nonexec_status=$?
set -e
test "$nonexec_status" -eq 2
test ! -s "$tmp/nonexec.out"
test "$nonexec_before" = "$(shasum -a 256 "$tmp/nonexec" | awk '{print $1}')"
test ! -x "$tmp/nonexec"
grep -q destination-is-not-executable "$tmp/nonexec.err"

cp "$tmp/one-direct.obs" "$tmp/wrong.obs"
printf '58' | xxd -r -p | dd of="$tmp/wrong.obs" bs=1 seek=0 conv=notrunc 2>/dev/null
"$artifact_qualifier" "$tmp/one-source" "$tmp/wrong.obs" >"$tmp/mismatch.receipt"
test "$(wc -c <"$tmp/mismatch.receipt" | tr -d ' ')" -eq 211
test "$(dd if="$tmp/mismatch.receipt" bs=1 skip=10 count=7 2>/dev/null | xxd -p)" = 01000600010002
test "$(dd if="$tmp/mismatch.receipt" bs=1 skip=81 count=32 2>/dev/null | xxd -p -c 32)" = \
  0000000000000000000000000000000000000000000000000000000000000000

max_hex=$(dd if=/dev/zero bs=4096 count=1 2>/dev/null | xxd -p -c 4096 | tr -d '\n')
make_literal "$tmp/max.rune" literal_max "$max_hex"
engrave_all_routes "$tmp/max.rune" literal_max max

set +e
"$tmp/one-source" extra >"$tmp/extra.out" 2>"$tmp/extra.err"
extra_status=$?
set -e
test "$extra_status" -eq 2
test ! -s "$tmp/extra.out"
test "$(wc -c <"$tmp/extra.err" | tr -d ' ')" -eq 80
test "$(dd if="$tmp/extra.err" bs=1 count=8 2>/dev/null)" = RUNENR01

slice_digest=$(printf '\252' | shasum -a 256 | awk '{print $1}')
cat >"$tmp/resource.rune" <<EOF
(domain NativeResource
(version 1)
(module NativeResource)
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
set +e
"$rune" engrave --target "$target" --profile byte-chunk-materialize-v4 \
  --entry resource_one "$tmp/resource.rune" -o "$tmp/resource-artifact" \
  >"$tmp/resource.out" 2>"$tmp/resource.err"
resource_status=$?
"$rune" engrave --target unsupported-target --profile byte-chunk-materialize-v4 \
  --entry literal_one "$tmp/one.rune" -o "$tmp/unsupported-artifact" \
  >"$tmp/unsupported.out" 2>"$tmp/unsupported.err"
unsupported_status=$?
set -e
test "$resource_status" -eq 2
test "$unsupported_status" -eq 2
test ! -e "$tmp/resource-artifact"
test ! -e "$tmp/unsupported-artifact"
test ! -s "$tmp/resource.out"
test ! -s "$tmp/unsupported.out"
grep -q MissingRuneOwnedBoundedSha256Projection "$tmp/resource.err"
grep -q UnsupportedTarget "$tmp/unsupported.err"

# The public implementation has one K call site, and native Engrave reaches it
# through the same typed-IR evaluator as direct ObjectInvoke.
source_file="$ocaml/frontdoor/composition_core.ml"
test "$(grep -c 'Byte_chunk_materialize_v4.invoke ~request ~binding' "$source_file")" -eq 1
test "$(grep -c 'evaluate_typed_ir ~object_sha ~entry typed_ir ~binding:None' "$source_file")" -eq 1
test "$(grep -c 'let image =' "$source_file")" -eq 1
test "$(grep -c 'Custody.write_once_at_zero fd (Bytes.of_string receipt) 211' \
  "$ocaml/frontdoor/native_literal_core.ml")" -eq 1
test "$(grep -c '^      seal_artifact_execution_receipt receipt)' \
  "$ocaml/frontdoor/native_literal_core.ml")" -eq 1

echo 'PASS BCM4 LiteralStatic native Engrave routes, image, execution, equality, refusals, and one-K path'
