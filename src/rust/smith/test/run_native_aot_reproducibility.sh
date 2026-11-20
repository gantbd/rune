#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d /private/tmp/rune-native-reproducibility.XXXXXX)
trap 'rm -rf "$work"' EXIT
fixture="$root/src/rust/smith/test/fixtures/native-aot-continuation.machine.rune"

build_projection() {
  label=$1
  target="$work/$label/target"
  mkdir -p "$work/$label"
  RUSTFLAGS="-C debuginfo=0 -C strip=symbols --remap-path-prefix=$root=/rune --remap-path-prefix=$target=/target" \
    CARGO_TARGET_DIR="$target" cargo build --manifest-path "$root/src/rust/Cargo.toml" \
      --package smith --release --bin smith-native-spike \
      --bin smith-native-verify-spike --bin smith-native-continuation-spike \
      --bin smith-native-authorize-spike --bin smith-native-release-spike \
      --bin smith-native-admission-spike \
      --locked --offline --quiet
  "$target/release/smith-native-spike" compile "$fixture" --scry "$root/bin/scry" \
    --object "$work/$label/kernel.o" --manifest "$work/$label/manifest.json" \
    --source-output "$work/$label/source.rune" \
    --typed-ir-output "$work/$label/typed-ir.sexp" \
    --execution-ir-output "$work/$label/execution-ir.json" \
    >"$work/$label/compile.stdout" 2>"$work/$label/compile.observation"
}

build_projection a
build_projection b

identical=0
for name in \
  source.rune typed-ir.sexp execution-ir.json kernel.o manifest.json \
  target/release/smith-native-spike \
  target/release/smith-native-verify-spike \
  target/release/smith-native-continuation-spike \
  target/release/smith-native-authorize-spike \
  target/release/smith-native-admission-spike \
  target/release/smith-native-release-spike; do
  cmp "$work/a/$name" "$work/b/$name"
  identical=$((identical + 1))
done

jq -n \
  --arg emitter_sha256 "sha256:$(shasum -a 256 "$work/a/target/release/smith-native-spike" | awk '{print $1}')" \
  --arg execution_ir_sha256 "sha256:$(shasum -a 256 "$work/a/execution-ir.json" | awk '{print $1}')" \
  --arg object_sha256 "sha256:$(shasum -a 256 "$work/a/kernel.o" | awk '{print $1}')" \
  --argjson emitter_bytes "$(stat -f %z "$work/a/target/release/smith-native-spike")" \
  --argjson identical_artifacts "$identical" \
  '{status:"reproducible-native-toolchain-qualified",
    independent_builds:2,identical_artifacts:$identical_artifacts,
    emitter_sha256:$emitter_sha256,execution_ir_sha256:$execution_ir_sha256,
    object_sha256:$object_sha256,emitter_bytes:$emitter_bytes,
    controls:{stripped_release:true,debug_info_disabled:true,
      source_path_remapped:true,target_path_remapped:true,offline_locked:true},
    nonclaims:["not reproducible across different Rust/Apple toolchain versions",
      "not a hermetic dependency build","not production admission"]}'
