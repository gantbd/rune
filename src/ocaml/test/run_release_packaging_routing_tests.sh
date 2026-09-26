#!/bin/sh
# A real release-artifact decision must recall the existing packaging SME.

set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"

actual="$($FOLD_CHECK "$TRIGGERS" release-packaging-decision --roles-dir "$ROOT/sme" | sed -n '1p')"
expected="release-packaging-decision: packaging"

if [ "$actual" != "$expected" ]; then
  printf "FAIL: expected '%s', got '%s'\n" "$expected" "$actual" >&2
  exit 1
fi

printf 'PASS: release packaging decisions route exactly to packaging\n'
