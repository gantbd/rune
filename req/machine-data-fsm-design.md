# Machine Data FSM Design (inventory, hierarchy, rules)

Status: **design-only.** The FSMs are the design: each is a Rune source confirmed by Scry, built by Weave as a `machine-kernel-v1` object, engraved to a native image, and checked mechanically. They are written before any implementation, per the owner's order ("we need to get FSMs designed first"). Companion to `machine-data-profile-v1.md` (revision 4) and `machine-data-surface-v1.md`. The Oracle stays at v7; machine-data-v1 is Deferred there.

## 1. Two kinds of machine, one rule each

| Kind | Cycles | Rule | Halting claim |
| --- | --- | --- | --- |
| **Body** (a refinement body, run to completion as one coarse edge) | none | acyclic; the **authored state order is its strict rank**; every edge goes to a later state; its exits are exactly its terminal states; every state reaches an exit | every run halts within the longest path, for every answer |
| **Daemon** (lives across attempts, e.g. an instance) | across attempts only | must cycle (else it is a body); **every attempt** halts within the sealed certificate; the park and resume loop within one attempt is bounded by the exchange count | every attempt halts; a run is not claimed to halt |

This is the step versus run distinction of profile section 4. A machine that is not provably one of the two is refused by design.

## 2. Inventory

