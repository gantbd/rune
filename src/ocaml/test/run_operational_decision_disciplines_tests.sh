#!/usr/bin/env bash
# Domain doctrine and activity frames for privacy, cost, outcome quality,
# diagnosis, consequential decisions, migration, and incident learning.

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
  if [ -f "$grounding" ] && "$SCRY" "$grounding" >/dev/null 2>&1; then
    pass "${role} is present and scry-valid"
  else
    fail "${role} is absent or scry-invalid"
    return
  fi
  for depth in ambient activated reference; do
    if grep -Fq "(surface ${depth}" "$grounding"; then pass "${role} authors ${depth}"; else fail "${role} is missing ${depth}"; fi
  done
  for entry_id in "$@"; do
    if grep -Fq "(entry ${entry_id} " "$grounding"; then pass "${role} identifies ${entry_id}"; else fail "${role} is missing ${entry_id}"; fi
  done
}

check_route() {
  tag="$1"
  expected="$2"
  out="$($FOLD_CHECK "$TRIGGERS" "$tag" --roles-dir "$ROOT/sme" 2>&1)"
  rc=$?
  actual="$(printf '%s\n' "$out" | sed -n '1p')"
  if [ "$rc" -eq 0 ] && [ "$actual" = "$tag: $expected" ]; then
    pass "${tag} routes exactly ${expected}"
  else
    fail "${tag} expected '${tag}: ${expected}', got '${actual}' (exit ${rc})"
  fi
}

check_machine() {
  name="$1"
  shift
  machine="$ROOT/fsm/${name}.machine.rune"
  if [ -f "$machine" ] && "$SCRY" "$machine" >/dev/null 2>&1; then
    pass "${name} is present and scry-valid"
  else
    fail "${name} is absent or scry-invalid"
    return
  fi
  for needle in "$@"; do
    if grep -Fq "$needle" "$machine"; then pass "${name} contains ${needle}"; else fail "${name} is missing ${needle}"; fi
  done
}

echo "Operational and decision discipline tests"
echo

check_role privacy-engineering purpose-before-collection minimize-across-lifecycle \
  linkability-is-capability inference-is-data-flow deletion-needs-propagation \
  consent-is-contextual activation-cues encryption-is-not-privacy
check_role cost-engineering value-before-spend unit-economics-need-a-denominator \
  allocation-enables-accountability marginal-cost-drives-control \
  forecast-and-actual-are-distinct variable-cost-needs-fast-feedback \
  activation-cues cheap-is-not-efficient
check_role effectiveness-efficiency intended-result-before-activity \
  effectiveness-precedes-efficiency denominator-is-explicit \
  optimize-the-system quality-constraints-are-invariants \
  measurement-changes-behavior activation-cues utilization-is-not-value

check_route privacy-impact-decision "privacy-engineering, data, identity, security, humanism"
check_route cost-governance-decision "cost-engineering"
check_route effectiveness-efficiency-review "effectiveness-efficiency"
check_route diagnosing-failure "observability"
check_route reproducing-failure "test-harness-engineering, tester"
check_route migration-decision "additive-change, operations"

check_machine diagnose-and-localize \
  "(context reproducing-failure)" \
  "(context diagnosing-failure)" \
  "(from discrimination) (to hypothesis) (emit hypothesis-rejected)" \
  "(context claiming-completion"
check_machine decision-cycle \
  "(context planning-decision)" \
  "(context creative-exploration)" \
  "(context evaluating-prior-art)" \
  "(from challenge) (to options) (emit reopen-options)" \
  "(context stating-a-design-decision claiming-completion)"
check_machine migration-cutover \
  "(context migration-decision changing-existing-behavior)" \
  "(from observation) (to rollback) (emit rollback-required)" \
  "(from reconciliation) (to preparation) (emit revise-preparation)" \
  "(context claiming-completion)"
check_machine incident-learning \
  "(context incident-response)" \
  "(context reviewing-implementation-history)" \
  "(context effectiveness-efficiency-review claiming-completion)" \
  "(from follow-through) (to actions) (emit actions-inadequate)" \
  "(context effectiveness-efficiency-review claiming-completion)"

echo
echo "operational and decision disciplines: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then printf '%b\n' "$FAILS"; exit 1; fi
