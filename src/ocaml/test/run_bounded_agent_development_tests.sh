#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd -P)
root=$(CDPATH= cd -- "$here/../../.." && pwd -P)
machine="$root/fsm/bounded-agent-development.machine.rune"
scry="$root/bin/scry"
path_check="$root/bin/machine_path_check"
corpus_check="$root/bin/corpus_check"
smith="$root/src/rust/target/debug/smith"
scratch=$(mktemp -d "/private/tmp/rune-bounded-agent-development.XXXXXX")

cleanup() {
  rm -rf "$scratch"
}
trap cleanup EXIT HUP INT TERM

"$scry" "$machine" >"$scratch/machine.ir"
"$corpus_check" "$root/sme/triggers.fold.rune" "$root/sme" "$machine"
"$path_check" "$machine" accepted \
  ensemble-fit-reviewed machine-validated changeset-proposed \
  candidate-frozen verification-recorded human-review

"$smith" compile "$machine" --target markdown --scry "$scry" \
  >"$scratch/machine.md"
"$smith" roundtrip "$machine" --target markdown --scry "$scry"

if "$smith" compile "$machine" --target rust --scry "$scry" \
  >"$scratch/machine.rs" 2>"$scratch/refusal.err"; then
  echo 'FAIL: Smith emitted an unqualified executable projection' >&2
  exit 1
fi
if [ -s "$scratch/machine.rs" ]; then
  echo 'FAIL: Smith wrote executable bytes before refusal' >&2
  exit 1
fi
for semantic in executable-source-ir-provenance transition-precondition-evaluation; do
  if ! grep -q "$semantic" "$scratch/refusal.err"; then
    echo "FAIL: Smith refusal omitted $semantic" >&2
    exit 1
  fi
done

echo 'PASS: bounded agent development machine is grounded, path-complete, presentation-lossless, and executable-fail-closed'
