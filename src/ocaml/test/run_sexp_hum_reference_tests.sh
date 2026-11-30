#!/bin/sh
# The canonical s-expression layer of self-hosting (milestone 2). self/sexp/hum_reference.py is the
# executable specification of Sexplib0's to_string_hum, a port of the parts of OCaml's Format it
# uses. It must equal the real printer: on fuzzed s-expressions and on every typed IR in the repo,
# byte for byte. The Rune port is later held to the same oracle.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
command -v python3 >/dev/null || { echo 'FAIL python3 required' >&2; exit 1; }
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe ./frontdoor/sexp_hum.exe)
export SEXP_HUM_ORACLE="$ocaml/_build/default/frontdoor/sexp_hum.exe"

mkdir "$tmp/ir" "$tmp/w"
for f in "$root"/fsm/*.machine.rune "$here"/fixtures/domain/*.domain.rune; do
  b=$(basename "$f" .rune); mkdir "$tmp/w/$b"; cp "$f" "$tmp/w/$b/m.rune"
  if "$rune" scry "$tmp/w/$b/m.rune" 2>/dev/null; then cp "$tmp/w/$b/m.rune.ir" "$tmp/ir/$b.ir"; fi
done
python3 "$root/self/sexp/corpus.py" "$tmp/ir" || { echo 'FAIL reference printer differs from OCaml on a repo IR' >&2; exit 1; }
for seed in 1 2 3; do
  python3 "$root/self/sexp/fuzz.py" "$seed" 500 || { echo 'FAIL reference printer differs from OCaml on fuzzed input' >&2; exit 1; }
done
echo 'PASS sexp hum reference: equals the OCaml printer on every repo IR and on fuzzed input'
