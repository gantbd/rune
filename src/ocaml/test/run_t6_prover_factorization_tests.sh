#!/bin/bash
# t6_prover PT-4 N=3 :grounded factorization verification test (per ADR-0376
# ENG-2-PT-4 + sketch ADR-0386 PT-4 ratify; extends PT-2 contract per
# ADR-0380 with N=3 lens-rune instances achieving :grounded T6 verdict per
# ADR-0288 N=3 path-verifier promotion precedent).
#
# Verifies the OCaml-side T6 prover at PT-4 SUBSTANTIVE tier per Mac Lane
# CWM §III.4 universal property of factorization. PT-4 contract:
#
#   - PT-4 header line names PT-4 tier + N=3 :bool promotion path
#     verbatim per ADR-0288 + Mac Lane CWM §III.4 anchor verbatim per
#     ADR-0263 §3 cite-the-deciding-discipline
#   - all N=3 known lens-rune instances report :grounded (third instance
#     tensor-holofractal-graph-projection-v1 added at PT-4 per ADR-0357
#     §"future tensor-holofractal-graph-projection-v1" verbatim
#     structural substantiation + ADR-0359 commutativity-witness cross-
#     reference)
#   - aggregate verdict line reports grounded/refuted/hold_quantum/mu
#     counts honestly per ADR-0283 §1.b R2 with N=3 SUBSTANTIATED
#     verbatim per ADR-0288 promotion-path
#   - no spurious :refuted, :hold_quantum, :mu at PT-4 happy path
#   - no Belnap :both per [[feedback_bool_rail_no_skip]]
#   - PT-4 emits N=3 :bool promotion path SUBSTANTIATED + PT-5
#     dispatcher aggregate per ADR-0367 earns the actual flip
#
# Sibling to run_t6_prover_smoke_tests.sh (V1 SKELETON contract — retired
# in PT-2 cycle); PT-2 contract is preserved at PT-4 (Mac Lane CWM §III.4
# verification mechanism is unchanged; PT-4 EXTENDS the closed-world
# Lens_rune.known set from N=2 to N=3 per ADR-0288 precedent).
#
# Mirrors scry's run_0280_suffix_tests.sh discipline.

set -euo pipefail

T6_PROVER=${T6_PROVER:?T6_PROVER env var must point at the built t6_prover.exe}

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

# Capture the output once; verify multiple BLUF-shaped invariants.
output="$("$T6_PROVER")"

# Invariant 1: tool name + PT-4 tier disclosure on header line per ADR-0290
# BLUF + N=3 :bool promotion path per ADR-0288 + Mac Lane CWM §III.4
# anchor named verbatim per ADR-0263 §3 cite-the-deciding-discipline.
echo "$output" | grep -qE '^t6_prover \(PT-4 :grounded admission tier; N=3 :bool promotion path per ADR-0288; Mac Lane CWM §III\.4 verification\)$' \
  || fail "header line missing or malformed (ADR-0290 BLUF violation OR ADR-0288 N=3 path missing OR Mac Lane §III.4 anchor missing)"

# Invariant 2: known lens-rune instance 1 (mass-energy-marginal per ADR-0359)
# verifies :grounded via Mac Lane CWM §III.4 universal property of
# factorization at PT-4 SEMANTIC layer (preserved from PT-2 substantive
# verification per ADR-0380).
echo "$output" | grep -qE 'mass-energy-marginal-projection-v1 ─ :grounded$' \
  || fail "ADR-0359 mass-energy-marginal-projection-v1 not reported :grounded at PT-4"

# Invariant 3: known lens-rune instance 2 (weapon-vs-forge-joint per ADR-0360)
# verifies :grounded via Mac Lane CWM §III.4 at PT-4 SEMANTIC layer
# (preserved from PT-2).
echo "$output" | grep -qE 'weapon-vs-forge-joint-projection-v1 ─ :grounded$' \
  || fail "ADR-0360 weapon-vs-forge-joint-projection-v1 not reported :grounded at PT-4"

