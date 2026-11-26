# Invoke finite-input-v1 interpreter

`invoke` is the canonical public entrypoint. `invoke test` performs exact Rune
validation through the sibling Scry executable; the modes documented below
execute the existing `finite_input_p1` reference evaluator. Scry and
`finite_input_p1` remain compatibility/provenance entrypoints.

P1 implements only Stage0 primitives 5–6 from the exact authorized G1 law:
the bounded Symbol/Stream codec and the total finite-input reference evaluator.
It consumes canonical P0 semantic IR and does not modify P0 lowering or provide
Smith/P2 projection.

Every semantic entry requires `--stage0-law PATH` and recomputes the raw SHA-256
before parsing IR or evaluating input. The only accepted digest is
`12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a`.

Build:

```sh
cd src/ocaml
opam exec -- dune build finite_input_p1.exe
opam exec -- dune build p1/invoke.exe
```

The executable reads one JSON object or an array of objects from stdin and
writes the corresponding object or array to stdout.

```text
finite_input_p1.exe decode --stage0-law LAW
finite_input_p1.exe run-word --stage0-law LAW --ir MACHINE.semantic-ir.sexp
finite_input_p1.exe step --stage0-law LAW --ir MACHINE.semantic-ir.sexp
finite_input_p1.exe decode-result-class --stage0-law LAW
finite_input_p1.exe decode-phase --stage0-law LAW

invoke.exe test MACHINE.machine.rune
invoke.exe decode --stage0-law LAW
invoke.exe run-word --stage0-law LAW --ir MACHINE.semantic-ir.sexp
invoke.exe step --stage0-law LAW --ir MACHINE.semantic-ir.sexp
invoke.exe decode-result-class --stage0-law LAW
invoke.exe decode-phase --stage0-law LAW
```

- `decode`: `{width,bound,inputBytesHex}`. Returns `reason`, `decodeSteps`, and
  `symbolsHex` (`null` on refusal).
- `run-word`: `{inputBytesHex,initialBudget}`. Returns the exact final typed
  fields, result-class bytes, costs, and deterministic post-decision trace.
- `step`: `{snapshot,event}`. Snapshot fields are `state`, `phase`, nullable
  `refusal`, `cursor`, `streamHex`, `outputs`, `cost`, and `budget`. An event is
  `OnEnd` or `OnSymbol` with `type` and `payloadHex`.
- `decode-result-class`: `{bytesHex}`.
- `decode-phase`: `{bytesHex}`.

U64 JSON values may be numbers or decimal strings. U64 results are emitted as
JSON integer literals. Expected fields are never accepted as evaluator inputs.
