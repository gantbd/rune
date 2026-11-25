#!/bin/sh
set -eu

HERE="$(CDPATH= cd -- "$(dirname "$0")" && pwd)"
ROOT="${RUNE_ROOT:-$(CDPATH= cd -- "$HERE/../../.." && pwd)}"
SCRY="${SCRY:-$ROOT/src/ocaml/_build/default/scry.exe}"
P1="${FINITE_INPUT_P1:-$ROOT/src/ocaml/_build/default/p1/finite_input_p1.exe}"

(cd "$ROOT/src/ocaml/test/fixtures/finite-input-p2p7-freeze" && shasum -a 256 -c MANIFEST.sha256)
ruby "$HERE/fixtures/finite-input-p2p7-freeze/verify_freeze.rb"
ruby "$HERE/verify_finite_input_p2p7_design.rb" "$ROOT" "$SCRY"

RUNE_ROOT="$ROOT" FINITE_INPUT_P1="$P1" \
  FINITE_INPUT_LAW="$ROOT/req/finite-input-design-v1.md" \
  ruby "$HERE/compare_fifth_finite_input_p1.rb"

echo "PASS: P2.7 TEST-first design gate"
