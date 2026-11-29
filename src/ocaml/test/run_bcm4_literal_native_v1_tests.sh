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
(cd "$root/src/rust" && cargo build -p shared --bin rune-h4-evaluator-bootstrap)
ln -sf "$root/src/rust/target/debug/rune-h4-evaluator-bootstrap" \
  "$ocaml/_build/default/frontdoor/rune-h4-evaluator-bootstrap"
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
  test "$(wc -c <"$tmp/$stem-source.evidence" | tr -d ' ')" -eq 1092
  test "$(wc -c <"$tmp/$stem-ir.evidence" | tr -d ' ')" -eq 1092
  test "$(wc -c <"$tmp/$stem-object.evidence" | tr -d ' ')" -eq 685
  test "$(tail -c 685 "$tmp/$stem-source.evidence" | dd bs=1 count=8 2>/dev/null)" = RUNERP01
  test "$(tail -c 353 "$tmp/$stem-source.evidence" | dd bs=1 count=8 2>/dev/null)" = RUNEXE01
  test "$(tail -c 129 "$tmp/$stem-source.evidence" | dd bs=1 count=8 2>/dev/null)" = RUNETC02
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
    3b61bce27dff7e90c00ae580562ea848cec720cc0b2993846cb01415ddc32773
  artifact_sha=$(shasum -a 256 "$tmp/$stem-source" | awk '{print $1}')
  observation_sha=$(shasum -a 256 "$tmp/$stem-direct.obs" | awk '{print $1}')
  test "$(dd if="$tmp/$stem-artifact-execution.receipt" bs=1 skip=49 count=32 2>/dev/null | xxd -p -c 32)" = "$artifact_sha"
  test "$(dd if="$tmp/$stem-artifact-execution.receipt" bs=1 skip=81 count=32 2>/dev/null | xxd -p -c 32)" = "$observation_sha"
  codesign --verify --strict "$tmp/$stem-source"
  test "$(otool -L "$tmp/$stem-source" | tail -n +2 | wc -l | tr -d ' ')" -eq 1
  otool -L "$tmp/$stem-source" | grep -q '/usr/lib/libSystem.B.dylib'
}

make_literal "$tmp/zero.rune" literal ''
engrave_all_routes "$tmp/zero.rune" literal zero

make_literal "$tmp/one.rune" literal 01
engrave_all_routes "$tmp/one.rune" literal one

# The exact H4 ignition profile is the seven-byte entry `literal`.  Prove a
# wider admitted language entry refuses before evaluator lookup/invocation.
make_literal "$tmp/non-h4-entry.rune" literal_one 01
evaluator_path="$ocaml/_build/default/frontdoor/rune-h4-evaluator-bootstrap"
mv "$evaluator_path" "$evaluator_path.held"
set +e
"$rune" engrave --target "$target" --profile byte-chunk-materialize-v4 \
  --entry literal_one "$tmp/non-h4-entry.rune" -o "$tmp/non-h4-artifact" \
  >"$tmp/non-h4.out" 2>"$tmp/non-h4.err"
non_h4_status=$?
set -e
mv "$evaluator_path.held" "$evaluator_path"
test "$non_h4_status" -eq 2
test ! -e "$tmp/non-h4-artifact"
test ! -s "$tmp/non-h4.out"
grep -q MissingRustH4BootstrapEntryProfile "$tmp/non-h4.err"

cp "$tmp/one.rune" "$tmp/default-source.rune"
"$rune" engrave --target "$target" --profile byte-chunk-materialize-v4 \
  --entry literal "$tmp/default-source.rune" 2>"$tmp/default-source.evidence"
test -x "$tmp/default-source"
cp "$tmp/one.rune.ir" "$tmp/default-ir.rune.ir"
"$rune" engrave --target "$target" --profile byte-chunk-materialize-v4 \
  --entry literal "$tmp/default-ir.rune.ir" 2>"$tmp/default-ir.evidence"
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
test "$(dd if="$tmp/mismatch.receipt" bs=1 skip=10 count=7 2>/dev/null | xxd -p)" = 01000600030002
test "$(dd if="$tmp/mismatch.receipt" bs=1 skip=81 count=32 2>/dev/null | xxd -p -c 32)" = \
  0000000000000000000000000000000000000000000000000000000000000000

assert_refusal() {
  receipt=$1 ordinal=$2 detail=$3
  test "$(wc -c <"$receipt" | tr -d ' ')" -eq 211
  test "$(dd if="$receipt" bs=1 skip=10 count=7 2>/dev/null | xxd -p)" = \
    "01$(printf '%04x%04x0002' "$ordinal" "$detail")"
}

"$artifact_qualifier" "$tmp/absent-native" "$tmp/one-direct.obs" \
  >"$tmp/ordinal1.receipt"
assert_refusal "$tmp/ordinal1.receipt" 1 2

