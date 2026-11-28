#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)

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
"$rune" scry "$tmp/sample.rune" -o - >"$tmp/stream.ir"
cmp "$tmp/sample.rune.ir" "$tmp/stream.ir"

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

cp "$tmp/sample.rune" "$tmp/missing.rune"
set +e
"$rune" engrave "$tmp/missing.rune" >"$tmp/missing.out" 2>"$tmp/missing.err"
missing_status=$?
set -e
test "$missing_status" -eq 2
test ! -e "$tmp/missing.rune.ir"
test ! -e "$tmp/missing.rune.obj"
grep -q 'InvocationMalformed' "$tmp/missing.err"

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

for size in 262144 262145; do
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
    "rune: scry: OutputConflict: $(if [ "$size" -eq 262145 ]; then printf destination-exceeds-artifact-bound; else printf destination-differs; fi)"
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
