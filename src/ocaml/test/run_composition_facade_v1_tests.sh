#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

# The source route has one Scry phase only; exact-reuse would otherwise hide a
# duplicated invocation from black-box output checks.
test "$(grep -o 'scry_to_path ~scry_path ~form:Default_output input path' \
  "$ocaml/frontdoor/composition_core.ml" | wc -l | tr -d ' ')" -eq 1

cat >"$tmp/sample.rune" <<'EOF'
(domain CompositionSample
(version 1)
(module CompositionSample)
(types)
(ports)
(functions
  (function literal_one (args) (returns ByteChunkMaterializeResultV4)
    (body (byte-chunk-materialize-v4 (literal (hex 01)))))
)
(codecs)
)
EOF

"$rune" scry "$tmp/sample.rune"
test -s "$tmp/sample.rune.ir"
"$rune" scry "$tmp/sample.rune"
set +e
"$rune" scry "$tmp/sample.rune" -o - \
  >"$tmp/stream.out" 2>"$tmp/stream.err"
stream_status=$?
set -e
test "$stream_status" -eq 2
test ! -s "$tmp/stream.out"
test -s "$tmp/stream.err"

"$rune" weave --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/sample.rune" 2>"$tmp/weave.receipt"
test -s "$tmp/sample.rune.obj"
test "$(wc -c <"$tmp/weave.receipt" | tr -d ' ')" -eq 407
"$rune" weave --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/sample.rune.ir" -o "$tmp/explicit.rune.obj" \
  2>"$tmp/explicit.receipt"
cmp "$tmp/sample.rune.obj" "$tmp/explicit.rune.obj"
cmp "$tmp/weave.receipt" "$tmp/explicit.receipt"

set +e
"$rune" engrave --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/sample.rune" >"$tmp/engrave.out" 2>"$tmp/engrave.err"
engrave_status=$?
set -e
test "$engrave_status" -eq 2
test ! -s "$tmp/engrave.out"
test -s "$tmp/sample.rune.ir"
test -s "$tmp/sample.rune.obj"
test "$(tail -c 63 "$tmp/engrave.err")" = \
  'rune: engrave: MissingObjectEngraveImplementation: unavailable'

set +e
"$rune" engrave "$tmp/sample.rune.obj" >"$tmp/object.out" 2>"$tmp/object.err"
object_status=$?
set -e
test "$object_status" -eq 2
test ! -s "$tmp/object.out"
test "$(cat "$tmp/object.err")" = \
  'rune: engrave: MissingObjectEngraveImplementation: unavailable'

cp "$tmp/sample.rune.ir" "$tmp/ir-start.rune.ir"
ir_before=$(shasum -a 256 "$tmp/ir-start.rune.ir" | awk '{print $1}')
set +e
"$rune" engrave --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/ir-start.rune.ir" >"$tmp/ir-start.out" 2>"$tmp/ir-start.err"
ir_start_status=$?
set -e
test "$ir_start_status" -eq 2
test ! -s "$tmp/ir-start.out"
test "$ir_before" = "$(shasum -a 256 "$tmp/ir-start.rune.ir" | awk '{print $1}')"
cmp "$tmp/sample.rune.obj" "$tmp/ir-start.rune.obj"
dd if="$tmp/ir-start.err" of="$tmp/ir-start.receipt" bs=1 count=407 2>/dev/null
cmp "$tmp/weave.receipt" "$tmp/ir-start.receipt"
test "$(tail -c 63 "$tmp/ir-start.err")" = \
  'rune: engrave: MissingObjectEngraveImplementation: unavailable'

cp "$tmp/sample.rune" "$tmp/explicit-final.rune"
set +e
"$rune" engrave --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/explicit-final.rune" -o "$tmp/final-artifact" \
  >"$tmp/explicit-final.out" 2>"$tmp/explicit-final.err"
