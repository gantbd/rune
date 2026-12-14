#!/bin/sh
# Closed SME surface grammar from rune/req/sme-surfaces.md.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRY="${SCRY:-$HERE/../_build/default/scry.exe}"
FIX="$HERE/fixtures/sme-surfaces"
PASS=0
FAIL=0

accept() {
  if "$SCRY" "$FIX/$1" >/dev/null 2>&1; then PASS=$((PASS + 1)); else
    FAIL=$((FAIL + 1)); printf 'FAIL accept %s\n' "$1"; "$SCRY" "$FIX/$1" 2>&1
  fi
}

reject() {
  out="$("$SCRY" "$FIX/$1" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q "$2"; then PASS=$((PASS + 1)); else
    FAIL=$((FAIL + 1)); printf 'FAIL reject %s (expected %s)\n%s\n' "$1" "$2" "$out"
  fi
}

accept valid-surfaces.grounding.rune
accept valid-identified-surfaces.grounding.rune
accept valid-legacy.grounding.rune
reject reject-depth.grounding.rune "rule=surface-depth"
reject reject-duplicate.grounding.rune "rule=surface-depth-twice"
reject reject-empty.grounding.rune "rule=surface-empty"
reject reject-kind.grounding.rune "rule=surface-entry-kind"
reject reject-empty-text.grounding.rune "rule=surface-entry-text"
reject reject-malformed-entry.grounding.rune "rule=surface-entry-shape"
reject reject-mixed-entry-identity.grounding.rune "rule=surface-mixed"
reject reject-duplicate-entry-id.grounding.rune "rule=surface-entry-id-twice"
reject reject-entry-id.grounding.rune "rule=surface-entry-id"
reject reject-over-limit.grounding.rune "rule=surface-too-long"

printf 'sme-surface-grammar: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
