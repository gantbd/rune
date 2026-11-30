# Typed flow graphs

`(flow NAME ...)` is a domain-neutral Rune graph for architectural and other
directed flows. It is not an FSM and does not require an HTTP or security
context. The source rune is canonical; Mermaid and PlantUML are visual
projections, and RDF/Turtle is a queryable graph projection. All three are
generated from the same validated graph. A projection is not an independent
authority. `flow_export shacl` emits reusable SHACL Core shapes for the
Rune-owned RDF vocabulary; it does not itself run a SHACL processor.

The accepted declarations are:

```rune
(flow example
  (boundary outside (label "Client trust zone"))
  (node client actor (label "Client") (in outside))
  (node service process (label "Service"))
  (edge request network client service (label "Request")
    (attr protocol "TLS")))
```

`boundary`, `node`, and `edge` IDs are unique across the graph. Their IDs,
the flow name, kinds, and attribute keys are identifier atoms. Each element
requires a nonempty label; a node may have one `(in BOUNDARY)`; any element
may have distinct `(attr KEY VALUE)` properties. Edges name existing source
and target nodes. Kinds are deliberately open to data, network, identity,
control, or future domains. Attributes carry domain-specific detail such as
protocol, classification, authority, evidence, or provenance without imposing
one domain's schema on another. Domain-level checks remain separate from the
generic graph integrity gate.

Validate with `bin/rune scry path/to/name.flow.rune`. Render with
`bin/flow_export mermaid|plantuml|rdf|shacl path/to/name.flow.rune`. The RDF
projection uses stable `urn:rune:flow:<name>:` subject IRIs and a Rune-owned
`urn:rune:flow:v1:` vocabulary. It preserves IDs, kinds, labels, boundaries,
endpoints, and attributes. The SHACL shapes specify cardinality, literal type,
nonempty required fields, referenced node and boundary types, and attribute
structure. Run the RDF data graph and SHACL shapes graph through a conforming
SHACL Core processor for an RDF-level validation report. An optional local
wrapper, `sh src/ocaml/flow/validate_shacl.sh FILE.flow.rune`, uses
`pyshacl` when installed and fails explicitly when it is unavailable. The
generic shapes do
not establish that a referenced node belongs to the *same* flow graph, that
IDs are unique, or that an attribute key occurs once; Scry checks these for
the authored Rune. Neither layer infers facts or validates domain semantics.

`make test-flow-export` checks valid and invalid graphs and all four outputs;
`make self-assess` includes that test.
