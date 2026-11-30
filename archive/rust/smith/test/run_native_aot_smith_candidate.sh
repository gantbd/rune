#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
fixture="$root/src/rust/smith/test/fixtures/native-aot-continuation.machine.rune"
unsupported="$root/src/rust/smith/test/fixtures/invoked.machine.rune"
harness="$root/src/rust/smith/test/native_aot_harness.c"
work=$(mktemp -d /private/tmp/rune-smith-native-candidate.XXXXXX)
trap 'rm -rf "$work"' EXIT
export CARGO_TARGET_DIR="$work/target"
smith="$CARGO_TARGET_DIR/debug/smith"
spike="$CARGO_TARGET_DIR/debug/smith-native-spike"
verifier="$CARGO_TARGET_DIR/debug/smith-native-verify-spike"

cargo build --manifest-path "$root/src/rust/Cargo.toml" --package smith \
  --bin smith --bin smith-native-spike --bin smith-native-verify-spike \
  --locked --offline --quiet

candidate_args=(
  "$fixture" --scry "$root/bin/scry"
  --object "$work/candidate.o" --manifest "$work/candidate-manifest.json"
  --source-output "$work/candidate-source.rune"
  --typed-ir-output "$work/candidate-typed-ir.sexp"
  --execution-ir-output "$work/candidate-execution-ir.json"
)
"$smith" native-candidate "${candidate_args[@]}" --non-production \
  >"$work/candidate.stdout" 2>"$work/candidate.observation"
"$verifier" "$work/candidate.o" "$work/candidate-manifest.json" \
  >"$work/candidate-verification.json"
jq -e '.status == "verified" and .code_bytes == 152 and .state_count == 3' \
  "$work/candidate-verification.json" >/dev/null

if "$smith" native-candidate "${candidate_args[@]/candidate/nonacknowledged}" \
  >"$work/nonacknowledged.stdout" 2>"$work/nonacknowledged.stderr"; then
  echo 'Smith native candidate compiled without the non-production acknowledgement' >&2
  exit 1
fi
test ! -e "$work/nonacknowledged.o"
test ! -e "$work/nonacknowledged-manifest.json"

if "$smith" native-candidate "$unsupported" --scry "$root/bin/scry" \
  --object "$work/unsupported.o" --manifest "$work/unsupported-manifest.json" \
  --source-output "$work/unsupported-source.rune" \
  --typed-ir-output "$work/unsupported-typed-ir.sexp" \
  --execution-ir-output "$work/unsupported-execution-ir.json" \
  --non-production >"$work/unsupported.stdout" 2>"$work/unsupported.stderr"; then
  echo 'Smith native candidate admitted unsupported invoked-machine semantics' >&2
  exit 1
fi
test ! -e "$work/unsupported.o"
test ! -e "$work/unsupported-manifest.json"
test ! -e "$work/unsupported-source.rune"
test ! -e "$work/unsupported-typed-ir.sexp"
test ! -e "$work/unsupported-execution-ir.json"

"$spike" compile "$fixture" --scry "$root/bin/scry" \
  --object "$work/spike.o" --manifest "$work/spike-manifest.json" \
  --source-output "$work/spike-source.rune" \
  --typed-ir-output "$work/spike-typed-ir.sexp" \
  --execution-ir-output "$work/spike-execution-ir.json" \
  >"$work/spike.stdout" 2>"$work/spike.observation"
cmp "$work/candidate-source.rune" "$work/spike-source.rune"
cmp "$work/candidate-typed-ir.sexp" "$work/spike-typed-ir.sexp"
jq -S 'del(.emitter_sha256)' "$work/candidate-execution-ir.json" \
  >"$work/candidate-semantic-ir.json"
jq -S 'del(.emitter_sha256)' "$work/spike-execution-ir.json" \
  >"$work/spike-semantic-ir.json"
cmp "$work/candidate-semantic-ir.json" "$work/spike-semantic-ir.json"

cc "$harness" "$work/candidate.o" -o "$work/candidate-runner"
cc "$harness" "$work/spike.o" -o "$work/spike-runner"
comparisons=0
for state in 0 1 2 99; do
  for evidence in {0..15}; do
    test "$($work/candidate-runner "$state" "$evidence")" = \
      "$($work/spike-runner "$state" "$evidence")"
    comparisons=$((comparisons + 1))
  done
done

jq -n \
  --argjson comparisons "$comparisons" \
  --arg object_sha256 "$(jq -r .object_sha256 "$work/candidate-manifest.json")" \
  --arg execution_ir_sha256 "$(jq -r .execution_ir_sha256 "$work/candidate-manifest.json")" \
  '{status:"smith-native-admission-candidate-qualified",
    comparisons:$comparisons,object_sha256:$object_sha256,
    execution_ir_sha256:$execution_ir_sha256,
    checks:{shared_compiler_implementation:true,artifact_verifier_passed:true,
      canonical_source_equal:true,typed_ir_equal:true,semantic_ir_equal:true,
      runtime_outcomes_equal:true,non_production_acknowledgement_required:true,
      unsupported_semantics_emit_zero_files:true},
    boundary:"Smith public admission-candidate surface; not an admitted target or production authorization"}'
