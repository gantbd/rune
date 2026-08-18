#!/bin/bash
# t6_prover PT-4 JSON wire-format test (per ADR-0376 ENG-2-PT-4 + sketch
# ADR-0386 PT-4 ratify; extends PT-3 contract per ADR-0384 with N=3
# lens-rune instances at NDJSON wire format).
#
# Verifies the OCaml-side T6 prover's --format=json wire-format
# contract at PT-4 tier. Locks the substrate-floor JSON shape the
# BEAM-runtime SmithT6Verifier.verify_via_ocaml/2 consumer parses
# across N=3 instances.
#
# Substrate-floor JSON shape per emitted per-instance NDJSON line:
#
#   {"verdict": "grounded" | "hold_quantum" | "refused" | "mu",
#    "lens_rune_id": "<lens-id-string>",
#    "tier": "pt-4"}
#
# Aggregate line shape:
#
#   {"aggregate": true, "grounded": N, "refused": N,
#    "hold_quantum": N, "mu": N, "total": N, "tier": "pt-4",
#    "anchor": "Mac Lane CWM §III.4",
#    "promotion_path": "PT-4 SUBSTANTIATES N=3 :bool promotion per ADR-0288 (PT-5 dispatcher per ADR-0367 earns the flip)"}
#
# Cites: ADR-0287 Belnap 4-valued (verdict closed-world atom set);
# ADR-0203 skip-not (unknown flag refused; non-zero exit);
# ADR-0314 §A b1 atom-DoS defense (closed-world atom emission only);
# ADR-0381 non-Turing-completeness substrate-floor (Layer 1 OCaml
# prover bounded by construction); ADR-0382 Curry-Howard tier-split
# (Layer 1 verdict serialization for Layer 2 BEAM consumption);
# ADR-0376 §ENG-2-PT-3 (Path A external-process fork/exec); ADR-0290
# BLUF (NDJSON one-line-per-emission discipline);
# [[feedback_bool_rail_no_skip]] (Belnap Both REFUSED at wire format).
#
# Sibling to run_t6_prover_factorization_tests.sh (PT-2 text format
# tests); both run at dune runtest.

set -euo pipefail

T6_PROVER=${T6_PROVER:?T6_PROVER env var must point at the built t6_prover.exe}

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

# Capture --format=json output once; verify multiple JSON-shape invariants.
json_output="$("$T6_PROVER" --format=json)"

# Invariant 1: JSON output is NON-EMPTY (substrate-floor regression check).
# Empty output would indicate silent default-pass per
# [[feedback_bool_rail_no_skip]] — refused.
if [ -z "$json_output" ]; then
  fail "PT-3 --format=json emitted empty output (silent default-pass refused per skip-not)"
fi

# Invariant 2: Per-instance NDJSON lines emit valid closed-world verdict
# atoms ONLY per ADR-0287 Belnap + ADR-0203 skip-not + ADR-0314 §A b1.
# Allowed: grounded, hold_quantum, refused, mu. Belnap Both REFUSED at
# proof per [[feedback_bool_rail_no_skip]].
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
# tier atom per ADR-0264 earned-only. PT-4 emits tier "pt-4" reflecting
# N=3 :bool promotion path SUBSTANTIATED per ADR-0288 (advanced from
# PT-3's "pt-2" tier on N=3 admission per ADR-0264 earned-only).
while IFS= read -r line; do
  if ! echo "$line" | grep -qE '"tier":"pt-4"'; then
    fail "PT-4 per-instance line missing or wrong tier (line: $line; expected pt-4 per ADR-0264 + ADR-0288)"
  fi
done <<< "$per_instance_lines"

# Invariant 5: Aggregate line emits with substrate-floor required fields
# (grounded/refused/hold_quantum/mu counts + total + tier + Mac Lane
# anchor verbatim per ADR-0263 §3 cite-the-deciding-discipline +
# promotion_path per ADR-0288).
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
echo "$aggregate_line" | grep -qE '"anchor":"Mac Lane CWM §III\.4"' \
  || fail "aggregate line missing Mac Lane CWM §III.4 anchor (ADR-0263 §3 cite-the-deciding-discipline violation)"
echo "$aggregate_line" | grep -qE '"promotion_path":"PT-4 SUBSTANTIATES N=3 :bool promotion per ADR-0288 \(PT-5 dispatcher per ADR-0367 earns the flip\)"' \
  || fail "aggregate line missing PT-4 SUBSTANTIATES N=3 promotion_path per ADR-0288 + ADR-0367"

# Invariant 5a (PT-4 NEW): aggregate "total" is N=3 + "tier" is "pt-4".
echo "$aggregate_line" | grep -qE '"total":3' \
  || fail "PT-4 aggregate line total != 3 (closed-world Lens_rune.known set regression — PT-4 substantiates N=3 per ADR-0288)"
echo "$aggregate_line" | grep -qE '"tier":"pt-4"' \
  || fail "PT-4 aggregate line tier missing or wrong (expected pt-4 per ADR-0264 earned-only)"
