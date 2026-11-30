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
reject reject-depth.grounding.rune "depth"
reject reject-duplicate.grounding.rune "duplicate"
reject reject-empty.grounding.rune "non-empty"
reject reject-kind.grounding.rune "kind"
reject reject-empty-text.grounding.rune "text"
reject reject-malformed-entry.grounding.rune "exactly"
reject reject-mixed-entry-identity.grounding.rune "mix"
reject reject-duplicate-entry-id.grounding.rune "duplicate surface entry id"
reject reject-entry-id.grounding.rune "entry id"
reject reject-over-limit.grounding.rune "64"

printf 'sme-surface-grammar: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
