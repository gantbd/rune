#!/usr/bin/env bash
# Cross-cutting domain/doctrine expansion and activity-boundary regression.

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

echo "Domain doctrine expansion tests"
echo

check_role data meaning-before-schema ownership-is-explicit provenance-crosses-boundaries migration-preserves-contract
check_role network framing-is-a-contract backpressure-is-end-to-end timeout-is-ambiguity compatibility-is-bidirectional
check_role identity principal-is-not-session authentication-is-evidence authorization-is-contextual revocation-is-a-path
check_role humanism preserve-human-agency consent-is-revocable burden-is-a-system-cost no-dark-patterns
check_role creativity defer-premature-judgment constraints-enable-search novelty-and-usefulness preserve-minority-options
check_role refactoring behavior-is-invariant characterize-before-transform small-reversible-steps structure-earns-change
check_role planning uncertainty-is-explicit dependencies-before-dates options-remain-visible replan-from-evidence
check_role user-experience task-before-interface errors-support-recovery accessibility-is-not-a-postpass evidence-over-preference
check_role maintainability changeability-over-score duplication-is-knowledge coupling-has-direction refactor-for-a-reason

check_route data-handling "data, security"
check_route data-model-decision "data"
check_route data-lifecycle-decision "data, data-lifecycle"
check_route external-calls "network, distributed-systems"
check_route network-design-decision "network"
check_route access-control-decision "identity, security"
check_route identity-design-decision "identity"
check_route planning-decision "planning"
check_route user-experience-decision "user-experience"
check_route human-impact-decision "humanism"
check_route creative-exploration "creativity"
check_route refactoring-change "refactoring, maintainability, additive-change"
check_route maintainability-review "maintainability"

check_machine idea-storming \
  "(context creative-exploration)" \
  "(from diverging) (to clustering) (emit ideas-externalized)" \
  "(from challenging) (to diverging) (emit reopen-search)" \
  "(context claiming-completion)"
check_machine safe-refactoring \
  "(context refactoring-change)" \
  "(from verification) (to transforming) (emit revise-transform)" \
  "(from verification) (to characterization) (emit recharacterize)" \
  "(context claiming-completion refactoring-change)"
check_machine refinement \
  "explicit criteria" \
  "smallest coherent improvement" \
  "(from verification) (to assessment) (emit reassess)" \
  "(context claiming-completion)"

echo
echo "domain doctrine expansion: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then printf '%b\n' "$FAILS"; exit 1; fi
