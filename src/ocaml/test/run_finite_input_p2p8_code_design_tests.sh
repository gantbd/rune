#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd)
cd "$root/src/ocaml"
opam exec -- dune build ./scry.exe ./p2/smith_finite_input_custody.exe
ruby test/verify_finite_input_p2p8_code_design.rb "$root" "$root/src/ocaml/_build/default/scry.exe"
