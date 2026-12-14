#!/bin/sh
# Mutation hygiene: a mutant is applied to a private clone of the tree (mutant_lib.sh) and never to the working tree. A suite that mutates the tree in place and restores it afterwards (a `restore` function
# that copies an original back) can overwrite later edits when it is stopped or run beside another run, and a stale build can hold the lock of the others. Such suites are listed in MUTATE_IN_PLACE with the
# rule that the list may only shrink: a suite that is not listed may not mutate in place unless it sources isolate.sh, which runs it in a private clone, and a listed suite that no longer does must leave the list.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
list="$here/MUTATE_IN_PLACE"
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }
found=$(cd "$here" && for f in $(grep -l '^ *restore *()' run_*.sh 2>/dev/null); do grep -q 'isolate.sh' "$f" || echo "$f"; done | sort)
listed=$(grep -v '^#' "$list" | sed '/^$/d' | sort)
for f in $found; do printf '%s\n' "$listed" | grep -qx "$f" || fail "$f mutates the tree in place and is not listed: use mutant_lib.sh"; done
for f in $listed; do printf '%s\n' "$found" | grep -qx "$f" || fail "$f is listed but no longer mutates in place: remove it from MUTATE_IN_PLACE"; done
n=$(printf '%s\n' "$listed" | sed '/^$/d' | wc -l | tr -d ' ')
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "    $n suites still mutate in place"
echo "PASS mutation-hygiene-v1"
