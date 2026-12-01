#!/bin/sh
# Standalone gate: Rune must not depend on, or name, a sibling product outside a reviewed
# allowlist of archival, evidence, historical and consumer-contract paths.
# usage: run_standalone_gate.sh REPO_ROOT
set -eu
root="${1:-.}"
cd "$root"
allow="src/ocaml/test/standalone_allowlist.txt"
names='aegis|pantheon|dendrite|chronos|moira|hermes|agora|vellum|oculus|daimon|hestia|keystone'
hits=$(grep -rliE --binary-files=without-match "$names" . --exclude-dir=.git --exclude-dir=_build --exclude-dir=archive --exclude-dir=evidence \
  | sed 's|^\./||' | grep -v "\.sha256$" | grep -v "^src/ocaml/test/run_standalone_gate.sh$" | sort || true)
bad=""
for f in $hits; do
  if ! grep -qxF "$f" "$allow"; then bad="$bad $f"; fi
done
# the allowlist must not rot: every entry must still exist and still need to be there
stale=""
while IFS= read -r a; do
  case "$a" in ''|'#'*) continue;; esac
  if ! echo "$hits" | grep -qxF "$a"; then stale="$stale $a"; fi
done < "$allow"
fail=0
[ -z "$bad" ] || { echo "FAIL standalone: unreviewed sibling-product mention in:$bad"; fail=1; }
[ -z "$stale" ] || { echo "FAIL standalone: stale allowlist entries:$stale"; fail=1; }
# no build or test script may reach a sibling checkout
if grep -rnE '\.\./(runes|dendrite|pies|engram|axon|forge|agora)' Makefile src/ocaml/test/*.sh 2>/dev/null | grep -vE '^\S+:[0-9]+:\s*#' | grep -v 'does not' ; then
  echo "FAIL standalone: build/test reaches a sibling checkout"; fail=1
fi
[ "$fail" = 0 ] && echo "PASS standalone gate ($(echo "$hits" | wc -w | tr -d ' ') allowlisted files)"
exit $fail
