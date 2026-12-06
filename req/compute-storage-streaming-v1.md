# Compute cycles, indexed storage and streaming: requirements record v1

Status: **design decisions; section 1 (the run bound) is implemented and qualified by the Weave suite, sections 2 and 3 are not.** Written 2026-12-03 as the three design FSMs
`fsm/rune-data-run-bound-v1`, `fsm/rune-data-indexed-storage-v1` and `fsm/rune-data-stream-v1` (confirmed by Scry, woven, engraved and
walked by `make test-machine-data-fsms`). It answers items 3.4, 3.1 and 3.2 of `req/self-hosting-path-v1.md`, which asked for them to be
decided together. All three change what an object means, so they arrive as revisions of the profile **version in the object header** (the id stays
`machine-data-v1`; `profile_version` 1 becomes 2 with the run bound, and later slices bump it again as they land). No v1-version object
exists outside the tests, so a version 1 object is simply refused (a profile mismatch), not kept alive. Growth rule: the named need is milestones 1 and 2 of the self-hosting path; each is total with a bound; the
profile version is v2; the oracles that can fail are named per section.

## 1. Compute cycles (decision)

An edge is **consuming** when its guard reads a symbol or the end, **compute** otherwise. Decision:

- the compute edges form an **acyclic graph** (Weave ranks them); every cycle of a machine passes through a consuming edge;
- Weave computes the longest chain L of compute edges and seals, in the certificate, `steps_per_symbol` (L + 1 with input: the chain and
  the consuming step that ends it; L without) and `run_bound` (with input `(stream_max + 1) x (L + 1) + L`: every symbol and the end follow
  a chain, and one more chain may follow the last; without input L). Every runner recomputes them. A compute cycle refuses
  `ComputeCycle` (receipt ordinal 10, the bound). The cost of the dearest chain is not sealed in this version;
- a loop that reads nothing is written **unrolled over a counter with `for`**, as the profile already says.

