#!/bin/sh
# config-grammar tests (rune/req/config.md).
#
# validate_config already exists in scry.ml (ADR-0174) and already
# works; this suite backfills real test coverage that never existed —
# confirmed by direct search before writing anything (no fixture, no
# suite, anywhere in this repo). Not a red-first TDD cycle (there's no
# new behavior to drive red); a coverage backfill for existing,
# previously untested structural validation. See rune/req/config.md's
# own "Implementation record" section.
#
# Exit 0 on all-pass; exit 1 on any-fail.
#
# Invoked by `dune runtest` via the `(rule (alias runtest))` stanza in
# src/ocaml/test/dune.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRY="${SCRY:-$HERE/../_build/default/scry.exe}"
FIX="$HERE/fixtures/config-grammar"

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

echo "config-grammar tests (rune/req/config.md)"
echo "  scry: $SCRY"
echo "  fixtures: $FIX"
echo

expect_accept "the minimal legal config rune (one section, one key/value)" "$FIX/valid-minimal.config.rune"
expect_accept "a config rune with multiple sections, nested clauses" "$FIX/valid-multi-section-nested.config.rune"
expect_accept "a section whose child is a bare value atom, not a sub-list" "$FIX/valid-leaf-value-atom.config.rune"
expect_reject "a rune not headed by 'config' is refused" "$FIX/reject-wrong-head.config.rune" "rule=suffix-mismatch"
expect_reject "an empty list clause is refused" "$FIX/reject-empty-list-clause.config.rune" "rule=clause-empty"
expect_reject "a clause headed by a list, not an atom, is refused" "$FIX/reject-list-headed-clause.config.rune" "rule=clause-list-headed"

echo
echo "config-grammar: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf "%b\n" "$FAILS"
  exit 1
fi
exit 0
