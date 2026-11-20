#!/bin/sh
# Optional interoperability check using a real SHACL Core processor.
set -eu

if [ "$#" -ne 1 ]; then
  printf 'usage: flow_shacl_validate.sh FILE.flow.rune\n' >&2
  exit 2
fi
if ! command -v pyshacl >/dev/null 2>&1; then
  printf 'flow_shacl_validate: pyshacl is required for RDF-level validation\n' >&2
  exit 2
fi

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
EXPORT="${FLOW_EXPORT:-$ROOT/bin/flow_export}"
STAGE="$(mktemp -d)"
trap 'rm -f "$STAGE/data.ttl" "$STAGE/shapes.ttl"; rmdir "$STAGE"' EXIT HUP INT TERM
"$EXPORT" rdf "$1" > "$STAGE/data.ttl"
"$EXPORT" shacl "$1" > "$STAGE/shapes.ttl"
pyshacl -s "$STAGE/shapes.ttl" -df turtle -sf turtle "$STAGE/data.ttl"
