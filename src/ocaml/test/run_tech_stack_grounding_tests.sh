#!/bin/sh
# Attributable ambient grounding for Axon/Dendrite's first-party languages.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SCRY="${SCRY:-$ROOT/bin/scry}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
PASS=0
FAIL=0
FAILS=""

pass() {
  PASS=$((PASS + 1))
  printf '  ok  %s\n' "$1"
}

fail() {
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL $1"
}

check_role() {
  role="$1"
  shift
  grounding="$ROOT/sme/${role}.grounding.rune"

  if "$SCRY" "$grounding" >/dev/null 2>&1; then
    pass "${role} is scry-valid"
  else
    fail "${role} is not scry-valid"
  fi

  for depth in ambient activated reference; do
    if grep -Fq "(surface ${depth}" "$grounding" 2>/dev/null; then
      pass "${role} authors ${depth}"
    else
      fail "${role} is missing ${depth}"
    fi
  done

  for entry_id in "$@"; do
    if grep -Fq "(entry ${entry_id} " "$grounding" 2>/dev/null; then
      pass "${role} identifies ${entry_id}"
    else
      fail "${role} is missing ambient id ${entry_id}"
    fi
  done
}

check_route() {
  tag="$1"
  shift
  out="$($FOLD_CHECK "$TRIGGERS" "$tag" --roles-dir "$ROOT/sme" 2>&1)"
  rc=$?

  if [ "$rc" -ne 0 ]; then
    fail "${tag} route failed: exit ${rc}; output: ${out}"
    return
  fi

  for role in "$@"; do
    if printf '%s' "$out" | grep -Fq "$role"; then
      pass "${tag} routes ${role}"
    else
      fail "${tag} did not route ${role}: ${out}"
    fi
  done
}

echo "Tech-stack ambient grounding tests"
echo

check_role beam-otp \
  explicit-process-owner supervisor-restores-known-good links-vs-monitors \
  ordering-is-pair-local timeout-is-not-cancellation mailbox-work-is-bounded \
  external-dependency-gate activation-cues process-isolation-is-not-durability

check_role elixir-engineering \
  pattern-match-at-boundary data-shapes-over-flag-branches atom-input-is-closed \
  bang-is-invariant enumerable-cost-is-real protocol-behaviour-contract \
  exception-vs-result-boundary activation-cues compiler-is-not-proof

check_role javascript-engineering \
  validate-dynamic-boundary distinguish-missing-null-undefined \
  return-or-await-promises cancellation-needs-owner listeners-need-lifecycle \
  numbers-need-domain-checks modules-are-runtime-contracts activation-cues \
  runtime-is-not-proof

check_role ocaml-engineering \
  variants-model-domain exhaustive-matches-no-catchall \
  option-result-over-sentinel exceptions-are-effect-boundary \
  modules-hide-representation mutation-needs-owner recursion-needs-space-model \
  structural-vs-physical-equality activation-cues typecheck-is-not-proof

check_role bash-engineering \
  quote-every-data-expansion arrays-preserve-argv errexit-is-contextual \
  pipelines-need-pipefail-status traps-own-cleanup tempdirs-are-resources \
  subprocess-status-is-data bytes-and-nul-limit activation-cues \
  shellcheck-is-not-proof

check_route beam-otp-code beam-otp
check_route elixir-code elixir-engineering beam-otp
check_route javascript-code javascript-engineering
check_route ocaml-code ocaml-engineering
check_route bash-code bash-engineering

echo
echo "Tech-stack ambient grounding: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
