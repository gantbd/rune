#!/bin/sh
# citation-grammar tests (rune/req/citation-structuring.md).
#
# scry's grounding dialect currently accepts (foundations ...)/(standards ...)
# as flat lists of opaque strings. This suite is TDD red by design: it
# specifies the replacement (citation KEY (rationale ...)?) sub-form before
# validate_grounding is changed to require it. See
# rune/req/citation-structuring.md's "Component Requirements" for why: key
# stays a single opaque string (no full bibliographic schema — no stated use
# case justified one), rationale is optional (90% of the real corpus's
# citations are bare key-only, measured directly).
#
# Exit 0 on all-pass; exit 1 on any-fail.
#
# Invoked by `dune runtest` via the `(rule (alias runtest))` stanza in
# src/ocaml/test/dune.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRY="${SCRY:-$HERE/../_build/default/scry.exe}"
FIX="$HERE/fixtures/citation-grammar"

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

echo "citation-grammar tests (rune/req/citation-structuring.md)"
echo "  scry: $SCRY"
echo "  fixtures: $FIX"
echo

expect_accept "bare key, no rationale" "$FIX/valid-bare-key.grounding.rune"
expect_accept "key with explicit rationale" "$FIX/valid-with-rationale.grounding.rune"
expect_reject "old-style bare string (no citation wrapper) is refused" "$FIX/reject-bare-string.grounding.rune" "citation"
expect_reject "citation with no key is refused" "$FIX/reject-empty-key.grounding.rune" "citation"
expect_reject "citation with empty rationale is refused" "$FIX/reject-empty-rationale.grounding.rune" "rationale"
expect_reject "citation with unknown sub-clause is refused" "$FIX/reject-unknown-subclause.grounding.rune" "citation"

echo
echo "citation-grammar: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf "%b\n" "$FAILS"
  exit 1
fi
exit 0
