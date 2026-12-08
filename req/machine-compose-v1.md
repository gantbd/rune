# Machine Compose v1 (design, 2026-12-06)

Status: **slices 1 to 4 implemented (reference, Scry, Weave, Invoke), and the walk of a stage with no stream (profile version two); Engrave (slice 5) is not.** Owner decision of record (2026-12-06): the host of the container cascade is realized as a language form (option B of the host discussion), a bounded composition of machines of `machine-data-v1`, and not as a native driver. This document is the design that the growth rule asks for before any construct enters the language. The design FSM is `fsm/rune-machine-product-v1.machine.rune`; the algebra is modelled in `src/ocaml/test/machine_product_model.py`.

## 1. The need, the laws, the form

**Named need.** The container cascade (`req/compute-storage-streaming-v1.md` section 9) is five engraved machines (layout, frame, body, SHA-256, signature) and a host that runs them, cuts the body into pages, hashes each page, carries the UUID from one run to the next and joins the pieces. The cascade equals the OCaml builder byte for byte, but the host is outside Rune, and the goal is that Rune hosts itself.

**Laws kept.**
1. **Not Turing complete; halting calculable.** A composition is a straight-line list of statements. A statement names only what an earlier statement defined, and every name is defined once, so the graph is acyclic by construction. There is no loop, no conditional, no recursion, no choice made from data. Every length is bounded by a number declared in the source, and the certificate says so before any run.
2. **Monoidal.** The things that flow are byte strings, a monoid under concatenation with the empty string as unit. `cat` is its product; a stage is a bounded transducer, and sequential composition is function composition (associative, with the identity stage as unit). The certificate of a composition is computed from the certificates of its parts, by the algebra of the design FSM: `S = S_A + E_A * S_B`, `E = E_A * E_B`.
3. **Holofractal.** A composition, once certified, is a machine of the same kind as its parts: it has a certificate, an input bound, an output bound, and may be a stage of a larger composition (a later profile version; not in v1).
4. **No effect.** A composition computes bytes from bytes. Reading the inputs and writing the output are the ports at the edge, as for every machine.
5. **Growth rule.** Named need (above), totality and a bound (section 4), a profile version (`machine-compose-v1`; `machine-data-v1` is not widened), an oracle that can fail (section 6).

## 2. The form

```
(composition container-cascade-v1
  (stage frame container-frame-v1)            ; a stage is a machine object, supplied by name when the composition is woven
  (stage body  container-body-v1)
  (stage hash  sha256-stream-v1)
  (stage sig   container-sig-v1)
  (input fnum (bytes 20))                     ; an input is a byte string of at most the declared length
  (input bnum (bytes 32))
  (input snum (bytes 24))
  (input pump (bytes 400000))
  (input identity (bytes 64))
  (let tags    (run frame (instance fnum) (stream pump)))
  (let body0   (run body  (instance (cat bnum (zeros 16))) (stream tags)))
  (let digest  (run hash  (stream body0)))
  (let body1   (run body  (instance (cat bnum (slice digest 0 16))) (stream tags)))
  (let hashes  (product hash (cut 16384) (max 32) (stream body1)))
  (let sigout  (run sig   (instance snum) (stream (cat (bytes 0 0 0 1 0 2 0 3 7) identity hashes))))
  (output (cat body1 sigout)))
```

**Byte expressions** (every one has a length bound computed from its parts): a name; `(bytes B...)` literal bytes; `(zeros N)`; `(cat E...)` concatenation; `(slice E OFFSET LENGTH)` with constant offset and length inside the bound of E.

