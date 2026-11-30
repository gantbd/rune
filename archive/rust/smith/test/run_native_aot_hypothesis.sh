#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
single="$root/src/rust/smith/test/fixtures/native-aot.machine.rune"
continuation="$root/src/rust/smith/test/fixtures/native-aot-continuation.machine.rune"
c_harness="$root/src/rust/smith/test/native_aot_harness.c"
rust_harness="$root/src/rust/smith/test/native_aot_continuation_rust_harness.rs"
rust_baseline="$root/src/rust/smith/test/native_aot_continuation_rust_baseline.rs"
work=$(mktemp -d /private/tmp/rune-native-hypothesis.XXXXXX)
trap 'rm -rf "$work"' EXIT
export CARGO_TARGET_DIR="$work/target"
native="$CARGO_TARGET_DIR/debug/smith-native-spike"
smith="$CARGO_TARGET_DIR/debug/smith"

cargo build --manifest-path "$root/src/rust/Cargo.toml" --package smith \
  --bin smith --bin smith-native-spike --locked --offline --quiet

{ /usr/bin/time -p "$native" compile "$single" --scry "$root/bin/scry" \
    --object "$work/single.o" --manifest "$work/single.json" >/dev/null; } \
  2>"$work/single-native.time"
{ /usr/bin/time -p "$native" compile "$continuation" --scry "$root/bin/scry" \
    --object "$work/continuation.o" --manifest "$work/continuation.json" >/dev/null; } \
  2>"$work/continuation-native.time"
{ /usr/bin/time -p "$native" compile "$single" --scry "$root/bin/scry" \
    --object "$work/single-warm.o" --manifest "$work/single-warm.json" >/dev/null; } \
  2>"$work/single-native-warm.time"
{ /usr/bin/time -p "$native" compile "$continuation" --scry "$root/bin/scry" \
    --object "$work/continuation-warm.o" --manifest "$work/continuation-warm.json" >/dev/null; } \
  2>"$work/continuation-native-warm.time"

file "$work/continuation.o" | grep -q 'Mach-O 64-bit object arm64'
nm "$work/continuation.o" | grep -q ' T _rune_step$'
otool -l "$work/continuation.o" | grep -q 'LC_BUILD_VERSION'
cc -O3 "$c_harness" "$work/continuation.o" -o "$work/native-runner"

{ /usr/bin/time -p "$smith" compile "$continuation" --target rust \
    --scry "$root/bin/scry" >"$work/generated.rs"; } 2>"$work/rust-projection.time"
{ /usr/bin/time -p env RUNE_GENERATED_RUST="$work/generated.rs" rustc \
    --edition=2021 -C opt-level=3 "$rust_harness" -o "$work/rust-runner"; } \
  2>"$work/rust-build.time"
{ /usr/bin/time -p rustc --edition=2021 -C opt-level=3 "$rust_baseline" \
    -o "$work/rust-baseline"; } 2>"$work/rust-baseline-build.time"

comparisons=0
for state in 0 1 2 99; do
  for evidence in {0..15}; do
    arm64=$($work/native-runner "$state" "$evidence")
    reference=$($native evaluate "$continuation" --scry "$root/bin/scry" \
      --state "$state" --evidence "$evidence")
    generated=$($work/rust-runner "$state" "$evidence")
    baseline=$($work/rust-baseline "$state" "$evidence")
    test "$arm64" = "$reference"
    test "$arm64" = "$generated"
    test "$arm64" = "$baseline"
    comparisons=$((comparisons + 1))
  done
done

first=$($work/native-runner 0 15)
test "$first" = '0x0000000000010001'
first_state=$((first & 65535))
second=$($work/native-runner "$first_state" 15)
test "$second" = '0x0000000000000002'
second_state=$((second & 65535))
terminal=$($work/native-runner "$second_state" 15)
test "$terminal" = '0x8000000000000003'

{ /usr/bin/time -p "$work/native-runner" 1 15 10000000 >/dev/null; } \
  2>"$work/native-runtime.time"
{ /usr/bin/time -p "$work/rust-runner" 1 15 10000000 >/dev/null; } \
  2>"$work/rust-runtime.time"
{ /usr/bin/time -p "$work/rust-baseline" 1 15 10000000 >/dev/null; } \
  2>"$work/rust-baseline-runtime.time"

