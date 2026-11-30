#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
if test -n "${RUNE_NATIVE_TRUST_WORK:-}"; then
  work=$RUNE_NATIVE_TRUST_WORK
  mkdir -p "$work"
else
  work=$(mktemp -d /private/tmp/rune-native-trust.XXXXXX)
  trap 'rm -rf "$work"' EXIT
fi
export CARGO_TARGET_DIR="$work/target"
export RUSTFLAGS="-C debuginfo=0 -C strip=symbols --remap-path-prefix=$root=/rune --remap-path-prefix=$CARGO_TARGET_DIR=/target"
emitter="$CARGO_TARGET_DIR/release/smith-native-spike"
verifier="$CARGO_TARGET_DIR/release/smith-native-verify-spike"
continuation="$CARGO_TARGET_DIR/release/smith-native-continuation-spike"
fixture="$root/src/rust/smith/test/fixtures/native-aot-continuation.machine.rune"

cargo build --manifest-path "$root/src/rust/Cargo.toml" --package smith \
  --bin smith-native-spike --bin smith-native-verify-spike \
  --bin smith-native-continuation-spike --bin smith-native-authorize-spike \
  --bin smith-native-release-spike \
  --bin smith-native-transparency-spike \
  --bin smith-native-build-environment-spike \
  --bin smith-native-admission-spike \
  --release --locked --offline --quiet
"$emitter" compile "$fixture" --scry "$root/bin/scry" \
  --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --source-output "$work/source.rune" --typed-ir-output "$work/typed-ir.sexp" \
  --execution-ir-output "$work/execution-ir.json" \
  >"$work/compile.stdout" 2>"$work/compile.observation"
cc "$root/src/rust/smith/test/native_aot_harness.c" "$work/kernel.o" \
  -o "$work/runner"

"$verifier" "$work/kernel.o" "$work/manifest.json" >"$work/verify.json"
jq -e '.status == "verified" and (.checks|index("non-executable-const-section"))' \
  "$work/verify.json" >/dev/null

"$continuation" advance --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/runner" --evidence 15 \
  --output "$work/step1.json" 2>"$work/step1.observation"
"$continuation" advance --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/runner" --continuation "$work/step1.json" \
  --evidence 15 --output "$work/step2.json" 2>"$work/step2.observation"
"$continuation" verify --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/runner" --continuation "$work/step2.json" \
  >"$work/continuation-verify.json"

test "$(jq -r .payload.state "$work/step1.json")" = 1
test "$(jq -r .payload.sequence "$work/step1.json")" = 1
test "$(jq -r .payload.state "$work/step2.json")" = 2
test "$(jq -r .payload.sequence "$work/step2.json")" = 2
test "$(jq -r .payload.previous_envelope_sha256 "$work/step2.json")" = \
  "$(jq -r .envelope_sha256 "$work/step1.json")"
jq -e '.outcome == "advanced" and .evaluated_obligations == 2 and
  .eligible_transitions == 1 and .candidate_capacity == 1 and
  .duration_boundary == "qualified-host-process"' \
  "$work/step1.observation" >/dev/null

"$continuation" advance --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/runner" --continuation "$work/step2.json" \
  --evidence 15 --output "$work/terminal.json" 2>"$work/terminal.observation"
test ! -e "$work/terminal.json"
jq -e '.outcome == "no_transition" and .checkpoint_written == false and
  .evaluated_obligations == 0 and .eligible_transitions == 0 and
  .candidate_capacity == 0' \
  "$work/terminal.observation" >/dev/null

"$continuation" advance --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/runner" --evidence 0 \
  --output "$work/refused.json" 2>"$work/refused.observation"
test ! -e "$work/refused.json"
jq -e '.outcome == "precondition_denied" and .obligation_digest != null and
  .evaluated_obligations == 1 and .eligible_transitions == 0 and
  .candidate_capacity == 0' \
  "$work/refused.observation" >/dev/null

