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
smith="$scratch/target/debug/smith"
machine="$root/fsm/task-agent-journey.machine.rune"

if [ ! -x "$scry" ]; then
  echo 'FAIL: build bin/scry before target qualification' >&2
  exit 1
fi

CARGO_TARGET_DIR="$scratch/target" cargo build \
  --manifest-path "$smith_manifest" --locked --offline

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

"$smith" compile "$machine" --target rust --scry "$scry" \
  >"$scratch/compile-rust.out"
if [ ! -s "$scratch/compile-rust.out" ] ||
   ! grep -q 'pub fn advance' "$scratch/compile-rust.out" ||
   ! grep -q 'source_sha256: "sha256:' "$scratch/compile-rust.out"; then
  echo 'FAIL: compile-rust did not emit the qualified causality and lineage surface' >&2
  exit 1
fi
rustc --edition=2021 --crate-type=lib "$scratch/compile-rust.out" \
  -o "$scratch/libtask_agent_journey.rlib"

for target in erlang gleam nif elixir typescript; do
  assert_refused "compile-$target" \
    "$smith" compile "$machine" --target "$target" --scry "$scry"
done

"$scry" "$machine" >"$scratch/task-agent.ir"
if "$smith" codegen rust "$scratch/task-agent.ir" \
    >"$scratch/codegen-rust.out" 2>"$scratch/codegen-rust.err"; then
  echo "FAIL: codegen-rust emitted executable bytes without verifiable Scry/source provenance" >&2
  exit 1
fi
if [ -s "$scratch/codegen-rust.out" ] ||
   ! grep -q 'no independently verifiable Scry/source provenance' "$scratch/codegen-rust.err"; then
  echo "FAIL: codegen-rust provenance refusal was not zero-byte and actionable" >&2
  sed -n '1,120p' "$scratch/codegen-rust.err" >&2
  exit 1
fi

cat >"$scratch/workspace.smith" <<EOF
(smith semantic-refusal
  (craft "$machine"
    (markdown "presentation.md")
    (erlang "runtime.erl")))
EOF
assert_refused build-atomic \
  "$smith" build --manifest "$scratch/workspace.smith" --scry "$scry"
if [ -e "$scratch/presentation.md" ] || [ -e "$scratch/runtime.erl" ]; then
  echo 'FAIL: build left a partial material set after semantic refusal' >&2
  exit 1
fi

mkdir "$scratch/staging"
: >"$scratch/staging/blocker"
cat >"$scratch/staging/workspace.smith" <<EOF
(smith staging-refusal
  (craft "$machine"
    (markdown "first.md")
    (markdown "blocker/second.md")))
EOF
if "$smith" build --manifest "$scratch/staging/workspace.smith" --scry "$scry" \
    >"$scratch/staging.out" 2>"$scratch/staging.err"; then
  echo 'FAIL: build accepted an unstaged multi-output set' >&2
  exit 1
fi
if [ -e "$scratch/staging/first.md" ] ||
   find "$scratch/staging" -name '*.smith-stage-*' -print | grep -q .; then
  echo 'FAIL: build exposed or retained candidate bytes after staging failure' >&2
  find "$scratch/staging" -maxdepth 2 -print >&2
  exit 1
fi

mkdir "$scratch/success"
cat >"$scratch/success/workspace.smith" <<EOF
(smith qualified-set
  (craft "$machine"
    (markdown "presentation.md")
    (rust "runtime.rs")))
EOF
"$smith" build --manifest "$scratch/success/workspace.smith" --scry "$scry" \
  >"$scratch/success.out"
if [ ! -s "$scratch/success/presentation.md" ] ||
   [ ! -s "$scratch/success/runtime.rs" ] ||
   find "$scratch/success" -name '*.smith-stage-*' -print | grep -q .; then
  echo 'FAIL: qualified multi-output set did not commit completely and cleanly' >&2
  find "$scratch/success" -maxdepth 2 -print >&2
  exit 1
fi
rustc --edition=2021 --crate-type=lib "$scratch/success/runtime.rs" \
  -o "$scratch/success/runtime.rlib"

"$smith" compile "$machine" --target markdown --scry "$scry" \
  >"$scratch/presentation.md"
if ! grep -q '@rune:source' "$scratch/presentation.md"; then
  echo 'FAIL: presentation target lost its source recovery contract' >&2
  exit 1
fi

echo 'PASS: Rust emits only its qualified semantic slice; unsupported targets, raw executable IR and mixed builds refuse before partial emission; presentation projection remains available'
