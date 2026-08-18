#!/bin/bash
# preservation_prover PT-2 N=2 :grounded counit-law verification test (per
# ADR-0391 ENG-3-PT-2 + sketch ADR-0395 PT-2 ratify; extends PT-1 SKELETON
# contract per ADR-0393 with N=2 lens-rune instances achieving :grounded
# preservation verdict via actual Awodey 2010 §6 cofree-comonad counit-law
# verification mechanism).
#
# Verifies the OCaml-side preservation prover at PT-2 SUBSTANTIVE tier per
# Awodey 2010 §6 cofree-comonad counit law ε ∘ inject = id_engram. PT-2
# contract:
#
#   - PT-2 header line names PT-2 tier + Awodey 2010 §6 cofree-comonad
#     counit law verification verbatim per ADR-0263 §3 cite-the-deciding-
#     discipline
#   - both known V1 lens-rune instances NOW report :grounded (promoted
#     from PT-1 SKELETON's blanket :hold_quantum per ADR-0288 V1 → :bool
#     earn-condition path)
#   - aggregate verdict line reports grounded/refuted/hold_quantum/mu
#     counts honestly per ADR-0283 §1.b R2 with Awodey 2010 §6 + ADR-0361
#     anchor named verbatim + PT-4 N=3 :bool promotion path verbatim per
#     ADR-0288
#   - no spurious :refuted, :hold_quantum, :mu at PT-2 happy path
#     (substrate-floor regression check)
#   - no Belnap :both per [[feedback_bool_rail_no_skip]] + ADR-0361
#     §Substrate-floor-refusal (universal invariant structurally exclusive
#     at engram-identity layer; DISTINCT from ENG-4 distinguishability
#     where Belnap Both IS diagnostic)
#   - no Curry-Howard folklore-trap reference at emission per ADR-0287
#     §3 + ADR-0382 Layer 2 refusal (Layer 1 OCaml HM + GADT IS Curry-
#     Howard appropriate but Awodey 2010 §6 IS the deciding discipline
#     named at emission per ADR-0263 §3)
#   - Cofree GADT structural exclusivity preserved (universal property
#     of counit law: ε ∘ inject = id_engram XOR does not — Both refused)
#   - closed-world atom discipline preserved across N=2 instances
#     (substrate-floor regression check — closed-world Lens_rune.known
#     set extension MUST surface all two at text emission per ADR-0290
#     BLUF + ADR-0203 skip-not)
#
# Sibling to run_t6_prover_factorization_tests.sh PT-2 contract at T6
# grain (ADR-0380 ENG-2-PT-2 PARALLEL PRECEDENT); MIRRORS structural
# shape at preservation grain — same per-instance :grounded check + same
# aggregate tier-honest check + same closed-world atom regression check.
#
# The V1 SKELETON test (run_preservation_prover_smoke_tests.sh) is
# RETIRED at this cycle — V1 SKELETON :hold_quantum contract is
# superseded by PT-2 :grounded contract per ADR-0264 earned-only earn-
# condition fulfilled. PT-3 BEAM↔OCaml integration earns new JSON wire-
# format test invariants when it lands (mirroring ENG-2-PT-3 ADR-0384
# precedent at preservation grain).
#
# Mirrors scry's run_0280_suffix_tests.sh discipline + t6_prover's
# run_t6_prover_factorization_tests.sh PT-2 discipline.

set -euo pipefail

PRESERVATION_PROVER=${PRESERVATION_PROVER:?PRESERVATION_PROVER env var must point at the built preservation_prover.exe}

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

# Capture the output once; verify multiple BLUF-shaped invariants.
output="$("$PRESERVATION_PROVER")"

# Invariant 1: tool name + PT-2 tier disclosure on header line per ADR-0290
# BLUF + Awodey 2010 §6 cofree-comonad counit law anchor named verbatim
# per ADR-0263 §3 cite-the-deciding-discipline.
echo "$output" | grep -qE '^preservation_prover \(PT-2 :grounded admission tier; Awodey 2010 §6 cofree-comonad counit law verification\)$' \
  || fail "header line missing or malformed (ADR-0290 BLUF violation OR Awodey 2010 §6 anchor missing)"

