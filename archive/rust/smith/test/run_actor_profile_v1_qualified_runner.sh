#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 4 ]]; then
  echo "usage: $0 SMITH SCRY SOURCE.rune TRANSCRIPT.raet" >&2
  exit 64
fi

smith="$1"
scry="$2"
source="$3"
transcript="$4"
root="$(cd "$(dirname "$0")/../../../.." && pwd)"
manifest="$root/src/rust/smith/test/actor_profile_v1_runner/Cargo.toml"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

"$smith" compile "$source" --target rust --scry "$scry" > "$work/generated.rs"
ACTOR_GENERATED_RS="$work/generated.rs" \
  cargo run --offline --quiet --manifest-path "$manifest" \
    --features actor-profile-v1 -- "$transcript"