# Invariant 4 (PT-4 NEW): known lens-rune instance 3 (tensor-holofractal-
# graph-projection-v1 per ADR-0357 §"future tensor-holofractal-graph-
# projection-v1" verbatim structural substantiation + ADR-0359
# commutativity-witness cross-reference) verifies :grounded via Mac Lane
# CWM §III.4 — THE PT-4 THIRD INSTANCE that lands N=3.
echo "$output" | grep -qE 'tensor-holofractal-graph-projection-v1 ─ :grounded$' \
  || fail "ADR-0357 + ADR-0359 tensor-holofractal-graph-projection-v1 (PT-4 third instance) not reported :grounded — substrate-floor PT-4 regression"

# Invariant 5: aggregate verdict line names PT-4 tier honestly per ADR-0283
# §1.b R2 — N=3 of 3 :grounded + 0 refuted/hold_quantum/mu + N=3 promotion
# path SUBSTANTIATED verbatim per ADR-0288 + PT-5 dispatcher per ADR-0367
# earns the flip.
echo "$output" | grep -qE 'verdict: 3 of 3 :grounded; 0 :refuted; 0 :hold_quantum; 0 :mu; PT-4 tier \(Mac Lane CWM §III\.4\); N=3 :bool promotion path SUBSTANTIATED per ADR-0288 \(PT-5 dispatcher aggregate per ADR-0367 earns the flip\)$' \
  || fail "aggregate verdict line missing or malformed (ADR-0283 tier-honesty OR ADR-0288 N=3 SUBSTANTIATED OR ADR-0367 PT-5 path missing)"

# Invariant 6: no spurious :refuted verdicts at PT-4 happy path. All N=3
# known lens-rune instances declare non-empty FN + T + commutativity-
# witness; factorization MUST succeed for each. Refusal would indicate
# substrate-floor regression OR lens-rune slot drift.
if echo "$output" | grep -qE '─ :refuted'; then
  fail "PT-4 emitted :refuted at known instance — substrate-floor regression OR lens-rune slot drift across N=3"
fi

# Invariant 7: no spurious :hold_quantum at PT-4 for known instances.
# Hold_quantum is reserved for unknown-lens-id path (PT-3 cross-language
# probe earns); all N=3 known instances promote to :grounded via Mac Lane
# §III.4.
if echo "$output" | grep -qE '(mass-energy-marginal-projection-v1|weapon-vs-forge-joint-projection-v1|tensor-holofractal-graph-projection-v1) ─ :hold_quantum$'; then
  fail "PT-4 emitted :hold_quantum at known instance — N=3 promotion path SUBSTANTIATED should keep all instances at :grounded"
fi

# Invariant 8: no Belnap Both at PT-4 verdict shape per
# [[feedback_bool_rail_no_skip]] — universal-property-of-factorization is
# structurally exclusive (η exists XOR does not). Both would indicate
# substrate-floor categorical-algebra violation.
if echo "$output" | grep -qiE ':both'; then
  fail "PT-4 emitted Belnap :both — refused kill-on-sight per substrate floor (factorization is structurally exclusive)"
fi

# Invariant 9: no Curry-Howard folklore-trap emission per ADR-0287 §3 +
# ADR-0376 §HQ + ADR-0382 Curry-Howard tier-split refinement (Layer 1
# at OCaml HM + GADTs IS Curry-Howard appropriate but the prover does
# NOT name Curry-Howard in emission — Mac Lane CWM §III.4 IS the
# deciding discipline). FSM is coalgebra, not λ-term; T6 is categorical-
# factorization, not type-as-proposition.
if echo "$output" | grep -qE 'curry_howard'; then
  fail "PT-4 emitted Curry-Howard reference — refused as folklore-trap per ADR-0287 §3 + ADR-0382 tier-split"
fi

# Invariant 10 (PT-4 NEW): N=3 distinct lens-id lines surface in the
# output (substrate-floor regression check — closed-world Lens_rune.known
# set extension MUST surface all three at text emission per ADR-0290 BLUF
# + ADR-0203 skip-not).
n_lens_lines=$(echo "$output" | grep -cE '^\s+[a-z][-a-z0-9]*-v1 ─ :' || true)
if [ "$n_lens_lines" -ne 3 ]; then
  fail "PT-4 expected N=3 per-instance lines; observed $n_lens_lines (substrate-floor closed-world Lens_rune.known set regression)"
fi

echo "PASS: t6_prover PT-4 N=3 factorization verification tests (10 invariants verified)"
