#!/bin/bash
# distinguishability_prover PT-2 N=2 Cover-Thomas 1991 §2 mutual information
# independence discriminator verification test (per ADR-0410 ENG-4-PT-2 +
# sketch ADR-0428 PT-2 ratify; extends PT-1 SKELETON contract per ADR-0427
# with N=2 lens-rune instances achieving substantive verdicts via actual
# Cover-Thomas 1991 §2 I(X;Y) calculation).
#
# Verifies the OCaml-side distinguishability prover at PT-2 SUBSTANTIVE tier
# per Cover-Thomas 1991 §2 mutual information independence discriminator
# I(X;Y) = ΣΣ p(x,y) log(p(x,y)/(p(x)p(y))). PT-2 contract:
#
#   - PT-2 header line names PT-2 tier + Cover-Thomas 1991 §2 mutual
#     information independence discriminator verbatim per ADR-0263 §3
#     cite-the-deciding-discipline
#   - mass-energy-marginal-projection-v1 (MARGINAL lens at wedge-107)
#     NOW reports :both with :marginal_joint_dependent_belnap_both_diagnostic
#     diagnostic_reason — Belnap Both DIAGNOSTIC FIRST OPERATIONAL per
#     ADR-0287 §3 + ADR-0360 §"marginal admits both readings at wedge-107"
#     LOAD-BEARING substrate-floor structure (promoted from V1 SKELETON
#     :hold_quantum per ADR-0288 V1 → :bool earn-condition path)
#   - weapon-vs-forge-joint-projection-v1 (JOINT lens at wedge-107) NOW
#     reports :grounded with :marginal_joint_independent diagnostic_reason
#     — Cover-Thomas 1991 §2 I(X;Y) ≈ 0 verifies independence
#   - aggregate verdict line reports grounded/refused/both/hold_quantum/mu
#     counts honestly per ADR-0283 §1.b R2 with Cover-Thomas 1991 §2 +
#     ADR-0360 anchor named verbatim + PT-4 N=3 :bool promotion path
#     verbatim per ADR-0288
#   - no spurious :refuted at PT-2 happy path (substrate-floor regression
#     check)
#   - no spurious :hold_quantum at known instances (PT-2 promotion check;
#     Hold_quantum reserved for insufficient-factor-data path)
#   - Belnap Both ADMITTED-AS-DIAGNOSTIC per ADR-0287 §3 + ADR-0360 +
#     ADR-0410 LOAD-BEARING substrate-floor structure — DISTINCT from
#     ENG-3 preservation kill-on-sight per ADR-0361 §Substrate-floor-refusal
#   - no Curry-Howard folklore-trap reference at emission per ADR-0287 §3
#     + ADR-0382 Layer 2 refusal (Layer 1 OCaml HM is appropriate but
#     Cover-Thomas 1991 IS the deciding discipline)
#   - closed-world atom discipline preserved (4-variant diagnostic_reason
#     V2 closed-world set: :marginal_joint_independent /
#     :marginal_joint_dependent_belnap_both_diagnostic /
#     :insufficient_factor_data / :epsilon_boundary_unresolvable +
#     :marginal_admits_both_readings_at_wedge_107 preserved from V1)
#
# Sibling to run_preservation_prover_counit_law_tests.sh PT-2 contract at
# preservation grain (ADR-0395 PARALLEL PRECEDENT). MIRRORS structural
# shape at distinguishability grain — but with substrate-floor asymmetry:
# preservation collapses Belnap Both to refused (kill-on-sight per ADR-
# 0361); distinguishability ADMITS Belnap Both as DIAGNOSTIC (per ADR-0287
# §3 + ADR-0360 wedge-107 LOAD-BEARING).
#
# The V1 SKELETON test (run_distinguishability_prover_smoke_tests.sh) is
# RETIRED at this cycle — V1 SKELETON :hold_quantum contract is superseded
# by V2 :grounded/:both substantive contract per ADR-0264 earned-only
# earn-condition fulfilled (mirrors ENG-3-PT-2 ADR-0395 retirement of V1
# SKELETON test at preservation grain).
#
# Mirrors scry's run_0280_suffix_tests.sh + t6_prover's
# run_t6_prover_factorization_tests.sh + preservation_prover's
# run_preservation_prover_counit_law_tests.sh PT-2 discipline.

set -euo pipefail

DISTINGUISHABILITY_PROVER=${DISTINGUISHABILITY_PROVER:?DISTINGUISHABILITY_PROVER env var must point at the built distinguishability_prover.exe}

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

# Capture the output once; verify multiple BLUF-shaped invariants.
output="$("$DISTINGUISHABILITY_PROVER")"

# Invariant 1: tool name + PT-2 tier disclosure on header line per ADR-0290
# BLUF + Cover-Thomas 1991 §2 mutual information independence discriminator
# anchor named verbatim per ADR-0263 §3 cite-the-deciding-discipline.
echo "$output" | grep -qE '^distinguishability_prover \(PT-2 :grounded/:both admission tier; Cover-Thomas 1991 §2 mutual information independence discriminator\)$' \
  || fail "header line missing or malformed (ADR-0290 BLUF violation OR Cover-Thomas 1991 §2 anchor missing)"

