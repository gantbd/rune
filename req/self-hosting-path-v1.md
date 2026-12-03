# Self-hosting path v1: an implementation-informed assessment

Status: **assessment, not a qualification result.** Written 2026-12-02 from the implementation on branch
`codex/rune-operational-authority-join` (through commit `1a56f166` and the Engrave of `machine-data-v1` objects) and from an independent
review of that branch. Nothing here was re-qualified when it was written; the capabilities named are the ones the qualification records
(`make self-assess`) back. The authority for what is available is Oracle L14 (`rune oracle`), and the README table follows it.

## 1. Where the project stands

Rune is an implemented, bounded language with a working Scry -> Weave -> Invoke / Engrave pipeline, Smith retired, a Rust projection
for machine, domain and domain-test artifacts, native generation for BCM4, `machine-kernel-v1`, `domain-native-v1` and, as of this
record, `machine-data-v1` (atom-free), and an independent oracle for each. It is **not yet self-hosted**: Scry, Weave, Scribe and the
object constructors are OCaml. The self-hosting test compiles and walks Rune's own lifecycle machines, which is dogfooding of the
machinery, not a Rune implementation of a compiler algorithm.

Three milestones, kept distinct:

1. **Algorithmic adequacy**: a bounded algorithm (SHA-256 over a block) written in Rune, engraved, and equal to a known-answer oracle.
2. **Compiler-component hosting**: a Rune-written reader and Scribe, behaviourally equal to the existing tools on a corpus.
3. **Compiler self-hosting**: Rune-written compiler components regenerate successive tool generations with reproducible bytes, the OCaml
   toolchain remaining the permanent differential oracle.

The present evidence supports a credible path to milestone 2. It does not establish milestone 3.

## 2. What a data machine can express now

Finite recognisers and transducers over a symbol stream; fixed-width arithmetic and logic on components, **only through atoms that have
a receipt** (today six single-result generators, on the VM); bounded loops written as generated states (Scry's limit is 4095 generated
forms); table-driven control whose scrutinees tile exactly.

## 3. What prevents expressing Scry or Weave, in order

1. **No indexed storage.** A product is a fixed set of named components. A reader, a symbol table, an IR tree and an object builder need
   slot N of a vector with a runtime index. This is the central gap, and a new language feature: it must stay total and bounded (for
   example an N-way case over a declared N, with a defined behaviour at the bound).
2. **Transport and streaming.** An instance travels as hex in one argument (about 8 KiB); the Engrave image caps a product at 32,768 bits;
   Scry reads a whole file. A compiler in Rune needs a bounded stream-in and stream-out interface, with defined ownership of input and
   output and defined behaviour when a bound is exhausted.
3. **Atoms.** SHA-256 needs `add32`, `rotr32`, `shr32` and `xor`; none has a receipt. Engrave refuses any object with an atom until an
   aarch64 lowering with a valid receipt exists. An atom with two results (`add16c`) cannot be written by a one-component edge until a
   result projection or a composition atom exists.
4. **Compute-state cycle semantics (undecided).** Whether a compute subgraph between two symbols may contain a cycle. Finite state does
   not by itself bound a loop; the language or the execution profile must enforce a termination bound. **Decide this before SHA-256.**
5. **The wire.** How the finite-input tags 06 and 08 relate to the machine-kernel question kinds (kind 6, the input symbol, is used by
   `machine-data-v1` replies today).
6. **Expansion and Weave bounds.** The 4095-form generator limit and Weave's own small bounds (262,144 and 4095) will need the same
   derivation from a corpus that Scry's limits received (`rune-scry-limits-v3`).

## 4. Dependencies and order

- Decide compute-state cycle semantics (3.4) **before** implementing SHA-256.
- Design indexed storage and streaming (3.1 and 3.2) **together**, even if they are implemented separately: their bounds, exhaustion
  behaviour and input and output ownership decide whether a reader can process realistic sources.
- Then: native receipts for the SHA-256 atoms (3.3); SHA-256 as the first closed loop; the reader; Scribe as the first compiler component
  (parsing and canonical emission, before validation and proof obligations); then Scry.
- Milestone 3 begins only when a component that compiles (the Engrave container builder is the smallest candidate) is itself Rune.

## 5. Measure

Progress is the number of closed executable loops, not the number of specifications: a component whose algorithm lives entirely in Rune,
produces its successor through the real toolchain, and reproduces identical output on the next generation, with behavioural tests that
are independent of the component. Every FSM-first design in this repository is a means to that, and none counts as one.

## 6. Update 2026-12-03

Sections 3.1, 3.2 and 3.4 are now decided as designs in `req/compute-storage-streaming-v1.md` (three FSMs, one profile revision
`machine-data-v2`). One consequence corrects section 4: **SHA-256 does not need indexed storage** (unrolled, statically named words), so
the order is run bound, atoms, SHA-256, then arrays and streaming, then the reader. Nothing here is implemented.
