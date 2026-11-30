#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d /private/tmp/rune-native-build-environment.XXXXXX)
trap 'rm -rf "$work"' EXIT
export CARGO_TARGET_DIR="$work/target"
tool="$CARGO_TARGET_DIR/debug/smith-native-build-environment-spike"

cargo build --manifest-path "$root/src/rust/Cargo.toml" --package smith \
  --bin smith-native-build-environment-spike --locked --offline --quiet
rustc_path=$(rustup which rustc)
cargo_path=$(command -v cargo)
git_path=$(command -v git)
source_commit=$(git -C "$root" rev-parse HEAD)
inputs=(
  --git "$git_path" --repository "$root"
  --rustc "$rustc_path" --cargo "$cargo_path" --cc /usr/bin/cc
  --scry "$root/bin/scry" --cargo-lock "$root/src/rust/Cargo.lock"
  --source-commit "$source_commit"
)

"$tool" capture "${inputs[@]}" --output "$work/environment-a.json" \
  >"$work/capture-a.json"
"$tool" capture "${inputs[@]}" --output "$work/environment-b.json" \
  >"$work/capture-b.json"
cmp "$work/environment-a.json" "$work/environment-b.json"
"$tool" verify "${inputs[@]}" --evidence "$work/environment-a.json" \
  >"$work/verify.json"
jq -e '.status == "verified" and .hermetic == false and
  .retained_dependency_count == 5 and .evidence_sha256 != null' \
  "$work/verify.json" >/dev/null

mismatched_inputs=("${inputs[@]}")
mismatched_inputs[15]="0000000000000000000000000000000000000000"
if "$tool" capture "${mismatched_inputs[@]}" \
  --output "$work/mismatched-commit.json" >/dev/null 2>&1; then
  echo 'build-environment capture accepted a commit other than repository HEAD' >&2
  exit 1
fi

touch "$root/native-build-environment-untracked-sentinel"
if "$tool" verify "${inputs[@]}" --evidence "$work/environment-a.json" \
  >/dev/null 2>&1; then
  rm -f "$root/native-build-environment-untracked-sentinel"
  echo 'build-environment verifier accepted an uncommitted worktree' >&2
  exit 1
fi
rm -f "$root/native-build-environment-untracked-sentinel"

cp "$root/bin/scry" "$work/foreign-scry"
chmod u+wx "$work/foreign-scry"
printf '\000' >>"$work/foreign-scry"
foreign_inputs=("${inputs[@]}")
foreign_inputs[11]="$work/foreign-scry"
if "$tool" verify "${foreign_inputs[@]}" --evidence "$work/environment-a.json" \
  >/dev/null 2>&1; then
  echo 'build-environment verifier accepted a different Scry binary' >&2
  exit 1
fi

jq -n \
  --arg evidence_sha256 "$(jq -r .evidence_sha256 "$work/verify.json")" \
  --arg source_commit "$source_commit" \
  --arg target "$(jq -r .target "$work/verify.json")" \
  '{status:"native-build-environment-qualified",
    evidence_sha256:$evidence_sha256,source_commit:$source_commit,target:$target,
    checks:{byte_identical_capture:true,live_tools_reverified:true,
      exact_head_required:true,clean_committed_tree_required:true,
      foreign_scry_refused:true,
      locked:true,offline:true,
      stripped_release:true,paths_remapped:true},
    hermetic:false,retained_dependency_count:5,
    nonclaims:["Apple SDK and local Cargo registry remain external",
      "same-host evidence is not cross-toolchain reproducibility",
      "not Smith admission or production rollout"]}'
