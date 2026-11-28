#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$root/bin/rune"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

zeros=$(printf '%08194d' 0)
cat >"$tmp/bcm4.domain.rune" <<EOF
(domain BcmWeave
(version 1)
(module BcmWeave)
(types)
(ports)
(functions
  (function literal_one (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex 01)))))
  (function resource_one (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (resource-slice (identity (sha256 4bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a)) (resource-length (u64 1)) (offset (u64 0)) (length (u64 1))))))
  (function literal_over (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (literal (hex $zeros)))))
)
(codecs)
)
EOF

"$rune" scry "$tmp/bcm4.domain.rune" >"$tmp/bcm4.typed.ir"

run_stdout() {
  set +e
  "$rune" weave --profile byte-chunk-materialize-v4 --entry "$1" \
    "$tmp/bcm4.domain.rune" >"$2" 2>"$3"
  status=$?
  set -e
  if [ "$status" -ne 0 ]; then
    echo "FAIL: Weave refused admitted entry $1" >&2
    xxd "$3" >&2
    exit 1
  fi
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

run_stdout literal_one "$tmp/literal.object" "$tmp/literal.receipt"
run_stdout literal_one "$tmp/literal-repeat.object" "$tmp/literal-repeat.receipt"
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

run_stdout resource_one "$tmp/resource.object" "$tmp/resource.receipt"
test "$(tail -c 71 "$tmp/resource.object" | head -c 8)" = RBCMIR04
run_stdout literal_over "$tmp/over.object" "$tmp/over.receipt"
test "$(tail -c 4116 "$tmp/over.object" | head -c 8)" = RBCMIR04

"$rune" weave --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/file.object" "$tmp/bcm4.domain.rune" >"$tmp/file.out" 2>"$tmp/file.receipt"
test ! -s "$tmp/file.out"
cmp "$tmp/literal.object" "$tmp/file.object"
test "$(wc -c <"$tmp/file.receipt" | tr -d ' ')" -eq 407
test "$(dd if="$tmp/file.receipt" bs=1 skip=335 count=4 2>/dev/null | xxd -p -c 64)" = 00000000

cp "$tmp/file.object" "$tmp/existing.object"
existing_sha=$(shasum -a 256 "$tmp/existing.object" | awk '{print $1}')
run_refusal 1 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o "$tmp/existing.object" "$tmp/bcm4.domain.rune"
test "$(shasum -a 256 "$tmp/existing.object" | awk '{print $1}')" = "$existing_sha"
run_refusal 1 --profile byte-chunk-materialize-v4 --entry literal_one \
  -o - "$tmp/bcm4.domain.rune"
run_refusal 1 --profile byte-chunk-materialize-v4 --entry
run_refusal 4 --profile unknown --entry literal_one "$tmp/bcm4.domain.rune"
run_refusal 6 --profile byte-chunk-materialize-v4 --entry literal_one \
  "$root/src/ocaml/test/fixtures/finite-input-p0/hostile/missing-input-cost.semantic-ir.sexp"
run_refusal 7 --profile byte-chunk-materialize-v4 --entry missing \
  "$tmp/bcm4.domain.rune"
run_refusal 7 --profile byte-chunk-materialize-v4 --entry literal-one \
  "$tmp/bcm4.domain.rune"
run_refusal 8 --profile byte-chunk-materialize-v4 --entry 'literal.one' \
  "$tmp/bcm4.domain.rune"
run_refusal 8 --profile byte-chunk-materialize-v4 --entry Literal_one \
  "$tmp/bcm4.domain.rune"
run_refusal 8 --profile byte-chunk-materialize-v4 --entry 'literal/one' \
  "$tmp/bcm4.domain.rune"

test -z "$(find "$tmp" -maxdepth 1 -name '.rune-weave-*.tmp' -print)"
echo 'PASS BCM4 Rune Weave neutral object, receipt, refusals, and restoration'