| FSM (Rune file) | Kind | Role | Refines or runs under | Exits | Status |
| --- | --- | --- | --- | --- | --- |
| `rune-weave-machine-data-v1` (`RuneWeaveMachineDataV1`) | body | the profile: admission lifecycle of machine-data-v1, revised to the Level 3 design (product layout, scrutinee tiling, atom resolution, certificate); implemented in slice 3a without atoms | the Weave phase of the parent lifecycle | `object-published`, `held` | Scry, Weave, engraved, walked |
| `rune-machine-data-v1-tests` (`RuneMachineDataV1Tests`) | body | the TEST Rune: the oracles that can fail, in order | qualification of the profile | `qualified`, `held` | Scry, Weave, engraved, walked |
| `rune-scry-expansion-v1` (`RuneScryExpansionV1`) | body | Scry expansion: generators and schemas expand into ordinary canonical IR | the Scry phase, `source -> IR` | `ir-published`, `held` | Scry, Weave, engraved, walked, rank and exits checked; revised 2026-12-02 to the implemented Levels 0 and 1 |
| `rune-refinement-check-v1` (`RuneRefinementCheckV1`) | body | the check of one refinement: well-founded, ranked, exit-exact, read only, sealed | the edge `product-bound -> refinements-checked` of the profile FSM | `refinement-sealed`, `held` | Scry, Weave, engraved, walked, rank and exits checked; revised 2026-12-02: the decided claim is implemented in Scry (Level 2a); the quotient and the sealed bound are Level 2b, Deferred |
| `rune-engrave-machine-data-v1` (`RuneEngraveMachineDataV1`) | body | **Engrave to a Mach-O target**: verify the object, bind lowerings, fix the stateless request and reply layout and the zero-filled working region, build the image with the Rune encoder, assemble and sign the Mach-O, settle equal to Invoke | the Engrave phase, target `aarch64-apple-darwin-machine-data-v1` | `image-settled`, `held` | Scry, Weave, engraved, walked, rank and exits checked |
| `rune-bootstrap-v1` (`RuneBootstrapV1`) | body | the toolchain bootstrap, on the custody shape of `byte-chunk-materialize-v2` (bound exception, independent authorship, differential qualification, stage-two fixed point, retirement): from the OCaml authority to a self-hosted toolchain, with a human retirement authorization | the whole-toolchain lifecycle | `toolchain-self-hosted`, `held` | Scry, Weave, engraved, walked, rank and exits checked |
| `rune-sexp-read-v1` (`RuneSexpReadV1`) | body | the s-expression reader as a pushdown with a **bounded stack node** (depth D) and a bounded tree arena (M nodes); recursion becomes iteration, an over-deep nesting is a typed refusal known before the run; the OCaml reader is the differential oracle | the Scry phase, `bytes -> tree` | `tree-published`, `held` | Scry, Weave, engraved, walked, rank and exits checked |
| `rune-sha256-v1` (`RuneSha256V1`) | body | SHA-256 at the message level: bound, pad, initial hash, fold the compression over the bounded block list, emit the digest | the identity layer used by every phase | `digest-emitted`, `held` | Scry, Weave, engraved, walked, rank and exits checked |
| `rune-sha256-compress-v1` (`RuneSha256CompressV1`) | body | SHA-256 block compression: 16 words, schedule to 64, 64 ordered rounds, fold into the hash; uses only add, rotate, shift, xor, and, not | the edge `hash-initialized -> blocks-folded` of `RuneSha256V1` | `hash-folded`, `held` | Scry, Weave, engraved, walked, rank and exits checked |
| `rune-scry-phase-v1` (`RuneScryPhaseV1`) | body | the Scry phase as a composition of bodies (read tree, expand, check structure, print canonical IR, seal identity), with every step charging the resource profile | `semantic-running` of `rune-scry-semantic-resource-profile-v2` | `ir-sealed`, `held` | Scry, Weave, engraved, walked, rank and exits checked |
| `rune-weave-phase-v1` (`RuneWeavePhaseV1`) | body | the Weave dispatcher: a lookup in the closed profile table, the profile body does the work, encode, bind lineage, publish atomically | the Weave phase | `output-published`, `held` | Scry, Weave, engraved, walked, rank and exits checked |
| `rune-engrave-phase-v1` (`RuneEngravePhaseV1`) | body | the Engrave dispatcher: a lookup in the closed target table, the target body does the work, publish atomically | the Engrave phase | `image-published`, `held` | Scry, Weave, engraved, walked, rank and exits checked |
| `rune-oracle-parity-v1` (`RuneOracleParityV1`) | **daemon** | the **eternal oracle**: on every change to either side, both toolchains run the corpus, outputs and refusals must be equal, and every injected fault must still be caught; a disagreement or a blind oracle is held until the human decides | the qualification boundary between Rune and OCaml | none (`held` is the broken-parity state) | Scry, Weave, engraved, walked |
| `rune-scry-limits-v3` (`RuneScryLimitsV3`) | body | state every Scry limit as a row of one derived, versioned policy (corpus measured, capacity by the next strict binary, checked before work, cost measured at the cap) instead of a bare constant; supersedes the v1 constants and leaves the v1 profile frozen | the Oracle outgrew Scry, and self-hosting needs files of any reasonable size | `limits-sealed`, `held` | Scry, Weave, engraved, walked |
| `rune-scry-data-forms-v1` (`RuneScryDataFormsV1`) | body | read the data forms of an expanded machine source (component, next, old, on-value, atom) as typed plain data with no catalogue and no enumeration, and seal them in the IR | Level 3 step 2, the Scry grammar | `data-ir-sealed`, `held` | Scry, Weave, engraved, walked |
| `rune-product-step-v1` (`RuneProductStepV1`) | body | **Level 3, the step law of a product instance**: bind the instance, select the one compelled joint edge by exact meet, step each component, apply each atom, join the declared effects, build the next instance, check the certificate, settle | the attempt law of machine-data-v1, beside `machine-kernel-v1` | `attempt-settled`, `held` | Scry, Weave, engraved, walked |
| `rune-atom-native-lowering-v1` (`RuneAtomNativeLoweringV1`) | body | emit one native lowering of a catalogue atom as a closed, assembler-checked, straight-line sequence and produce its table by running it on every row; it decides no equality and grants no fidelity | the first native lowering (`add16c` on aarch64) | `handed-to-equivalence`, `held` | Scry, Weave, engraved, walked |
| `rune-weave-atom-resolution-v1` (`RuneWeaveAtomResolutionV1`) | body | resolve every atom use of an admitted machine against the closed catalogue: recompute entry digests, bind receipts that can go stale, fold the fidelity phase, check each use, seal the resolution | Weave slice 3b | `resolution-sealed`, `held` | Scry, Weave, engraved, walked |
| `rune-atom-equivalence-v1` (`RuneAtomEquivalenceV1`) | body | the oracle that grounds a catalogue atom: expand its schema offline, compare every lowering on every row, check composition and coordinate maps, inject faults, record the receipt | qualification of the lowering catalogue | `receipt-recorded`, `held` | Scry, Weave, engraved, walked |
| `rune-product-denotation-v1` (`RuneProductDenotationV1`) | body | the equivalence obligation of L10: the product step equals the step of its expanded denotation wherever enumerable, the chunked replay law holds, and equality at every width follows from the components | qualification of the product step law | `equivalence-sealed`, `held` | Scry, Weave, engraved, walked |
| `rune-data-run-bound-v1` (`RuneDataRunBoundV1`) | body | the compute-state cycle law: compute edges are acyclic, every cycle consumes a symbol, and `steps_per_symbol` and `run_bound` are computed and sealed | `machine-data-v2`, req/compute-storage-streaming-v1.md | `run-bound-sealed`, `held` | Scry, Weave, engraved, walked |
| `rune-data-indexed-storage-v1` (`RuneDataIndexedStorageV1`) | body | an array of a power of two length, an index of exactly log2 N bits, a read as a tiling case, a write as one value and the rest kept | `machine-data-v2` | `storage-settled`, `held` | Scry, Weave, engraved, walked |
| `rune-data-stream-v1` (`RuneDataStreamV1`) | body | a chunk of symbols per request, the instance on standard input, a bounded declared output in the reply, the driver owning every file | `machine-data-v2` | `stream-settled`, `held` | Scry, Weave, engraved, walked |
| `rune-data-word-atoms-v1` (`RuneDataWordAtomsV1`) | body | the word layer: a 32 bit word as a read-only view of four bytes; families instantiated as fixed entries; add32 derived by composition; rotate, shift and pointwise entries grounded by their index maps; straight-line aarch64 lowerings | the atoms an unrolled SHA-256 needs | `words-settled`, `held` | Scry, Weave, engraved, walked |
| `rune-engrave-atoms-v1` (`RuneEngraveAtomsV1`) | body | the machine-data Engrave cell takes atoms: verify the aarch64 lowerings against the catalogue and receipts, lay out the operands, emit one receipted straight-line block per atom, settle against Invoke; an image without atoms is unchanged | Level 3 |
| `rune-data-emit-v1` (`RuneDataEmitV1`) | body | an edge may emit an ordered list of u8 bytes (literal, old of a u8 component, or the one byte symbol) read from the pre-step values; the bound is sealed in the certificate (profile version 4, at most 32 per edge), carried in the reply after the next instance, never read back, and held by Engrave until the stream interface gives an image an output |
| `rune-engrave-data-emit-v1` (`RuneEngraveDataEmitV1`) | body | the machine-data Engrave cell takes an object that emits: an output section laid out after the writes (a header word only when the object emits), the bytes of the selected edge evaluated from the pre-step values in the image and appended to the reply after a count byte, equal to Invoke; the stream mode of the image is a later slice | the engraved image of an emitting object |
| `rune-engrave-data-stream-v1` (`RuneEngraveDataStreamV1`) | body | the image takes the mode 3: a chunk of symbols and the end flag per request, the machine walked by the single step law inside the image, the emitted bytes gathered after the instance and returned with the class, the state and the symbols consumed, equal to `rune invoke --stream` | the engraved image of an object that reads input |
| `rune-flat-print-v1` (`RuneFlatPrintV1`) | body | the first reader slice: a stream transducer that prints one Rune source on its flat layout (whitespace outside strings becomes the one space the layout owes; atoms and strings are copied byte for byte; one final newline), with no stack and no memory of the source; checked against an independent printer on every `.rune` file of the repository | the flat layout of Scribe and the lexical core of the reader |
| `rune-layout-width-v1` (`RuneLayoutWidthV1`) | body | the second reader slice: one flat form laid out by width as a stream transducer, a form that fits in 96 columns inline and any other broken with its head line and each child two columns deeper, decided by a window of at most the width plus one code point and a stack of at most 16 indentations; a machine in canonical order is laid out whole, the order of sections by rank being a later slice | the 96 column layout of Scribe |
| `rune-data-byte-output-v1` (`RuneDataByteOutputV1`) | body | an edge may emit `(byte K C)`, the K-th byte from the most significant of the pre-step value of a component of a whole number of bytes up to 64 bits, so a machine writes the integers it computed in either byte order; profile version 5 | integers in headers, signatures and digests |
| `rune-sha256-framing-v1` (`RuneSha256FramingV1`) | body | SHA-256 over a stream of bytes: blocks of 64 read one byte per reading state, the padding the end of the stream decides (one block or two, the second after the end is asked again), the bit length by three doublings, the unrolled block, the chaining words folded across blocks, the digest by the byte selection; no atom added | the digests of the container builder |
| `rune-engrave-container-layout-v1` (`RuneEngraveContainerLayoutV1`) | body | every offset, size and count of the signed Mach-O container from three lengths by add32, doubling and the and of a literal mask, the page count a decision chain of ranges (no shift atom, no comparison of two variables), written as bytes by the selection | the first stage of the container cascade |
| `rune-engrave-container-body-v1` (`RuneEngraveContainerBodyV1`) | body | every byte of the signed Mach-O container before its signature (the header in twenty five rows, the program with its three kinds of patched word, the const, the zero fill, the bind stream) from the layout numbers, the UUID and a stream of tags and bytes, equal to the bytes of the images the OCaml builder wrote | the second stage of the container cascade |
| `rune-engrave-container-sig-v1` (`RuneEngraveContainerSigV1`) | body | the ad hoc signature (superblob, code directory, identity, one SHA-256 a page) and the chain of digests that makes the cascade of layout, body, stream SHA-256 and signature write the file of the OCaml builder | the third stage of the container cascade |
| `rune-engrave-container-tag-v1` (`RuneEngraveContainerTagV1`) | body | the tag of every word of the program for the body machine (the adrp of x16, the adrp of x7, the add that follows it, or a copy), found by masks on the word and a flag | the fourth stage of the container cascade |
| `rune-engrave-container-frame-v1` (`RuneEngraveContainerFrameV1`) | body | the tag stream of the body machine from the program, the const, a filler and the bind stream, every section counted down to a range of zero | the fifth stage of the container cascade |
| `rune-machine-product-v1` (`RuneMachineProductV1`) | body | the monoidal composition of data machines: sequential at a seam of byte symbols and parallel over a number of cuts the certificate names, with a certificate computed before the run (design and model; no form of the language yet) | the host of the container cascade |
| `rune-weave-machine-compose-v1` (`RuneWeaveMachineComposeV1`) | body | Weave of a composition of machines: bind the stage objects by plan and digest, check the shapes the plans decide, derive the bound of every value and the steps of every run, seal the certificate with the stage digests | the host of the container cascade |
| `rune-engrave-machine-compose-v1` (`RuneEngraveMachineComposeV1`) | body | Engrave of a composition of machines: verify the object and the stage objects against the sealed digests, check every stage table with the engine of the machine-data image, flatten the expressions into segments, derive the frame from the sealed bounds, build one image with a table of statements and one routine of the engine for each stage, publish it. Answers what Invoke of the composition answers. |
| `rune-engrave-machine-data-fixed-v1` (`RuneEngraveMachineDataFixedV1`) | body | Design only (`req/machine-compose-v1.md` 8.1). Engrave of a stage as a product of a constant program and data: verify the object, derive the header of sizes, split the object, concatenate. The program is the same bytes for every table; sizes are read from the header and checked against compiled maxima at entry. Answers what Invoke and the machine-data-v1 image answer. |
| `rune-engrave-container-v1` (`RuneEngraveContainerV1`) | body | the signed Mach-O container of an engraved image as a cascade of Rune machines (body emitter, SHA-256 over a stream, signature emitter) equal byte for byte to `Macho_container.build`, the driver passing only streams, fixed page cuts and digests | the first compiler component of milestone 3 |
| `rune-instance-lifecycle-v1` (`RuneInstanceLifecycleV1`) | **daemon** | one instance of a woven object in the BEAM-like VM: inspect, create, attempt, park, resume, settle, checkpoint | the VM host, under the Invoke contract | none (`held` on fault) | Scry, Weave, engraved, walked through park, resume, advance, refuse, fault |