explicit_final_status=$?
set -e
test "$explicit_final_status" -eq 2
test ! -s "$tmp/explicit-final.out"
test ! -e "$tmp/final-artifact"
cmp "$tmp/sample.rune.ir" "$tmp/explicit-final.rune.ir"
cmp "$tmp/sample.rune.obj" "$tmp/explicit-final.rune.obj"

mkdir "$tmp/fresh-cwd"
(cd "$tmp/fresh-cwd" && "$rune" weave --profile byte-chunk-materialize-v4 \
  --entry literal_one "$tmp/sample.rune.ir" -o "$tmp/fresh.rune.obj" \
  >"$tmp/fresh.out" 2>"$tmp/fresh.receipt")
test ! -s "$tmp/fresh.out"
cmp "$tmp/sample.rune.obj" "$tmp/fresh.rune.obj"
cmp "$tmp/weave.receipt" "$tmp/fresh.receipt"
(cd "$tmp" && "$rune" weave --profile byte-chunk-materialize-v4 \
  --entry literal_one sample.rune.ir -o relative.rune.obj \
  >relative.out 2>relative.receipt)
test ! -s "$tmp/relative.out"
cmp "$tmp/sample.rune.obj" "$tmp/relative.rune.obj"
cmp "$tmp/weave.receipt" "$tmp/relative.receipt"

for mutation in bad-magic bad-version bad-tag bad-source-tag bad-framing bad-length trailing; do
  cp "$tmp/sample.rune.obj" "$tmp/$mutation.rune.obj"
  case "$mutation" in
    bad-magic)
      printf '53' | xxd -r -p | dd of="$tmp/$mutation.rune.obj" bs=1 seek=139 conv=notrunc 2>/dev/null ;;
    bad-version)
      printf '05' | xxd -r -p | dd of="$tmp/$mutation.rune.obj" bs=1 seek=148 conv=notrunc 2>/dev/null ;;
    bad-tag)
      printf '35' | xxd -r -p | dd of="$tmp/$mutation.rune.obj" bs=1 seek=152 conv=notrunc 2>/dev/null ;;
    bad-source-tag)
      printf '02' | xxd -r -p | dd of="$tmp/$mutation.rune.obj" bs=1 seek=153 conv=notrunc 2>/dev/null ;;
    bad-framing)
      printf '02' | xxd -r -p | dd of="$tmp/$mutation.rune.obj" bs=1 seek=157 conv=notrunc 2>/dev/null ;;
    bad-length)
      printf '00001002' | xxd -r -p | dd of="$tmp/$mutation.rune.obj" bs=1 seek=154 conv=notrunc 2>/dev/null ;;
    trailing)
      printf '\000' >>"$tmp/$mutation.rune.obj"
      printf '00000015' | xxd -r -p | dd of="$tmp/$mutation.rune.obj" bs=1 seek=103 conv=notrunc 2>/dev/null ;;
  esac
  payload_length=$(( $(wc -c <"$tmp/$mutation.rune.obj" | tr -d ' ') - 139 ))
  tail -c "$payload_length" "$tmp/$mutation.rune.obj" | shasum -a 256 | awk '{print $1}' | \
    xxd -r -p | dd of="$tmp/$mutation.rune.obj" bs=1 seek=107 conv=notrunc 2>/dev/null
  before=$(shasum -a 256 "$tmp/$mutation.rune.obj" | awk '{print $1}')
  set +e
  "$rune" engrave "$tmp/$mutation.rune.obj" \
    >"$tmp/$mutation.out" 2>"$tmp/$mutation.err"
  mutation_status=$?
  set -e
  test "$mutation_status" -eq 2
  test ! -s "$tmp/$mutation.out"
  test "$before" = "$(shasum -a 256 "$tmp/$mutation.rune.obj" | awk '{print $1}')"
  test "$(cat "$tmp/$mutation.err")" = \
    'rune: engrave: PhaseRefused: invalid-neutral-object'
done

