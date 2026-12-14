#!/bin/sh
# The law of admission as a property (src/ocaml/test/admission_property.py): lawful machines of machine-data-v1, each changed by one random edit of its text. Scry answers every one with a rule or admits it,
# except for the classes listed in corpus/UNNAMED_REFUSALS (the list may only shrink); and what Scry admits, Weave under machine-data-v1 binds: it refuses none of them for a rule of the language.
# Fixed seeds, so the run is deterministic; the quick tier runs it with fewer cases.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
[ "${1:-}" = "--suite" ] || (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null) || { echo "FAIL build" >&2; exit 1; }
python3 "$here/admission_property.py" "$rune" "$tmp/w" "${PROPERTY_CASES:-250}" 1,2,3 || { echo "FAIL admission-property-v1" >&2; exit 1; }
echo "PASS admission-property-v1"
