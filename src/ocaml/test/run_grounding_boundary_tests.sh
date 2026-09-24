#!/bin/sh
# SME/FSM responsibility boundary regression.
#
# Domain grounding may describe construction invariants and validation
# evidence. It must not prescribe activity ordering such as red-before-green;
# that control flow belongs to a selected FSM. This test guards the generic
# engineering role because it is broadly routed and therefore the easiest
# place for procedural framing to leak back into SME content.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ENGINEERING_GROUNDING="${ENGINEERING_GROUNDING:-$HERE/../../../sme/engineering.grounding.rune}"
PASS=0
FAIL=0
FAILS=""

expect_contains() {
  desc="$1"
  needle="$2"
  if grep -Fq "$needle" "$ENGINEERING_GROUNDING"; then
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: missing '${needle}'"
  fi
}

expect_absent() {
  desc="$1"
  needle="$2"
  if grep -Fq "$needle" "$ENGINEERING_GROUNDING"; then
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: found prohibited '${needle}'"
  else
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  fi
}

echo "grounding responsibility boundary tests"
echo "  engineering grounding: $ENGINEERING_GROUNDING"
echo

expect_contains "engineering retains information-hiding domain grounding" \
  "information-hiding boundaries"
expect_contains "engineering retains real-entry verification grounding" \
  "real entry point"
expect_contains "engineering retains exact-duplication restraint" \
  "duplication is confirmed exact"
expect_contains "engineering concern remains a two-atom domain pair" \
  "(concern software-construction software-validation)"

expect_absent "SME does not prescribe test-first ordering" \
  "write tests before code"
expect_absent "SME does not claim test-first as its domain" \
  "test-first development"
expect_absent "SME does not prescribe machine-to-code activity flow" \
  "generate implementation from .machine.rune"
expect_absent "SME does not own the TDD concern" \
  "test-driven-development"
expect_absent "SME does not cite the activity-frame source" \
  "Beck-2003"

echo
echo "grounding responsibility boundary: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