single_compile=$(awk '/^real / {print $2}' "$work/single-native.time")
continuation_compile=$(awk '/^real / {print $2}' "$work/continuation-native.time")
single_compile_warm=$(awk '/^real / {print $2}' "$work/single-native-warm.time")
continuation_compile_warm=$(awk '/^real / {print $2}' "$work/continuation-native-warm.time")
rust_projection=$(awk '/^real / {print $2}' "$work/rust-projection.time")
rust_build=$(awk '/^real / {print $2}' "$work/rust-build.time")
rust_baseline_build=$(awk '/^real / {print $2}' "$work/rust-baseline-build.time")
native_runtime=$(awk '/^real / {print $2}' "$work/native-runtime.time")
rust_runtime=$(awk '/^real / {print $2}' "$work/rust-runtime.time")
rust_baseline_runtime=$(awk '/^real / {print $2}' "$work/rust-baseline-runtime.time")
single_code=$(jq -r .code_bytes "$work/single.json")
continuation_code=$(jq -r .code_bytes "$work/continuation.json")
single_object=$(wc -c <"$work/single.o" | tr -d ' ')
continuation_object=$(wc -c <"$work/continuation.o" | tr -d ' ')
native_executable=$(wc -c <"$work/native-runner" | tr -d ' ')
rust_executable=$(wc -c <"$work/rust-runner" | tr -d ' ')
rust_baseline_executable=$(wc -c <"$work/rust-baseline" | tr -d ' ')

jq -n \
  --argjson comparisons "$comparisons" \
  --arg single_compile "$single_compile" \
  --arg continuation_compile "$continuation_compile" \
  --arg single_compile_warm "$single_compile_warm" \
  --arg continuation_compile_warm "$continuation_compile_warm" \
  --arg rust_projection "$rust_projection" \
  --arg rust_build "$rust_build" \
  --arg rust_baseline_build "$rust_baseline_build" \
  --arg native_runtime "$native_runtime" \
  --arg rust_runtime "$rust_runtime" \
  --arg rust_baseline_runtime "$rust_baseline_runtime" \
  --arg single_code "$single_code" \
  --arg continuation_code "$continuation_code" \
  --arg single_object "$single_object" \
  --arg continuation_object "$continuation_object" \
  --arg native_executable "$native_executable" \
  --arg rust_executable "$rust_executable" \
  --arg rust_baseline_executable "$rust_baseline_executable" \
  '{status:"directional-hypothesis-evidence",comparisons:$comparisons,
    continuation:{steps:2,terminal_refusal_preserved:true,
      nonzero_signal_packing_exercised:true},
    native:{single_edge_compile_seconds:($single_compile|tonumber),
      two_edge_compile_seconds:($continuation_compile|tonumber),
      single_edge_warm_compile_seconds:($single_compile_warm|tonumber),
      two_edge_warm_compile_seconds:($continuation_compile_warm|tonumber),
      runtime_seconds_per_10000000_calls:($native_runtime|tonumber),
      single_edge_code_bytes:($single_code|tonumber),
      two_edge_code_bytes:($continuation_code|tonumber),
      single_edge_object_bytes:($single_object|tonumber),
      two_edge_object_bytes:($continuation_object|tonumber),
      host_executable_bytes:($native_executable|tonumber)},
    generated_rust:{projection_seconds:($rust_projection|tonumber),
      rustc_seconds:($rust_build|tonumber),
      runtime_seconds_per_10000000_calls:($rust_runtime|tonumber),
      executable_bytes:($rust_executable|tonumber)},
    minimal_rust_baseline:{rustc_seconds:($rust_baseline_build|tonumber),
      runtime_seconds_per_10000000_calls:($rust_baseline_runtime|tonumber),
      executable_bytes:($rust_baseline_executable|tonumber)},
    interpretation:"tests deterministic-kernel feasibility only; effects, durable recovery, authority and independent verifier remain outside this result"}'
