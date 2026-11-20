#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
fixture="$root/src/rust/smith/test/fixtures/native-aot.machine.rune"
unsupported="$root/src/rust/smith/test/fixtures/invoked.machine.rune"
harness_source="$root/src/rust/smith/test/native_aot_harness.c"
rust_harness_source="$root/src/rust/smith/test/native_aot_rust_harness.rs"
work=$(mktemp -d /private/tmp/rune-native-aot.XXXXXX)
trap 'rm -rf "$work"' EXIT
target="$work/target"
native="$target/debug/smith-native-spike"
smith="$target/debug/smith"

export CARGO_TARGET_DIR="$target"
cargo test --manifest-path "$root/src/rust/Cargo.toml" --package smith \
  --bin smith-native-spike --locked --offline --quiet
cargo build --manifest-path "$root/src/rust/Cargo.toml" --package smith \
  --bin smith --bin smith-native-spike --locked --offline --quiet

{ /usr/bin/time -p "$native" compile "$fixture" --scry "$root/bin/scry" \
    --object "$work/kernel.o" --manifest "$work/manifest.json" \
    >"$work/compile.json"; } 2>"$work/compile.time"

file "$work/kernel.o" | grep -q 'Mach-O 64-bit object arm64'
nm "$work/kernel.o" | grep -q ' T _rune_step$'
grep '"event":"rune.native.compile"' "$work/compile.time" | head -1 | \
  jq -e '.error == false and .resource_error == false and .saturation == false' >/dev/null
{ /usr/bin/time -p cc "$harness_source" "$work/kernel.o" -o "$work/kernel"; } \
  2>"$work/link.time"

"$smith" compile "$fixture" --target rust --scry "$root/bin/scry" \
  >"$work/generated.rs"
RUNE_GENERATED_RUST="$work/generated.rs" rustc --edition=2021 \
  "$rust_harness_source" -o "$work/rust-kernel"

for state in 0 1 2 4095 4096 4294967295; do
  for evidence in 0 1 2 3; do
    arm64=$($work/kernel "$state" "$evidence")
    reference=$($native evaluate "$fixture" --scry "$root/bin/scry" \
      --state "$state" --evidence "$evidence")
    generated=$($work/rust-kernel "$state" "$evidence")
    test "$arm64" = "$reference"
    test "$arm64" = "$generated"
  done
done

if "$native" compile "$unsupported" --scry "$root/bin/scry" \
  --object "$work/refused.o" --manifest "$work/refused.json" \
  >"$work/refused.stdout" 2>"$work/refused.stderr"; then
  echo 'unsupported invoked-machine semantics were incorrectly admitted' >&2
  exit 1
fi
test ! -e "$work/refused.o"
test ! -e "$work/refused.json"

object_digest="sha256:$(shasum -a 256 "$work/kernel.o" | awk '{print $1}')"
test "$object_digest" = "$(jq -r .object_sha256 "$work/manifest.json")"
typed_ir_digest=$(sed -n 's/.*typed_ir_sha256: "\([^"]*\)".*/\1/p' \
  "$work/generated.rs" | head -1)
test "$typed_ir_digest" = "$(jq -r .typed_ir_sha256 "$work/manifest.json")"

{ /usr/bin/time -p "$work/kernel" 0 3 10000000 \
    >"$work/runtime.out"; } 2>"$work/runtime.time"
test "$(cat "$work/runtime.out")" = '0x0000000000000001'

compile_seconds=$(awk '/^real / {print $2}' "$work/compile.time")
runtime_seconds=$(awk '/^real / {print $2}' "$work/runtime.time")
link_seconds=$(awk '/^real / {print $2}' "$work/link.time")
object_bytes=$(wc -c <"$work/kernel.o" | tr -d ' ')
executable_bytes=$(wc -c <"$work/kernel" | tr -d ' ')
code_bytes=$(jq -r .code_bytes "$work/manifest.json")
link_warning=$(awk '!/^(real|user|sys) /' "$work/link.time" | tr '\n' ' ' | \
  sed 's/[[:space:]]*$//')

jq -n \
  --arg status qualified-bounded-spike \
  --arg target arm64-apple-macos-transition-kernel-spike-v1 \
  --arg host_arch "$(uname -m)" \
  --arg host_os "macOS $(sw_vers -productVersion)" \
  --arg compile_seconds "$compile_seconds" \
  --arg runtime_seconds_10m "$runtime_seconds" \
  --arg link_seconds "$link_seconds" \
  --arg object_bytes "$object_bytes" \
  --arg executable_bytes "$executable_bytes" \
  --arg code_bytes "$code_bytes" \
  --arg linker_observation "$link_warning" \
  --argjson comparisons 24 \
  '{status:$status,target:$target,comparisons:$comparisons,
    measurements:{host_arch:$host_arch,host_os:$host_os,
      compile_seconds:($compile_seconds|tonumber),
      link_seconds:($link_seconds|tonumber),
      runtime_seconds_per_10000000_calls:($runtime_seconds_10m|tonumber),
      maximum_resident_bytes_observed:null,
      object_bytes:($object_bytes|tonumber),
      executable_bytes:($executable_bytes|tonumber),code_bytes:($code_bytes|tonumber)},
    observations:{errors:0,refusals_exercised:true,lineage_verified:true,
      unsupported_semantics_emitted_bytes:false,linker_observation:$linker_observation},
    measurement_gaps:["resident-set measurement unavailable: macOS time -l requires a sandbox-denied sysctl"],
    retained_dependencies:["Scry","Rust spike emitter","Apple arm64 ABI",
      "host C compiler/linker","Mach-O loader","macOS kernel","arm64 CPU"],
    nonclaims:["not an admitted Smith target","not a production runtime",
      "not a closed executable toolchain","no effect/authority/invoke/choice support"]}'
