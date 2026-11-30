#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d /private/tmp/rune-native-transparency.XXXXXX)
trap 'rm -rf "$work"' EXIT
export RUNE_NATIVE_RELEASE_WORK="$work/release"
bash "$root/src/rust/smith/test/run_native_aot_release_bundle.sh" \
  >"$work/release-result.json"

transparency="$work/release/trust/target/release/smith-native-transparency-spike"
release_verifier="$work/release/trust/target/release/smith-native-release-spike"
environment_tool="$work/release/trust/target/release/smith-native-build-environment-spike"
bundle="$work/release/release-a.rnb"
trust_policy="$work/release/allowed-signers"
revocation_policy="$work/release/revoked-keys"
candidate_commit=$(git -C "$root" rev-parse HEAD)
environment_inputs=(
  --git "$(command -v git)" --repository "$root"
  --rustc "$(rustup which rustc)" --cargo "$(command -v cargo)" --cc /usr/bin/cc
  --scry "$root/bin/scry" --cargo-lock "$root/src/rust/Cargo.lock"
  --source-commit "$candidate_commit"
)
"$environment_tool" capture "${environment_inputs[@]}" \
  --output "$work/build-environment.json" >/dev/null
"$environment_tool" verify "${environment_inputs[@]}" \
  --evidence "$work/build-environment.json" >/dev/null
mkdir "$work/ledger"

"$transparency" record --ledger "$work/ledger" --bundle "$bundle" \
  --trusted-policy "$trust_policy" --revocation-policy "$revocation_policy" \
  --release-verifier "$release_verifier" \
  --build-environment "$work/build-environment.json" \
  --candidate-commit "$candidate_commit" \
  >"$work/record.json"
"$transparency" verify --ledger "$work/ledger" >"$work/verify.json"
jq -e '.status == "verified" and .entries == 1 and
  .head_sha256 != null and .latest_bundle_sha256 != null' \
  "$work/verify.json" >/dev/null

if "$transparency" record --ledger "$work/ledger" --bundle "$bundle" \
  --trusted-policy "$trust_policy" --revocation-policy "$revocation_policy" \
  --release-verifier "$release_verifier" \
  --build-environment "$work/build-environment.json" \
  --candidate-commit "$candidate_commit" \
  >/dev/null 2>&1; then
  echo 'transparency chain accepted a duplicate bundle identity' >&2
  exit 1
fi

mkdir "$work/tampered-ledger"
jq '.payload.candidate_commit = "0000000000000000000000000000000000000000"' \
  "$work/ledger/00000000000000000000.json" \
  >"$work/tampered-ledger/00000000000000000000.json"
if "$transparency" verify --ledger "$work/tampered-ledger" >/dev/null 2>&1; then
  echo 'transparency verifier accepted a tampered entry' >&2
  exit 1
fi

mkdir "$work/revoked-ledger"
if "$transparency" record --ledger "$work/revoked-ledger" --bundle "$bundle" \
  --trusted-policy "$trust_policy" \
  --revocation-policy "$work/release/revoked-sponsor" \
  --release-verifier "$release_verifier" \
  --build-environment "$work/build-environment.json" \
  --candidate-commit "$candidate_commit" \
  >/dev/null 2>&1; then
  echo 'transparency chain recorded a bundle signed by a revoked sponsor' >&2
  exit 1
fi
test -z "$(find "$work/revoked-ledger" -type f -print -quit)"

jq -n \
  --arg head_sha256 "$(jq -r .head_sha256 "$work/verify.json")" \
  --arg bundle_sha256 "$(jq -r .latest_bundle_sha256 "$work/verify.json")" \
  --arg candidate_commit "$candidate_commit" \
  '{status:"local-transparency-chain-qualified",entries:1,
    head_sha256:$head_sha256,bundle_sha256:$bundle_sha256,
    candidate_commit:$candidate_commit,
    checks:{release_reverified:true,revocation_applied:true,
      build_environment_bound:true,
      durable_no_overwrite_entry:true,duplicate_bundle_refused:true,
      tampered_entry_refused:true,revoked_sponsor_refused_before_record:true},
    nonclaims:["local head is not externally witnessed",
      "deletion or rollback requires an external checkpoint to detect",
      "not Smith admission or production rollout"]}'
