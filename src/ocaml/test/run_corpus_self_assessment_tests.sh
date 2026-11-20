#!/bin/sh
# Rune-only structural self-assessment and negative-space checks.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SCRY="${SCRY:-$ROOT/bin/scry}"
CORPUS_CHECK="${CORPUS_CHECK:-$ROOT/bin/corpus_check}"
PATH_CHECK="${PATH_CHECK:-$ROOT/bin/machine_path_check}"
FOLD="$ROOT/sme/triggers.fold.rune"
FIXTURES="$HERE/fixtures/fold-grammar"
PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); printf '  ok  %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; }

printf 'Rune corpus self-assessment\n'
count=0
for rune in "$ROOT"/fsm/*.rune "$ROOT"/sme/*.rune; do
  count=$((count + 1))
  if ! "$SCRY" "$rune" >/dev/null 2>&1; then
    fail "scry rejects ${rune#"$ROOT"/}"
  fi
done
if [ "$FAIL" -eq 0 ]; then pass "scry accepts all $count top-level corpus runes"; fi

if "$CORPUS_CHECK" "$FOLD" "$ROOT/sme" "$ROOT"/fsm/*.machine.rune >/dev/null 2>&1; then
  pass 'all authored FSM context tags resolve through local fold rules and roles'
else
  fail 'local context and role resolution'
fi

missing_context_output="$("$CORPUS_CHECK" "$FIXTURES/valid-single-rule.fold.rune" "$FIXTURES/roles" \
  "$FIXTURES/valid-context-clause.machine.rune" 2>&1)"
if printf '%s\n' "$missing_context_output" | grep -Fq 'context data-handling has no rule'; then
  pass 'missing context rule is detected'
else
  fail 'missing context rule was accepted'
fi

missing_role_output="$("$CORPUS_CHECK" "$FIXTURES/unresolvable-role.fold.rune" "$FIXTURES/roles" \
  "$FIXTURES/valid-context-clause.machine.rune" 2>&1)"
if printf '%s\n' "$missing_role_output" | grep -Fq 'nonexistent-role-xyz.grounding.rune'; then
  pass 'missing role is detected'
else
  fail 'missing role was accepted'
fi

for name in test-driven-change instrumented-tdd behavior-driven-development instrumented-bdd user-acceptance-driven-development; do
  file="$ROOT/fsm/$name.machine.rune"
  if [ "$name" = user-acceptance-driven-development ]; then
    if "$PATH_CHECK" "$file" completion adversarial-validation finding-triage user-review >/dev/null 2>&1; then
      pass "$name cannot bypass adversarial, triage, or user review stages"
    else
      fail "$name path check"
    fi
  elif "$PATH_CHECK" "$file" completion adversarial-validation finding-triage >/dev/null 2>&1; then
    pass "$name cannot bypass adversarial validation or triage"
  else
    fail "$name path check"
  fi
done

bypass_output="$("$PATH_CHECK" "$HERE/fixtures/corpus-check/bypass.machine.rune" \
  completion adversarial-validation finding-triage 2>&1)"
if printf '%s\n' "$bypass_output" | grep -Fq 'completion can be reached without adversarial-validation'; then
  pass 'a completion bypass is detected'
else
  fail 'completion bypass was accepted'
fi

order_output="$("$PATH_CHECK" "$ROOT/fsm/instrumented-tdd.machine.rune" \
  completion finding-triage adversarial-validation 2>&1)"
if printf '%s\n' "$order_output" | grep -Fq 'adversarial-validation can be reached before finding-triage'; then
  pass 'reversed mandatory-stage order is detected'
else
  fail 'reversed mandatory-stage order was accepted'
fi

printf 'Rune corpus self-assessment: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
