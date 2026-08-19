#!/bin/sh
# fold_check tests (rune/req/folding.md).
#
# Real invocations against real fixture files — a fold rune (reusing
# valid-multi-rule.fold.rune, already scry-verified by the fold-grammar
# suite) and dedicated, isolated role stubs under fixtures/fold-grammar/
# roles/ — not the real rune/sme corpus, so this suite doesn't break if
# that corpus changes (the same reasoning dendrite's own
# test/fixtures/lattice/ already documents for the identical choice).
#
# Exit 0 on all-pass; exit 1 on any-fail.
#
# Invoked by `dune runtest` via the `(rule (alias runtest))` stanza in
# src/ocaml/test/dune.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
FOLD_CHECK="${FOLD_CHECK:-$HERE/../../../bin/fold_check}"
FIX="$HERE/fixtures/fold-grammar"
ROLES="$FIX/roles"

PASS=0
FAIL=0
FAILS=""

# expect_contains DESC NEEDLE ARGS... — asserts exit 0 and stdout contains NEEDLE
expect_contains() {
  desc="$1"; needle="$2"; shift 2
  out="$("$FOLD_CHECK" "$@" --roles-dir "$ROLES" 2>&1)"
  rc=$?
  if [ $rc -ne 0 ]; then
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: exited $rc, expected 0"
    printf '%s\n' "$out" | sed 's/^/         /'
  elif printf '%s' "$out" | grep -q "$needle"; then
    PASS=$((PASS + 1))
    printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: output did not contain '${needle}'"
    printf '%s\n' "$out" | sed 's/^/         /'
  fi
}

expect_die() {
  desc="$1"; needle="$2"; shift 2
  out="$("$FOLD_CHECK" "$@" --roles-dir "$ROLES" 2>&1)"
  rc=$?
  if [ $rc -eq 0 ]; then
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: exited 0, expected a real error"
  elif printf '%s' "$out" | grep -q "$needle"; then
    PASS=$((PASS + 1))
    printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: error did not contain '${needle}'"
    printf '%s\n' "$out" | sed 's/^/         /'
  fi
}

echo "fold_check tests (rune/req/folding.md)"
echo "  fold_check: $FOLD_CHECK"
echo "  fixtures: $FIX"
echo

expect_contains "a matched tag resolves its own real roles" \
  "security" "$FIX/valid-multi-rule.fold.rune" data-handling

expect_contains "a matched tag with multiple roles resolves all of them" \
  "engineering, rigor" "$FIX/valid-multi-rule.fold.rune" tdd-request

expect_contains "two tags in one call union into one summary" \
  "3 unique role(s)" "$FIX/valid-multi-rule.fold.rune" data-handling tdd-request

expect_contains "an unmatched tag is not an error — it's informative, nothing folds in" \
  "no rule" "$FIX/valid-multi-rule.fold.rune" totally-unrecognized-tag

expect_die "a role a matched rule names but that doesn't resolve to a real file is a real error" \
  "does not resolve" "$FIX/unresolvable-role.fold.rune" some-tag

echo
echo "fold_check: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf "%b\n" "$FAILS"
  exit 1
fi
exit 0