Why: finite state does not bound a loop; this is the finite-input law (every continue consumes) made into a computed certificate field, so
halting stays calculable without running anything. Before profile version 2 Weave accepted a compute cycle and bounded only a single attempt. **Implemented 2026-12-03** (`machine_data.ml`
`longest_compute_chain`, `run_bounds`, checked by `validate`, so Weave and the inspector refuse alike); the independent oracle is
`weave_data_oracle.py` (a memoised depth first search, not Kahn's order) and the named cases are in `run_machine_data_weave_v1_tests.sh`.
Oracle that can fail: an independent Python rank checker; a machine with a counter that cycles without reading must refuse.

## 2. Indexed storage (decision)

An **array** of N cells (N a power of two, 2..1024) is a product of N components. Its **index is a component of exactly log2 N bits**, so
every index value names a cell and there is no out-of-range case to define. A read is an N-way case over the index (the tiling Weave
already checks); a write sets one cell and keeps the others, so every component still takes exactly one value. The encoding is the
concatenation of the cells (the product monoid), so the step equals the machine with N separate components, **checked wherever that
machine is enumerable**; the image computes a bit offset and loads or stores that field. Read and write cost one each. Oracle that can
fail: the expanded-denotation equality, a not-power-of-two length, a wrong index width, a double write, a case that does not tile.

## 3. Streaming (decision)

Keep the **stateless step**; change what one request carries. The instance moves from a hex argument to **standard input**; a request
carries up to the chunk bound of symbols and the reply returns the symbols consumed, the stopping class, the next instance and the
**emitted bytes**. A chunk equals its symbols one at a time (the chunked replay law). `emit` is a declared output that the reply carries;
**the driver owns every file** and performs the I/O, so Rune still performs no effect. A step emits at most a certified `emit_bound`, so
output exhaustion cannot happen inside a reply; input exhaustion is the mandatory `on-end` edge and `MissingExchange`. The finite-input
tags 06 and 08 are **not reused**: the question kinds stay those of `machine-kernel-v1` (kind 6, the input symbol), and the stream is a
framing around the same attempts. Oracle that can fail: the same stream in chunks of 1, 7 and the bound gives one final instance and one
output, in Invoke and in the image.

**Implemented (2026-12-04), as the first slice of the stream:** `rune invoke OBJ --stream` reads the request from standard input (state u16, count u16, end flag u8, the instance at exactly the certificate width, then `count` symbols) and prints one hex line: the stopping class (0 waiting for a symbol the request no longer holds, 1 halted, 2 a symbol that matched no edge, 3 malformed), the state u16, the symbols consumed u16, the next instance, the emitted length u32 and the emitted bytes; a second line describes it, and the exit status is the class. The driver walks the machine by the single attempt law (`Machine_data.stream`): a state that reads takes the next symbol or the end, any other state takes its compute edge, and the walk rests only where the machine waits for input, so a stream cut anywhere reaches the same state, instance and output. The chunk bound is `max_chunk = 4096` symbols (the example in the design FSM) and also at most `stream_max`; a request longer than the bound, a wrong length, a count above the bound or an end flag other than 0 or 1 is refused before any attempt. `make test-machine-data-stream` checks chunks of 1, 7 and 4096 against an independent walk over the step denotation (53 machines, 212 streams, 754 requests) and carries 11 mutants. **Engraved emit (2026-12-05, `fsm/rune-engrave-data-emit-v1`):** Engrave now takes an emitting object; the image evaluates the declared bytes of the selected edge from the pre-step values and appends the count byte and the bytes to its reply, equal to Invoke (44 generated emitting machines, 1566 attempts). **Engraved stream (2026-12-05, `fsm/rune-engrave-data-stream-v1`):** the image of an object that reads input of at least one byte takes the mode 3: `u16 state, 3, 0, u16 count, u8 end flag, the instance, the symbols`, and replies with the bytes of `rune invoke --stream` (class, state, consumed, instance, emitted length u32, emitted bytes; the exit status is the class). The image walks the machine by the single step law and gathers the output after the instance in the reply buffer; the chunk is the smaller of 4096 and `stream_max`; an object whose stream output could exceed 1 MiB is refused `BoundExceeded stream-exceeds-the-image-frame`. 34 generated machines, 136 streams equal to Invoke, chunks of 1 and 7 equal to the whole, 10 mutants. An object whose symbol is zero bytes has no mode 3 in the image. **Not yet:** a chunk bound derived rather than chosen, and the reader itself.

**The first reader slice (2026-12-05, `fsm/rune-flat-print-v1`, `fsm/rune-flat-v1.machine.rune`, `make test-flat`):** a Rune machine of 8 states and 42 edges, no stack and no memory of the source, prints a source on its flat layout: whitespace outside strings becomes the one space the layout owes, atoms and strings are copied byte for byte, one newline ends the stream (`steps_per_symbol` 3, `emit_bound` 2, `stream_max` 4096). Scry accepts it, Weave certifies it, Engrave makes an image of it, and the image's stream mode, in chunks of 4096, prints all 266 `.rune` files of the repository (6,538,138 bytes) and 73 stress strings equal to an independent printer (a tokenizer and a join rule); for each of the 202 sources Scry accepts, Scry gives the **identical IR** from the flat print. Eight faults injected by `src/ocaml/test/flat_gen.py` (which also reproduces the machine text) are each caught. It does not validate and does not break lines or order sections; depth, the 96 column layout and the rank order are later slices, each with its own bound and oracle.

## 4. Findings that change the order

1. **SHA-256 does not need indexed storage.** Its words are named by an unrolled `for` with literal offsets, `(name w (sub (val t) 2))`,
   and `K[t]` is a literal. About 72 words of 32 bits is about 2.3 Kbit of the 32 Kbit product bound. So the first closed loop needs
   **the run bound (section 1), atoms (add32, rotr32, shr32, xor, with native receipts) and an answer to how four byte components read as
   one word** (a view over four u8 components if atoms may read views, else a pack atom), and nothing from sections 2 and 3. Indexed
   storage and streaming are the prerequisites of **the reader** (milestone 2), not of milestone 1. Recorded order: run bound, atoms,
   SHA-256 unrolled, then arrays and streaming, then the reader.
2. **An estimate, not a measurement:** one round is about ten sequential edges (every atom reads the pre-step tuple, so chains need steps),
   so 64 rounds plus the 48 schedule words are about 1,000 edges and states, close to the 4095 generated-form bound once overhead is
   counted. Measure it before relying on it; raising the bound is a derived change (`rune-scry-limits-v3`).
3. **A compiler stage cannot hold its data in 32 Kbit.** Scry's IR is up to 16 MiB. A Rune stage is a bounded stream transducer; a compiler
   is a **cascade of transducers** (reader, expander, checker, printer), composition being the monoid. Scribe (canonical emission with an
   indentation stack of bounded depth, an array) is the realistic first component. Stages that need random access to a large structure
   are outside this design until the product bound is raised by a version.
4. **Two-result atoms** (`add16c`) still cannot be used by a one-write edge; a result projection or composition atom is open.

## 5. Open questions (for the review)

- Whether `machine-data-v2` should keep `steps_per_symbol` per control state in the plan (more precise) or only the maximum (smaller).
- The chunk bound and `emit_bound` values: derive them from the milestone-2 corpus as `rune-scry-limits-v3` did; do not guess.
- Whether a view of four bytes as one word is a source form, a catalogue coordinate map, or an atom.
- Whether `ComputeCycle` should also be reported by Scry (an earlier phase) or only by Weave.

## 6. Decisions taken (2026-12-03)

| # | Decision | Taken |
| --- | --- | --- |
| 1 | four bytes as one word | a read-only **view** over four u8 components (`fsm/rune-data-word-atoms-v1`). **Implemented (profile version 3):** the atom operand `(view C0 C1 C2 C3)`, four distinct u8 components read big endian (first component most significant, the product encoding order), only as an operand of a 32 bit atom and never a write target; Scry checks the components, Weave the types, the distinctness and the width; sealed in the object as operand tag 3 and in the plan as `view:C0,C1,C2,C3` |
| 2 | two-result atoms | **composition atoms** (`add32`); no projection form until a need names one |
| 3 | native lowerings | `add32`, `rotr32`, `shr32`, `xor` and the pointwise family, as **fixed finite entries**. The catalogue already declares them as families with a closed `(amounts ...)` or `(widths ...)` set, and a use of a family refuses today (`a family entry has no fixed widths`), so they become one entry per member, names strictly ascending (`rotr32-02`) | **Implemented:** each word entry has a one-word aarch64 lowering (`and`, `eor`, `mvn`, `add`, `ror`, `lsr` on w registers), run by a word evaluation image (`Atom_native.word_image`) on the 4096 corpus rows and compared with the schema digest, with assembler equality and injected faults; 16 aarch64 receipts (`corpus-NAME-aarch64`). The fold admits the aarch64 lowering of `add32`, `rotr32-NN` and `shr32-NN` but withholds that of the products `and32`, `xor32` and `not32`, since a product is grounded only with its generator on the same lowering and `and1`, `xor1` and `not1` have no aarch64 receipt. The 1 bit generators `and1`, `xor1`, `not1` have aarch64 receipts too, so all 16 word entries are admitted on aarch64. **Engrave takes atoms (`fsm/rune-engrave-atoms-v1`):** an object woven with `--lowering aarch64` is engraved with `rune engrave --catalogue C --receipts R OBJ -o EXE`; Engrave re-resolves every atom against them (a stale or missing receipt refuses `MissingLoweringImplementation`), embeds the receipted sequence inline, and reads operands (literals, components, the symbol, views) from the pre-step values; its replies equal Invoke on 60 generated word machines and the 1 bit atoms; an object without atoms gets the same image as before.
| 4 | the 4095 generated-form bound | **measure first**; raise only as a derived row. **Measured (2026-12-04) with the unrolled SHA-256 (`fsm/rune-sha256-block-v1.machine.rune`, `make test-sha256`):** the whole block is 1,534 generated forms (736 states, 734 edges, 64 words by generators; 37% of 4095), so the bound **stays**; the estimate in section 4 finding 2 (about 1,000 edges) was high by a quarter because a round is six parallel edges and a schedule word five (738 states, 737 edges, run bound 737, 3,424 bits of 32,768). The measurement found three other things: Scry's `(range LO HI)` ignored `LO` (every earlier test started at 0; fixed, with a fixture that starts at 5 and a mutant), the Engrave image bound was a chosen constant (66,560 bytes) that the first real machine exceeded at 197,185 bytes, so it is now the next strict binary, 262,144, and a larger image is the typed refusal `BoundExceeded image-exceeds-the-bound`, and Weave accepted the 1.5 MB typed IR with no change (the 262,144-byte typed-IR bound recorded for Weave did not apply to this profile). The engraved image and Invoke equal Python's `hashlib` on 24 and 3 messages, and ten injected faults in the source are caught |
| 5 | arrays | power-of-two length with a full-width index |
| 6 | stream | stateless chunks; the instance on stdin; chunk and emit bounds derived from the Scribe corpus |
| 7 | `ComputeCycle` | **Weave** only |
| 8 | steps per symbol | **per state**: every `state` line of the plan carries `chain=N`, the longest chain of compute edges that starts there; the certificate keeps the maximum (implemented) |
| 9 | dearest-chain cost | not sealed until a runner enforces a budget |
| 10 | profile versioning | the id stays `machine-data-v1`, the header version is 2 |

## 7. Measured for streaming (2026-12-04), before any chunk or emit bound is chosen

Decision 6 says the chunk and `emit_bound` come from the Scribe corpus, not from a guess. Measured over every `.rune` source in the repository (261 files; Scribe accepts the 203 that Scry accepts, and refuses the other 58 with `SourceRefused`, including the 1,895,331 byte `rune-p2p7-smith-custody-test-v1`):

| quantity | measured maximum | where |
| --- | --- | --- |
| scribed output | 81,697 bytes | `fsm/rune-parent-lifecycle-v1.machine.rune` |
| output over input | 1.19 | `fsm/direct-c0-bootstrap-evidence-profile-v6.machine.rune` |
| nesting of parentheses | 12 | `src/ocaml/test/fixtures/domain/shapes.domain.rune` |
| indentation of the scribed output | 16 columns | the same file |
| one atom or token | 8,194 bytes | an archived BCM4 source |
| one quoted string | 9,963 bytes | `fsm/rune-oracle-core-v7.grounding.rune` |
| one output line | 9,994 bytes | `fsm/rune-oracle-core-v7.grounding.rune` |

What follows, and what does not yet:

1. **A bounded indentation stack is enough**: depth 12 is the maximum, so a stack of 16 is the next strict binary (an array of 16 cells, or 16 unrolled components; section 4 finding 3 holds).
2. **Strings and atoms stream.** A token of 9,963 bytes is never held; the machine copies it byte by byte, so these lengths bound nothing but the chunk, not the state.
3. **Scribe cannot be one bounded pass.** Its output is a stable sort of the sections of a machine by rank, so the whole machine (up to 81,697 bytes) must be held, against a product of at most 4,096 bytes. The law-abiding shape is **one pass per rank** (eleven ranks, 0 to 10): the same transducer, run eleven times over the same input with the rank as part of the initial instance, each pass emitting only the top-level forms of that rank. The passes compose by concatenation (a monoid), every pass consumes its input (the run bound holds), and the cascade is acyclic. This needs the head token of a top-level form before its first byte is emitted, so a lookahead of the head length (a bounded token, longer heads rank as unknown, rank 10).
4. **Open: `use` takes the rank of its schema's declared kind**, which is a table from schema names to kinds filled earlier in the same file. A pass has to carry that table (its size is bounded by the generated-form bound, 4095, but not by 32 Kbit in general). Either the table is bounded by a derived row measured from the corpus, or the rank of a `use` is stated in the source. This is a question for the owner, not a default.
5. **The chunk bound is not a corpus quantity.** The corpus fixes how much one pass must be able to emit per input byte (an indentation of at most 16 columns plus a newline and the byte: 18), so `emit_bound` per symbol is at least 18 and is chosen as the next strict binary, 32, once the machine exists to measure it; the chunk bound is a driver choice and is sized by the largest scribable source (about 82 KB), not by the machine.

Nothing here is implemented; no bound above is a constant in the code.

## 8. The layout of Scribe, measured (2026-12-05), before any machine is written

`src/ocaml/test/layout_model.py` is the layout of `rune scribe` as a bounded-lookahead pretty printer over the flat token stream; `make test-layout-model` shows it equal to `rune scribe` byte for byte on all 208 sources Scribe accepts (56 are refused by Scribe, 2 are above the model size) and a width of 95 different from it. What the model needs to know, and what the corpus bounds it by:

| quantity | measured maximum | consequence |
| --- | --- | --- |
| the window of the decision of one form | 97 code points (the width plus one), 105 bytes | a form is decided by its close or by the byte that passes the width; a window of 388 bytes covers four byte code points; no form is held whole (the longest child of the corpus is 28,843 bytes flat) |
| nesting of broken forms | 8, so an indentation of 16 | a stack of 16 indentations is the next binary; deeper is refused |
| leading atoms before the first form child | 5 | emitted as they pass; a form that passes the width with no form child is printed on one line, so nothing waits for it |
| top-level children of a machine | 344 | not held; they stream |
| bytes before the rank of a top-level child is known | 43 for every child but one; **740** for one `for` of `fsm/rune-sha256-block-v1.machine.rune` (its bindings come before its body, and the rank of a `for` is the rank of its body) | see the owner decision below |

The layout of one form by width (`fsm/rune-layout-width-v1`) needs the window and the stack and nothing else; every source whose sections are already in canonical order (every canonical source of the repository) is laid out whole by it, so its oracle is the source itself, computed by `rune scribe` and not by anything written here.

**Owner decision, taken 2026-12-05: option 3 (a scan stage and a driver that copies by offsets) for the order of the sections of a machine.** The reasons are in the list below; the other two are recorded as rejected: option 1 spends the image's whole component bound on one `for`, and option 2 makes the Rune Scribe differ from the permanent oracle on the corpus. The routing must be held by the end-to-end comparison with `rune scribe` and by mutants of the driver's routing (a wrong offset, a dropped range, ranges in the wrong order). Options as put to the owner: Scribe sorts the top-level children of a machine by rank, a stable sort, and a stream cannot reorder. The design in section 7 runs the transducer once per rank. A pass must know the rank of a child before it prints it, and the measure above is 740 bytes for one child against 43 for the rest. Three ways, each with what it costs:

1. **A pre-rank buffer of 1024 bytes (the next binary over 740).** 1024 components, which is the image's whole component bound (`max_components` 1,024) and a quarter of the product bound; no driver parsing. Not recommended: it spends the bound on one `for`.
2. **A bound of 64 bytes (the next binary over 43) and a typed refusal above it.** The Rune Scribe then refuses `fsm/rune-sha256-block-v1.machine.rune`, the largest and most generated machine of the corpus, so it is not equal to `rune scribe` on the corpus, which is the milestone's test. Not recommended.
3. **A scan stage and a driver that copies by offsets.** A first machine reads the flat print and emits one record per top-level child, its rank and its length (a few counters, no buffer); the driver, which owns every file, builds the input of each rank pass by copying byte ranges it was told, and the pass machine has no rank logic at all. No bound is spent, no input is parsed by the driver, and the passes compose by concatenation (the monoid). Cost: a second machine and a driver that routes bytes by numbers that a Rune machine computed. **Recommended**, since it is the one that keeps every bound at its measure.

## 9. The critical path: the Engrave container builder (2026-12-05)

The width layout and the order of sections are the milestone 2 test of Scribe, a formatter that no compiler stage depends on; they are on hold (the model, the design and the owner decision stay). `req/self-hosting-path-v1.md` names the first component of milestone 3: **the Engrave container builder**, `src/ocaml/frontdoor/macho_container.ml`, 162 lines, the one place every engraved image becomes a signed executable. Measured on the images the tests make (the flat printer and the SHA-256 block):

| quantity | flat printer | SHA-256 block |
| --- | --- | --- |
| file | 33,025 bytes | 197,185 bytes |
| program words / const bytes | 821 / 4,434 | 566 / 168,522 |
| signature slots (16,384 bytes each) | 3 | 13 |
| instructions patched to the GOT | 4 | 4 |

The container is a pure function of the identity, the program words, the indexes of the patched instructions, the table pair and the const; it writes a fixed header whose numbers follow from the lengths, copies the program with three kinds of instruction patched, copies the const, fills with zero to a page, appends the bind stream, sets a UUID from SHA-256 of the whole body (zero UUID) and ends with a signature blob of one SHA-256 per page. What Rune cannot yet do for it, in order:

1. **Write an integer.** `(output (byte K C))`, a new form (`fsm/rune-data-byte-output-v1`, profile version 5): the byte of the pre-step value of a component. The only output form today is a byte that is already a byte.
2. **SHA-256 over a stream (implemented, below).** Pad, assemble 64 byte blocks, chain the eight words, and write the digest by the selection above. The block is the unrolled machine of `make test-sha256`; the new part is the framing around it (about 64 reading cases and the padding). Oracle: `hashlib` on lengths 0 to several blocks, equal in chunks of 1, 7 and the bound.
3. **The cascade** (first stage implemented, below) (`fsm/rune-engrave-container-v1`): a body emitter that computes the layout and streams the image (run twice, the second time with the UUID), the SHA-256 machine over the body and over each 16,384 byte page, and a signature emitter. The driver passes streams, cuts pages at a fixed number and carries digests. Oracle: the file `Macho_container.build` wrote, byte for byte, for every image of the Engrave tests, and the image running.

**Step 1 implemented (2026-12-05, profile version 5):** `(output (byte K C))` is the K-th byte, from the most significant, of the pre-step value of a component `(u N)` with N a multiple of 8 from 8 to 64 and K below N divided by 8. Scry refuses a component of another type and a position outside it; Weave checks both again for an IR Scry did not write (a named case forges one); the object seals it as output tag 3; Invoke and the image return the byte, the image by a shift of the pre-step value (the 64 bit shift is defined in `native_data_image.ml` because the aarch64 receipts are bound to the source of `aarch64.ml`, and an edit there would stale all of them). `make test-data-forms` (44 laws), the Weave, Invoke and Engrave suites carry machines with selections and 7 new mutants.

**Step 2 implemented (2026-12-05, `fsm/rune-sha256-framing-v1`, `fsm/rune-sha256-stream-v1.machine.rune`, `make test-sha256-stream`):** the machine is the unrolled block spliced as it stands (`src/ocaml/test/sha_stream_gen.py`) with a framing around it: 64 reading states keep one byte each in a `u8` component and count it, the sixteen words are `(view bb0 bb1 bb2 bb3)` added to zero (the big endian reading, no shift atom, none added to the catalogue), the bit length is the count doubled three times by `add32`, the chaining words are kept apart from the working variables and folded by one `add32` per word, and the digest is 32 `(byte K C)` of the eight chaining words. The end of the stream decides the padding in the state of its position: the marker, the zeros, and one block or two by position below 56. **The second block cannot be a loop back into the block**: Weave refuses a cycle of edges that read no symbol (`ComputeCycle: 741 states lie on a cycle...`), so the spilled message waits in a reading state that takes only the end, and the end is asked a second time; a request that ends cannot be assumed to end once, and the driver repeats the end until the machine halts. A byte in that state is refused in the state `bad` with nothing emitted. The bit length is thirty two bits, so a message of 512 MiB or more is outside the version (the container is at most 524,288 bytes). The machine is 811 states, 877 edges and 182 components of 4,258 bits (the block has 107 and 3,424), and its certificate is 743 steps per symbol (the second block is a second attempt, not a longer one) and a run bound of 3,044,813. **Oracle:** `hashlib` equal on every length from 0 to 200 in the image (chunks 1, 7 and 4096 below 70), on ten lengths that decide the padding in Invoke, and on twelve random lengths to 5000; six faults of the generator (the initial hash, the marker, the spill, the bit length, the zero fill, the order of the length words) each change a digest or are refused. **Two derived bounds moved, each from a measure.** (1) The stream machine is **262,849 bytes**, 705 over the image bound of 262,144 that the bare block had derived; the image bound is now the next binary, **524,288** (at most 32 pages of 16,384 bytes, so at most 32 signature slots; the container design of section 9 said 17). (2) The frame of a stream was `(chunk + 2) x steps_per_symbol x emit_bound`, which 743 steps and one 32 byte digest made 97 MB, over the 1 MiB frame; it is now `(chunk + 2) x emit_per_symbol`, the most output along any chain of compute steps (the same acyclic walk as the step bound, weighted by output), which is never larger than the old product (a chain has at most `steps_per_symbol` edges of at most `emit_bound` bytes) and is 32 here (the old product was 4,098 x 743 x 32). A chain that emits 255 bytes per symbol engraves and equals Invoke, one that emits 256 is refused `Stream_frame`, and each of two mutants of the derivation (a chain's output not counted, the reading edge's output not counted) is caught. **Rate measured:** a whole 197,185 byte message is hashed by the engraved image in 23.9 seconds in 49 requests of 4096 bytes (about 8 KB/s, most of it the 64 attempts of a block by the 737 steps of the compression, and the request processes), so the container's two digests of its 197,185 byte image cost about a minute; a slow hash is a result, not a reason to change the design.

**Step 3, first stage implemented (2026-12-05, `fsm/rune-engrave-container-layout-v1`, `fsm/rune-container-layout-v1.machine.rune`, `make test-container-layout`):** the layout machine computes the ten numbers of the container (const offset, text size, bind offset, signature offset, slots, directory length, blob length, file size, program size, identity length with its terminator) from three lengths carried in its instance (program words, const bytes, identity bytes), in 55 steps, with no stream and no atom but `add32` and `and32`. Two things the design had assumed were wrong and are measured: the bind stream is 30 bytes (not 40), and the page count cannot be a shift (`shr32` has amounts 3 and 10 only) nor a comparison of two variables (`lt8` and `eq8` have no aarch64 receipt, and are 8 bit), so it is a decision chain of `on-value` ranges from 1 to 32 pages; the signature offset is always the text size plus 16,416 so the chain never meets a page boundary. **Oracle, independent:** the numbers it computes from the three lengths read back from the files the OCaml builder wrote (the flat printer, 33,025 bytes and 3 slots; the SHA-256 stream machine, 262,849 bytes and 17 slots; the layout machine itself, 33,025 bytes) equal the numbers in those files, and a transcription of the arithmetic agrees on 216 random and boundary triples; three faults of the generator (a rounding mask, a page limit, the slot hash term) are caught. **What this fixes for the body emitter:** the program arrives with a tag per word (copy, the GOT adrp, the table adrp, the table add) instead of the indexes `got_adrps` and `table_patch`, because a machine that compares a counter to an input index needs a 32 bit comparison of two variables that the catalogue does not have; the driver derives the tags from the indexes, and the `adrp` immediates need the page of the word, which a counter that carries into a page number gives without a shift.
