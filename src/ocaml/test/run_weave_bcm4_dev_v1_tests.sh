#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$root/bin/rune"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe \
  ./p1/invoke.exe ./p1/byte_chunk_materialize_v4_cli.exe)

zeros=$(printf '%08194d' 0)
max_zeros=$(printf '%08192d' 0)
cat >"$tmp/bcm4.domain.rune" <<EOF
(domain BcmWeave
(version 1)
(module BcmWeave)
(types)
(ports)
(functions
  (function literal_one (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex 01)))))
  (function resource_one (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (resource-slice (identity (sha256 4bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a)) (resource-length (u64 1)) (offset (u64 0)) (length (u64 1))))))
  (function literal_max (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex $max_zeros)))))
  (function resource_max (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (resource-slice (identity (sha256 ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7)) (resource-length (u64 4096)) (offset (u64 0)) (length (u64 4096))))))
  (function literal_over (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex $zeros)))))
)
(codecs)
)
EOF

"$rune" scry "$tmp/bcm4.domain.rune" >"$tmp/bcm4.typed.ir"
printf '(' >"$tmp/malformed.typed.ir"
cp "$tmp/bcm4.typed.ir" "$tmp/trailing.typed.ir"
printf '\n' >>"$tmp/trailing.typed.ir"
typed_length=$(wc -c <"$tmp/bcm4.typed.ir" | tr -d ' ')
dd if="$tmp/bcm4.typed.ir" of="$tmp/truncated.typed.ir" bs=1 \
  count=$((typed_length - 1)) 2>/dev/null
dd if=/dev/zero of="$tmp/max.typed.ir" bs=262144 count=1 2>/dev/null
dd if=/dev/zero of="$tmp/max-plus-one.typed.ir" bs=262145 count=1 2>/dev/null

run_weave() {
  set +e
  "$rune" weave --profile byte-chunk-materialize-v4 --entry "$1" \
    -o "$2" "$tmp/bcm4.typed.ir" >"$tmp/success.out" 2>"$3"
  status=$?
  set -e
  if [ "$status" -ne 0 ]; then
    echo "FAIL: Weave refused admitted entry $1" >&2
    xxd "$3" >&2
    exit 1
  fi
  test ! -s "$tmp/success.out"
}

run_refusal() {
  ordinal=$1
  shift
  set +e
  "$rune" weave "$@" >"$tmp/refuse.out" 2>"$tmp/refuse.err"
  status=$?
  set -e
  test "$status" -eq 2
  test ! -s "$tmp/refuse.out"
  test "$(wc -c <"$tmp/refuse.err" | tr -d ' ')" -eq 407
  test "$(dd if="$tmp/refuse.err" bs=1 skip=330 count=5 2>/dev/null | xxd -p -c 64)" = \
    "01$(printf '%04x' "$ordinal")0002"
}

mutate_literal_ir4() {
  new_ir4=$1
  output=$2
  old_ir4=5242434d49523034000442434d34000000000101
  old_identity=9a0e35dad85524cd807b8b647aec1c2a228d36dcdde05c62446ccbc53c236370
  new_identity=$(printf '%s' "$new_ir4" | xxd -r -p | shasum -a 256 | awk '{print $1}')
  sed -e "s/$old_ir4/$new_ir4/" -e "s/$old_identity/$new_identity/" \
    "$tmp/bcm4.typed.ir" >"$output"
}

run_weave literal_one "$tmp/literal.object" "$tmp/literal.receipt"
run_weave literal_one "$tmp/literal-repeat.object" "$tmp/literal-repeat.receipt"
cmp "$tmp/literal.object" "$tmp/literal-repeat.object"
cmp "$tmp/literal.receipt" "$tmp/literal-repeat.receipt"
test "$(wc -c <"$tmp/literal.object" | tr -d ' ')" -eq 159
test "$(wc -c <"$tmp/literal.receipt" | tr -d ' ')" -eq 407
test "$(dd if="$tmp/literal.object" bs=1 count=8 2>/dev/null)" = RUNEFAB1
test "$(tail -c 20 "$tmp/literal.object" | xxd -p -c 128)" = \
  5242434d49523034000442434d34000000000101
test "$(dd if="$tmp/literal.object" bs=1 skip=79 count=9 2>/dev/null | xxd -p -c 128)" = \
  000762636d342d6972
test "$(dd if="$tmp/literal.receipt" bs=1 skip=266 count=32 2>/dev/null | xxd -p -c 128)" = \
  "$(shasum -a 256 "$tmp/literal.object" | awk '{print $1}')"
test "$(dd if="$tmp/literal.receipt" bs=1 skip=330 count=5 2>/dev/null | xxd -p -c 64)" = \
  0000000000

payload_hex=5242434d49523034000442434d34000000000101
payload_sha=$(printf '%s' "$payload_hex" | xxd -r -p | shasum -a 256 | awk '{print $1}')
profile_hex=$(printf '%s' byte-chunk-materialize-v4 | xxd -p -c 128)
entry_hex=$(printf '%s' literal_one | xxd -p -c 128)
object_hex="52554e45464142310001000472756e6500010019${profile_hex}0004a0613654478a9658b02fd1404dcb8b145949f1f49823e90d98e57f46e82cf720000762636d342d69720004000b${entry_hex}00000014${payload_sha}${payload_hex}"
printf '%s' "$object_hex" | xxd -r -p >"$tmp/expected.object"
cmp "$tmp/literal.object" "$tmp/expected.object"

