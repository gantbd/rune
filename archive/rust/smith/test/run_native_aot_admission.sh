#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d /private/tmp/rune-native-admission.XXXXXX)
trap 'rm -rf "$work"' EXIT
export CARGO_TARGET_DIR="$work/target"
tool="$CARGO_TARGET_DIR/debug/smith-native-admission-spike"
packet="$work/packet"
identity="human-sponsor@example.invalid"
namespace="rune.native.smith-admission.v1"

cargo build --manifest-path "$root/src/rust/Cargo.toml" --package smith \
  --bin smith-native-admission-spike --locked --offline --quiet
mkdir -p "$packet/ledger"

for name in \
  build-environment-verification.json build-environment.json \
  bundle-verification.json ledger/00000000000000000000.json \
  native-smith-admission.machine.rune native-smith-admission.sexp \
  qualification-allowed-signers qualification-bundle.rnb \
  release-qualification.json revoked-keys transparency-record.json \
  transparency-verification.json; do
  printf 'qualified fixture: %s\n' "$name" >"$packet/$name"
done

digest_a="sha256:$(printf a | shasum -a 256 | awk '{print $1}')"
digest_b="sha256:$(printf b | shasum -a 256 | awk '{print $1}')"
digest_c="sha256:$(printf c | shasum -a 256 | awk '{print $1}')"
digest_d="sha256:$(printf d | shasum -a 256 | awk '{print $1}')"
digest_e="sha256:$(printf e | shasum -a 256 | awk '{print $1}')"
jq -n \
  --arg machine "$digest_a" --arg typed_ir "$digest_b" \
  --arg bundle "$digest_c" --arg build "$digest_d" --arg head "$digest_e" \
  '{format:"rune.native-smith-admission-review.v1",
    status:"pending-human-sponsor",
    candidate_commit:"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    machine_sha256:$machine,typed_ir_sha256:$typed_ir,
    qualification:{full_command:"make test-native-aot-spike",passed:true,
      semantic_outcomes:64,reproducible_artifacts:10,
      unsupported_semantics_emit_zero_files:true},
    bundle:{sha256:$bundle,signer_kind:"ephemeral-qualification-identity",
      accountable_sponsor_signature:false},
    build_environment:{evidence_sha256:$build,clean_committed_tree:true,
      hermetic:false,retained_dependency_count:5},
    transparency:{head_sha256:$head,checkpointed_outside_ledger:true,
      publicly_witnessed:false},
    allowed_decisions:["admit-bounded-native-smith-target",
      "return-for-remediation"],
    production_rollout_authorized:false,
    excluded_semantics:["effects","authority settlement","invoked children",
      "choice","cross-platform claims"],
    known_gaps:["ephemeral qualification signer","same-repository verifier",
      "local transparency checkpoint","non-hermetic build"]}' \
  >"$packet/review.json"

packet_files=(
  build-environment-verification.json build-environment.json
  bundle-verification.json ledger/00000000000000000000.json
  native-smith-admission.machine.rune native-smith-admission.sexp
  qualification-allowed-signers qualification-bundle.rnb
  release-qualification.json review.json revoked-keys
  transparency-record.json transparency-verification.json
)
(
  cd "$packet"
  shasum -a 256 "${packet_files[@]}" >SHA256SUMS
)

ssh-keygen -q -t ed25519 -N '' -f "$work/sponsor-key"
printf '%s %s\n' "$identity" "$(cat "$work/sponsor-key.pub")" \
  >"$work/allowed-signers"
: >"$work/revoked-keys"
common=(
  --review "$packet/review.json" --checksums "$packet/SHA256SUMS"
  --trust-policy "$work/allowed-signers"
  --revocation-policy "$work/revoked-keys"
  --sponsor-identity "$identity"
)

"$tool" prepare "${common[@]}" \
  --decision admit-bounded-native-smith-target \
  --output "$work/request.json" \
  >"$work/prepare.json"
jq -e '.status == "prepared-unsigned" and
  .decision == "admit-bounded-native-smith-target" and
  .production_rollout_authorized == false' "$work/prepare.json" >/dev/null
ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "$namespace" \
  "$work/request.json"
"$tool" verify "${common[@]}" --request "$work/request.json" \
  --signature "$work/request.json.sig" >"$work/admitted.json"
jq -e '.status == "bounded-smith-target-admitted" and
  .decision == "admit-bounded-native-smith-target" and
  .production_rollout_authorized == false' "$work/admitted.json" >/dev/null

"$tool" prepare "${common[@]}" --decision return-for-remediation \
  --output "$work/return.json" >"$work/prepare-return.json"