"$artifact_qualifier" "$tmp/one-source" "$tmp/one-direct.obs" \
  --artifact-sha 0000000000000000000000000000000000000000000000000000000000000000 \
  >"$tmp/ordinal2.receipt"
assert_refusal "$tmp/ordinal2.receipt" 2 2

"$artifact_qualifier" "$tmp/one-source" "$tmp/one-direct.obs" \
  --runtime-arg forbidden >"$tmp/ordinal3.receipt"
assert_refusal "$tmp/ordinal3.receipt" 3 1

printf '#!/not/a/real/interpreter\n' >"$tmp/create-failure"
create_pad=$((33025 - $(wc -c <"$tmp/create-failure")))
dd if=/dev/zero bs=1 count="$create_pad" 2>/dev/null | tr '\000' '#' \
  >>"$tmp/create-failure"
chmod 0700 "$tmp/create-failure"
"$artifact_qualifier" "$tmp/create-failure" "$tmp/one-direct.obs" \
  >"$tmp/ordinal4.receipt"
assert_refusal "$tmp/ordinal4.receipt" 4 1

printf '#!/bin/sh\nhead -c 4413 /dev/zero\nexit 0\n' >"$tmp/output-bound"
output_pad=$((33025 - $(wc -c <"$tmp/output-bound")))
dd if=/dev/zero bs=1 count="$output_pad" 2>/dev/null | tr '\000' '#' \
  >>"$tmp/output-bound"
chmod 0700 "$tmp/output-bound"
"$artifact_qualifier" "$tmp/output-bound" "$tmp/one-direct.obs" \
  >"$tmp/ordinal5.receipt"
assert_refusal "$tmp/ordinal5.receipt" 5 1
ordinal5_work=$(printf '%016x' $((33025 + 4413 + 4)))
one_observation_length=$(wc -c <"$tmp/one-direct.obs" | tr -d ' ')
ordinal5_memory=$(printf '%016x' $((33025 + one_observation_length + 4412 + 4096)))
test "$(dd if="$tmp/ordinal5.receipt" bs=1 skip=195 count=8 2>/dev/null | xxd -p)" = "$ordinal5_work"
test "$(dd if="$tmp/ordinal5.receipt" bs=1 skip=203 count=8 2>/dev/null | xxd -p)" = "$ordinal5_memory"
test "$(dd if="$tmp/ordinal5.receipt" bs=1 skip=115 count=8 2>/dev/null | xxd -p)" = \
  000000000000113c
prefix_sha=$(dd if=/dev/zero bs=4412 count=1 2>/dev/null | shasum -a 256 | awk '{print $1}')
test "$(dd if="$tmp/ordinal5.receipt" bs=1 skip=123 count=32 2>/dev/null | xxd -p -c 32)" = "$prefix_sha"

printf '#!/bin/sh\ncat %s\nprintf x >&2\nexit 0\n' "$tmp/one-direct.obs" \
  >"$tmp/stderr-mismatch"
stderr_pad=$((33025 - $(wc -c <"$tmp/stderr-mismatch")))
dd if=/dev/zero bs=1 count="$stderr_pad" 2>/dev/null | tr '\000' '#' \
  >>"$tmp/stderr-mismatch"
chmod 0700 "$tmp/stderr-mismatch"
"$artifact_qualifier" "$tmp/stderr-mismatch" "$tmp/one-direct.obs" \
  >"$tmp/stderr-mismatch.receipt"
assert_refusal "$tmp/stderr-mismatch.receipt" 6 4
stderr_work=$(printf '%016x' $((33025 + 2 * one_observation_length + 1 + 5)))
test "$(dd if="$tmp/stderr-mismatch.receipt" bs=1 skip=195 count=8 2>/dev/null | xxd -p)" = "$stderr_work"

assert_refusal "$tmp/mismatch.receipt" 6 3

"$artifact_qualifier" "$tmp/one-source" "$tmp/one-direct.obs" \
  --force-receipt-failure >"$tmp/ordinal7.receipt"
assert_refusal "$tmp/ordinal7.receipt" 7 3

set +e
"$artifact_qualifier" "$tmp/one-source" "$tmp/one-direct.obs" \
  --force-persistent-receipt-failure >"$tmp/persistent-seal.out" \
  2>"$tmp/persistent-seal.err"
persistent_seal_status=$?
set -e
test "$persistent_seal_status" -eq 2
test ! -s "$tmp/persistent-seal.out"
test ! -s "$tmp/persistent-seal.err"

