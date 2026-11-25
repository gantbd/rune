#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd)
cd "$root/src/ocaml"
opam exec -- dune build ./scry.exe ./p1/finite_input_p1.exe
ruby test/verify_finite_input_p2p8_test_design.rb "$root" "$root/src/ocaml/_build/default/scry.exe"
