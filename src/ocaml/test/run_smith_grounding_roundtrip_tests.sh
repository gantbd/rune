#!/bin/sh
# Smith lossless roundtrip coverage for Scry-valid grounding runes.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SMITH="${SMITH:-$ROOT/bin/smith}"
SCRY="${SCRY:-$ROOT/bin/scry}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
if [ "${GROUNDINGS+x}" != x ]; then
  GROUNDINGS="$({
    awk -v root="$ROOT" '/^  \(rule / {
      for (i = 3; i <= NF; i++) {
        gsub(/[()]/, "", $i)
        if ($i != "") print root "/sme/" $i ".grounding.rune"
      }
    }' "$TRIGGERS"
  } | sort -u)"
fi
GROUNDING="$ROOT/sme/context-engineering.grounding.rune"
MACHINES="${MACHINES:-$ROOT/fsm/test-driven-change.machine.rune $ROOT/fsm/instrumented-tdd.machine.rune $ROOT/fsm/behavior-driven-development.machine.rune $ROOT/fsm/instrumented-bdd.machine.rune $ROOT/fsm/user-acceptance-driven-development.machine.rune $ROOT/fsm/idea-storming.machine.rune $ROOT/fsm/safe-refactoring.machine.rune $ROOT/fsm/refinement.machine.rune $ROOT/fsm/diagnose-and-localize.machine.rune $ROOT/fsm/decision-cycle.machine.rune $ROOT/fsm/migration-cutover.machine.rune $ROOT/fsm/incident-learning.machine.rune}"
PASS=0
FAIL=0
FAILS=""

echo "Smith grounding roundtrip tests"
echo "  groundings: $GROUNDINGS"
echo

for grounding in $GROUNDINGS; do
  out="$($SMITH roundtrip "$grounding" --target markdown --scry "$SCRY" 2>&1)"
  rc=$?
  if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "roundtrip ok:"; then
    PASS=$((PASS + 1))
    printf '  ok  %s survives lossless Markdown roundtrip\n' "$(basename "$grounding")"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL grounding Markdown roundtrip for ${grounding}: exit ${rc}; output: ${out}"
  fi
done

out="$($SMITH roundtrip "$GROUNDING" --target mermaid --scry "$SCRY" 2>&1)"
rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -Fq "grounding roundtrip supports Markdown only"; then
  PASS=$((PASS + 1))
  printf '  ok  unsupported grounding projections refuse explicitly\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL grounding Mermaid refusal: exit ${rc}; output: ${out}"
fi

for machine in $MACHINES; do
  out="$($SMITH roundtrip "$machine" --target markdown --scry "$SCRY" 2>&1)"
  rc=$?
  if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "roundtrip ok:"; then
    PASS=$((PASS + 1))
    printf '  ok  %s survives lossless Markdown roundtrip\n' "$(basename "$machine")"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL machine Markdown roundtrip for ${machine}: exit ${rc}; output: ${out}"
  fi
done

echo
echo "Smith grounding roundtrip: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
