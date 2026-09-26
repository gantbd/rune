#!/bin/sh
# Test-harness engineering grounding and routing regression.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
GROUNDING="${GROUNDING:-$ROOT/sme/test-harness-engineering.grounding.rune}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
SCRY="${SCRY:-$ROOT/bin/scry}"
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

echo "test-harness engineering grounding tests"
echo "  grounding: $GROUNDING"
echo

if [ -f "$GROUNDING" ] && "$SCRY" "$GROUNDING" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  grounding is present and scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL grounding is absent or scry-invalid"
fi

for surface in Recognize Ambient Ask Constrain Challenge Probe Conclude Escalate Reference; do
  expect_contains "exposes ${surface} surface" "$GROUNDING" "${surface}:"
done

expect_contains "requires declared hermetic dependencies" "$GROUNDING" \
  "declared dependency"
expect_contains "rejects sleeping as synchronization" "$GROUNDING" \
  "sleep is not synchronization"
expect_contains "separates readiness from process existence" "$GROUNDING" \
  "readiness is not process existence"
expect_contains "owns dynamic ports at the launcher" "$GROUNDING" \
  "bind port zero"
expect_contains "isolates fixture namespaces" "$GROUNDING" \
  "unique fixture namespace"
expect_contains "proves teardown" "$GROUNDING" \
  "teardown is an assertion"
expect_contains "detects stale processes" "$GROUNDING" \
  "stale process"
expect_contains "preserves real-boundary fidelity" "$GROUNDING" \
  "real production boundary"
expect_contains "uses bounded condition-based waiting" "$GROUNDING" \
  "bounded deadline"
expect_contains "declares the narrow route" "$TRIGGERS" \
  "(rule designing-test-harness test-harness-engineering)"

out="$($FOLD_CHECK "$TRIGGERS" designing-test-harness --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "test-harness-engineering" && printf '%s' "$out" | grep -Fq "1 unique role(s)"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold_check resolves only test-harness-engineering\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL test-harness route: exit ${rc}; output: ${out}"
fi

echo
echo "test-harness engineering grounding: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
