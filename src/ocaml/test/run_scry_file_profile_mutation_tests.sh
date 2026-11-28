#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
production="$root/src/ocaml/scry.ml"
baseline=$(shasum -a 256 "$production" | awk '{print $1}')

run_mutant() {
  label=$1
  expression=$2
  suite=$3
  case_root="$tmp/$label"
  mkdir "$case_root"
  git -C "$root" archive HEAD | tar -x -C "$case_root"
  candidate="$case_root/src/ocaml/scry.ml"
  before=$(shasum -a 256 "$candidate" | awk '{print $1}')
  perl -0pi -e "$expression" "$candidate"
  after=$(shasum -a 256 "$candidate" | awk '{print $1}')
  test "$before" != "$after"
  set +e
  RUNE_ROOT="$case_root" sh "$case_root/src/ocaml/test/$suite" \
    >"$tmp/$label.out" 2>"$tmp/$label.err"
  mutant_status=$?
  set -e
  if test "$mutant_status" -eq 0; then
    echo "SURVIVED Scry mutant: $label" >&2
    exit 1
  fi
  test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
  printf 'KILLED %s\n' "$label"
}

run_mutant bypass-semantic-taxonomy \
  's/if cli_stage0_law = None then check_public_atom_taxonomy sexp;/if cli_stage0_law = None then ();/' \
  run_scry_file_profile_v1_tests.sh
run_mutant weaken-identifier-bound \
  's/size = 0 \|\| size > 128/size = 0 || size > 8194/' \
  run_scry_file_profile_v1_tests.sh
run_mutant shrink-hex-transport \
  's/if size > 8194 \|\| size mod 2/if size > 8192 || size mod 2/' \
  run_weave_bcm4_dev_v1_tests.sh
run_mutant weaken-source-bound \
  's/let public_source_limit = 131_072/let public_source_limit = 131_073/' \
  run_scry_file_profile_v1_tests.sh
run_mutant weaken-digest-length \
  's/String.length value <> 64/String.length value > 65/' \
  run_scry_file_profile_v1_tests.sh
run_mutant weaken-decimal-canonical \
  's/let canonical = size = 1 || (size > 1 && value.\[0\] <> '\''0'\'') in/let canonical = true in/' \
  run_scry_file_profile_v1_tests.sh
run_mutant weaken-quoted-string-bound \
  's/> 8192/> 8193/g' \
  run_scry_file_profile_v1_tests.sh
run_mutant omit-digest-role \
  's/; "source-sha256"//' \
  run_scry_file_profile_v1_tests.sh
run_mutant omit-decimal-role \
  's/"version"; "work"/"work"/' \
  run_scry_file_profile_v1_tests.sh
run_mutant omit-quoted-role \
  's/; "scope" \]/ ]/' \
  run_scry_file_profile_v1_tests.sh

test "$(shasum -a 256 "$production" | awk '{print $1}')" = "$baseline"
sh "$root/src/ocaml/test/run_scry_file_profile_v1_tests.sh" >/dev/null
echo 'PASS Scry high-value mutants killed and exact source restored'