`make test-machine-data-design` checks the first two; `make test-machine-data-fsms` checks the others (the product step law and its two qualification bodies among them). The checks read the typed IR through `machine_walk.py`, independent of Weave and of the OCaml tables, and each rule can fail: a back edge, an undeclared exit, an unreachable state, a missing hold edge, and an acyclic daemon are each refused.

## 3. The refinement hierarchy (as designed)

```text
Rune lifecycle (parent v6)
 +-- Scry phase
 |     +-- RuneSexpReadV1                      (body: bytes -> tree, bounded stack)
 |     +-- RuneScryExpansionV1                 (body: source -> IR, Levels 0 and 1)
 +-- Weave phase, profile machine-data-v1
 |     +-- RuneWeaveMachineDataV1              (body: admission lifecycle)
 |           +-- RuneRefinementCheckV1         (body: refines product-bound -> refinements-checked)
 +-- Engrave phase, target aarch64-apple-darwin-machine-data-v1
 |     +-- RuneEngraveMachineDataV1            (body: the Mach-O exit)
 +-- Invoke phase, hosted in the VM
 |     +-- RuneInstanceLifecycleV1             (daemon: one instance)
 |     +-- RuneProductStepV1                   (body: one attempt over a product instance, Level 3)
 +-- Identity layer
 |     +-- RuneSha256V1                        (body: message level)
 |           +-- RuneSha256CompressV1          (body: refines hash-initialized -> blocks-folded)
 +-- Scry phase body, Weave phase body, Engrave phase body   (RuneScryPhaseV1, RuneWeavePhaseV1, RuneEngravePhaseV1)
 +-- Bootstrap (OCaml: build authority, then eternal oracle)
 |     +-- RuneOracleParityV1                  (daemon: the standing parity loop)
 |     +-- RuneBootstrapV1                     (body: OCaml authority -> self-hosted, custody shape of byte-chunk-materialize-v2)
 +-- Qualification
       +-- RuneMachineDataV1Tests              (body: the oracles)
       +-- RuneAtomEquivalenceV1               (body: an atom equals its schema, by an oracle that can fail)
       +-- RuneProductDenotationV1             (body: a product step equals its denotation; replay law)
```