# Invariant 2: known lens-rune instance 1 (mass-energy-marginal per ADR-0359)
# verifies :grounded via Awodey 2010 §6 cofree-comonad counit law at
# PT-2 SEMANTIC layer (promoted from V1 SKELETON :hold_quantum per
# ADR-0288 V1 → :bool earn-condition path).
echo "$output" | grep -qE 'mass-energy-marginal-projection-v1 ─ :grounded$' \
  || fail "ADR-0359 mass-energy-marginal-projection-v1 not reported :grounded at PT-2"

# Invariant 3: known lens-rune instance 2 (weapon-vs-forge-joint per ADR-0360)
# verifies :grounded via Awodey 2010 §6 counit law at PT-2 SEMANTIC layer
# (promoted from V1 SKELETON).
echo "$output" | grep -qE 'weapon-vs-forge-joint-projection-v1 ─ :grounded$' \
  || fail "ADR-0360 weapon-vs-forge-joint-projection-v1 not reported :grounded at PT-2"

# Invariant 4: aggregate verdict line names PT-2 tier honestly per ADR-0283
# §1.b R2 — N=2 of 2 :grounded + 0 refuted/hold_quantum/mu + Awodey 2010
# §6 cofree-comonad counit law cite per ADR-0263 §3 + ADR-0361 cite +
# PT-4 N=3 :bool promotion path verbatim per ADR-0288.
echo "$output" | grep -qE 'verdict: 3 of 3 :grounded; 0 :refuted; 0 :hold_quantum; 0 :mu; PT-2 tier \(Awodey 2010 §6 cofree-comonad counit law per ADR-0361\); PT-4 earns N=3 :bool promotion per ADR-0288$' \
  || fail "aggregate verdict line missing or malformed at N=3 substantiation (PT-4 ADR-0398)"

# Invariant 5: no spurious :refuted verdicts at PT-2 happy path. Both known
# lens-rune instances declare non-empty FN + commutativity-witness slots;
# counit law MUST verify for each. Refusal would indicate substrate-floor
# regression OR lens-rune slot drift.
if echo "$output" | grep -qE '─ :refuted'; then
  fail "PT-2 emitted :refuted at known instance — substrate-floor regression OR lens-rune slot drift across N=2"
fi

# Invariant 6: no spurious :hold_quantum at PT-2 for known instances.
# Hold_quantum is reserved for unknown-lens-id path (PT-3 cross-language
# probe earns); both known instances promote to :grounded via Awodey
# 2010 §6 counit law per ADR-0288 V1 → :bool earn-condition path.
if echo "$output" | grep -qE '(mass-energy-marginal-projection-v1|weapon-vs-forge-joint-projection-v1|tensor-holofractal-graph-projection-v1) ─ :hold_quantum$'; then
  fail "PT-2 emitted :hold_quantum at known instance — counit-law verification mechanism shipped should promote to :grounded across N=3 (PT-4 ADR-0398)"
fi

# Invariant 7: no Belnap Both at PT-2 verdict shape per
# [[feedback_bool_rail_no_skip]] + ADR-0361 §Substrate-floor-refusal —
# the universal invariant identity-chain-of(P(E,L)) ⊇ identity-chain-of(E)
# is structurally exclusive at engram-identity layer (containment holds
# OR does not); Belnap Both refused kill-on-sight at preservation —
# DISTINCT from ENG-4 distinguishability where Belnap Both IS diagnostic.
if echo "$output" | grep -qiE ':both'; then
  fail "PT-2 emitted Belnap :both — refused kill-on-sight per ADR-0361 §Substrate-floor-refusal + [[feedback_bool_rail_no_skip]] (universal invariant is structurally exclusive at engram-identity layer)"
fi

