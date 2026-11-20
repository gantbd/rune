#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/../../../.." && pwd -P)
scratch=$(mktemp -d "/private/tmp/rune-smith-refusal.XXXXXX")

cleanup() {
  rm -rf "$scratch"
}
trap cleanup EXIT HUP INT TERM

scry="$root/bin/scry"
smith_manifest="$root/src/rust/smith/Cargo.toml"
smith="$root/src/rust/target/debug/smith"
machine="$root/fsm/task-agent-journey.machine.rune"

if [ ! -x "$scry" ]; then
  echo 'FAIL: build bin/scry before target qualification' >&2
  exit 1
fi

cargo build --manifest-path "$smith_manifest" --locked --offline

assert_refused() {
  label=$1
  shift
  stdout="$scratch/$label.out"
  stderr="$scratch/$label.err"
  if "$@" >"$stdout" 2>"$stderr"; then
    echo "FAIL: $label emitted an unsupported executable" >&2
    exit 1
  fi
  if [ -s "$stdout" ]; then
    echo "FAIL: $label wrote executable bytes before refusal" >&2
    exit 1
  fi
  if ! grep -q 'unsupported semantics:' "$stderr" ||
     ! grep -q 'transition-precondition-evaluation' "$stderr" ||
     ! grep -q 'executable-source-ir-provenance' "$stderr"; then
    echo "FAIL: $label refusal was not actionable" >&2
    sed -n '1,120p' "$stderr" >&2
    exit 1
  fi
}

for target in rust erlang gleam nif elixir typescript; do
  assert_refused "compile-$target" \
    "$smith" compile "$machine" --target "$target" --scry "$scry"
done

"$scry" "$machine" >"$scratch/task-agent.ir"
assert_refused codegen-rust \
  "$smith" codegen rust "$scratch/task-agent.ir"

cat >"$scratch/workspace.smith" <<EOF
(smith semantic-refusal
  (craft "$machine"
    (markdown "presentation.md")
    (rust "runtime.rs")))
EOF
assert_refused build-atomic \
  "$smith" build --manifest "$scratch/workspace.smith" --scry "$scry"
if [ -e "$scratch/presentation.md" ] || [ -e "$scratch/runtime.rs" ]; then
  echo 'FAIL: build left a partial material set after semantic refusal' >&2
  exit 1
fi

"$smith" compile "$machine" --target markdown --scry "$scry" \
  >"$scratch/presentation.md"
if ! grep -q '@rune:source' "$scratch/presentation.md"; then
  echo 'FAIL: presentation target lost its source recovery contract' >&2
  exit 1
fi

echo 'PASS: Smith refuses unsupported executable semantics before emission across compile, codegen and build; presentation projection remains available'
