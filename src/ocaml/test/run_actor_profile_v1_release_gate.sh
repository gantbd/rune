#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
receipt="${ACTOR_PROFILE_RECEIPT:-${TMPDIR:-/tmp}/actor-profile-v1-release.receipt}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
evidence="$work/evidence"
mkdir -p "$evidence"

cd "$root"
cargo build --manifest-path src/rust/Cargo.toml -p smith --bin smith >/dev/null
(
  cd src/ocaml
  opam exec -- dune build ./scry.exe actor/actor_invoke.exe actor/actor_profile_test.exe \
    frontdoor/rune.exe
)

git ls-files \
  Makefile \
  'fsm/actor-execution-profile-v1*.rune' \
  'req/actor-execution-profile-v1*' \
  profile/actor-execution-profile-v1.classifier \
  src/ocaml/actor \
  'src/ocaml/test/*actor_profile_v1*' \
  src/ocaml/test/fixtures/actor-profile-v1 \
  src/rust/shared/src/actor_profile.rs \
  src/rust/smith/src/codegen_rust.rs \
  src/rust/smith/src/main.rs \
  src/rust/smith/test/actor_profile_v1_runner \
  src/rust/smith/test/fixtures > "$work/custody-paths"
cat >> "$work/custody-paths" <<'PATHS'
src/rust/target/debug/smith
src/ocaml/_build/default/scry.exe
src/ocaml/_build/default/actor/actor_invoke.exe
src/ocaml/_build/default/frontdoor/rune.exe
PATHS
LC_ALL=C sort -u "$work/custody-paths" -o "$work/custody-paths"

hash_manifest() {
  local output="$1"
  while IFS= read -r path; do
    test -f "$path" || {
      echo "release gate: custody asset missing: $path" >&2
      return 1
    }
    printf '%s  %s\n' "$(shasum -a 256 "$path" | awk '{print $1}')" "$path"
  done < "$work/custody-paths" > "$output"
}

hash_manifest "$work/pre.sha256"
started="$(date +%s)"
ACTOR_PROFILE_EVIDENCE_DIR="$evidence" make test-actor-profile-v1
make test-actor-profile-v1-mutations
finished="$(date +%s)"
hash_manifest "$work/post.sha256"
cmp "$work/pre.sha256" "$work/post.sha256"

test -s "$evidence/generated-artifacts.sha256"
test -s "$evidence/differential-artifacts.sha256"
custody_digest="$(shasum -a 256 "$work/pre.sha256" | awk '{print $1}')"
generated_digest="$(shasum -a 256 "$evidence/generated-artifacts.sha256" | awk '{print $1}')"
differential_digest="$(shasum -a 256 "$evidence/differential-artifacts.sha256" | awk '{print $1}')"
candidate="$(git rev-parse HEAD)"
duration="$((finished-started))"

mkdir -p "$(dirname "$receipt")"
cat > "$receipt" <<EOF
actor_profile_release_receipt=v1
candidate_commit=$candidate
classifier_identity=593194dc804fb547718b90ff1910a75d651df17b282c1e764a42ac67a893798f
custody_asset_count=$(wc -l < "$work/pre.sha256" | tr -d ' ')
custody_pre_sha256=$custody_digest
custody_post_sha256=$custody_digest
custody_restoration=exact
generated_artifact_manifest_sha256=$generated_digest
differential_artifact_manifest_sha256=$differential_digest
shared_unit_tests=pass
smith_unit_tests=pass
ocaml_actor_unit_tests=pass
invoke_engrave_differential=pass
implementation_perturbations_killed=18/18
qualification_duration_seconds=$duration
red_attempts=bounded-unit-differential-and-18-perturbation-campaigns
red_unexpected_errors=0
red_duration_seconds=$duration
use_utilization=source-ir-transcript-result-exact-2MiB-admitted
use_saturation=source-ir-transcript-result-2MiB-plus-1-refused
use_resource_errors=closed-io-and-allocation-failures-remain-host-owned-nonsemantic
golden_traffic=qualification-attempts-recorded-by-test-corpus
golden_latency=qualification-duration-recorded-noncontrolling
golden_errors=unexpected-test-failures-fail-gate
golden_saturation=exact-and-over-bound-rows-pass
hosted_boundary_disposition=no-hosted-service-is-in-scope;the-qualified-process-runner-proves-the-Boolean-adapter;deployment-hosts-must-export-RED-USE-and-golden-signals-as-noncontrolling-operational-evidence
human_release_gate=required
EOF

echo "actor-profile-v1 release qualification: PASS"
echo "receipt: $receipt"