Each arrow is a read-only, exit-exact refinement in the sense of profile section 3 once `refine` exists in the surface. Until then the relation is recorded here and in each FSM's rosetta, and the mechanical checks apply the rank and exit rules directly.

## 4. A design finding about evidence phases

The profile's evidence phase (AXIOM, DERIVED, OBSERVABLE, DESIGNED, QUANTUM) must **not** be an FSM lifecycle. Engram's rule is that a phase is **computed** from grounds-in edges and never stamped, so a lifecycle machine that moves a claim from QUANTUM toward AXIOM would contradict it. The phase is a **fold** (a meet) that Weave computes; the only machine involved is the profile FSM's `lowerings-resolved` step, which refuses a QUANTUM result.

## 4b. The catalogue is data, and it is a config Rune

The lowering catalogue is `fsm/rune-lowering-catalogue-v1.config.rune`, a `config` Rune that Scry already validates (a `config` is generic: every clause atom-headed; the consumer parses the rest, exactly as for the public corpus config). **No grammar growth is needed.** The names `lattice` and `fold` in Scry's head list are different mechanisms (a concern taxonomy and the SME composition rule table) and are not reused.

Findings that shaped it:

- **Scry's config atom rules.** Any atom is an identifier of at most 128 bytes; free text must sit under one of the closed string-field heads (`what`, `why`, `how`, `rationale`, ...), up to 8192 bytes; a key named `status` is typed as a decimal. The catalogue is written to those rules.
- **Two claims, not one.** *Membership* (which atoms exist) is a design choice, recorded under `membership`. *Fidelity* (the lowering equals its canonical schema) is grounded only in theorems, receipts and derivations. A choice therefore never taints a fidelity phase, which Engram's meet rule would otherwise force.
- **Phases are computed, never stored.** `evidence_fold.py` is an independent meet over the entry's `grounds-in` edges: a registered theorem is an axiom, a present receipt is observable, a choice is designed, a derivation is the supporting phase capped at derived, an absent receipt or an empty list is a quantum. Admission is **at least OBSERVABLE**, stronger than "not QUANTUM".
- **A phase belongs to one lowering.** The fifteen entries (the SHA-256 and reader slice: `add16c`, `add32`, `add64`, `and`, `eq8`, `lt8`, `not`, `or`, `rotr32`, `shr32`, `xor` and their one-bit generators) each have a VM and an aarch64 lowering, and each lowering names the receipt that will qualify it, so a receipt for the VM built-in never grounds the aarch64 instruction. Every entry also declares an integer cost (a design choice, recorded under membership). **Today exactly seven lowerings are observable**: the VM built-ins of the generators `add16c`, `and1`, `eq8`, `lt8`, `not1`, `or1` and `xor1`, each with a receipt from an oracle that compares the built-in (`frontdoor/atom_builtins.ml`) with the table of its canonical schema on every row (2^33 rows for `add16c`, in about a minute on 24 cores) after two independent expanders, `frontdoor/atom_schema.ml` in OCaml and `test/atom_expander.py` in Python, agree on the table digest, and after every injected fault in the built-in is shown to change that digest. A receipt (`fsm/rune-atom-receipts-v1.config.rune`) binds the digest of the schema entry, of the built-ins and of the oracle, so it goes **stale** and its lowering falls back to quantum the moment any of them changes. `make qualify-atoms` writes the receipts and `make test-atom-receipts` recomputes them and shows each fault in a built-in or an expander is caught. Every other lowering is still a quantum: the compositions (`add32`, `add64`), the pointwise products and the permutations need their own receipts, and no aarch64 lowering exists yet.
- **The fold can fail.** Five injected mistakes (an unregistered receipt counted, a choice ignored, an empty list treated as designed, a derivation ignored, a maximum instead of a meet) are each caught.