if "$continuation" advance --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/runner" --evidence 15 \
  --output "$work/step1.json" >"$work/overwrite.stdout" 2>"$work/overwrite.stderr"; then
  echo 'continuation host overwrote an existing checkpoint' >&2
  exit 1
fi

jq '.payload.state = 0' "$work/step2.json" >"$work/tampered-continuation.json"
if "$continuation" verify --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/runner" \
  --continuation "$work/tampered-continuation.json" \
  >"$work/tampered-continuation.stdout" 2>"$work/tampered-continuation.stderr"; then
  echo 'continuation verifier accepted a tampered envelope' >&2
  exit 1
fi

cp "$work/kernel.o" "$work/tampered-kernel.o"
const_offset=$(otool -l "$work/tampered-kernel.o" | awk '
  $1 == "sectname" && $2 == "__const" { found=1; next }
  found && $1 == "offset" { print $2; exit }')
printf '\002' | dd of="$work/tampered-kernel.o" bs=1 seek=$((const_offset + 5)) \
  conv=notrunc 2>/dev/null
tampered_digest="sha256:$(shasum -a 256 "$work/tampered-kernel.o" | awk '{print $1}')"
jq --arg digest "$tampered_digest" '.object_sha256 = $digest' \
  "$work/manifest.json" >"$work/tampered-manifest.json"
if "$verifier" "$work/tampered-kernel.o" "$work/tampered-manifest.json" \
  >"$work/tampered-object.stdout" 2>"$work/tampered-object.stderr"; then
  echo 'artifact verifier accepted invalid descriptor flags' >&2
  exit 1
fi

cp "$work/runner" "$work/foreign-runner"
printf '\000' >>"$work/foreign-runner"
chmod +x "$work/foreign-runner"
if "$continuation" verify --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/foreign-runner" \
  --continuation "$work/step2.json" \
  >"$work/foreign-runner.stdout" 2>"$work/foreign-runner.stderr"; then
  echo 'continuation verifier accepted a foreign runner' >&2
  exit 1
fi

"$continuation" advance --object "$work/kernel.o" --manifest "$work/manifest.json" \
  --verifier "$verifier" --runner "$work/runner" --evidence 15 \
  --output "$work/silent-step.json" 2>&-
test -e "$work/silent-step.json"

for observation in "$work/step1.observation" "$work/step2.observation" \
  "$work/terminal.observation" "$work/refused.observation"; do
  jq -e '.event == "rune.native.step" and .error == false and
    .resource_error == false and .saturation == false and
    .duration_boundary == "qualified-host-process" and
    (.evaluated_obligations | type == "number") and
    (.eligible_transitions | type == "number") and
    (.candidate_capacity | type == "number")' "$observation" >/dev/null
  ! grep -q 'expression' "$observation"
done

qualification=$(jq -n \
  --arg object_sha256 "$(jq -r .object_sha256 "$work/manifest.json")" \
  --arg execution_ir_sha256 "$(jq -r .execution_ir_sha256 "$work/manifest.json")" \
  --arg step1 "$(jq -r .envelope_sha256 "$work/step1.json")" \
  --arg step2 "$(jq -r .envelope_sha256 "$work/step2.json")" \
  '{status:"trust-closure-qualified",object_sha256:$object_sha256,
    execution_ir_sha256:$execution_ir_sha256,
    checks:{non_executable_fabric:true,independent_verifier:true,
      verifier_rejects_rehashed_structural_mutation:true,
      durable_two_step_continuation:true,continuation_chain:[$step1,$step2],
      terminal_refusal_writes_no_checkpoint:true,
      denied_obligation_is_observable:true,overwrite_refused:true,
      tampered_envelope_refused:true,foreign_runner_refused:true,
      telemetry_failure_does_not_control_checkpoint:true,
      observations_are_content_free:true,
      observations_match_verified_fabric:true},
    nonclaims:["no signature or owner authorization","no effect settlement",
      "no child-machine continuation","no rollout decision"]}')
printf '%s\n' "$qualification" >"$work/trust-qualification.json"
printf '%s\n' "$qualification"
