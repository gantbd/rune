#!/bin/bash
# preservation_prover PT-3 JSON wire-format test (per sketch ADR-0397
# Tensordb ENG-3-PT-3 + ADR-0391 §"Proposed ENG-3 prototyping sequencing"
# PT-3 verbatim; MIRRORS ADR-0384 ENG-2-PT-3 PARALLEL PRECEDENT at
# preservation grain).
#
# Verifies the OCaml-side preservation prover's --format=json wire-format
# contract at PT-3 tier. Locks the substrate-floor JSON shape the BEAM-
# runtime Pies.Tensordb.PreservationRail.verify_via_ocaml/2 consumer parses
# across N=2 lens-rune instances. Per ADR-0395 ENG-3-PT-2 substantive
# Awodey 2010 §6 cofree-comonad counit-law verification mechanism: both
# known instances promoted to :grounded.
#
# Substrate-floor JSON shape per emitted per-instance NDJSON line:
#
#   {"verdict": "grounded" | "hold_quantum" | "refused" | "mu",
#    "lens_rune_id": "<lens-id-string>",
#    "tier": "pt-2"}
#
# Aggregate line shape:
#
#   {"aggregate": true, "grounded": N, "refused": N,
#    "hold_quantum": N, "mu": N, "total": N, "tier": "pt-2",
#    "anchor": "Awodey 2010 §6 cofree-comonad counit law",
#    "adr_cite": "ADR-0361",
#    "promotion_path": "PT-4 earns N=3 :bool promotion per ADR-0288 (ENG-3-PT-5 dispatcher per ADR-0367 + ADR-0389 ENG-2-PT-5 precedent earns the BEAM-side flip)"}
#
# Cites: ADR-0287 Belnap 4-valued (verdict closed-world atom set);
# ADR-0203 skip-not (unknown flag refused; non-zero exit);
# ADR-0314 §A b1 atom-DoS defense (closed-world atom emission only);
# ADR-0381 non-Turing-completeness substrate-floor (Layer 1 OCaml prover
# bounded by construction; bounded verdict serialization);
# ADR-0382 Curry-Howard tier-split (Layer 1 verdict serialization for
# Layer 2 BEAM consumption); ADR-0384 ENG-2-PT-3 PARALLEL PRECEDENT
# (Path A external-process fork/exec at T6 grain; PT-3 mirrors at
# preservation grain); ADR-0395 ENG-3-PT-2 (SEMANTIC verdict substantive
# at OCaml side via Awodey 2010 §6 counit law); ADR-0263 §3 cite-the-
# deciding-discipline (Awodey 2010 §6 + ADR-0361 named verbatim at
# aggregate line); ADR-0290 BLUF (NDJSON one-line-per-emission
# discipline); [[feedback_bool_rail_no_skip]] (Belnap Both REFUSED at
# wire format per ADR-0361 §Substrate-floor-refusal — universal-invariant
# structurally exclusive at engram-identity layer; DISTINCT from ENG-4
# distinguishability where Belnap Both IS diagnostic).
#
# Sibling to run_preservation_prover_counit_law_tests.sh (PT-2 text
# format tests); both run at dune runtest. MIRRORS
# run_t6_prover_json_format_tests.sh PT-3 discipline at T6 grain.

set -euo pipefail

PRESERVATION_PROVER=${PRESERVATION_PROVER:?PRESERVATION_PROVER env var must point at the built preservation_prover.exe}

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

# Capture --format=json output once; verify multiple JSON-shape invariants.
json_output="$("$PRESERVATION_PROVER" --format=json)"

# Invariant 1: JSON output is NON-EMPTY (substrate-floor regression check).
# Empty output would indicate silent default-pass per
# [[feedback_bool_rail_no_skip]] — refused.
if [ -z "$json_output" ]; then
  fail "PT-3 --format=json emitted empty output (silent default-pass refused per skip-not)"
fi

# Invariant 2: Per-instance NDJSON lines emit valid closed-world verdict
# atoms ONLY per ADR-0287 Belnap + ADR-0203 skip-not + ADR-0314 §A b1.
# Allowed: grounded, hold_quantum, refused, mu. Belnap Both REFUSED at
# preservation per [[feedback_bool_rail_no_skip]] + ADR-0361
# §Substrate-floor-refusal.
allowed_verdicts="grounded|hold_quantum|refused|mu"
per_instance_lines=$(echo "$json_output" | grep -E '^\{"verdict":' || true)
if [ -z "$per_instance_lines" ]; then
  fail "PT-3 --format=json missing per-instance verdict lines (NDJSON contract violation)"
fi
while IFS= read -r line; do
  if ! echo "$line" | grep -qE "\"verdict\":\"($allowed_verdicts)\""; then
    fail "PT-3 emitted verdict outside closed-world atom set (line: $line; allowed: $allowed_verdicts per ADR-0287)"
  fi
done <<< "$per_instance_lines"

