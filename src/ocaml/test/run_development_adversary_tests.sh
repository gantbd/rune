#!/bin/sh
# Method/SME orthogonality and adversarial STRIDE gate regression.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
ADVERSARY="${ADVERSARY:-$ROOT/sme/adversarial-tester.grounding.rune}"
SCRY="${SCRY:-$ROOT/bin/scry}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
PASS=0
FAIL=0
FAILS=""

check() {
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

echo "development method adversary and SME tests"
for name in test-driven-change instrumented-tdd behavior-driven-development instrumented-bdd user-acceptance-driven-development; do
  file="$ROOT/fsm/$name.machine.rune"
  if "$SCRY" "$file" >/dev/null 2>&1; then
    PASS=$((PASS + 1))
    printf '  ok  %s remains scry-valid\n' "$name"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${name} is scry-invalid"
  fi
  check "$name has tester oracle grounding" "$file" "test-oracle-design"
  check "$name has STRIDE design grounding" "$file" "security-test-design"
  check "$name has adversarial execution grounding" "$file" "adversarial-security-validation"
  check "$name has a separate adversary state" "$file" "(state adversarial-validation"
  check "$name maps the attack route" "$file" "actor, entry, authority, crossings, controls, evidence, and protected effect"
  check "$name consults architectural flow grounding" "$file" "architecture-flow-review"
  check "$name separates discovery disposition" "$file" "(state finding-triage"
  check "$name retains adjacent discoveries" "$file" "adjacent findings are durably recorded with owner, evidence, and priority"
  check "$name sends challenge through triage" "$file" "(from adversarial-validation) (to finding-triage)"
  if [ "$name" = user-acceptance-driven-development ]; then
    check "$name triages before user acceptance review" "$file" "(from finding-triage) (to user-review)"
  else
    check "$name blocks untriaged completion" "$file" "(from finding-triage) (to completion)"
  fi
  check "$name has a repair/reframe edge from the adversary" "$file" "(from adversarial-validation) (to"
  check "$name is not HTTP-bound" "$file" "language- and interface-neutral"
done

check "oracle role is tester only" "$TRIGGERS" "(rule test-oracle-design tester)"
check "path role is observability only" "$TRIGGERS" "(rule instrumenting-test-pathways observability)"
check "behavior discovery excludes test mechanics" "$TRIGGERS" "(rule behavior-example-design domain-expert user-experience)"
check "adversary role is separate from STRIDE modeling" "$TRIGGERS" "(rule adversarial-security-validation adversarial-tester)"
check "user acceptance review has UX grounding" "$TRIGGERS" "(rule user-acceptance-review user-experience)"
check "architecture flow route composes distinct domains" "$TRIGGERS" "(rule architecture-flow-review architecture network identity data)"
check "instrumentation fortification adds security beside observability" "$TRIGGERS" "(rule instrumentation-fortification security)"
check "adversary SME distinguishes current and adjacent findings" "$ADVERSARY" "current-slice critical path"
check "adversary SME retains other discoveries" "$ADVERSARY" "durable backlog"
check "observability SME checks evidence integrity" "$ROOT/sme/observability.grounding.rune" "forged, suppressed, reordered, or duplicated evidence"
check "security SME treats telemetry as attack surface" "$ROOT/sme/security.grounding.rune" "instrumentation is an attack surface"
check "adversary SME separates threat model from attack execution" "$ADVERSARY" "independently challenge the mapped STRIDE countermeasures"
check "adversary SME requires controlled conditions" "$ADVERSARY" "authorized, bounded, non-destructive"
check "UADD names actual user as adversary" "$ROOT/fsm/user-acceptance-driven-development.machine.rune" "the named user or authorized delegate acts as the adversary"
check "UADD routes acceptance separately" "$ROOT/fsm/user-acceptance-driven-development.machine.rune" "user-acceptance-review"
for name in instrumented-tdd instrumented-bdd; do
  file="$ROOT/fsm/$name.machine.rune"
  check "$name hardens its path evidence" "$file" "instrumentation-fortification"
  check "$name tests attack-path evidence independently" "$file" "attack-path evidence is independently corroborated"
done

for pair in "instrumenting-test-pathways:observability" "behavior-example-design:domain-expert, user-experience"; do
  tag="${pair%%:*}"
  roles="${pair#*:}"
  out="$($FOLD_CHECK "$TRIGGERS" "$tag" --roles-dir "$ROOT/sme" 2>&1)"
  rc=$?
  if [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -Fxq "$tag: $roles"; then
    PASS=$((PASS + 1))
    printf '  ok  %s resolves only its distinct SME roles\n' "$tag"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${tag} distinct roles: exit ${rc}; output: ${out}"
  fi
done

for name in test-driven-change instrumented-tdd behavior-driven-development instrumented-bdd; do
  file="$ROOT/fsm/$name.machine.rune"
  if grep -Fq '(from live-verification) (to completion)' "$file"; then
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${name} bypasses its adversarial gate"
  else
    PASS=$((PASS + 1))
    printf '  ok  %s has no live-to-completion bypass\n' "$name"
  fi
done
if grep -Fq '(from verification) (to user-review)' "$ROOT/fsm/user-acceptance-driven-development.machine.rune" || grep -Fq '(from adversarial-validation) (to user-review)' "$ROOT/fsm/user-acceptance-driven-development.machine.rune"; then
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL UADD bypasses the user adversary"
else
  PASS=$((PASS + 1))
  printf '  ok  UADD has no verification-to-user-review bypass\n'
fi

for pair in test-oracle-design:tester adversarial-security-validation:adversarial-tester user-acceptance-review:user-experience "architecture-flow-review:architecture, network, identity, data" instrumentation-fortification:security; do
  tag="${pair%%:*}"
  role="${pair#*:}"
  out="$($FOLD_CHECK "$TRIGGERS" "$tag" --roles-dir "$ROOT/sme" 2>&1)"
  rc=$?
  if [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -Fxq "$tag: $role"; then
    PASS=$((PASS + 1))
    printf '  ok  %s live fold resolves\n' "$tag"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${tag} live fold: exit ${rc}; output: ${out}"
  fi
done

if [ -f "$ADVERSARY" ] && "$SCRY" "$ADVERSARY" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  adversarial SME is scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL adversarial SME is absent or scry-invalid"
fi

echo "development method adversary: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
