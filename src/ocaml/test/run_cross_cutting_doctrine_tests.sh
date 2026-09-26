#!/bin/sh
# Attributable ambient doctrine for cross-cutting software decisions.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SCRY="${SCRY:-$ROOT/bin/scry}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
PASS=0
FAIL=0
FAILS=""

pass() { PASS=$((PASS + 1)); printf '  ok  %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); FAILS="${FAILS}\n  FAIL $1"; }

check_role() {
  role="$1"
  shift
  grounding="$ROOT/sme/${role}.grounding.rune"
  if "$SCRY" "$grounding" >/dev/null 2>&1; then pass "${role} is scry-valid"; else fail "${role} is not scry-valid"; fi
  for depth in ambient activated reference; do
    if grep -Fq "(surface ${depth}" "$grounding" 2>/dev/null; then pass "${role} authors ${depth}"; else fail "${role} is missing ${depth}"; fi
  done
  for entry_id in "$@"; do
    if grep -Fq "(entry ${entry_id} " "$grounding" 2>/dev/null; then pass "${role} identifies ${entry_id}"; else fail "${role} is missing ambient id ${entry_id}"; fi
  done
}

check_route() {
  tag="$1"
  shift
  out="$($FOLD_CHECK "$TRIGGERS" "$tag" --roles-dir "$ROOT/sme" 2>&1)"
  rc=$?
  if [ "$rc" -ne 0 ]; then fail "${tag} route failed: ${out}"; return; fi
  expected="$tag: $1"
  shift
  for role in "$@"; do expected="$expected, $role"; done
  actual="$(printf '%s\n' "$out" | sed -n '1p')"
  if [ "$actual" = "$expected" ]; then
    pass "${tag} routes exactly ${expected#*: }"
  else
    fail "${tag} expected '${expected}', got '${actual}'"
  fi
}

echo "Cross-cutting doctrine grounding tests"
echo

check_role strategy choice-forecloses-alternatives diagnosis-before-policy \
  coherent-actions proximate-objective capabilities-constrain-commitment \
  feedback-revises-strategy activation-cues roadmap-is-not-strategy
check_role architecture hide-changeable-decisions boundary-follows-change-axis \
  quality-attribute-is-explicit dependency-direction-is-deliberate \
  contract-before-internals reversibility-matches-uncertainty activation-cues \
  diagram-is-not-system
check_role engineering observable-contract simple-not-easy values-before-identity \
  make-invalid-states-hard localize-effects-and-failure real-entry-reachability \
  evidence-proportional-to-claim measure-before-optimize activation-cues \
  green-is-not-proof
check_role operations operator-without-author runbook-is-executable \
  readiness-is-semantic reversible-operational-change bounded-blast-radius \
  explicit-escalation-owner incident-becomes-procedure activation-cues \
  runbook-is-not-recovery-proof
check_role sre user-journey-sli slo-before-error-budget burn-rate-over-snapshot \
  error-budget-has-policy toil-has-budget capacity-and-failure-are-tested \
  automation-has-safe-terminal-state activation-cues uptime-is-not-reliability

check_route strategy-decision strategy
check_route architecture-decision architecture engineering
check_route engineering-decision engineering
check_route operational-readiness operations
check_route reliability-decision sre

echo
echo "Cross-cutting doctrine grounding: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then printf '%b\n' "$FAILS"; exit 1; fi
