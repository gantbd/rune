#!/bin/sh
# User-acceptance-driven development activity-frame regression.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
MACHINE="${UADD_MACHINE:-$ROOT/fsm/user-acceptance-driven-development.machine.rune}"
SCRY="${SCRY:-$ROOT/bin/scry}"
PASS=0
FAIL=0
FAILS=""

expect_contains() {
  desc="$1"
  needle="$2"
  if grep -Fq "$needle" "$MACHINE" 2>/dev/null; then
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: missing '${needle}'"
  fi
}

echo "user-acceptance-driven development tests"
if [ -f "$MACHINE" ] && "$SCRY" "$MACHINE" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  machine is scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL machine is absent or scry-invalid"
fi
expect_contains "names user acceptance as the driver" '(machine user-acceptance-driven-development'
expect_contains "begins by framing the user outcome" '(initial acceptance-framing)'
expect_contains "names the acceptance authority" 'acceptance authority'
expect_contains "formulates reviewable criteria" '(from acceptance-framing) (to acceptance-design)'
expect_contains "verification precedes the user's attack challenge" '(from verification) (to adversarial-validation)'
expect_contains "user attack challenge precedes findings triage" '(from adversarial-validation) (to finding-triage)'
expect_contains "findings triage precedes acceptance review" '(from finding-triage) (to user-review)'
expect_contains "feedback can revise acceptance criteria" '(from user-review) (to acceptance-design)'
expect_contains "feedback can revise implementation" '(from user-review) (to implementation)'
expect_contains "changed user goal returns to framing" '(from user-review) (to acceptance-framing)'
expect_contains "only explicit acceptance closes" '(from user-review) (to completion)'
expect_contains "acceptance cannot be inferred from green tests" 'green tests do not impersonate user acceptance'
expect_contains "unavailable reviewer leaves acceptance pending" 'unavailable reviewer leaves the slice pending, not complete'
expect_contains "STRIDE applies to any code" 'security-test-design'
expect_contains "introduced threats block closure" 'no introduced threat lacks a passing countermeasure test'
expect_contains "completion checks route" '(context claiming-completion'

echo "user-acceptance-driven development: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