# Invariant 3: Per-instance lines carry "lens_rune_id" field with non-empty
# string value per ADR-0290 BLUF + ADR-0203 skip-not (lens-rune identity
# is LOAD-BEARING for BEAM-side correlation; absent ID = silent default
# refused).
while IFS= read -r line; do
  if ! echo "$line" | grep -qE '"lens_rune_id":"[^"]+"'; then
    fail "PT-3 per-instance line missing or empty lens_rune_id (line: $line; ADR-0290 BLUF violation)"
  fi
done <<< "$per_instance_lines"

# Invariant 4: Per-instance lines carry "tier" field with closed-world
# tier atom per ADR-0264 earned-only. PT-3 emits tier "pt-2" reflecting
# the OCaml-side SEMANTIC verdict substantive at PT-2 per ADR-0395
# (PT-3 ships the integration boundary only; PT-4 N=3 substantiation
# earns the tier flip to "pt-4" per ADR-0288 + ADR-0386 PT-4 inheritance
# at preservation grain).
while IFS= read -r line; do
  if ! echo "$line" | grep -qE '"tier":"pt-2"'; then
    fail "PT-3 per-instance line missing or wrong tier (line: $line; expected pt-2 per ADR-0264 + ADR-0395 PT-2 substantive)"
  fi
done <<< "$per_instance_lines"

# Invariant 5: Aggregate line emits with substrate-floor required fields
# (grounded/refused/hold_quantum/mu counts + total + tier + Awodey 2010 §6
# anchor verbatim per ADR-0263 §3 cite-the-deciding-discipline + ADR-0361
# substrate-identity-chain invariant cite + PT-4 N=3 promotion path).
aggregate_line=$(echo "$json_output" | grep -E '^\{"aggregate":true' || true)
if [ -z "$aggregate_line" ]; then
  fail "PT-3 --format=json missing aggregate line (ADR-0290 BLUF + tier-honesty discipline violation)"
fi
echo "$aggregate_line" | grep -qE '"grounded":[0-9]+' \
  || fail "aggregate line missing grounded count"
echo "$aggregate_line" | grep -qE '"refused":[0-9]+' \
  || fail "aggregate line missing refused count"
echo "$aggregate_line" | grep -qE '"hold_quantum":[0-9]+' \
  || fail "aggregate line missing hold_quantum count"
echo "$aggregate_line" | grep -qE '"mu":[0-9]+' \
  || fail "aggregate line missing mu count"
echo "$aggregate_line" | grep -qE '"total":[0-9]+' \
  || fail "aggregate line missing total"
echo "$aggregate_line" | grep -qE '"anchor":"Awodey 2010 §6 cofree-comonad counit law"' \
  || fail "aggregate line missing Awodey 2010 §6 cofree-comonad counit law anchor (ADR-0263 §3 cite-the-deciding-discipline violation)"
echo "$aggregate_line" | grep -qE '"adr_cite":"ADR-0361"' \
  || fail "aggregate line missing ADR-0361 substrate-identity-chain preservation invariant cite (ADR-0263 §3 violation)"
echo "$aggregate_line" | grep -qE '"promotion_path":"PT-4 earns N=3 :bool promotion per ADR-0288 \(ENG-3-PT-5 dispatcher per ADR-0367 \+ ADR-0389 ENG-2-PT-5 precedent earns the BEAM-side flip\)"' \
  || fail "aggregate line missing PT-4 N=3 promotion_path per ADR-0288 + ADR-0367 + ADR-0389 inheritance"

# Invariant 5a (PT-4): aggregate "total" is N=3 + "tier" is "pt-2".
echo "$aggregate_line" | grep -qE '"total":3' \
  || fail "PT-4 aggregate line total != 3 (closed-world Lens_rune.known set regression — PT-4 ships N=3 per ADR-0398)"
echo "$aggregate_line" | grep -qE '"tier":"pt-2"' \
  || fail "PT-3 aggregate line tier missing or wrong (expected pt-2 per ADR-0264 earned-only + ADR-0395 PT-2 substantive)"
echo "$aggregate_line" | grep -qE '"grounded":3' \
  || fail "PT-4 aggregate line grounded count != 3 (Awodey 2010 §6 counit law verification regression at N=3 substantiation per ADR-0398)"

# Invariant 6: Substrate-floor regression — at PT-3 happy path, both N=2
# known instances (mass-energy-marginal-projection-v1 per ADR-0359 +
# weapon-vs-forge-joint-projection-v1 per ADR-0360) MUST emit
# "verdict":"grounded" via Awodey 2010 §6 counit-law verification per
# ADR-0395 PT-2 substantive mechanism (PT-3 wire format preserves PT-2
# substantive at JSON serialization layer).
echo "$json_output" | grep -qE '"verdict":"grounded","lens_rune_id":"mass-energy-marginal-projection-v1"' \
  || fail "PT-3 mass-energy-marginal-projection-v1 not :grounded (PT-2 substantive regression OR JSON ordering violation)"