**Statements.**
- `(run STAGE (instance E)? (stream E))` runs the stage from its initial state on the instance (the bytes E, padded with zeros to the stage's instance width; refused when longer; the stage's own initial instance when omitted), feeds it the bytes of the stream as symbols of one byte (the stage's input symbol must be one byte), then asks for the end until the stage halts, and yields what it emitted. A stage that does not halt, or refuses a symbol, makes the run refuse (a class other than 1): a refusal of the composition, with nothing else yielded.
- `(product STAGE (cut C) (max N) (instance E)? (stream E))` cuts the stream into pieces of C bytes (the last may be shorter, none is empty), runs the stage on each piece from the same initial instance, and yields the concatenation of the outputs in order. The number of pieces is `ceil(length / C)` and must be at most N; a stream of more than `C * N` bytes is refused **before any stage runs**. C and N are constants of the source, so the count of runs is bounded by a number the certificate states.
- `(output E)` is the one result; exactly one, last.
- **`(bound N)`**, an optional clause of `run` and `product`, declares the most bytes the statement yields. The certificate uses the smaller of N and the static bound, and the run **refuses** a stage that writes more (a named refusal of the composition: `a stage wrote more than its declared bound`). Without it the static bound `E_t * (n + 2)` is used, and that bound multiplies the per-symbol bounds along the chain (50 for the frame, then 32 for the body), which is far too loose to certify the 32 pages of a product (the first run of the cascade was refused for it). A declared bound is a claim the run enforces, so the steps certified from it are sound; it is the author's statement of the largest image, and the one place a number of the source is not derived.

**What it cannot say.** A name used before its `let`, a name defined twice, a stage that is not declared, a `cut` or `max` that is not a positive constant, an `instance` expression longer than the stage's width, a `slice` outside its bytes, a stream into a stage whose symbol is not one byte, an `output` that is not last or not unique, a second `composition` in a file: each is refused by Scry. There is no way to name a stage by a computed value, to run a stage a computed number of times, to choose between two statements, or to feed an output back to an earlier stage.

## 3. Semantics (the reference, `src/ocaml/test/compose_ref.py`)

The reference executes a composition over stage objects through `rune invoke --stream` (the denotation): requests of at most the chunk bound, cut anywhere (the chunked replay law makes the cut free), the end asked until the stage halts. It also reports the steps and the bytes of every statement, so that the certificate can be held against a run.

## 4. The certificate

Let `n_e` be the declared maximum length of an expression and `(S_t, E_t, R_t)` the plan of a stage `t` (steps_per_symbol, emit_per_symbol, run_bound):
- a `run` of `t` on a stream of at most `n` bytes takes at most `S_t * (n + 2)` steps and yields at most `E_t * (n + 2)` bytes (the initial chain, the symbols, the end);
- a `product` takes at most `N` runs of pieces of at most `C` bytes, so at most `N * S_t * (C + 2)` steps and `N * E_t * (C + 2)` bytes, and the stream is at most `C * N`;
- `cat` adds lengths, `slice` is at most its length, `zeros N` is N, a literal is its length.
The composition's certificate is the table of the bound of every statement, the sum of the step bounds, and the bound of the output; it is sealed in the object with the digest of every stage object, so the object that runs is the object that was certified. The numbers are bounds (loose by the product of the two parts for a seam); a run must stay within them, which is an oracle (section 6).

## 5. Stages of work, each with its oracle

1. **Reference and the first test (slice 1, implemented 2026-12-06, `make test-machine-compose`).** `compose_ref.py` parses the form, checks every refusal of section 2, computes the certificate of section 4, executes through Invoke, and the cascade written as a composition equals the OCaml builder's file byte for byte. `make test-machine-compose`.
2. **Scry (slice 2, implemented 2026-12-06, `make test-scry-composition`)** accepts the form `(composition NAME (rosetta ...) ...)` in a file named `*.composition.rune`, checks every refusal the source alone decides, and publishes the canonical form as its typed IR (the form is its own IR, as the config and fold forms are). **Scry refuses:** a name used before it is defined, a name defined twice or named like a stage or an input, a stage that is not declared, a cut or a maximum that is zero or not a constant, a product without its cut, maximum and stream, a clause that does not belong to the statement, a statement after the output, no output, a byte outside 0 to 255, a slice or zeros of a non constant, a name that is not one, an input without its bytes, an unknown clause, a missing rosetta. **Scry accepts and Weave refuses with the plans:** an instance wider than a stage, a slice outside its bytes, a product stream over its cut times its maximum, a stream into a stage whose symbol is not one byte, a stage that is not supplied. Eight mutants of the validator are each caught by a source it must refuse; a second output is a statement after the first, so the count check decides only the absence of an output. (`rune scry` runs the separate `scry.exe`, so a suite that changes Scry must build it as well as `rune.exe`.)
3. **Weave (slice 3, implemented 2026-12-06, `make test-weave-composition`)**: `rune weave --profile machine-compose-v1 --entry NAME --stage LOCAL=OBJECT ... IR -o OBJ` takes the typed IR and the stage objects, reads the plan of each stage from its object (steps per symbol, bytes between two symbols, instance width, symbol width, initial state), checks what Scry left to it, derives the certificate and seals it with the digest of every stage object in an object of profile `machine-compose-v1` version 1 (payload kind `machine-compose-plan`, profile digest the digest of `fsm/rune-weave-machine-compose-v1.machine.rune`). `rune invoke OBJ --plan` prints the certificate after the inspector has recomputed it. **Measured:** the sealed certificate of the cascade (824,344,393 steps, output bound 526,336 bytes) equals the reference's, statement by statement, for the cascade and three variants; Weave refuses an instance wider than a stage, a slice outside its bytes, a product stream over its cut times its maximum, an entry that names no composition, a stage not supplied, a stage supplied and not declared, a stage object of another machine, a stage that reads no symbols, a file that is not an object and a corrupted object, with a refusal and not an exception; the inspector refuses a changed total, seal, bound or stage digest even when the digest of the payload is made right again; thirteen mutants of Weave are each caught (one only after the test required a clean refusal and not an uncaught exception).
4. **Invoke (slice 4, implemented 2026-12-07, `make test-invoke-composition`)**: `rune invoke COMP --stage LOCAL=OBJECT... --input NAME=FILE... -o OUT` runs the statements in order over the stage objects the caller supplies and writes the one output atomically; each stage object must be the object whose digest the composition sealed, every input must be supplied once and be within its declared bytes, and each statement is held against the sealed certificate (bytes and steps), so a run that leaves it is refused with nothing written. A stage run is the chunked replay (requests of at most min(4096, stream_max) symbols), a slice of a value shorter than its bytes is the bytes that exist, and the stdout names the bytes and steps of every statement. **Measured:** a small composition of the SHA-256 stage (a run, a product of three pages, a short slice, a declared bound, a stream of two chunks) yields the bytes `hashlib` computes, and the bytes and steps of every statement equal the reference's; the cascade yields the 33,025 bytes the OCaml builder wrote for the flat printer and the layout machine (about 1.08 million steps, codesign verifies); eleven refusals leave the destination unwritten; ten mutants of the run are each caught. Scry gained the value statement `(let NAME BYTES)`, which its message named and no test had used (the cascade has none).
5. **Engrave** writes a native image of the composition (the stages' code and tables linked, a fixed schedule), equal to Invoke.
Each stage of work needs its profile-version entry and its mutants, and the full self-assess before a commit that changes tool code.

**Slice 1 measured.** The cascade as a composition of four stages (frame, body, SHA-256, signature) yields the OCaml builder's file byte for byte for the flat printer and for the layout machine (33,025 bytes each), through Invoke, about 1.08 million steps in 90 seconds. The shipped source declares its bounds for the largest image (524,288 bytes) and certifies 824 million steps, loose by about 770 times for these small images; with the bounds of the run declared, the certificate is 62.7 million steps (58 times). A certificate this loose cannot catch a fault whose effect is below the slack (a product counted once adds one run of 12 million steps to a run of 590 thousand), so the product is certified by the equality of its formula with its own arithmetic (N runs of S (C + 2) steps), and the faults that the run does catch are the additive ones (`E_A + E_B`, `S_A + S_B`) and a certificate that ignores the declared bounds. **Closed in profile version two (2026-12-07):** a stage that reads no symbols is walked, `(run STAGE (instance E))`, with no stream (a stream or a product into it is refused by Weave). A walk is one chain from the initial state: at most `steps_per_symbol` steps (which, without input, is the longest chain, and is the run bound) and `emit_per_symbol` bytes (the most any chain emits), with no symbol and no end to add, so the certificate of a walk is the plan itself; the plan fields are those of version one, so the object format is unchanged and only the profile version, and the digest of `fsm/rune-weave-machine-compose-v1.machine.rune`, moved. The layout machine is now a stage of `fixtures/compose/container-cascade-layout-v1.composition.rune`: the host supplies three lengths, the program bytes and the identity, and the numbers of the layout, the frame, the body and the signature are all slices of the walk's output. The reference walks a stage one attempt at a time through `rune invoke --state`, which is independent of the stream route Invoke runs.

## 6. Oracles that can fail

- The cascade as a composition equals the file of `Macho_container.build` for three images (the independent oracle), codesign verifies it, and it runs.
- Each refusal of section 2 is exercised by a source that must be refused (a use before definition, a second definition, a product over its maximum, an instance too wide, a slice out of range, a stage that is not one byte wide).
- The observed steps and bytes of every statement stay within the certificate, and each faulty certificate (steps `S_A + S_B`, emitted `E_A + E_B`, a product counted once) is exceeded by a run.
- A fault of the composition itself (a wrong cut size, a UUID taken from the wrong digest, a stream not passed whole, the hashes in the wrong order) changes the file.

## 7. Open points

- A composition as a stage of another (holofractal closure) is v2.
- The count of pieces is `ceil(length / C)`; whether a later version lets a number of an instance set the cut is a question for the owner (it would move a bound from the source to a datum, and so must be checked before the run).
- The stage name is resolved when the composition is woven, from objects the caller names; the sealed digests make the choice part of the certified object.