jq -e '.status == "prepared-unsigned" and
  .decision == "return-for-remediation" and
  (.boundary | contains("cannot admit the target")) and
  .production_rollout_authorized == false' \
  "$work/prepare-return.json" >/dev/null
ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "$namespace" \
  "$work/return.json"
"$tool" verify "${common[@]}" --request "$work/return.json" \
  --signature "$work/return.json.sig" >"$work/returned.json"
jq -e '.status == "smith-admission-returned" and
  .decision == "return-for-remediation" and
  .production_rollout_authorized == false' "$work/returned.json" >/dev/null

if "$tool" prepare "${common[@]}" \
  --decision admit-bounded-native-smith-target \
  --output "$work/request.json" \
  >/dev/null 2>&1; then
  echo 'admission tool overwrote an existing request' >&2
  exit 1
fi

if "$tool" prepare "${common[@]}" --decision production-rollout \
  --output "$work/unknown-decision.json" >/dev/null 2>&1; then
  echo 'admission tool prepared an unknown human decision' >&2
  exit 1
fi

broadened_payload=$(jq -c \
  '.payload.decision = "production-rollout" |
   .payload.production_rollout_authorized = true | .payload' \
  "$work/request.json")
broadened_digest="sha256:$(printf '%s' "$broadened_payload" | shasum -a 256 | awk '{print $1}')"
jq --arg digest "$broadened_digest" \
  '.payload.decision = "production-rollout" |
   .payload.production_rollout_authorized = true |
   .request_sha256 = $digest' "$work/request.json" >"$work/broadened.json"
ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "$namespace" \
  "$work/broadened.json"
if "$tool" verify "${common[@]}" --request "$work/broadened.json" \
  --signature "$work/broadened.json.sig" >/dev/null 2>&1; then
  echo 'valid sponsor signature broadened admission into production rollout' >&2
  exit 1
fi

cp "$work/sponsor-key.pub" "$work/revoked-sponsor"
revoked_common=("${common[@]}")
revoked_common[7]="$work/revoked-sponsor"
if "$tool" verify "${revoked_common[@]}" --request "$work/request.json" \
  --signature "$work/request.json.sig" >/dev/null 2>&1; then
  echo 'admission tool accepted a revoked sponsor' >&2
  exit 1
fi

cp "$work/request.json" "$work/wrong-namespace.json"
ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "rune.native.unrelated.v1" \
  "$work/wrong-namespace.json"
if "$tool" verify "${common[@]}" --request "$work/wrong-namespace.json" \
  --signature "$work/wrong-namespace.json.sig" >/dev/null 2>&1; then
  echo 'admission tool accepted another signature namespace' >&2
  exit 1
fi

cp "$packet/build-environment.json" "$work/build-environment.backup"
printf 'tamper\n' >>"$packet/build-environment.json"
if "$tool" verify "${common[@]}" --request "$work/request.json" \
  --signature "$work/request.json.sig" >/dev/null 2>&1; then
  echo 'admission tool accepted a mutated packet entry' >&2
  exit 1
fi
mv "$work/build-environment.backup" "$packet/build-environment.json"

cp "$packet/review.json" "$work/review.backup"
jq '.build_environment.hermetic = true' "$work/review.backup" \
  >"$packet/review.json"
(
  cd "$packet"
  shasum -a 256 "${packet_files[@]}" >SHA256SUMS
)
if "$tool" prepare "${common[@]}" \
  --decision admit-bounded-native-smith-target \
  --output "$work/false-hermetic.json" \
  >/dev/null 2>&1; then
  echo 'admission tool accepted a false hermeticity claim' >&2
  exit 1
fi

jq -n \
  --arg request_sha256 "$(jq -r .request_sha256 "$work/admitted.json")" \
  --arg candidate_commit "$(jq -r .candidate_commit "$work/admitted.json")" \
  '{status:"native-smith-admission-control-qualified",
    request_sha256:$request_sha256,candidate_commit:$candidate_commit,
    decision:"admit-bounded-native-smith-target",
    checks:{exact_packet_bound:true,closed_decision:true,
      human_return_path:true,unknown_decision_refused:true,
      production_rollout_false:true,no_overwrite:true,
      live_policy_rechecked_around_signature:true,
      broadened_signed_decision_refused:true,revoked_sponsor_refused:true,
      wrong_namespace_refused:true,mutated_packet_refused:true,
      false_hermeticity_claim_refused:true},
    boundary:"qualified control only; the ephemeral test sponsor does not admit the real candidate"}'
