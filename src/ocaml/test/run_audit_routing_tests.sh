#!/bin/sh
# Retrospective implementation-audit routing regression.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
PASS=0
FAIL=0
FAILS=""

if grep -Fq "(rule reviewing-implementation-history historian)" "$TRIGGERS"; then
  PASS=$((PASS + 1))
  printf '  ok  declares the narrow implementation-history route\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL missing reviewing-implementation-history route"
fi

out="$($FOLD_CHECK "$TRIGGERS" reviewing-implementation-history --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "reviewing-implementation-history: historian"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold_check resolves only historian\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL audit route: exit ${rc}; output: ${out}"
fi

echo
echo "audit routing: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