echo "$aggregate_line" | grep -qE '"grounded":3' \
  || fail "PT-4 aggregate line grounded count != 3 (Mac Lane CWM §III.4 verification regression across N=3)"

# Invariant 6: Substrate-floor regression — at PT-4 happy path, all N=3
# known instances (mass-energy-marginal-projection-v1 per ADR-0359 +
# weapon-vs-forge-joint-projection-v1 per ADR-0360 + tensor-holofractal-
# graph-projection-v1 per ADR-0357 §"future tensor-holofractal-graph-
# projection-v1" + ADR-0359 commutativity-witness cross-reference) MUST
# emit "verdict":"grounded" via Mac Lane §III.4 verification per PT-2
# substantive mechanism (PT-4 EXTENDS PT-2's known set with the third
# instance per ADR-0288 N=3 path-verifier promotion precedent).
echo "$json_output" | grep -qE '"verdict":"grounded","lens_rune_id":"mass-energy-marginal-projection-v1"' \
  || fail "PT-4 mass-energy-marginal-projection-v1 not :grounded (PT-2 substantive regression OR JSON ordering violation)"
echo "$json_output" | grep -qE '"verdict":"grounded","lens_rune_id":"weapon-vs-forge-joint-projection-v1"' \
  || fail "PT-4 weapon-vs-forge-joint-projection-v1 not :grounded (PT-2 substantive regression OR JSON ordering violation)"
echo "$json_output" | grep -qE '"verdict":"grounded","lens_rune_id":"tensor-holofractal-graph-projection-v1"' \
  || fail "PT-4 tensor-holofractal-graph-projection-v1 not :grounded — PT-4 third-instance substrate-floor regression (ADR-0357 + ADR-0359 substantiation broken OR Lens_rune.known set inconsistent)"

# Invariant 7: No folklore markers in JSON output per ADR-0287 §3 +
# ADR-0376 §HQ folklore-trap discipline (Curry-Howard) +
# [[project_pies_belnap_evaluator_mapping]] (Kleene refused as
# folklore-trap). Belnap Both refused per [[feedback_bool_rail_no_skip]].
if echo "$json_output" | grep -qiE 'curry_howard|kleene'; then
  fail "PT-3 emitted folklore-trap marker (Curry-Howard or Kleene refused per ADR-0287 §3 + ADR-0376 §HQ)"
fi
if echo "$json_output" | grep -qE '"verdict":"both"'; then
  fail "PT-3 emitted Belnap :both — refused kill-on-sight per [[feedback_bool_rail_no_skip]]"
fi

# Invariant 8: Unknown --format value refused per ADR-0203 skip-not +
# ADR-0314 §A b1 closed-world atom set discipline. Non-zero exit
# REQUIRED (silent default-pass would violate substrate-floor).
set +e
"$T6_PROVER" --format=xml > /dev/null 2>&1
exit_code=$?
set -e
if [ "$exit_code" -eq 0 ]; then
  fail "PT-3 admitted --format=xml (closed-world atom set violation per ADR-0314 §A b1)"
fi

# Invariant 9: Unknown flag refused per ADR-0203 skip-not. Non-zero exit
# REQUIRED.
set +e
"$T6_PROVER" --bogus-flag > /dev/null 2>&1
exit_code=$?
set -e
if [ "$exit_code" -eq 0 ]; then
  fail "PT-3 admitted unknown flag --bogus-flag (skip-not discipline violation)"
fi

# Invariant 10: --format=text (default) remains BACKWARD-COMPATIBLE
# at PT-4 — PT-2 verification mechanism preserved per ADR-0264 earned-
# only; PT-4 header advances tier disclosure to PT-4 reflecting N=3
# :bool promotion path SUBSTANTIATED. The text format MUST emit the
# PT-4 header line + N=3 per-instance lines + aggregate line per PT-4
# test contract (run separately at run_t6_prover_factorization_tests.sh).
text_output="$("$T6_PROVER" --format=text)"
echo "$text_output" | grep -qE '^t6_prover \(PT-4 :grounded admission tier; N=3 :bool promotion path per ADR-0288; Mac Lane CWM §III\.4 verification\)$' \
  || fail "PT-4 --format=text header tier regression (expected PT-4 header per ADR-0288 N=3 path)"

# Invariant 11 (PT-4 NEW): NDJSON per-instance line count is N=3 (the
# substrate-floor Lens_rune.known set size). Closed-world admission
# discipline per ADR-0203 skip-not + ADR-0314 §A b1 — N=N+1 admission
# earns substrate-touching commit.
n_per_instance=$(echo "$json_output" | grep -cE '^\{"verdict":' || true)
if [ "$n_per_instance" -ne 3 ]; then
  fail "PT-4 expected N=3 per-instance NDJSON lines; observed $n_per_instance (substrate-floor closed-world Lens_rune.known set regression)"
fi

echo "PASS: t6_prover PT-4 JSON wire-format tests (12 invariants verified)"