`make test-lowering-catalogue` runs it.

## 5. FSMs still to design (in this order)

1. The per-profile and per-target bodies the dispatchers refine into, as they are admitted (for example the machine-data-v1 Weave profile and Engrave target already exist as design FSMs; the machine-kernel-v1 and domain-native-v1 ones already exist in `fsm/`).

## 5b. The goal is unchanged: `rune invoke` and `rune engrave` with a Mach-O target

The end state is the same two commands for machine-data-v1 that machine-kernel-v1 already has: `rune invoke` runs a woven object (in the reference Invoke or the BEAM-like VM) and `rune engrave --target aarch64-apple-darwin-machine-data-v1` produces a signed Mach-O compiled by Rune alone. Today's Implemented cells are the BCM4 literal, machine-kernel-v1 and domain-native-v1 targets (Oracle L08); machine-data-v1 stays Held until a successor admits it. Findings from designing the Engrave FSM:

- **The image is stateless per execution**, as the existing machine-kernel images are: stdin request, stdout reply, exit status as the class. For data machines the request therefore carries the instance (state and the product state bytes of the certificate width) with the answers, and the reply carries the next product state. The earlier text that placed registers inside the image was wrong and is corrected.
- **Equality is the exit.** The final edge settles only if the executable's reply equals Invoke for every instance, answer stream, and chunking, so the VM and the Mach-O image share one law.
- **No host toolchain.** The image program comes from the Rune aarch64 encoder (verified word for word against the system assembler as a test oracle only) and the Mach-O and ad hoc signature are built by Rune, as for domain-native-v1.
- **The catalogue serves both exits.** A lowering exists per target; the same atom has a VM built-in and an aarch64 lowering, qualified by one exhaustive oracle.

