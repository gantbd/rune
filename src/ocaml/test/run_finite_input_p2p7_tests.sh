#!/bin/sh
set -eu

HERE="$(CDPATH= cd -- "$(dirname "$0")" && pwd)"
ROOT="${RUNE_ROOT:-$(CDPATH= cd -- "$HERE/../../.." && pwd)}"
CANDIDATE="${FINITE_INPUT_P2P7:-$ROOT/src/ocaml/_build/default/p2/smith_finite_input_custody.exe}"

(cd "$ROOT" && shasum -a 256 -c P2P7-DESIGN-MANIFEST.sha256)
(cd "$ROOT" && shasum -a 256 -c P2P7-CANDIDATE-MANIFEST.sha256)
sh "$HERE/run_finite_input_p2p7_design_tests.sh"

if [ ! -x "$CANDIDATE" ]; then
  echo "RED: primitive-7 Smith custody candidate is absent" >&2
  exit 1
fi

ruby "$HERE/verify_finite_input_p2p7_candidate.rb" "$ROOT" "$CANDIDATE"
echo "PASS: primitive-7 Smith custody candidate gate"
