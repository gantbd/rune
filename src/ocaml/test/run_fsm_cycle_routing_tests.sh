#!/bin/sh
# FSM cycle-shape grounding route regression.
#
# A real Axon machine-authoring slice needed PDCA/SDCA to decide whether its
# graph was a bounded generative cycle or a continuous standard-maintenance
# loop. The grounding existed, but no trigger selected it; this test preserves
# the narrow decision-point route that repairs that interaction gap.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
SCRY="${SCRY:-$ROOT/bin/scry}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
PASS=0
FAIL=0
FAILS=""

echo "FSM cycle-shape routing tests"
echo "  triggers: $TRIGGERS"
echo

if "$SCRY" "$TRIGGERS" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  trigger table is scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL trigger table is not scry-valid"
fi

out="$($FOLD_CHECK "$TRIGGERS" choosing-fsm-cycle-shape --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "pdca-sdca"; then
  PASS=$((PASS + 1))
  printf '  ok  cycle-shape decisions resolve pdca-sdca\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL cycle-shape route: exit ${rc}; output: ${out}"
fi

if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "1 unique role(s)"; then
  PASS=$((PASS + 1))
  printf '  ok  cycle-shape route remains narrow\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL cycle-shape route is not exactly one role: ${out}"
fi

echo
echo "FSM cycle-shape routing: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