max_hex=$(dd if=/dev/zero bs=4096 count=1 2>/dev/null | xxd -p -c 4096 | tr -d '\n')
max_entry=literal
make_literal "$tmp/max.rune" "$max_entry" "$max_hex"
engrave_all_routes "$tmp/max.rune" "$max_entry" max
max_observation_length=$(wc -c <"$tmp/max-direct.obs" | tr -d ' ')
max_work_hex=$(printf '%016x' $((33025 + 2 * max_observation_length + 5)))
max_memory_hex=$(printf '%016x' $((33025 + 2 * max_observation_length + 4096)))
test "$(dd if="$tmp/max-artifact-execution.receipt" bs=1 skip=195 count=8 2>/dev/null | xxd -p)" = "$max_work_hex"
test "$(dd if="$tmp/max-artifact-execution.receipt" bs=1 skip=203 count=8 2>/dev/null | xxd -p)" = "$max_memory_hex"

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
  --entry literal "$tmp/one.rune" -o "$tmp/unsupported-artifact" \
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
test "$(grep -c 'Rust_h4_evaluator.execute' "$source_file")" -eq 1
test "$(grep -c 'Bounded_transducer_executor.execute_authorized' "$source_file")" -eq 0
test "$(grep -c 'Bounded_transducer_executor.execute transducer_object' "$source_file")" -eq 0
test "$(grep -c 'Program_resource_constructor.construct ()' "$source_file")" -eq 1
test "$(grep -c 'Program_resource_constructor.instantiate program_resource' "$source_file")" -eq 1
test "$(grep -c 'Native_transducer_object' "$source_file")" -eq 0
test "$(grep -c 'native_transducer_object' "$ocaml/frontdoor/dune")" -eq 0
test "$(grep -R -l 'Program_resource_constructor.Internal' "$ocaml/frontdoor" \
  --include='*.ml' | wc -l | tr -d ' ')" -eq 2
test "$(grep -c 'Custody.write_once_at_zero fd (Bytes.of_string receipt) 211' \
  "$ocaml/frontdoor/native_literal_core.ml")" -eq 1
test "$(grep -c 'seal_artifact_execution_receipt' \
  "$ocaml/frontdoor/native_literal_core.ml")" -eq 3

# Installed-route N+1/N+2: N+1 installs the exact candidate in one clean root;
# N+2 reuses that installed capability in a distinct clean root.  Both are
# separate public processes over byte-identical canonical objects.  No
# in-memory builder comparison participates in this proof.
mkdir "$tmp/n-plus-one" "$tmp/n-plus-two"
cp "$rune" "$tmp/n-plus-one/rune"
cp "$ocaml/_build/default/frontdoor/rune-h4-evaluator-bootstrap" \
  "$tmp/n-plus-one/rune-h4-evaluator-bootstrap"
cp "$tmp/one.rune.obj" "$tmp/n-plus-one/input.rune.obj"
cp "$tmp/one.rune.obj" "$tmp/n-plus-two/input.rune.obj"
"$tmp/n-plus-one/rune" engrave --target "$target" \
  "$tmp/n-plus-one/input.rune.obj" -o "$tmp/n-plus-one/artifact" \
  >"$tmp/n-plus-one/stdout" 2>"$tmp/n-plus-one/evidence"
cp "$tmp/n-plus-one/rune" "$tmp/n-plus-two/rune"
cp "$tmp/n-plus-one/rune-h4-evaluator-bootstrap" \
  "$tmp/n-plus-two/rune-h4-evaluator-bootstrap"
"$tmp/n-plus-two/rune" engrave --target "$target" \
  "$tmp/n-plus-two/input.rune.obj" -o "$tmp/n-plus-two/artifact" \
  >"$tmp/n-plus-two/stdout" 2>"$tmp/n-plus-two/evidence"
cmp "$tmp/n-plus-one/input.rune.obj" "$tmp/n-plus-two/input.rune.obj"
cmp "$tmp/n-plus-one/rune" "$tmp/n-plus-two/rune"
cmp "$tmp/n-plus-one/rune-h4-evaluator-bootstrap" \
  "$tmp/n-plus-two/rune-h4-evaluator-bootstrap"
cmp "$tmp/n-plus-one/artifact" "$tmp/n-plus-two/artifact"
cmp "$tmp/n-plus-one/evidence" "$tmp/n-plus-two/evidence"
test ! -s "$tmp/n-plus-one/stdout"
test ! -s "$tmp/n-plus-two/stdout"
test "$(wc -c <"$tmp/n-plus-one/artifact" | tr -d ' ')" -eq 33025
test "$(tail -c 353 "$tmp/n-plus-one/evidence" | dd bs=1 count=8 2>/dev/null)" = RUNEXE01
test "$(tail -c 129 "$tmp/n-plus-one/evidence" | dd bs=1 count=8 2>/dev/null)" = RUNETC02

# The selected public route has no hosted emitter call or fallback symbol.
test "$(grep -R -c 'Native_literal_core\.encode_image' \
  "$ocaml/frontdoor" --include='*.ml' | awk -F: '{n += $2} END {print n + 0}')" -eq 0

echo 'PASS BCM4 LiteralStatic native Engrave routes, image, execution, equality, refusals, and one-K path'