# Invariant 2: wedge-107 MARGINAL lens (mass-energy-marginal-projection-v1
# per ADR-0359) verifies :both with :marginal_joint_dependent_belnap_both_diagnostic
# diagnostic_reason. Belnap Both DIAGNOSTIC FIRST OPERATIONAL per ADR-0287
# §3 + ADR-0360 §"marginal admits both readings at wedge-107" verbatim
# LOAD-BEARING substrate-floor structure — DISTINCT from ENG-3 preservation
# kill-on-sight per ADR-0361 §Substrate-floor-refusal.
echo "$output" | grep -qE 'mass-energy-marginal-projection-v1 ─ :both \(:marginal_joint_dependent_belnap_both_diagnostic; mi=' \
  || fail "ADR-0359 mass-energy-marginal-projection-v1 not reported :both with :marginal_joint_dependent_belnap_both_diagnostic at PT-2 — Belnap Both DIAGNOSTIC FIRST OPERATIONAL path violated"

# Invariant 3: wedge-107 JOINT lens (weapon-vs-forge-joint-projection-v1
# per ADR-0360) verifies :grounded with :marginal_joint_independent
# diagnostic_reason. Cover-Thomas 1991 §2 Theorem 2.4.1: I(X;Y) ≈ 0
# verifies independence — distinguishability achieved at joint pairing.
echo "$output" | grep -qE 'weapon-vs-forge-joint-projection-v1 ─ :grounded \(:marginal_joint_independent; mi=' \
  || fail "ADR-0360 weapon-vs-forge-joint-projection-v1 not reported :grounded with :marginal_joint_independent at PT-2"

# Invariant 4: aggregate verdict line names PT-2 tier honestly per ADR-0283
# §1.b R2 — 1 :grounded + 0 :refuted + 1 :both (DIAGNOSTIC) + 0 :hold_quantum
# + 0 :mu — Cover-Thomas 1991 §2 cite + ADR-0360 cite per ADR-0263 §3 +
# PT-4 N=3 :bool promotion path verbatim per ADR-0288.
echo "$output" | grep -qE 'verdict: 1 of 2 :grounded; 0 :refuted; 1 :both \(DIAGNOSTIC\); 0 :hold_quantum; 0 :mu; PT-2 tier \(Cover-Thomas 1991 §2 mutual information per ADR-0360\); PT-4 earns N=3 :bool promotion per ADR-0288$' \
  || fail "aggregate verdict line missing or malformed (ADR-0283 tier-honesty violation OR Cover-Thomas 1991 §2 cite missing OR PT-4 promotion path absent)"

# Invariant 5: no spurious :refuted at PT-2 happy path. Both known
# lens-rune instances declare well-formed engram_pair shapes (balanced
# factor arrays + N≥3 samples); Cover-Thomas 1991 §2 MI MUST compute
# substantively. Refusal would indicate substrate-floor regression OR
# engram_pair shape drift.
if echo "$output" | grep -qE '─ :refuted'; then
  fail "PT-2 emitted :refuted at known instance — substrate-floor regression OR engram_pair shape drift across N=2"
fi

# Invariant 6: no spurious :hold_quantum at PT-2 for known instances. The
# wedge-107 hardcoded engram_pairs ship N=8 samples per factor; well
# above the N≥3 threshold for Cover-Thomas 1991 §2 MI convergence.
# Hold_quantum is reserved for :insufficient_factor_data path.
if echo "$output" | grep -qE '(mass-energy-marginal-projection-v1|weapon-vs-forge-joint-projection-v1) ─ :hold_quantum'; then
  fail "PT-2 emitted :hold_quantum at known instance — Cover-Thomas 1991 §2 mechanism shipped should promote to :grounded/:both across N=2"
fi

# Invariant 7: Cover-Thomas 1991 named verbatim per ADR-0263 §3 at
# aggregate emission. The deciding informational discipline per ADR-0263
# §3 MUST be named at the substrate-floor formatter emission — folklore-
# tier substitutes refused. The Cover-Thomas 1991 §2 citation IS the
# substrate-floor anchor for the PT-2 mutual information independence
# discriminator mechanism per ADR-0410 §"Default recommendation Candidate
# C" + ADR-0369 V2 promotion at distinguishability grain.
echo "$output" | grep -qE 'Cover-Thomas 1991' \
  || fail "Cover-Thomas 1991 mutual information independence discriminator NOT named verbatim — ADR-0263 §3 cite-the-deciding-discipline violation"

