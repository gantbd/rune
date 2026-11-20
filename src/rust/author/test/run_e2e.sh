#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/../../../.." && pwd -P)
scratch=$(mktemp -d /private/tmp/rune-author-e2e.XXXXXX)
trap 'rm -rf "$scratch"' EXIT HUP INT TERM

manifest="$root/src/rust/Cargo.toml"
binary="$root/src/rust/target/debug/rune-author"
smith="$root/src/rust/target/debug/smith"
request="$root/src/rust/author/test/complete-request.json"
machine="$root/fsm/rune-authoring.machine.rune"
generated="$root/src/rust/author/src/generated.inc.rs"
scry="$root/bin/scry"

cargo build --manifest-path "$manifest" --package rune-author --package smith --locked --offline
rustc=$(rustup which rustc)

source_digest=$(shasum -a 256 "$machine" | awk '{print $1}')
grep -q "source_sha256: \"sha256:$source_digest\"" "$generated"

RUNE_AUTHOR_SMITH="$smith" RUNE_AUTHOR_RUSTC="$rustc" \
  "$binary" <"$request" >"$scratch/result.json"
jq -e '.status == "projection_qualified" and .machine_state == "projection_qualified" and .signal == "projection-prepared" and .compatibility.status == "complete" and (.compatibility.unsupported | length) == 0' "$scratch/result.json" >/dev/null
jq -j .canonical_candidate "$scratch/result.json" >"$scratch/candidate.machine.rune"

reported=$(jq -r '.canonical_source_sha256 | sub("^sha256:"; "")' "$scratch/result.json")
actual=$(shasum -a 256 "$scratch/candidate.machine.rune" | awk '{print $1}')
test "$reported" = "$actual"
"$scry" "$scratch/candidate.machine.rune" >"$scratch/candidate.ir"
reported_scry_ir=$(jq -r '.scry_ir_transport_sha256 | sub("^sha256:"; "")' "$scratch/result.json")
actual_scry_ir=$(shasum -a 256 "$scratch/candidate.ir" | awk '{print $1}')
test "$reported_scry_ir" = "$actual_scry_ir"
jq -j .projection "$scratch/result.json" >"$scratch/projection.rs"
reported_projection=$(jq -r '.projection_sha256 | sub("^sha256:"; "")' "$scratch/result.json")
actual_projection=$(shasum -a 256 "$scratch/projection.rs" | awk '{print $1}')
test "$reported_projection" = "$actual_projection"
source_lineage=$(jq -r .canonical_source_sha256 "$scratch/result.json")
typed_ir_lineage=$(jq -r .typed_ir_sha256 "$scratch/result.json")
smith_lineage=$(jq -r .smith_sha256 "$scratch/result.json")
grep -q "source_sha256: \"$source_lineage\"" "$scratch/projection.rs"
grep -q "typed_ir_sha256: \"$typed_ir_lineage\"" "$scratch/projection.rs"
grep -q "smith_sha256: \"$smith_lineage\"" "$scratch/projection.rs"
rustc --edition=2021 --crate-name rune_author_fixture --crate-type=lib \
  "$scratch/projection.rs" -o "$scratch/libprojection.rlib"

printf '%s' '{"version":1,"dialect":{"kind":"machine","version":1},"projection":"rust"}' |
  "$binary" >"$scratch/questions.json"
jq -e '.status == "questions_pending" and .machine_state == "questions_pending" and (.questions | length) > 0 and (has("candidate") | not)' "$scratch/questions.json" >/dev/null

set +e
RUNE_AUTHOR_SCRY="$root/src/rust/author/test/refusing-scry.sh" \
  "$binary" <"$request" >"$scratch/refused.json"
refused_status=$?
set -e
test "$refused_status" -eq 3
jq -e '.status == "scry_refused" and .machine_state == "refused" and .signal == "scry-refusal-recorded" and .exit_code == 3 and (.diagnostic | contains("exact candidate refused")) and (has("typed_ir") | not) and (has("canonical_candidate") | not)' "$scratch/refused.json" >/dev/null

set +e
RUNE_AUTHOR_SMITH="$root/src/rust/author/test/refusing-smith.sh" \
  RUNE_AUTHOR_RUSTC="$rustc" \
  "$binary" <"$request" >"$scratch/smith-refused.json"
smith_refused_status=$?
set -e
test "$smith_refused_status" -eq 4
jq -e '.status == "smith_refused" and .stage == "compatibility" and .machine_state == "refused" and .signal == "projection-refusal-recorded" and .compatibility.status == "incomplete" and (.compatibility.unsupported == ["fixture-semantic"]) and (has("projection") | not)' "$scratch/smith-refused.json" >/dev/null

echo "PASS: forged controller -> questions or canonical source -> Scry -> Smith compatibility/projection/refusal"
