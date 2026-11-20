#!/bin/sh
# Shared BDD and instrumented-BDD activity-frame and routing regression.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
BDD="${BDD_MACHINE:-$ROOT/fsm/behavior-driven-development.machine.rune}"
IBDD="${IBDD_MACHINE:-$ROOT/fsm/instrumented-bdd.machine.rune}"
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

expect_valid() {
  desc="$1"
  file="$2"
  if [ -f "$file" ] && "$SCRY" "$file" >/dev/null 2>&1; then
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: absent or scry-invalid"
  fi
}

echo "behavior-driven development tests"
expect_valid "BDD machine is valid" "$BDD"
expect_valid "instrumented BDD machine is valid" "$IBDD"
expect_contains "BDD begins with discovery" "$BDD" "(initial discovery)"
expect_contains "BDD turns discovery into formulation" "$BDD" "(from discovery) (to formulation)"
expect_contains "BDD automates a red scenario before implementation" "$BDD" "(from red-scenario) (to implementation)"
expect_contains "BDD returns a wrong example to formulation" "$BDD" "(from validation) (to formulation)"
expect_contains "BDD checks security design" "$BDD" "security-test-design"
expect_contains "BDD blocks introduced vulnerabilities at completion" "$BDD" "no introduced threat lacks a passing countermeasure test"
expect_contains "instrumented BDD preserves discovery and formulation" "$IBDD" "(from discovery) (to formulation)"
expect_contains "instrumented BDD distinguishes scenario and pathway oracles" "$IBDD" "scenario outcome is the oracle; instrumentation is independent pathway evidence"
expect_contains "instrumented BDD revises measurement separately" "$IBDD" "(from validation) (to instrumentation) (emit measurement-revise)"
expect_contains "instrumented BDD reframes an incomplete model" "$IBDD" "(from validation) (to formulation) (emit model-reframe)"
expect_contains "instrumented BDD checks security design" "$IBDD" "security-test-design"
expect_contains "instrumented BDD blocks introduced vulnerabilities" "$IBDD" "no introduced threat lacks a passing countermeasure test"
expect_contains "behavior example design routes domain and UX" "$TRIGGERS" \
  "(rule behavior-example-design domain-expert user-experience)"
expect_contains "scenario oracle separately routes tester" "$TRIGGERS" \
  "(rule test-oracle-design tester)"

out="$($FOLD_CHECK "$TRIGGERS" behavior-example-design --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -Fxq "behavior-example-design: domain-expert, user-experience"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold resolves behavior example roles\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL behavior-example-design route: exit ${rc}; output: ${out}"
fi

echo "behavior-driven development: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
