#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../../../.." && pwd)
work=$(mktemp -d /private/tmp/rune-native-benchmark.XXXXXX)
trap 'rm -rf "$work"' EXIT
export CARGO_TARGET_DIR="$work/target"
native="$CARGO_TARGET_DIR/debug/smith-native-spike"
generator="$work/generate-fixture"
c_harness="$root/src/rust/smith/test/native_aot_benchmark_harness.c"
iterations=${RUNE_BENCH_ITERATIONS:-5000000}
repetitions=${RUNE_BENCH_REPETITIONS:-7}
sizes=(2 4 8 16 32)
scenarios=(first last pre-refusal post-refusal terminal invalid random)

cargo build --manifest-path "$root/src/rust/Cargo.toml" --package smith \
  --bin smith-native-spike --locked --offline --quiet
rustc --edition=2021 -C opt-level=3 \
  "$root/src/rust/smith/test/native_aot_benchmark_fixture.rs" -o "$generator"
: >"$work/raw.jsonl"
: >"$work/build.jsonl"

for states in "${sizes[@]}"; do
  directory="$work/$states"
  mkdir "$directory"
  "$generator" "$states" "$directory/machine.rune" "$directory/baseline.rs"
  "$root/bin/scry" "$directory/machine.rune" >/dev/null
  { /usr/bin/time -p "$native" compile "$directory/machine.rune" \
      --scry "$root/bin/scry" --object "$directory/kernel.o" \
      --manifest "$directory/manifest.json" >/dev/null; } 2>"$directory/native.time"
  { /usr/bin/time -p rustc --edition=2021 -C opt-level=3 \
      "$directory/baseline.rs" -o "$directory/rust-runner"; } \
    2>"$directory/rust.time"
  cc -O3 "$c_harness" "$directory/kernel.o" -o "$directory/native-runner"

  native_compile=$(awk '/^real / {print $2}' "$directory/native.time")
  rust_compile=$(awk '/^real / {print $2}' "$directory/rust.time")
  jq -nc --argjson states "$states" \
    --arg native_compile "$native_compile" --arg rust_compile "$rust_compile" \
    --argjson code_bytes "$(jq -r .code_bytes "$directory/manifest.json")" \
    --argjson fabric_bytes "$(jq -r .fabric_bytes "$directory/manifest.json")" \
    --argjson object_bytes "$(wc -c <"$directory/kernel.o")" \
    --argjson native_executable_bytes "$(wc -c <"$directory/native-runner")" \
    --argjson rust_executable_bytes "$(wc -c <"$directory/rust-runner")" \
    '{states:$states,native_compile_seconds:($native_compile|tonumber),
      rust_compile_seconds:($rust_compile|tonumber),code_bytes:$code_bytes,
      fabric_bytes:$fabric_bytes,
      object_bytes:$object_bytes,native_executable_bytes:$native_executable_bytes,
      rust_executable_bytes:$rust_executable_bytes}' >>"$work/build.jsonl"

  for scenario in "${scenarios[@]}"; do
    native_check=$("$directory/native-runner" "$scenario" "$states" 100000)
    rust_check=$("$directory/rust-runner" "$scenario" 100000)
    test "$(jq -r .checksum <<<"$native_check")" = \
      "$(jq -r .checksum <<<"$rust_check")"
    for ((repeat = 0; repeat < repetitions; repeat++)); do
      for implementation in native rust; do
        if [[ "$implementation" == native ]]; then
          result=$("$directory/native-runner" "$scenario" "$states" "$iterations")
        else
          result=$("$directory/rust-runner" "$scenario" "$iterations")
        fi
        jq -c --arg implementation "$implementation" \
          --arg scenario "$scenario" --argjson states "$states" \
          '. + {implementation:$implementation,scenario:$scenario,states:$states,
            ns_per_step:(.elapsed_nanos / .iterations)}' <<<"$result" \
          >>"$work/raw.jsonl"
      done
    done
  done
done

jq -s '
  sort_by(.states,.scenario,.implementation,.ns_per_step)
  | group_by([.states,.scenario,.implementation])
  | map(. as $group | {
      states:$group[0].states,scenario:$group[0].scenario,
      implementation:$group[0].implementation,
      median_ns_per_step:($group[($group|length)/2|floor].ns_per_step),
      minimum_ns_per_step:($group|map(.ns_per_step)|min),
      maximum_ns_per_step:($group|map(.ns_per_step)|max),
      checksum:$group[0].checksum})' "$work/raw.jsonl" >"$work/medians.json"

jq -s --slurpfile medians "$work/medians.json" \
  --argjson iterations "$iterations" --argjson repetitions "$repetitions" '
  {status:"comparative-kernel-benchmark",method:{iterations:$iterations,
      repetitions:$repetitions,statistic:"median with min/max retained",
      clock:"CLOCK_MONOTONIC_RAW in C; std::time::Instant in Rust",
      optimization:"cc -O3; rustc -C opt-level=3",
      semantic_check:"100000-input checksum equality before timing"},
    builds:.,medians:$medians[0],
    caveats:["single host and run","different monotonic clock APIs",
      "kernel-only comparison excludes generated Rust observation machinery",
      "32-state ceiling follows the current 64-evidence bound"]}' \
  "$work/build.jsonl"