echo "$json_output" | grep -qE '"verdict":"grounded","lens_rune_id":"weapon-vs-forge-joint-projection-v1"' \
  || fail "PT-3 weapon-vs-forge-joint-projection-v1 not :grounded (PT-2 substantive regression OR JSON ordering violation)"
echo "$json_output" | grep -qE '"verdict":"grounded","lens_rune_id":"tensor-holofractal-graph-projection-v1"' \
  || fail "PT-4 tensor-holofractal-graph-projection-v1 third instance not :grounded (ADR-0398 N=3 admission regression)"

# Invariant 7: No folklore markers in JSON output per ADR-0287 §3 +
# ADR-0382 Curry-Howard Layer 2 refusal + [[project_pies_belnap_evaluator_mapping]]
# (Kleene refused as folklore-trap). Belnap Both refused per
# [[feedback_bool_rail_no_skip]] + ADR-0361 §Substrate-floor-refusal.
if echo "$json_output" | grep -qiE 'curry_howard|kleene'; then
  fail "PT-3 emitted folklore-trap marker (Curry-Howard or Kleene refused per ADR-0287 §3 + ADR-0382 Layer 2 refusal)"
fi
if echo "$json_output" | grep -qE '"verdict":"both"'; then
  fail "PT-3 emitted Belnap :both — refused kill-on-sight per [[feedback_bool_rail_no_skip]] + ADR-0361 §Substrate-floor-refusal"
fi

# Invariant 8: Unknown --format value refused per ADR-0203 skip-not +
# ADR-0314 §A b1 closed-world atom set discipline. Non-zero exit
# REQUIRED (silent default-pass would violate substrate-floor).
set +e
"$PRESERVATION_PROVER" --format=xml > /dev/null 2>&1
exit_code=$?
set -e
if [ "$exit_code" -eq 0 ]; then
  fail "PT-3 admitted --format=xml (closed-world atom set violation per ADR-0314 §A b1)"
fi

# Invariant 9: Unknown flag refused per ADR-0203 skip-not. Non-zero exit
# REQUIRED.
set +e
"$PRESERVATION_PROVER" --bogus-flag > /dev/null 2>&1
exit_code=$?
set -e
if [ "$exit_code" -eq 0 ]; then
  fail "PT-3 admitted unknown flag --bogus-flag (skip-not discipline violation)"
fi

# Invariant 10: --format=text (default) remains BACKWARD-COMPATIBLE
# at PT-3 — PT-2 verification mechanism preserved per ADR-0264 earned-
# only; PT-3 ships --format=json as opt-in extension without disturbing
# the PT-2 text contract per ADR-0395. The text format MUST emit the
# PT-2 header line + N=2 per-instance lines + aggregate line per
# run_preservation_prover_counit_law_tests.sh PT-2 test contract.
text_output="$("$PRESERVATION_PROVER" --format=text)"
echo "$text_output" | grep -qE '^preservation_prover \(PT-2 :grounded admission tier; Awodey 2010 §6 cofree-comonad counit law verification\)$' \
  || fail "PT-3 --format=text header tier regression (expected PT-2 header per ADR-0395 SEMANTIC substantive)"

# Invariant 11: NDJSON per-instance line count is N=2 (the substrate-
# floor Lens_rune.known set size at PT-2 per ADR-0395). Closed-world
# admission discipline per ADR-0203 skip-not + ADR-0314 §A b1 — N=N+1
# admission earns substrate-touching commit (PT-4 inherits ADR-0386
# tensor-holofractal-graph-projection-v1 admission at preservation grain).
n_per_instance=$(echo "$json_output" | grep -cE '^\{"verdict":' || true)
if [ "$n_per_instance" -ne 3 ]; then
  fail "PT-4 expected N=3 per-instance NDJSON lines; observed $n_per_instance (substrate-floor closed-world Lens_rune.known set regression OR ADR-0398 third instance admission missing)"
fi

# Invariant 12: NDJSON aggregate line carries Awodey 2010 §6 anchor
# AND ADR-0361 cite — both LOAD-BEARING per ADR-0263 §3 cite-the-
# deciding-discipline. The Awodey 2010 §6 cite is the categorical
# discipline; ADR-0361 is the substrate-floor invariant ID. Two distinct
# substrate-floor cites at the wire-format aggregate per ADR-0290 BLUF
# + ADR-0283 §1.b R2 tier-honesty.
echo "$aggregate_line" | grep -qE 'Awodey 2010' \
  || fail "PT-3 aggregate line missing Awodey 2010 anchor — ADR-0263 §3 cite-the-deciding-discipline violation at wire format"
echo "$aggregate_line" | grep -qE 'ADR-0361' \
  || fail "PT-3 aggregate line missing ADR-0361 substrate-floor invariant cite — ADR-0263 §3 violation at wire format"

echo "PASS: preservation_prover PT-3 JSON wire-format tests (12 invariants verified)"