# Invariant 8: counit law named verbatim per Awodey 2010 §6 at aggregate
# emission line. The deciding categorical discipline per ADR-0263 §3
# MUST be named at the substrate-floor formatter emission — folklore-tier
# substitutes refused. The Awodey 2010 §6 citation IS the substrate-floor
# anchor for the PT-2 counit-law verification mechanism per ADR-0186 §6
# cofree-comonad-extract LOAD-BEARING.
echo "$output" | grep -qE 'Awodey 2010 §6' \
  || fail "Awodey 2010 §6 cofree-comonad counit law NOT named verbatim — ADR-0263 §3 cite-the-deciding-discipline violation"

# Invariant 9: Cofree GADT structural exclusivity preserved per ADR-0287
# §3 + ADR-0382 Curry-Howard tier-split. The counit law ε ∘ inject =
# id_engram is structurally exclusive (Belnap T/F at categorical lattice);
# no Curry-Howard reference at emission per ADR-0287 §3 + ADR-0376 §HQ +
# ADR-0382 Layer 2 refusal (Layer 1 at OCaml HM + GADTs IS Curry-Howard
# appropriate but the prover does NOT name Curry-Howard in emission —
# Awodey 2010 §6 IS the deciding discipline per ADR-0263 §3). Cofree-
# comonad is NOT λ-term; counit-law is categorical-comonad-law not
# type-as-proposition.
if echo "$output" | grep -qE 'curry_howard'; then
  fail "PT-2 emitted Curry-Howard reference — refused as folklore-trap per ADR-0287 §3 + ADR-0382 Layer 2 refusal"
fi

# Invariant 10: substrate-identity-chain anchor named at aggregate per
# ADR-0361 PS-C5 invariant LOAD-BEARING. The PT-2 verification mechanism
# discharges the substrate-identity-chain preservation invariant per
# ADR-0361 §Composition-with-substrate-floor; the aggregate emission
# MUST name ADR-0361 at substrate-floor per ADR-0263 §3 + ADR-0290 BLUF.
echo "$output" | grep -qE 'ADR-0361' \
  || fail "ADR-0361 substrate-identity-chain preservation invariant NOT named — ADR-0263 §3 cite-the-deciding-discipline violation at substrate-floor anchor"

# Invariant 11: closed-world Lens_rune.known set discipline preserved
# across N=2 instances per ADR-0203 skip-not + ADR-0314 §A b1 atom-DoS
# defense — substrate-floor regression check; closed-world Lens_rune.known
# set MUST surface all two at text emission per ADR-0290 BLUF.
n_lens_lines=$(echo "$output" | grep -cE '^\s+[a-z][-a-z0-9]*-v1 ─ :' || true)
if [ "$n_lens_lines" -ne 3 ]; then
  fail "PT-4 expected N=3 per-instance lines; observed $n_lens_lines (substrate-floor closed-world Lens_rune.known set regression OR Lens_rune.find_by_id failure per ADR-0398 N=3 admission)"
fi

# Invariant 13 (PT-4 NEW): tensor-holofractal-graph-projection-v1 :grounded
# per ADR-0357 §"future" structural declaration admitted at OCaml-side
# Lens_rune.known set; Awodey 2010 §6 counit-law verification mechanism
# from PT-2 ADR-0395 unchanged; instance count extended; promotion-path
# substantiated per ADR-0288 N=3 + ADR-0386 PARALLEL PRECEDENT at T6 grain.
echo "$output" | grep -qE 'tensor-holofractal-graph-projection-v1 ─ :grounded$' \
  || fail "ADR-0357 §future tensor-holofractal-graph-projection-v1 third instance not reported :grounded at PT-4"

# Invariant 12: PT-4 N=3 promotion path named verbatim per ADR-0288 V1 →
# :bool earn-condition. PT-2 substantiates the counit-law verification
# mechanism; PT-4 earns N=3 :grounded across heterogeneous lens-rune
# shapes per ENG-2-PT-4 ADR-0386 N=3 substantiation discipline at
# preservation grain.
echo "$output" | grep -qE 'PT-4 earns N=3 :bool promotion per ADR-0288' \
  || fail "PT-4 N=3 :bool promotion path NOT named verbatim — ADR-0288 V1 → :bool earn-condition path missing"

echo "PASS: preservation_prover PT-4 N=3 counit-law verification tests (13 invariants verified)"
