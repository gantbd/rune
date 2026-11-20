#!/bin/sh
set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
ROLE="$ROOT/sme/theory.grounding.rune"
FOLD="$ROOT/sme/triggers.fold.rune"

"$ROOT/bin/scry" "$ROLE" >/dev/null
"$ROOT/bin/scry" "$FOLD" >/dev/null
result="$("$ROOT/bin/fold_check" "$FOLD" grounding-ambient-sme --roles-dir "$ROOT/sme")"
printf '%s\n' "$result" | grep -Fq 'grounding-ambient-sme: theory, researcher, rigor'
grep -Fq '(entry warrant-before-authority guidance ' "$ROLE"
grep -Fq '(entry premises-are-visible guidance ' "$ROLE"
grep -Fq '(entry empirical-is-not-theoretical hazard ' "$ROLE"
grep -Fq '(entry mathematics-is-not-universal guidance ' "$ROLE"
grep -Fq 'code observation -> mathematical model where one genuinely applies -> primary theoretical warrant' "$ROLE"
grep -Fq 'not source search itself (researcher), general proof or falsifiability review (rigor)' "$ROLE"
grep -Fq 'A formal model proves a' "$ROOT/req/theory-domain-canvas.md"
printf 'PASS: ambient SME theory review routes to distinct theory, research, and rigor roles\n'