## 5c. OCaml is an eternal oracle

The goal is self-hosting with **OCaml as an eternal oracle**, not a retired bootstrap. Two roles, one of them permanent:

- **Build authority** is temporary. `RuneBootstrapV1` ends when executable two equals executable three, and the human authorizes demoting OCaml from build authority; after that nothing in the build or run path calls OCaml or Rust.
- **Differential oracle** is permanent. `RuneOracleParityV1` is a daemon: on every change to the Rune source, the OCaml oracle, the corpus, or a bound, both sides run the whole corpus and must agree byte for byte and refusal for refusal, and every injected fault must still be caught (an oracle that can no longer fail has gone blind and holds the release). A disagreement holds; neither side is trusted automatically (Maybe investigates, the human decides which side is wrong).

This differs from the byte-chunk custody precedent, which ends in permanent retirement and quarantine of the bootstrap code. Here the OCaml code stays buildable, maintained and checked forever, which is why parity is a standing loop and not a one-time gate.

## 6. What this settles and what it does not

Settled by the mechanical checks: the body and daemon rules are implementable and can fail; the three new FSMs are well-formed machines the existing kernel runs today. **Not** settled: that these are the right states (they encode my reading of the design and need your review as the owner), the `refine` and `schema` surface syntax (still unbuilt), and any behavior of machine-data-v1 itself (the profile is Deferred and refuses).
