#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d /private/tmp/rune-native-authorization.XXXXXX)
trap 'rm -rf "$work"' EXIT
export RUNE_NATIVE_TRUST_WORK="$work/trust"
bash "$root/src/rust/smith/test/run_native_aot_trust_closure.sh" \
  >"$work/trust.stdout"

authorizer="$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-authorize-spike"
verifier="$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-verify-spike"
continuation_verifier="$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-continuation-spike"
identity="human-sponsor@example.invalid"
namespace="rune.native.authorization.v1"

ssh-keygen -q -t ed25519 -N '' -f "$work/sponsor-key"
printf '%s %s\n' "$identity" "$(cat "$work/sponsor-key.pub")" \
  >"$work/allowed-signers"

common=(
  --source "$RUNE_NATIVE_TRUST_WORK/source.rune"
  --scry "$root/bin/scry"
  --typed-ir "$RUNE_NATIVE_TRUST_WORK/typed-ir.sexp"
  --emitter "$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-spike"
  --execution-ir "$RUNE_NATIVE_TRUST_WORK/execution-ir.json"
  --object "$RUNE_NATIVE_TRUST_WORK/kernel.o"
  --manifest "$RUNE_NATIVE_TRUST_WORK/manifest.json"
  --verifier "$verifier"
  --runner "$RUNE_NATIVE_TRUST_WORK/runner"
  --continuation-verifier "$continuation_verifier"
  --continuation "$RUNE_NATIVE_TRUST_WORK/step2.json"
  --qualification "$RUNE_NATIVE_TRUST_WORK/trust-qualification.json"
  --trust-policy "$work/allowed-signers"
  --sponsor-identity "$identity"
)

"$authorizer" prepare "${common[@]}" --output "$work/request.json" \
  >"$work/prepare.json"
jq -e '.status == "prepared-unsigned" and
  .decision == "continue-bounded-experiment"' "$work/prepare.json" >/dev/null

ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "$namespace" "$work/request.json"
"$authorizer" verify "${common[@]}" --request "$work/request.json" \
  --signature "$work/request.json.sig" >"$work/authorized.json"
jq -e '.status == "owner-authorized" and
  .decision == "continue-bounded-experiment" and
  .sponsor_identity == "human-sponsor@example.invalid"' \
  "$work/authorized.json" >/dev/null

jq '.payload.continuation_sequence = 999' "$work/request.json" \
  >"$work/tampered-request.json"
if "$authorizer" verify "${common[@]}" --request "$work/tampered-request.json" \
  --signature "$work/request.json.sig" >/dev/null 2>&1; then
  echo 'authorization verifier accepted request bytes not covered by signature' >&2
  exit 1
fi

broadened_payload=$(jq -c '.payload.decision = "production-rollout" | .payload' \
  "$work/request.json")
broadened_digest="sha256:$(printf '%s' "$broadened_payload" | shasum -a 256 | awk '{print $1}')"
jq --arg digest "$broadened_digest" \
  '.payload.decision = "production-rollout" | .request_sha256 = $digest' \
  "$work/request.json" >"$work/broadened-request.json"
ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "$namespace" \
  "$work/broadened-request.json"
if "$authorizer" verify "${common[@]}" --request "$work/broadened-request.json" \
  --signature "$work/broadened-request.json.sig" >/dev/null 2>&1; then
  echo 'authorization verifier let a valid sponsor signature broaden decision scope' >&2
  exit 1
fi

if "$authorizer" verify "${common[@]/$identity/foreign@example.invalid}" \
  --request "$work/request.json" --signature "$work/request.json.sig" \
  >/dev/null 2>&1; then
  echo 'authorization verifier accepted a foreign sponsor identity' >&2
  exit 1
fi

ssh-keygen -q -t ed25519 -N '' -f "$work/foreign-key"
printf '%s %s\n' "$identity" "$(cat "$work/foreign-key.pub")" \
  >"$work/foreign-policy"
cp "$work/request.json" "$work/foreign-request.json"
ssh-keygen -q -Y sign -f "$work/foreign-key" -n "$namespace" \
  "$work/foreign-request.json"
foreign_common=("${common[@]}")
foreign_common[${#foreign_common[@]}-3]="$work/foreign-policy"
if "$authorizer" verify "${foreign_common[@]}" --request "$work/foreign-request.json" \
  --signature "$work/foreign-request.json.sig" >/dev/null 2>&1; then
  echo 'authorization verifier accepted a cryptographically valid replacement policy' >&2
  exit 1
fi

printf '%s valid-before="20200101Z" %s\n' "$identity" \
  "$(cat "$work/sponsor-key.pub")" >"$work/expired-policy"
expired_common=("${common[@]}")
expired_common[${#expired_common[@]}-3]="$work/expired-policy"
"$authorizer" prepare "${expired_common[@]}" --output "$work/expired-request.json" \
  >/dev/null
ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "$namespace" \
  "$work/expired-request.json"
if "$authorizer" verify "${expired_common[@]}" --request "$work/expired-request.json" \
  --signature "$work/expired-request.json.sig" >/dev/null 2>&1; then
  echo 'authorization verifier accepted a sponsor key outside its validity window' >&2
  exit 1
fi

cp "$work/request.json" "$work/wrong-namespace-request.json"
ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "rune.native.unrelated.v1" \
  "$work/wrong-namespace-request.json"
if "$authorizer" verify "${common[@]}" --request "$work/wrong-namespace-request.json" \
  --signature "$work/wrong-namespace-request.json.sig" >/dev/null 2>&1; then
  echo 'authorization verifier accepted a signature from another namespace' >&2
  exit 1
fi

cp "$RUNE_NATIVE_TRUST_WORK/trust-qualification.json" "$work/qualification.backup"
jq '.checks.observations_match_verified_fabric = false' \
  "$work/qualification.backup" >"$RUNE_NATIVE_TRUST_WORK/trust-qualification.json"
if "$authorizer" verify "${common[@]}" --request "$work/request.json" \
  --signature "$work/request.json.sig" >/dev/null 2>&1; then
  echo 'authorization verifier accepted degraded qualification evidence' >&2
  exit 1
fi
mv "$work/qualification.backup" "$RUNE_NATIVE_TRUST_WORK/trust-qualification.json"

jq -n \
  --arg request_sha256 "$(jq -r .request_sha256 "$work/authorized.json")" \
  --arg trust_policy_sha256 "$(jq -r .trust_policy_sha256 "$work/authorized.json")" \
  '{status:"bounded-owner-authorization-qualified",
    decision:"continue-bounded-experiment",
    request_sha256:$request_sha256,
    trust_policy_sha256:$trust_policy_sha256,
    checks:{exact_request_signature:true,external_policy_identity:true,
      live_lineage_reverified:true,qualification_lineage_joined:true,
      tampered_request_refused:true,foreign_identity_refused:true,
      broadened_signed_decision_refused:true,
      replacement_policy_rebinding_refused:true,
      wrong_signature_namespace_refused:true,
      expired_sponsor_policy_refused:true,
      degraded_qualification_refused:true},
    nonclaims:["not Smith admission","not production rollout",
      "not effect settlement","not proof of correctness",
      "ephemeral test sponsor is not the accountable human"]}'
