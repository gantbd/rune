#!/bin/sh
# Smith lossless roundtrip coverage for Scry-valid grounding runes.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SMITH="${SMITH:-$ROOT/bin/smith}"
SCRY="${SCRY:-$ROOT/bin/scry}"
GROUNDINGS="${GROUNDINGS:-$ROOT/sme/context-engineering.grounding.rune $ROOT/sme/test-harness-engineering.grounding.rune $ROOT/sme/rust-engineering.grounding.rune $ROOT/sme/beam-otp.grounding.rune $ROOT/sme/elixir-engineering.grounding.rune $ROOT/sme/javascript-engineering.grounding.rune $ROOT/sme/ocaml-engineering.grounding.rune $ROOT/sme/bash-engineering.grounding.rune $ROOT/sme/strategy.grounding.rune $ROOT/sme/architecture.grounding.rune $ROOT/sme/engineering.grounding.rune $ROOT/sme/operations.grounding.rune $ROOT/sme/sre.grounding.rune}"
GROUNDING="$ROOT/sme/context-engineering.grounding.rune"
MACHINE="${MACHINE:-$ROOT/fsm/instrumented-tdd.machine.rune}"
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

out="$($SMITH roundtrip "$MACHINE" --target markdown --scry "$SCRY" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "roundtrip ok:"; then
  PASS=$((PASS + 1))
  printf '  ok  existing machine roundtrip remains intact\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL existing machine roundtrip: exit ${rc}; output: ${out}"
fi

echo
echo "Smith grounding roundtrip: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
