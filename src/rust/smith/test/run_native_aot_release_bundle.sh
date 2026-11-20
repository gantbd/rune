#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
if test -n "${RUNE_NATIVE_RELEASE_WORK:-}"; then
  work=$RUNE_NATIVE_RELEASE_WORK
  mkdir -p "$work"
else
  work=$(mktemp -d /private/tmp/rune-native-release.XXXXXX)
  trap 'rm -rf "$work"' EXIT
fi
export RUNE_NATIVE_TRUST_WORK="$work/trust"
bash "$root/src/rust/smith/test/run_native_aot_trust_closure.sh" \
  >"$work/trust.stdout"

emitter="$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-spike"
artifact_verifier="$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-verify-spike"
continuation_verifier="$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-continuation-spike"
authorizer="$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-authorize-spike"
release="$RUNE_NATIVE_TRUST_WORK/target/release/smith-native-release-spike"
identity="human-sponsor@example.invalid"
namespace="rune.native.authorization.v1"

ssh-keygen -q -t ed25519 -N '' -f "$work/sponsor-key"
printf '%s %s\n' "$identity" "$(cat "$work/sponsor-key.pub")" \
  >"$work/allowed-signers"

authorization_common=(
  --source "$RUNE_NATIVE_TRUST_WORK/source.rune"
  --scry "$root/bin/scry"
  --typed-ir "$RUNE_NATIVE_TRUST_WORK/typed-ir.sexp"
  --emitter "$emitter"
  --execution-ir "$RUNE_NATIVE_TRUST_WORK/execution-ir.json"
  --object "$RUNE_NATIVE_TRUST_WORK/kernel.o"
  --manifest "$RUNE_NATIVE_TRUST_WORK/manifest.json"
  --verifier "$artifact_verifier"
  --runner "$RUNE_NATIVE_TRUST_WORK/runner"
  --continuation-verifier "$continuation_verifier"
  --continuation "$RUNE_NATIVE_TRUST_WORK/step2.json"
  --qualification "$RUNE_NATIVE_TRUST_WORK/trust-qualification.json"
  --trust-policy "$work/allowed-signers"
  --sponsor-identity "$identity"
)
"$authorizer" prepare "${authorization_common[@]}" --output "$work/request.json" \
  >"$work/prepare.json"
ssh-keygen -q -Y sign -f "$work/sponsor-key" -n "$namespace" "$work/request.json"
: >"$work/revoked-keys"

bundle_inputs=(
  --source "$RUNE_NATIVE_TRUST_WORK/source.rune"
  --scry "$root/bin/scry"
  --typed-ir "$RUNE_NATIVE_TRUST_WORK/typed-ir.sexp"
  --emitter "$emitter"
  --execution-ir "$RUNE_NATIVE_TRUST_WORK/execution-ir.json"
  --object "$RUNE_NATIVE_TRUST_WORK/kernel.o"
  --manifest "$RUNE_NATIVE_TRUST_WORK/manifest.json"
  --artifact-verifier "$artifact_verifier"
  --runner "$RUNE_NATIVE_TRUST_WORK/runner"
  --continuation-verifier "$continuation_verifier"
  --continuation "$RUNE_NATIVE_TRUST_WORK/step2.json"
  --qualification "$RUNE_NATIVE_TRUST_WORK/trust-qualification.json"
  --authorization-tool "$authorizer"
  --trust-policy "$work/allowed-signers"
  --authorization-request "$work/request.json"
  --authorization-signature "$work/request.json.sig"
)

"$release" assemble "${bundle_inputs[@]}" --output "$work/release-a.rnb" \
  >"$work/assemble-a.json"
"$release" assemble "${bundle_inputs[@]}" --output "$work/release-b.rnb" \
  >"$work/assemble-b.json"
cmp "$work/release-a.rnb" "$work/release-b.rnb"
"$release" verify --bundle "$work/release-a.rnb" \
  --trusted-policy "$work/allowed-signers" \
  --revocation-policy "$work/revoked-keys" >"$work/verify.json"
jq -e '.status == "verified" and .entries == 16 and
  .decision == "continue-bounded-experiment" and
  .bundle_sha256 != null and .format_overhead_bytes > 0 and
  .revocation_checked == true and .revocation_policy_sha256 != null' \
  "$work/verify.json" >/dev/null

cp "$work/sponsor-key.pub" "$work/revoked-sponsor"
if "$release" verify --bundle "$work/release-a.rnb" \
  --trusted-policy "$work/allowed-signers" \
  --revocation-policy "$work/revoked-sponsor" >/dev/null 2>&1; then
  echo 'release verifier accepted a signature from a revoked sponsor key' >&2
  exit 1
fi

if "$release" assemble "${bundle_inputs[@]}" --output "$work/release-a.rnb" \
  >/dev/null 2>&1; then
  echo 'release assembler overwrote an existing bundle' >&2
  exit 1
fi

cp "$work/release-a.rnb" "$work/corrupted.rnb"
printf '\000' | dd of="$work/corrupted.rnb" bs=1 seek=64 conv=notrunc 2>/dev/null
if "$release" verify --bundle "$work/corrupted.rnb" \
  --trusted-policy "$work/allowed-signers" >/dev/null 2>&1; then
  echo 'release verifier accepted a corrupted bundle' >&2
  exit 1
fi

ssh-keygen -q -t ed25519 -N '' -f "$work/foreign-key"
printf '%s %s\n' "$identity" "$(cat "$work/foreign-key.pub")" \
  >"$work/foreign-policy"
if "$release" verify --bundle "$work/release-a.rnb" \
  --trusted-policy "$work/foreign-policy" >/dev/null 2>&1; then
  echo 'release verifier accepted a foreign external trust anchor' >&2
  exit 1
fi

cp "$RUNE_NATIVE_TRUST_WORK/source.rune" "$work/foreign-source.rune"
printf '\n' >>"$work/foreign-source.rune"
foreign_inputs=("${bundle_inputs[@]}")
foreign_inputs[1]="$work/foreign-source.rune"
if "$release" assemble "${foreign_inputs[@]}" --output "$work/foreign.rnb" \
  >/dev/null 2>&1; then
  echo 'release assembler accepted source bytes outside signed lineage' >&2
  exit 1
fi

jq -n \
  --arg bundle_sha256 "$(jq -r .bundle_sha256 "$work/verify.json")" \
  --argjson bundle_bytes "$(jq -r .bundle_bytes "$work/verify.json")" \
  --argjson payload_bytes "$(jq -r .payload_bytes "$work/verify.json")" \
  --argjson overhead_bytes "$(jq -r .format_overhead_bytes "$work/verify.json")" \
  '{status:"deterministic-release-bundle-qualified",
    bundle_sha256:$bundle_sha256,bundle_bytes:$bundle_bytes,
    payload_bytes:$payload_bytes,format_overhead_bytes:$overhead_bytes,
    entries:16,
    checks:{byte_identical_reassembly:true,path_independent_verification:true,
      exact_external_trust_anchor:true,no_overwrite_publication:true,
      corruption_refused:true,foreign_trust_anchor_refused:true,
      empty_revocation_policy_passed:true,revoked_sponsor_refused:true,
      unsigned_source_substitution_refused:true,
      canonical_source_preserved:true,typed_ir_preserved:true,
      scry_and_emitter_identities_preserved:true},
    nonclaims:["reproducibility not established across toolchain versions",
      "not a hermetic dependency build",
      "not the accountable human sponsor ceremony","not Smith admission",
      "not production rollout","not correctness proof"]}'
