#!/bin/sh
# scry filename shape-suffix gate tests (ADR-0280).
#
# Runs scry against the fixtures and asserts accept/reject per the brief.
# Exit 0 on all-pass; exit 1 on any-fail.
#
# Path conventions:
#   - SCRY: the scry binary; defaults to the private kernel ../_build/default/scry.exe
#   - FIX:  the fixtures dir relative to this script
#
# Invoked by `dune runtest` via the `(rule (alias runtest))` stanza in
# src/ocaml/test/dune.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRY="${SCRY:-$HERE/../_build/default/scry.exe}"
FIX="$HERE/fixtures/0280-suffix-validation"

PASS=0
FAIL=0
FAILS=""

expect_accept() {
  desc="$1"
  file="$2"
  if "$SCRY" "$file" >/dev/null 2>&1; then
    PASS=$((PASS + 1))
    printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: scry rejected an expected-accept fixture (${file})"
    "$SCRY" "$file" 2>&1 | sed 's/^/         /'
  fi
}

expect_reject() {
  desc="$1"
  file="$2"
  needle="$3"
  out="$("$SCRY" "$file" 2>&1)"
  rc=$?
  if [ $rc -eq 0 ]; then
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: scry accepted an expected-reject fixture (${file})"
  elif printf '%s' "$out" | grep -q "$needle"; then
    PASS=$((PASS + 1))
    printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: scry rejected but error did not contain '${needle}'"
    printf '%s\n' "$out" | sed 's/^/         /'
  fi
}

echo "ADR-0280 scry filename shape-suffix gate tests"
echo "  scry: $SCRY"
echo "  fixtures: $FIX"
echo

expect_accept "01 bare .rune with (machine …) — accepted (transition window)" \
  "$FIX/01-bare-machine-accepted.rune"

expect_accept "02 .machine.rune with (machine …) — accepted" \
  "$FIX/02-typed-machine-accepted.machine.rune"

expect_reject "03 .machine.rune with (realm …) — rejected" \
  "$FIX/03-typed-machine-mismatch-realm-body.machine.rune" \
  'filename suffix "machine" does not match parsed form "(realm'

expect_accept "04 .realm.rune with (realm …) — accepted" \
  "$FIX/04-typed-realm-accepted.realm.rune"

expect_reject "05 .realm.rune with (machine …) — rejected" \
  "$FIX/05-typed-realm-mismatch-machine-body.realm.rune" \
  'filename suffix "realm" does not match parsed form "(machine'

expect_accept "06 .world.rune with (world …) — accepted" \
  "$FIX/06-typed-world-accepted.world.rune"

expect_reject "07 .audit.rune unknown suffix — rejected with rename-or-extend guidance" \
  "$FIX/07-unknown-suffix-rejected.audit.rune" \
  'is not a recognized rune shape'

expect_accept "08 multi-dot .cycles.0001.machine.rune — rightmost segment used as suffix" \
  "$FIX/08-multidot-typed-accepted.cycles.0001.machine.rune"

echo
echo "summary: $PASS pass, $FAIL fail"
if [ $FAIL -gt 0 ]; then
  printf 'failures:%s\n' "$FAILS"
  exit 1
fi
exit 0