tool_sha=$(shasum -a 256 "$(realpath "$rune")" | awk '{print $1}')
empty_sha=e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
typed_sha=$(shasum -a 256 "$tmp/bcm4.typed.ir" | awk '{print $1}')
object_sha=$(shasum -a 256 "$tmp/literal.object" | awk '{print $1}')
work_used=$((typed_length + 20 + 159 + 1))
memory_used=$((typed_length + 20 + 159 + 4096))
receipt_hex="52554e45575230310001${tool_sha}${empty_sha}${empty_sha}${empty_sha}${typed_sha}c91d42783c75884b668792f2b3be931617d1dd79d79c86bd3e96cc37a5d2c19da0613654478a9658b02fd1404dcb8b145949f1f49823e90d98e57f46e82cf720${payload_sha}${object_sha}00000000000c015d$(printf '%016x' "$work_used")00000000000c115c$(printf '%016x' "$memory_used")000000000000000000${empty_sha}00000000${empty_sha}"
printf '%s' "$receipt_hex" | xxd -r -p >"$tmp/expected.receipt"
cmp "$tmp/literal.receipt" "$tmp/expected.receipt"

run_weave resource_one "$tmp/resource.object" "$tmp/resource.receipt"
test "$(tail -c 71 "$tmp/resource.object" | head -c 8)" = RBCMIR04
run_weave literal_over "$tmp/over.object" "$tmp/over.receipt"
test "$(tail -c 4116 "$tmp/over.object" | head -c 8)" = RBCMIR04
run_weave literal_max "$tmp/literal-max.object" "$tmp/literal-max.receipt"
test "$(tail -c 4115 "$tmp/literal-max.object" | head -c 8)" = RBCMIR04
run_weave resource_max "$tmp/resource-max.object" "$tmp/resource-max.receipt"
test "$(tail -c 71 "$tmp/resource-max.object" | head -c 8)" = RBCMIR04
"$rune" invoke byte-chunk-materialize-v4 --source "$tmp/bcm4.domain.rune" \
  --entry literal_over >"$tmp/plus-one.rc4"
test "$(wc -c <"$tmp/plus-one.rc4" | tr -d ' ')" -eq 201
test "$(cut -c 149-152 "$tmp/plus-one.rc4")" = 0301
test "$(cut -c 153-168 "$tmp/plus-one.rc4")" = 0000000000001001
test "$(cut -c 169-184 "$tmp/plus-one.rc4")" = 0000000000001000

cp "$tmp/literal.object" "$tmp/existing.object"
existing_sha=$(shasum -a 256 "$tmp/existing.object" | awk '{print $1}')
run_refusal 1 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/existing.object" "$tmp/bcm4.typed.ir"
test "$(shasum -a 256 "$tmp/existing.object" | awk '{print $1}')" = "$existing_sha"
run_refusal 1 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o - "$tmp/bcm4.typed.ir"
run_refusal 1 --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/bcm4.typed.ir"
run_refusal 1 --profile byte-chunk-materialize-v4 --entry
run_refusal 4 --profile unknown --entry literal_one -o "$tmp/unknown.object" \
  "$tmp/bcm4.typed.ir"
mutate_literal_ir4 5342434d49523034000442434d34000000000101 "$tmp/bad-magic.ir"
mutate_literal_ir4 5242434d49523034000542434d34000000000101 "$tmp/bad-version.ir"
mutate_literal_ir4 5242434d49523034000442434d35000000000101 "$tmp/bad-tag.ir"
mutate_literal_ir4 5242434d49523034000442434d34020000000101 "$tmp/bad-source-tag.ir"
for mutation in bad-magic bad-version bad-tag bad-source-tag; do
  run_refusal 5 --profile byte-chunk-materialize-v4 --entry literal_one \
    -o "$tmp/$mutation.object" "$tmp/$mutation.ir"
done
run_refusal 6 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/malformed.object" "$tmp/malformed.typed.ir"
run_refusal 6 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/trailing.object" "$tmp/trailing.typed.ir"
run_refusal 6 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/truncated.object" "$tmp/truncated.typed.ir"
run_refusal 6 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/max.object" "$tmp/max.typed.ir"
run_refusal 10 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/max-plus-one.object" "$tmp/max-plus-one.typed.ir"
run_refusal 6 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/source.object" "$tmp/bcm4.domain.rune"
test ! -e "$tmp/source.object"
run_refusal 7 --profile byte-chunk-materialize-v4 --entry missing \
  -o "$tmp/missing.object" "$tmp/bcm4.typed.ir"
run_refusal 7 --profile byte-chunk-materialize-v4 --entry literal-one \
  -o "$tmp/hyphen.object" "$tmp/bcm4.typed.ir"
run_refusal 8 --profile byte-chunk-materialize-v4 --entry 'literal.one' \
  -o "$tmp/dot.object" "$tmp/bcm4.typed.ir"
run_refusal 8 --profile byte-chunk-materialize-v4 --entry Literal_one \
  -o "$tmp/uppercase.object" "$tmp/bcm4.typed.ir"
run_refusal 8 --profile byte-chunk-materialize-v4 --entry 'literal/one' \
  -o "$tmp/slash.object" "$tmp/bcm4.typed.ir"

mkdir "$tmp/fresh-cwd"
(cd "$tmp/fresh-cwd" && "$rune" weave --profile byte-chunk-materialize-v4 \
  --entry literal_one -o "$tmp/fresh.object" "$tmp/bcm4.typed.ir" \
  >"$tmp/fresh.out" 2>"$tmp/fresh.receipt")
test ! -s "$tmp/fresh.out"
cmp "$tmp/literal.object" "$tmp/fresh.object"
cmp "$tmp/literal.receipt" "$tmp/fresh.receipt"

test -z "$(find "$tmp" -maxdepth 1 -name '.rune-weave-*.tmp' -print)"
echo 'PASS BCM4 Rune Weave neutral object, receipt, refusals, and restoration'
