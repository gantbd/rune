#!/bin/sh
# Completeness of the edit sentences (req/scribe-edit-v1.md): every machine and every composition of the repository that Scry admits is built
# from nothing by sentences, one run, and equals its own canonical layout. A form that no named sentence says is added with add form; the count
# of those is printed so that the sentences cover what the repository writes.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null) || { echo "FAIL build" >&2; exit 1; }
files=$(cd "$root" && find fsm src/ocaml/test/fixtures -name '*.rune' | sort | sed "s|^|$root/|")
# shellcheck disable=SC2086
out=$(python3 "$here/scribe_edit_check.py" corpus "$rune" "$tmp" $files) || { echo "$out" >&2; echo "FAIL scribe-edit-corpus-v1" >&2; exit 1; }
echo "$out"
n=$(echo "$out" | sed -n 's/^  corpus: \([0-9]*\) files.*/\1/p')
[ "${n:-0}" -ge 150 ] || { echo "FAIL scribe-edit-corpus-v1: only ${n:-0} files were built" >&2; exit 1; }
echo "PASS scribe-edit-corpus-v1: $n admitted machines and compositions are built from nothing by sentences and equal their canonical layout"
