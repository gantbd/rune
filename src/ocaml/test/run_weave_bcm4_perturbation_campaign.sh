#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
commit=$(git -C "$root" rev-parse HEAD)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

core=src/ocaml/frontdoor/weave_core.ml
focused=src/ocaml/test/run_weave_bcm4_dev_v1_tests.sh
core_before=$(shasum -a 256 "$root/$core" | awk '{print $1}')
focused_before=$(shasum -a 256 "$root/$focused" | awk '{print $1}')

git -C "$root" archive "$commit" >"$tmp/baseline.tar"
archive_sha=$(shasum -a 256 "$tmp/baseline.tar" | awk '{print $1}')
mkdir "$tmp/baseline"
tar -xf "$tmp/baseline.tar" -C "$tmp/baseline"
test "$(shasum -a 256 "$tmp/baseline/$core" | awk '{print $1}')" = "$core_before"
test "$(shasum -a 256 "$tmp/baseline/$focused" | awk '{print $1}')" = "$focused_before"

mutate() {
  label=$1
  work="$tmp/$label"
  cp -R "$tmp/baseline" "$work"
  case "$label" in
    required-field)
      perl -0pi -e 's/add_identifier buffer "rune";/add_identifier buffer "run";/' \
        "$work/$core" ;;
    field-order)
      perl -0pi -e 's/add_identifier buffer "rune";\n  add_u16 buffer 1;/add_u16 buffer 1;\n  add_identifier buffer "rune";/' \
        "$work/$core" ;;
    endian)
      perl -0pi -e 's/add_u8 buffer \(\(value lsr 8\) land 0xff\);\n  add_u8 buffer \(value land 0xff\)/add_u8 buffer (value land 0xff);\n  add_u8 buffer ((value lsr 8) land 0xff)/' \
        "$work/$core" ;;
    digest)
      perl -0pi -e 's/Buffer\.add_string buffer \(digest payload\);/Buffer.add_string buffer empty_digest;/' \
        "$work/$core" ;;
    payload)
      perl -0pi -e 's/Buffer\.add_string buffer payload;\n  Buffer\.contents buffer/Buffer.add_string buffer "";\n  Buffer.contents buffer/' \
        "$work/$core" ;;
    default-selection)
      perl -0pi -e 's/if profile <> profile_id then Error 4/if profile = "" then Error 4/' \
        "$work/$core" ;;
    ambient)
      perl -0pi -e 's/\[ context\.tool; empty_digest; empty_digest;/[ context.tool; context.tool; empty_digest;/' \
        "$work/$core" ;;
    refusal)
      perl -0pi -e 's/\| Error ordinal -> refuse ordinal/| Error ordinal -> refuse (if ordinal = ordinal then 1 else ordinal)/g' \
        "$work/$core" ;;
    bound)
      perl -0pi -e 's/let max_input = 262144/let max_input = 262145/' \
        "$work/$core" ;;
    partial-publication)
      perl -0pi -e 's/Sys\.file_exists path \|\|/false ||/; s/Unix\.link temporary path/Unix.rename temporary path/' \
        "$work/$core" ;;
    *) echo "unknown mutant $label" >&2; exit 1 ;;
  esac
  test "$(shasum -a 256 "$work/$core" | awk '{print $1}')" != "$core_before"
  (cd "$work/src/ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe \
    ./p1/invoke.exe ./p1/byte_chunk_materialize_v4_cli.exe) \
    >"$tmp/$label.build.out" 2>"$tmp/$label.build.err"
  set +e
  RUNE_ROOT="$work" "$work/$focused" \
    >"$tmp/$label.test.out" 2>"$tmp/$label.test.err"
  status=$?
  set -e
  if [ "$status" -eq 0 ]; then
    echo "SURVIVED $label" >&2
    exit 1
  fi
  printf 'MUTANT %s KILLED status=%s\n' "$label" "$status"
}

printf 'ARCHIVE commit=%s sha256=%s core=%s focused=%s\n' \
  "$commit" "$archive_sha" "$core_before" "$focused_before"
for label in required-field field-order endian digest payload default-selection \
  ambient refusal bound partial-publication; do
  mutate "$label"
done

test "$(shasum -a 256 "$root/$core" | awk '{print $1}')" = "$core_before"
test "$(shasum -a 256 "$root/$focused" | awk '{print $1}')" = "$focused_before"
printf 'RESTORED core=%s focused=%s\n' "$core_before" "$focused_before"
