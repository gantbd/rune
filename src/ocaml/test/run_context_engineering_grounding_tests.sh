#!/bin/sh
# Context-engineering grounding and routing regression.
#
# The role teaches stable domain constraints for selecting, projecting, and
# reconstructing model context. It must remain distinct from activity ordering
# and must be routed only at an actual model-context curation decision.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
GROUNDING="${GROUNDING:-$ROOT/sme/context-engineering.grounding.rune}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
SCRY="${SCRY:-$ROOT/bin/scry}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
PASS=0
FAIL=0
FAILS=""

expect_contains() {
  desc="$1"
  file="$2"
  needle="$3"
  if grep -Fq "$needle" "$file" 2>/dev/null; then
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: missing '${needle}'"
  fi
}

echo "context-engineering grounding tests"
echo "  grounding: $GROUNDING"
echo

if [ -f "$GROUNDING" ] && "$SCRY" "$GROUNDING" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  grounding is present and scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL grounding is absent or scry-invalid"
fi

expect_contains "exposes Recognize surface" "$GROUNDING" "Recognize:"
expect_contains "exposes compact Ambient surface" "$GROUNDING" "Ambient:"
expect_contains "exposes Ask surface" "$GROUNDING" "Ask:"
expect_contains "exposes Constrain surface" "$GROUNDING" "Constrain:"
expect_contains "exposes Challenge surface" "$GROUNDING" "Challenge:"
expect_contains "exposes Probe surface" "$GROUNDING" "Probe:"
expect_contains "exposes Conclude surface" "$GROUNDING" "Conclude:"
expect_contains "exposes Escalate surface" "$GROUNDING" "Escalate:"
expect_contains "exposes Reference surface" "$GROUNDING" "Reference:"
expect_contains "separates retrieval from projection" "$GROUNDING" \
  "retrieved, projected, and reconstructable are separate claims"
expect_contains "preserves exact source authority" "$GROUNDING" \
  "source identity and digest"
expect_contains "treats summaries as lossy derivatives" "$GROUNDING" \
  "summary is a lossy derivative"
expect_contains "challenges more-context intuition" "$GROUNDING" \
  "a larger context window does not prove"
expect_contains "requires invalidation and reconstruction probes" "$GROUNDING" \
  "compaction, replacement, restart, and source change"
expect_contains "declares the narrow route" "$TRIGGERS" \
  "(rule curating-model-context context-engineering)"

out="$($FOLD_CHECK "$TRIGGERS" curating-model-context --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "context-engineering" && printf '%s' "$out" | grep -Fq "1 unique role(s)"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold_check resolves only context-engineering\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL context-engineering route: exit ${rc}; output: ${out}"
fi

echo
echo "context-engineering grounding: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
