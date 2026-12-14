#!/bin/sh
# Native semantic-effect grammar tests (rune/req/semantic-effects.md).

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRY="${SCRY:-$HERE/../_build/default/scry.exe}"
FIX="$HERE/fixtures/semantic-effects"
PASS=0
FAIL=0
FAILS=""

expect_accept() {
  desc="$1"; file="$2"
  if "$SCRY" "$file" >/dev/null 2>&1; then
    PASS=$((PASS + 1)); printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1)); FAILS="${FAILS}\n  FAIL ${desc}: expected acceptance (${file})"
    "$SCRY" "$file" 2>&1 | sed 's/^/         /'
  fi
}

expect_reject() {
  desc="$1"; file="$2"; needle="$3"
  out="$("$SCRY" "$file" 2>&1)"; rc=$?
  if [ $rc -eq 0 ]; then
    FAIL=$((FAIL + 1)); FAILS="${FAILS}\n  FAIL ${desc}: expected rejection (${file})"
  elif printf '%s' "$out" | grep -q "$needle"; then
    PASS=$((PASS + 1)); printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1)); FAILS="${FAILS}\n  FAIL ${desc}: error omitted '${needle}'"
    printf '%s\n' "$out" | sed 's/^/         /'
  fi
}

echo "semantic-effect grammar tests (rune/req/semantic-effects.md)"
expect_accept "closed read and elevation declarations" "$FIX/valid.machine.rune"
expect_reject "duplicate read declarations" "$FIX/reject-duplicate-read.machine.rune" "rule=semantic-read-twice"
expect_reject "unknown read child" "$FIX/reject-unknown-read-child.machine.rune" "rule=unknown-clause"
expect_reject "missing required read child" "$FIX/reject-missing-required.machine.rune" "rule=semantic-child-count"
expect_reject "duplicate read child" "$FIX/reject-duplicate-child.machine.rune" "rule=semantic-child-count"
expect_reject "out-of-range limit" "$FIX/reject-limit.machine.rune" "rule=semantic-limit-range"
expect_reject "oversized tag" "$FIX/reject-long-tag.machine.rune" "Identifier bound exceeded"
expect_reject "unsorted tags" "$FIX/reject-unsorted-tags.machine.rune" "rule=semantic-tags-invalid"
expect_reject "elevation requires explicit Maybe" "$FIX/reject-inherited-maybe.machine.rune" "rule=semantic-tier-missing"
expect_reject "elevation rejects an unknown scope" "$FIX/reject-scope.machine.rune" "rule=semantic-scope-shape"
expect_reject "signals cannot read semantic state" "$FIX/reject-signal-read.machine.rune" "rule=semantic-read-not-executable"

echo "semantic-effects: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then printf "%b\n" "$FAILS"; exit 1; fi
exit 0
