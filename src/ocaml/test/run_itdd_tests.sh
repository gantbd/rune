#!/bin/sh
# Instrumented TDD (ITDD) activity-frame and routing regression.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
MACHINE="${ITDD_MACHINE:-$ROOT/fsm/instrumented-tdd.machine.rune}"
TDD_MACHINE="${TDD_MACHINE:-$ROOT/fsm/test-driven-change.machine.rune}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
STRIDE_ROLE="${STRIDE_ROLE:-$ROOT/sme/security.stride.grounding.rune}"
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

echo "instrumented TDD tests"
echo "  machine: $MACHINE"
echo

if [ -f "$MACHINE" ] && "$SCRY" "$MACHINE" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  machine is present and scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL machine is absent or scry-invalid"
fi

expect_contains "names the canonical ITDD machine" "$MACHINE" \
  "(machine instrumented-tdd"
expect_contains "tests define the end state" "$MACHINE" \
  "tests define the required observable end state"
expect_contains "instrumentation measures pathways" "$MACHINE" \
  "instrumentation measures the pathway or pathways"
expect_contains "telemetry cannot replace the test oracle" "$MACHINE" \
  "path evidence cannot waive or weaken an end-state assertion"
expect_contains "instrumentation follows real production boundaries" "$MACHINE" \
  "production-representative boundaries"
expect_contains "path evidence preserves causal correlation" "$MACHINE" \
  "causal correlation"
expect_contains "behavior failures revise implementation" "$MACHINE" \
  "(from validation) (to implementation) (emit behavior-revise)"
expect_contains "measurement failures revise instrumentation" "$MACHINE" \
  "(from validation) (to instrumentation) (emit measurement-revise)"
expect_contains "unexpected valid paths reframe the model" "$MACHINE" \
  "(from validation) (to framing) (emit path-reframe)"
expect_contains "completion requires end-state and pathway evidence" "$MACHINE" \
  "both the end-state assertion and the pathway assessment pass"
expect_contains "declares the narrow observability route" "$TRIGGERS" \
  "(rule instrumenting-test-pathways observability)"
expect_contains "declares a separate tester oracle route" "$TRIGGERS" \
  "(rule test-oracle-design tester)"
expect_contains "ITDD framing routes security test design for any code" "$MACHINE" \
  "(context architecture-flow-review test-oracle-design instrumenting-test-pathways security-test-design)"
expect_contains "ITDD validation revisits security tests" "$MACHINE" \
  "(context claiming-completion test-oracle-design instrumenting-test-pathways security-test-design)"
expect_contains "framing checks all six STRIDE categories" "$MACHINE" \
  "Spoofing, Tampering, Repudiation, Information Disclosure, Denial of Service, and Elevation of Privilege"
expect_contains "red tests include identified security threats" "$MACHINE" \
  "threat-derived regression tests"
expect_contains "completion bars unresolved introduced threats" "$MACHINE" \
  "no introduced threat lacks a passing countermeasure test and adversarial challenge"
expect_contains "a missing threat returns to framing" "$MACHINE" \
  "validation classified a framing or threat-model failure"
expect_contains "security evidence gates live verification" "$MACHINE" \
  "validation's outcomes hold and end-state, path, and security claims pass"
expect_contains "live verification exercises applicable threat cases" "$MACHINE" \
  "applicable threat-derived tests through the real entry point"
expect_contains "security test design routes security and STRIDE grounding" "$TRIGGERS" \
  "(rule security-test-design security security.stride)"

if [ -f "$STRIDE_ROLE" ] && "$SCRY" "$STRIDE_ROLE" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  STRIDE grounding is present and scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL STRIDE grounding is absent or scry-invalid"
fi

if [ -f "$TDD_MACHINE" ] && "$SCRY" "$TDD_MACHINE" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  canonical TDD machine is present and scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL canonical TDD machine is absent or scry-invalid"
fi

out="$($FOLD_CHECK "$TRIGGERS" security-test-design --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "security.stride" && printf '%s' "$out" | grep -Fq "security"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold_check resolves security and STRIDE\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL security-test-design route: exit ${rc}; output: ${out}"
fi

expect_contains "names the canonical TDD machine" "$TDD_MACHINE" \
  "(machine test-driven-change"
expect_contains "plain TDD is the explicit low-path-value choice" "$TDD_MACHINE" \
  "pathway evidence would not affect a decision"
expect_contains "ITDD is presumptive when pathway uncertainty is material" "$MACHINE" \
  "ITDD is the presumptive frame when pathway uncertainty is material"

out="$($FOLD_CHECK "$TRIGGERS" instrumenting-test-pathways --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -Fxq "instrumenting-test-pathways: observability"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold_check resolves observability only\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL ITDD route: exit ${rc}; output: ${out}"
fi

echo
echo "instrumented TDD: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
