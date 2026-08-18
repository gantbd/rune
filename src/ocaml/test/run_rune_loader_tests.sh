#!/bin/sh
# rune-loader tests (rune/fsm/rune-loader.machine.rune).
#
# TDD red by design: rune_loader.exe does not exist yet (task #4 in the
# session's own tracked list — implementation follows these tests, not the
# other way around). Every test below is expected to fail with a build/
# missing-target error until it's written, the same correct-red status
# test/axon/boot_test.exs had before Axon.Boot existed.
#
# Interface this file specifies (drives task #4's implementation):
#   rune_loader ENTRY.rune --namespace NS=DIR [--namespace NS=DIR ...]
#   A (ref RELATION NS:barename) target resolves by searching DIR (the
#   namespace NS maps to) for a file named barename.*.rune — trying every
#   recognized dialect suffix. More than one match for one barename is a
#   collision, refused rather than silently resolved to whichever match
#   the search order happened to reach first.
#   Exit 0 + stdout naming the resolved set on success (ready).
#   Exit 1 + stderr naming every unresolved target / cycle member / colliding
#   file on failure (load-failed) — never just the first one.
#   Exit 2 on a usage error (matches lattice_check's own exit-code convention).
#   Cycle/shared-dependency detection (three-color marking, Cormen et al.) is
#   keyed by each target's RESOLVED FILE PATH, not by its qualified name —
#   two different qualified names that happen to resolve to the identical
#   file (tests 06/07 below) must not be treated as two different nodes, and
#   a legitimately shared dependency reached by two different paths (test 06,
#   the diamond case) must not be falsely flagged as a cycle. Keying by
#   qualified name instead would be a real, silent correctness bug, not a
#   cosmetic one — it's what tests 06/07 exist specifically to catch.
#
# Path conventions mirror run_0280_suffix_tests.sh:
#   - RUNE_LOADER: the rune_loader binary; defaults to ../bin/rune_loader
#   - FIX: the fixtures dir relative to this script
#
# Invoked by `dune runtest` via the `(rule (alias runtest))` stanza in
# src/ocaml/test/dune.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
RUNE_LOADER="${RUNE_LOADER:-$HERE/../../../bin/rune_loader}"
FIX="$HERE/fixtures/rune-loader"

PASS=0
FAIL=0
FAILS=""

# expect_ready DESC ARGS... — asserts exit 0
expect_ready() {
  desc="$1"; shift
  out="$("$RUNE_LOADER" "$@" 2>&1)"
  rc=$?
  if [ $rc -eq 0 ]; then
    PASS=$((PASS + 1))
    printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: expected ready (exit 0), got exit ${rc}"
    printf '%s\n' "$out" | sed 's/^/         /'
  fi
}

# expect_load_failed DESC "needle1;needle2;..." ARGS... — asserts nonzero
# exit AND every semicolon-separated needle appears in the output — the
# "names every failure, not just one" property, the exact bug class fixed
# in rune-loader.machine.rune's own resolving/load-failed fields before
# any implementation existed (mirroring axon.machine.rune's loading-registry
# and starting-services fixes for the identical non-determinism problem).
expect_load_failed() {
  desc="$1"; needles="$2"; shift 2
  out="$("$RUNE_LOADER" "$@" 2>&1)"
  rc=$?
  if [ $rc -eq 0 ]; then
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: expected load-failed (nonzero exit), got exit 0 (ready)"
    return
  fi
  missing=""
  old_ifs="$IFS"
  IFS=';'
  for needle in $needles; do
    if ! printf '%s' "$out" | grep -q "$needle"; then
      missing="${missing} '${needle}'"
    fi
  done
  IFS="$old_ifs"
  if [ -z "$missing" ]; then
    PASS=$((PASS + 1))
    printf "  ok  %s\n" "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: output missing needle(s):${missing}"
    printf '%s\n' "$out" | sed 's/^/         /'
  fi
}

echo "rune-loader tests (rune/fsm/rune-loader.machine.rune)"
echo "  rune_loader: $RUNE_LOADER"
echo "  fixtures: $FIX"
echo

expect_ready "01 no-refs: a trivial entry with no (ref ...) clauses resolves to ready" \
  "$FIX/no-refs/entry.machine.rune"

expect_ready "02 clean-deps: one real, resolvable (ref depends-on ...) target resolves to ready" \
  "$FIX/clean-deps/entry.machine.rune" --namespace "rune=$FIX/clean-deps/deps"

expect_load_failed "03 unresolved-multi: two different missing targets are BOTH named, not just one" \
  "missing-one;missing-two" \
  "$FIX/unresolved-multi/entry.machine.rune" --namespace "rune=$FIX/unresolved-multi"

# needles are the full filenames, not bare "a"/"b" — a single-letter needle
# would match almost any output trivially (grep -q "a" matches "machine",
# "path", nearly anything), which wouldn't actually verify the cycle's
# specific members got named
expect_load_failed "04 cycle: a two-file cycle is detected and BOTH members are named" \
  "a.machine.rune;b.machine.rune" \
  "$FIX/cycle/a.machine.rune" --namespace "rune=$FIX/cycle"

expect_load_failed "05 collision: two different-dialect files sharing a barename are refused, not silently picked" \
  "widget" \
  "$FIX/collision/entry.machine.rune" --namespace "rune=$FIX/collision/deps"

expect_ready "06 diamond: a dependency shared by two branches (entry->b->d, entry->c->d) resolves to ready, not flagged as a cycle" \
  "$FIX/diamond/entry.machine.rune" --namespace "rune=$FIX/diamond/deps"

expect_ready "07 shared-alias: the same underlying file reached via two different namespace-qualified names resolves to ready — proves keying is by resolved file path, not by qualified name" \
  "$FIX/shared-alias/entry.machine.rune" \
  --namespace "ns1=$FIX/shared-alias/deps" \
  --namespace "ns2=$FIX/shared-alias/deps"

echo
echo "summary: $PASS pass, $FAIL fail"
if [ $FAIL -gt 0 ]; then
  printf 'failures:%s\n' "$FAILS"
  exit 1
fi
exit 0
