#!/bin/sh
set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"
SCRY="${SCRY:-$ROOT/src/ocaml/_build/default/scry.exe}"
EXPORT="${FLOW_EXPORT:-$ROOT/bin/flow_export}"
FIXTURE="$HERE/fixtures/flow/valid.flow.rune"

"$SCRY" "$FIXTURE" >/dev/null
for invalid in "$HERE"/fixtures/flow/reject-*.flow.rune; do
  if "$SCRY" "$invalid" >/dev/null 2>&1; then
    printf 'FAIL: scry accepted %s\n' "$invalid" >&2
    exit 1
  fi
  if "$EXPORT" mermaid "$invalid" >/dev/null 2>&1; then
    printf 'FAIL: exporter accepted %s\n' "$invalid" >&2
    exit 1
  fi
done

if "$EXPORT" unknown "$FIXTURE" >/dev/null 2>&1; then
  printf 'FAIL: exporter accepted an unknown target\n' >&2
  exit 1
fi

mermaid="$($EXPORT mermaid "$FIXTURE")"
plantuml="$($EXPORT plantuml "$FIXTURE")"
rdf="$($EXPORT rdf "$FIXTURE")"
shacl="$($EXPORT shacl "$FIXTURE")"
printf '%s\n' "$mermaid" | grep -Fq 'flowchart LR'
printf '%s\n' "$mermaid" | grep -Fq 'subgraph b0'
printf '%s\n' "$mermaid" | grep -Fq "network: Request / 'quoted'"
printf '%s\n' "$plantuml" | grep -Fq '@startuml'
printf '%s\n' "$plantuml" | grep -Fq 'package "Service boundary"'
printf '%s\n' "$plantuml" | grep -Fq 'identity: Identity assertion'
printf '%s\n' "$rdf" | grep -Fq 'flow:from <urn:rune:flow:example:node:user>'
printf '%s\n' "$rdf" | grep -Fq 'flow:kind "data"'
printf '%s\n' "$rdf" | grep -Fq 'flow:key "classification" ; flow:value "restricted"'
printf '%s\n' "$rdf" | grep -Fq 'flow:label "Request | \"quoted\""'
printf '%s\n' "$shacl" | grep -Fq 'flow:GraphShape a sh:NodeShape'
printf '%s\n' "$shacl" | grep -Fq 'sh:targetClass flow:Edge'
printf '%s\n' "$shacl" | grep -Fq 'sh:path flow:from ; sh:class flow:Node ; sh:minCount 1 ; sh:maxCount 1'
printf '%s\n' "$shacl" | grep -Fq 'sh:path flow:attribute ; sh:node flow:AttributeShape'
printf 'PASS: validated flow graph renders to Mermaid, PlantUML, RDF, and SHACL shapes\n'
