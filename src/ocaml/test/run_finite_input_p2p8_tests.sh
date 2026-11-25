#!/bin/sh
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
candidate=${FINITE_INPUT_P2P8:-$root/src/ocaml/_build/default/p2/table/smith_finite_input_table.exe}

cd "$root"
shasum -a 256 -c P2P8-CODE-DESIGN-MANIFEST.sha256
shasum -a 256 -c P2P8-CANDIDATE-MANIFEST.sha256
cd "$root/src/ocaml"
opam exec -- dune build ./scry.exe ./p1/finite_input_p1.exe ./p2/smith_finite_input_custody.exe ./p2/table/smith_finite_input_table.exe
cd "$root"
sh src/ocaml/test/run_finite_input_p0_tests.sh
sh src/ocaml/test/run_finite_input_p1_tests.sh
sh src/ocaml/test/run_finite_input_p2p7_tests.sh
test "$(src/ocaml/_build/default/scry.exe fsm/smith-finite-input-table.machine.rune | shasum -a 256 | cut -d' ' -f1)" = \
  "346865ed3e17fe5211c2118f42739d3ee58c7fc5fd3786bcc3ec00e4a3cea9fe"
ruby src/ocaml/test/fixtures/finite-input-p2p8-oracle/verify_oracle.rb

if [ ! -x "$candidate" ]; then
  echo "RED: primitive-8 RFTB-v1 candidate is absent" >&2
  exit 1
fi

ruby "$here/verify_finite_input_p2p8_candidate.rb" "$root" "$candidate"
echo "PASS: primitive-8 backend-neutral RFTB-v1 candidate gate"