# Invariant 8: ADR-0360 substrate-floor anchor named at aggregate per
# ADR-0263 §3 cite-the-deciding-discipline. The V2 mechanism discharges
# the distinguishability invariant per ADR-0360; the aggregate emission
# MUST name ADR-0360 at substrate-floor per ADR-0263 §3 + ADR-0290 BLUF.
echo "$output" | grep -qE 'ADR-0360' \
  || fail "ADR-0360 weapon-vs-forge marginal-vs-joint distinguishability invariant NOT named — ADR-0263 §3 cite-the-deciding-discipline violation at substrate-floor anchor"

# Invariant 9: Belnap Both ADMITTED at distinguishability per ADR-0287 §3
# + ADR-0360 + ADR-0410 LOAD-BEARING substrate-floor structure asymmetry.
# DISTINCT from ENG-3 preservation kill-on-sight per ADR-0361. The
# wedge-107 case MUST surface :both verdict — this is the substrate-floor
# Belnap Both DIAGNOSTIC FIRST OPERATIONAL path per ADR-0287 §3.
echo "$output" | grep -qE ':both \(DIAGNOSTIC\)' \
  || fail "Belnap Both DIAGNOSTIC not surfaced at aggregate — ADR-0287 §3 + ADR-0360 LOAD-BEARING substrate-floor structure violated"

# Invariant 10: no Curry-Howard folklore-trap reference at emission per
# ADR-0287 §3 + ADR-0382 Layer 2 refusal. Layer 1 OCaml HM + GADT IS
# Curry-Howard appropriate but the prover does NOT name Curry-Howard in
# emission — Cover-Thomas 1991 §2 IS the deciding discipline per ADR-0263
# §3. mutual information is informational-theoretic NOT type-as-proposition.
if echo "$output" | grep -qE 'curry_howard'; then
  fail "PT-2 emitted Curry-Howard reference — refused as folklore-trap per ADR-0287 §3 + ADR-0382 Layer 2 refusal"
fi

# Invariant 11: closed-world Lens_rune.known set discipline preserved at
# N=2 per ADR-0203 skip-not + ADR-0314 §A b1 atom-DoS defense — substrate-
# floor regression check; closed-world known_lens_ids set MUST surface
# both instances at text emission per ADR-0290 BLUF.
n_lens_lines=$(echo "$output" | grep -cE '^\s+[a-z][-a-z0-9]*-v1 ─ :' || true)
if [ "$n_lens_lines" -ne 2 ]; then
  fail "PT-2 expected N=2 per-instance lines; observed $n_lens_lines (substrate-floor closed-world known_lens_ids set regression)"
fi

# Invariant 12: PT-4 N=3 promotion path named verbatim per ADR-0288 V1 →
# :bool earn-condition. PT-2 substantiates the Cover-Thomas 1991 §2
# mechanism at N=2; PT-4 earns N=3 across heterogeneous projection shapes
# per ENG-2-PT-4 ADR-0386 + ENG-3-PT-4 ADR-0398 N=3 substantiation
# discipline at distinguishability grain.
echo "$output" | grep -qE 'PT-4 earns N=3 :bool promotion per ADR-0288' \
  || fail "PT-4 N=3 :bool promotion path NOT named verbatim — ADR-0288 V1 → :bool earn-condition path missing"

# Invariant 13: mi_value substrate-floor observability per ADR-0290 BLUF.
# V2 emits the computed I(X;Y) value on Grounded + Both verdicts for
# downstream observability — the substrate-floor evidence carrier.
echo "$output" | grep -qE 'mi=[0-9]+\.[0-9]+e' \
  || fail "mi_value substrate-floor observability missing — ADR-0290 BLUF discipline violation"

# Invariant 14: closed-world refusal_reason atom set extension at V2
# (Malformed_engram_pair added per the dispatch contract closed-world
# requirement). The refusal_reason set is 5-variant at V2 (4 V1 + 1 V2);
# the diagnostic_reason set is 5-variant at V2 (1 V1 + 4 V2). New atoms
# are forward-declared at V2 + surface via the closed-world OCaml ADT
# discipline per ADR-0314 §A b1 + warning 37 downgrade — this invariant
# verifies the V2 atom-set EXPANSION did not regress the V1 EMIT path
# (Tensor_factor_overlap_below_threshold still surfaces on unknown-lens-id;
# tested out-of-band — the binary only emits known instances). The
# substantive coverage rides on the OCaml type-system layer per warning
# 37 downgrade preserving forward-declared atoms.
echo "$output" | grep -qE ':marginal_joint_dependent_belnap_both_diagnostic|:marginal_joint_independent' \
  || fail "V2 diagnostic_reason atom set extension not observable at emission — substrate-floor regression"

# Invariant 15: substrate-floor BLUF discipline preserved per ADR-0290.
# The verdict atom MUST surface BEFORE the diagnostic_reason atom in
# per-instance emission shape. Verdict-led emission is substrate-floor.
echo "$output" | grep -qE '─ :(grounded|both|refuted|hold_quantum|mu)' \
  || fail "BLUF verdict-led emission shape regression per ADR-0290 substrate-floor formatter"

echo "PASS: distinguishability_prover PT-2 Cover-Thomas 1991 §2 mutual information tests (15 invariants verified)"
