#!/bin/sh
# Data lifecycle grounding and routing regression.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
ROLE="${DATA_LIFECYCLE_ROLE:-$ROOT/sme/data-lifecycle.grounding.rune}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
PASS=0
FAIL=0
FAILS=""

expect_contains() {
  desc="$1"
  file="$2"
  needle="$3"
  if grep -Fq "$needle" "$file" 2>/dev/null; then
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: missing '${needle}'"
  fi
}

expect_contains "distinguishes catalog identity retirement" "$ROLE" "catalog tombstone"
expect_contains "distinguishes payload collection" "$ROLE" "payload collection"
expect_contains "separates physical sanitization" "$ROLE" "media sanitization"
expect_contains "tracks derivative copies" "$ROLE" "derivative copies"
expect_contains "honors legal holds" "$ROLE" "legal hold"
expect_contains "discloses external providers" "$ROLE" "external provider"
expect_contains "scopes erasure claims" "$ROLE" "erasure claim"
expect_contains "names disposition authority" "$ROLE" "disposition authority"
expect_contains "declares the narrow lifecycle route" "$TRIGGERS" \
  "(rule data-lifecycle-decision data data-lifecycle)"

out="$($FOLD_CHECK "$TRIGGERS" data-lifecycle-decision --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "data-lifecycle-decision: data, data-lifecycle"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold_check resolves data-lifecycle-decision\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL live fold_check route: exit ${rc}; output: ${out}"
fi

echo
echo "data lifecycle grounding: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
