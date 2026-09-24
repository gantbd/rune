#!/bin/sh
# Terminal-UI grounding and routing regression.
#
# The shared terminal-ui-code route must surface the domain constraints that
# repeatedly shaped real Axon work: cell width, grapheme-safe operations,
# logical source order, styled-span integrity, application-owned selection,
# explicit input ownership, and source-snapshot invalidation.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
UI_TUI="${UI_TUI:-$ROOT/sme/ui.tui.grounding.rune}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
PASS=0
FAIL=0
FAILS=""

expect_contains() {
  desc="$1"
  file="$2"
  needle="$3"
  if grep -Fq "$needle" "$file"; then
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: missing '${needle}'"
  fi
}

expect_contains "grounds terminal-cell display geometry" "$UI_TUI" \
  "terminal-cell display width"
expect_contains "grounds extended grapheme boundaries" "$UI_TUI" \
  "extended grapheme clusters"
expect_contains "preserves logical source order" "$UI_TUI" \
  "logical source order"
expect_contains "preserves styled-span integrity" "$UI_TUI" \
  "styled spans"
expect_contains "distinguishes application-owned selection" "$UI_TUI" \
  "application-owned selection"
expect_contains "names the active input owner" "$UI_TUI" \
  "active input owner"
expect_contains "requires source snapshot invalidation" "$UI_TUI" \
  "source snapshot"
expect_contains "declares the narrow shared route" "$TRIGGERS" \
  "(rule terminal-ui-code ui.tui)"

out="$($FOLD_CHECK "$TRIGGERS" terminal-ui-code --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "ui.tui"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold_check resolves terminal-ui-code to ui.tui\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL live fold_check route: exit ${rc}; output: ${out}"
fi

echo
echo "TUI grounding boundary: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
