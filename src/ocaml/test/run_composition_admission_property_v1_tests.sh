#!/bin/sh
# The law of admission as a property, for compositions (src/ocaml/test/composition_admission_property.py): the cascade composition, each changed by one random edit of its text. Scry answers every one with a rule or admits it;
# what Scry admits, Weave under machine-compose-v1 binds with the stage objects, except for what the source alone cannot decide (the plans of the stages, the machine a stage object is), and the independent reference
# (compose_ref.py) must refuse the first kind too. Fixed seeds, so the run is deterministic.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
[ "${1:-}" = "--suite" ] || (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null) || { echo "FAIL build" >&2; exit 1; }
python3 "$here/composition_admission_property.py" "$rune" "$tmp/w" "${PROPERTY_CASES:-250}" 1,2,3 || { echo "FAIL composition-admission-property-v1" >&2; exit 1; }
echo "PASS composition-admission-property-v1"
