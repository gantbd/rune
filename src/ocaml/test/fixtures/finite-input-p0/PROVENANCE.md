# P0 independent oracle provenance

This packet was authored by the independent TEST/oracle seat from the exact frozen Rune source bytes, G1 actor-IR extension schema, G2 lowering field list, and existing actor-IR section contract. It does not invoke, import, or read output from candidate Scry. `reference_lowerer.rb` is a separate bounded parser, lowerer, compact serializer, and framing implementation.

The four expected fixtures are byte-complete canonical actor IR. Their raw hashes and independently framed `SemanticIrId` values are recorded in `oracle-manifest.json`. They are expectations, not candidate observations.

The hostile fixtures exercise the typed IR decoder boundary. Their expected refusal classes distinguish malformed bytes, noncanonical field order, missing and duplicate semantic fields, and the forbidden legacy `(on ...)` field in a finite-input transition.

Limits: source input is capped at 2 MiB; top-level and list cardinalities are bounded; only the four frozen finite-input source paths are routed. This oracle makes no claim about Step, RunWord, Smith, RFTB, executable projection, or general Rune lowering.