cp "$tmp/sample.rune" "$tmp/missing.rune"
set +e
"$rune" engrave "$tmp/missing.rune" >"$tmp/missing.out" 2>"$tmp/missing.err"
missing_status=$?
set -e
test "$missing_status" -eq 2
test ! -e "$tmp/missing.rune.ir"
test ! -e "$tmp/missing.rune.obj"
grep -q 'InvocationMalformed' "$tmp/missing.err"

for collision in source ir object; do
  case "$collision" in
    source) input="$tmp/sample.rune"; arguments="$input -o -"; expected=provide-profile-and-entry ;;
    ir) input="$tmp/sample.rune.ir"; arguments="$input -o -"; expected=provide-profile-and-entry ;;
    object) input="$tmp/sample.rune.obj"; arguments="--profile byte-chunk-materialize-v4 --entry literal_one $input -o -"; expected=object-is-self-bound ;;
  esac
  before=$(shasum -a 256 "$input" | awk '{print $1}')
  set +e
  # Intentional field splitting supplies the exact collision argv shapes.
  "$rune" engrave $arguments >"$tmp/collision-$collision.out" \
    2>"$tmp/collision-$collision.err"
  collision_status=$?
  set -e
  test "$collision_status" -eq 2
  test ! -s "$tmp/collision-$collision.out"
  test "$before" = "$(shasum -a 256 "$input" | awk '{print $1}')"
  test "$(cat "$tmp/collision-$collision.err")" = \
    "rune: engrave: InvocationMalformed: $expected"
done

for phase in weave engrave; do
  for empty_field in profile entry; do
    cp "$tmp/sample.rune" "$tmp/empty-$phase-$empty_field.rune"
    if [ "$empty_field" = profile ]; then profile=''; entry=literal_one
    else profile=byte-chunk-materialize-v4; entry=''; fi
    set +e
    "$rune" "$phase" --profile "$profile" --entry "$entry" \
      "$tmp/empty-$phase-$empty_field.rune" \
      >"$tmp/empty-$phase-$empty_field.out" \
      2>"$tmp/empty-$phase-$empty_field.err"
    empty_status=$?
    set -e
    test "$empty_status" -eq 2
    test ! -s "$tmp/empty-$phase-$empty_field.out"
    test ! -e "$tmp/empty-$phase-$empty_field.rune.ir"
    test ! -e "$tmp/empty-$phase-$empty_field.rune.obj"
    test "$(cat "$tmp/empty-$phase-$empty_field.err")" = \
      "rune: $phase: InvocationMalformed: $(if [ "$phase" = weave ]; then printf provide-profile-entry-and-input; else printf provide-canonical-input; fi)"

    cp "$tmp/sample.rune.ir" "$tmp/empty-$phase-$empty_field.rune.ir"
    ir_before=$(shasum -a 256 "$tmp/empty-$phase-$empty_field.rune.ir" | awk '{print $1}')
    set +e
    "$rune" "$phase" --profile "$profile" --entry "$entry" \
      "$tmp/empty-$phase-$empty_field.rune.ir" \
      >"$tmp/empty-ir-$phase-$empty_field.out" \
      2>"$tmp/empty-ir-$phase-$empty_field.err"
    empty_ir_status=$?
    set -e
    test "$empty_ir_status" -eq 2
    test ! -s "$tmp/empty-ir-$phase-$empty_field.out"
    test "$ir_before" = "$(shasum -a 256 "$tmp/empty-$phase-$empty_field.rune.ir" | awk '{print $1}')"
    test ! -e "$tmp/empty-$phase-$empty_field.rune.obj"
    test "$(cat "$tmp/empty-ir-$phase-$empty_field.err")" = \
      "rune: $phase: InvocationMalformed: $(if [ "$phase" = weave ]; then printf provide-profile-entry-and-input; else printf provide-canonical-input; fi)"
  done
done

