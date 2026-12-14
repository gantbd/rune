#!/bin/sh
# fold-grammar tests (rune/req/folding.md).
#
# scry has no `fold` dialect yet, and `machine`/`state`/`gate`/`signal`
# have no `(context ...)` clause. This suite is TDD red by design: it
# specifies both — the (fold NAME (rosetta ...) (rule TAG role role
# ...)+) dialect, and the optional (context TAG TAG ...) clause on
# states — before validate_fold/parse_node are changed to accept them.
# See rune/req/folding.md's own "Settled by direct scry.ml inspection"
# sections for why this shape, not lattice's own (member A B) pairing:
# a fold rule maps one context tag to a *set* of roles, the same flat
# atom-list shape grounding's own (concern A B ...) already uses, not a
# pairing.
#
# Exit 0 on all-pass; exit 1 on any-fail.
#
# Invoked by `dune runtest` via the `(rule (alias runtest))` stanza in
# src/ocaml/test/dune.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRY="${SCRY:-$HERE/../_build/default/scry.exe}"
FIX="$HERE/fixtures/fold-grammar"

PASS=0
FAIL=0
FAILS=""

expect_accept() {
  desc="$1"
  file="$2"
  if "$SCRY" "$file" >/dev/null 2>&1; then
    PASS=$((PASS + 1))
    printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: scry rejected an expected-accept fixture (${file})"
    "$SCRY" "$file" 2>&1 | sed 's/^/         /'
  fi
}

expect_reject() {
  desc="$1"
  file="$2"
  needle="$3"
  out="$("$SCRY" "$file" 2>&1)"
  rc=$?
  if [ $rc -eq 0 ]; then
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: scry accepted an expected-reject fixture (${file})"
  elif printf '%s' "$out" | grep -q "$needle"; then
    PASS=$((PASS + 1))
    printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: scry rejected but error did not contain '${needle}'"
    printf '%s\n' "$out" | sed 's/^/         /'
  fi
}

echo "fold-grammar tests (rune/req/folding.md)"
echo "  scry: $SCRY"
echo "  fixtures: $FIX"
echo

expect_accept "a fold rune with two rules, one multi-role" "$FIX/valid-multi-rule.fold.rune"
expect_accept "the minimal legal fold rune (one rule, one role)" "$FIX/valid-single-rule.fold.rune"
expect_reject "a fold rune with no rules is refused" "$FIX/reject-no-rules.fold.rune" "rule"
expect_reject "a rule naming a tag but no roles is refused" "$FIX/reject-empty-rule.fold.rune" "role"
expect_reject "the same rule tag declared twice is refused" "$FIX/reject-duplicate-tag.fold.rune" "rule=fold-tag-twice"
expect_reject "an unknown top-level clause on a fold rune is refused" "$FIX/reject-unknown-clause.fold.rune" "rule=unknown-clause"

expect_accept "a state carrying a real (context ...) clause" "$FIX/valid-context-clause.machine.rune"
expect_reject "an empty (context ...) clause is refused" "$FIX/reject-empty-context.machine.rune" "context"

echo
echo "fold-grammar: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf "%b\n" "$FAILS"
  exit 1
fi
exit 0
