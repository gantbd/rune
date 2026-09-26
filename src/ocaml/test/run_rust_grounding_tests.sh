#!/bin/sh
# Layered Rust-engineering grounding regression.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
GROUNDING="${GROUNDING:-$ROOT/sme/rust-engineering.grounding.rune}"
TRIGGERS="${TRIGGERS:-$ROOT/sme/triggers.fold.rune}"
SCRY="${SCRY:-$ROOT/bin/scry}"
FOLD_CHECK="${FOLD_CHECK:-$ROOT/bin/fold_check}"
PASS=0
FAIL=0
FAILS=""

expect_contains() {
  desc="$1"
  needle="$2"
  if grep -Fq "$needle" "$GROUNDING" 2>/dev/null; then
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: missing '${needle}'"
  fi
}

expect_file_contains() {
  desc="$1"
  file="$2"
  needle="$3"
  if grep -Fq "$needle" "$file" 2>/dev/null; then
    PASS=$((PASS + 1))
    printf '  ok  %s\n' "$desc"
  else
    FAIL=$((FAIL + 1))
    FAILS="${FAILS}\n  FAIL ${desc}: missing '${needle}'"
  fi
}

echo "Rust engineering grounding tests"
echo "  grounding: $GROUNDING"
echo

if "$SCRY" "$GROUNDING" >/dev/null 2>&1; then
  PASS=$((PASS + 1))
  printf '  ok  grounding is scry-valid\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL grounding is not scry-valid"
fi

expect_contains "preserves public role identity" "(grounding rust-engineering"
for surface in Recognize Ambient Ask Constrain Challenge Probe Conclude Escalate Reference; do
  expect_contains "exposes ${surface} surface" "${surface}:"
done
expect_contains "models ownership before cloning" "model ownership before adding Clone"
expect_contains "places borrow and ownership boundaries deliberately" "borrow at call boundaries and own across storage, task, or thread boundaries"
expect_contains "uses types to exclude invalid states" "invalid states unrepresentable"
expect_contains "grounds Send and Sync" "Send and Sync"
expect_contains "grounds cancellation at await" "canceled at any await point"
expect_contains "challenges lock guards across await" "lock guard across await"
expect_contains "requires an unsafe safety invariant" "safety invariant"
for depth in ambient activated reference; do
  expect_contains "authors the ${depth} machine-readable surface" "(surface ${depth}"
done
expect_contains "activated surface asks ownership" \
  '(entry question "who owns each resource and when is it dropped?")'
expect_contains "activated surface carries a cancellation probe" \
  '(entry probe "test cancellation at each material await boundary")'
for entry_id in typed-boundary single-invariant-owner borrow-transient-own-retained typed-failure explicit-resource-lifecycle deliberate-abstraction activation-cues compiler-is-not-proof; do
  expect_contains "ambient surface identifies ${entry_id}" "(entry ${entry_id} "
done
expect_contains "ambient converts representations once at the boundary" \
  "convert untrusted or representation-shaped input into domain types at one boundary"
expect_contains "ambient assigns mutable invariants one owner" \
  "give each mutable invariant one authoritative owning type and transition path"
expect_contains "ambient makes external failures typed and attributable" \
  "typed, identity-bearing failure for expected external or effect failure"
expect_contains "ambient gives resources a terminal policy" \
  "give every task, channel, process, subscription, lock, and resource handle a named owner, terminal condition, and shutdown or join policy"
expect_contains "ambient calibrates abstraction cost" \
  "introduce traits, generics, typestate, or shared ownership only for real variability, consequential invalid-state exclusion, or a genuinely shared lifetime"
expect_contains "ambient routes concrete source cues to activation" \
  "Clone, Rc, Arc, Mutex, broad lifetime propagation, spawn, channels, await, unsafe, FFI, public traits, feature flags, guards, or partial setup"
expect_file_contains "declares the existing narrow route" "$TRIGGERS" \
  "(rule rust-code rust-engineering)"

out="$($FOLD_CHECK "$TRIGGERS" rust-code --roles-dir "$ROOT/sme" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -Fq "rust-engineering" && printf '%s' "$out" | grep -Fq "1 unique role(s)"; then
  PASS=$((PASS + 1))
  printf '  ok  live fold_check still resolves only rust-engineering\n'
else
  FAIL=$((FAIL + 1))
  FAILS="${FAILS}\n  FAIL rust-code route: exit ${rc}; output: ${out}"
fi

echo
echo "Rust engineering grounding: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '%b\n' "$FAILS"
  exit 1
fi