for collision in missing-io duplicate-flags reordered-flags; do
  case "$collision" in
    missing-io) arguments="$tmp/absent.rune -o -"; expected=provide-profile-and-entry ;;
    duplicate-flags) arguments="--profile p --profile p --entry e $tmp/absent.rune -o -"; expected=provide-canonical-input ;;
    reordered-flags) arguments="--entry e --profile p $tmp/absent.rune -o -"; expected=provide-canonical-input ;;
  esac
  set +e
  # Intentional field splitting supplies the exact malformed argv shapes.
  "$rune" engrave $arguments >"$tmp/grammar-$collision.out" \
    2>"$tmp/grammar-$collision.err"
  collision_status=$?
  set -e
  test "$collision_status" -eq 2
  test ! -s "$tmp/grammar-$collision.out"
  test ! -e "$tmp/absent.rune.ir"
  test ! -e "$tmp/absent.rune.obj"
  test "$(cat "$tmp/grammar-$collision.err")" = \
    "rune: engrave: InvocationMalformed: $expected"
done

cp "$tmp/sample.rune.ir" "$tmp/conflict.rune.ir"
printf 'conflict' >"$tmp/conflict.rune.obj"
before=$(shasum -a 256 "$tmp/conflict.rune.obj" | awk '{print $1}')
set +e
"$rune" weave --profile byte-chunk-materialize-v4 --entry literal_one \
  "$tmp/conflict.rune.ir" >"$tmp/conflict.out" 2>"$tmp/conflict.err"
conflict_status=$?
set -e
test "$conflict_status" -eq 2
test "$before" = "$(shasum -a 256 "$tmp/conflict.rune.obj" | awk '{print $1}')"
grep -q 'OutputConflict' "$tmp/conflict.err"

for size in 16777216 16777217; do
  bounded="$tmp/bounded-$size.rune.ir"
  dd if=/dev/zero of="$bounded" bs="$size" count=1 2>/dev/null
  before=$(shasum -a 256 "$bounded" | awk '{print $1}')
  set +e
  "$rune" scry "$tmp/sample.rune" -o "$bounded" \
    >"$tmp/bounded-$size.out" 2>"$tmp/bounded-$size.err"
  bounded_status=$?
  set -e
  test "$bounded_status" -eq 2
  test ! -s "$tmp/bounded-$size.out"
  test "$before" = "$(shasum -a 256 "$bounded" | awk '{print $1}')"
  test "$(cat "$tmp/bounded-$size.err")" = \
    "rune scry refused: ordinal=$(if [ "$size" -eq 16777217 ]; then printf 16; else printf 17; fi);detail=1;phase=8"
  test ! -e "$tmp/bounded-$size.rune.obj"
  test -z "$(find "$tmp" -name '.rune-compose-kernel-*' -print)"
done

for size in 262492 262493; do
  bounded="$tmp/bounded-$size.rune.obj"
  dd if=/dev/zero of="$bounded" bs="$size" count=1 2>/dev/null
  before=$(shasum -a 256 "$bounded" | awk '{print $1}')
  set +e
  "$rune" weave --profile byte-chunk-materialize-v4 --entry literal_one \
    "$tmp/sample.rune.ir" -o "$bounded" \
    >"$tmp/bounded-$size.out" 2>"$tmp/bounded-$size.err"
  bounded_status=$?
  set -e
  test "$bounded_status" -eq 2
  test ! -s "$tmp/bounded-$size.out"
  test "$before" = "$(shasum -a 256 "$bounded" | awk '{print $1}')"
  test "$(cat "$tmp/bounded-$size.err")" = \
    "rune: weave: OutputConflict: $(if [ "$size" -eq 262493 ]; then printf destination-exceeds-artifact-bound; else printf destination-differs; fi)"
  test ! -e "$tmp/bounded-$size"
  test -z "$(find "$tmp" -name '.rune-compose-kernel-*' -print)"
done

set +e
"$rune" scry - >"$tmp/stdin.out" 2>"$tmp/stdin.err"
stdin_status=$?
set -e
test "$stdin_status" -eq 2
test ! -s "$tmp/stdin.out"
grep -q 'InputSuffixMismatch' "$tmp/stdin.err"

echo 'PASS Rune canonical file composition facade'
