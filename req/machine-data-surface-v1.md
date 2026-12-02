# Machine Data Surface v1 (schema and refinement syntax)

Status: **revision 1.4 (variables are read as `(val x)`; Level 2a refinement is a nested machine with `(exits ...)`). Levels 0, 1 and 2a (section 9) are implemented in Scry and qualified** (`make test-expand`, `make test-refine`, `src/ocaml/rune_expand.ml`); Levels 2b and 3 remain design-only. The owner approved the review recommendations (2026-12-01): build Level 0 and then Level 1 before any profile work; `add` and `sub` with literals; `name` and `text` as the only string operations; atoms and wide products as designed here; keep the bound at 4095; the six-slot cell is a hypothesis until its first two falsifiers run; the VM starts at Path A. **Level 3 (atoms, products, joint edges) is a new profile with its own step law and an equivalence obligation (section 6); it is not built.** The Oracle stays at v7 (machine-data-v1 is Deferred there). Nothing here widens an Implemented profile.

## 1. What the surface must do

The profile says a value is the state of a node and a view is a read-only refinement. Authors cannot write 256 states or 65,536 edges by hand, and the Lisp lesson is that the answer is the same one constructor, not a second language. So the surface adds only:

1. a **finite generator** (so a node family is one definition),
2. a **Reader arrow** (one definition, many contexts),
3. a **refinement declaration** (the owner's facade), with a rank,
4. a **catalogue atom** reference (an irreducible primitive, so no table above the bound is ever expanded).

Everything is an s-expression. Everything either expands (Scry-phase, before any other phase sees it) into ordinary nodes the existing phases already handle, or is a profile construct the machine-data-v1 Weave must enforce or refuse (L15).

## 2. Findings from the code that shape the design

- **The expansion target already exists.** `fsm/rune-finite-input-advanced-test.machine.rune` is a hand-expanded chain `q0 ... q11` with `(on-symbol evidence-symbol LITERAL)` and `(on-end)` edges plus `(input-symbol)`, `(input-stream (vector N SYM))`, `(input-cost ...)`. A `for` over `(range 0 10)` is precisely what generates it. No new IR is needed for Level 0.
- **Exclusive guards come from the input alphabet.** Distinct `on-symbol` literals on one state are exclusive by construction (one symbol per step). A cell write must therefore be guarded by the symbol read, not by independent declared conditions: independent literals (`write-0`, `write-1`) are not provably exclusive, so Scry would derive a `choose` rung, an ascent point that the data rail refuses. This resolves the open `Read(symbol)` question: the symbol is the exclusivity source.
- **The v2 table still says input and emits belong to finite-input profiles** (`req/actor-execution-profile-v2.md`). machine-data-v1 therefore *admits* `input-symbol`, `input-stream`, `on-symbol`, `on-end`, `emit` in the machine-data-v1 profile; the machine-kernel-v1 profile keeps refusing them.

## 3. Options for the expansion mechanism

| Option | Precedents | Pros | Cons |
| --- | --- | --- | --- |
| **A. `for` generator** over a closed range, spliced into the machine body | Verilog `generate` with `genvar`; Lustre V6 `map`/`fill`/`red`; Dhall's structural folds | smallest; every use is statically finite; total; matches the existing q-chain | no reuse across machines on its own |
| **B. `schema` with parameters + `use`** (Reader arrow) | Pies ADR-0186 Reader fold ("one definition, many contexts"); Dhall functions (total) | reuse; matches the owner's Reader reading; well-founded if a schema may only `use` earlier schemas | needs a parameter-substitution rule |
| **C. External generator emitting `.rune`** | build-system codegen | no language growth | generator is outside the rail; breaks self-description |
| **D. Quasiquote macros with `eval`** | Lisp, C++ templates | maximal | needs recursion and eval, Turing complete: **refused** |

**Recommendation: A, then B built on A.** They are one mechanism (a schema is a named `for` body with parameters), staged so each level is independently useful and testable.

## 4. The forms

```text
(range LO HI)                    closed inclusive non-empty integer interval; LO and HI are literals
(set A B ...)                    closed enumerated set of plain atoms or literals; (set) is the empty set, the unit of splicing
(for ((X ITER) ...) FORM ...)    splice FORMs once per element; several bindings walk in LOCKSTEP and must have EQUAL size, else
                                 refused (nest `for` for a product); depth <= 3; every FORM (through nested generators and uses)
                                 has ONE head, so a generator splices one kind; ITER is a range, a set, or (val P) naming one
(val X)                          the value of a loop variable or schema parameter: the ONLY way a variable is read
(add X K) (sub X K)              index arithmetic: X is a (val x) or an integer, K a literal; the result must lie in 0..4095
(name PART ...)                  build an identifier from plain atoms and integers: (name q (val i)) -> q7
(text PART ...)                  build a string from strings and integers (rosetta and precondition text)
(schema NAME KIND (P ...) FORM ...)  a first-order Reader arrow over a finite context; each P is a plain atom naming a parameter; KIND is the one head every generated form has
(use NAME ARG ...)               instantiate; ARG is an atom, a (name ...) or (text ...) builder, a (val x), a range or a set (never a schema or a list); a schema may `use` only schemas defined EARLIER in the file
(atom KIND ARG ...)              a reference to a closed catalogue primitive (add, rotr, xor, ...); never expanded
(machine NAME ... (exits (EXIT-STATE COARSE-DESTINATION) ...) ...)   a nested machine declares that it refines the state it stands for (section 7; Level 2a, implemented)
```

Rules that keep it non-Turing and its halting calculable:

- **Total and static.** Every expression is over closed finite sets with literal offsets. An index leaving its range, an open range, a name collision, a duplicate edge, or a bound exceeded is a **Scry refusal at expansion**, with the first refusal as its typed record.
- **No recursion.** `use` is ordered, so the schema graph is a DAG (T5). A schema cannot use itself or a later schema. Nesting of `for` and `use` is bounded (proposed 3 and 4).
- **No `eval`, no mutation, no I/O.** Expansion is a pure function from source bytes to IR bytes.
- **Expansion bound.** Two counters, each checked **before** the iteration or instantiation that would exceed it: at most 4095 generated forms (every form a generator or schema body splices) and 16384 loop iterations (so a loop that generates nothing still cannot run away). Both are chosen constants, to be raised only when the compiler needs it (profile section 5). Work is therefore bounded by the constants, and an expansion that would exceed either is a typed refusal at the offending `for` or `use`. This replaces the first draft's statically summed weight, which counted only states and edges and left loops over other forms unbounded.
- **Schemas.** A schema body sees only its parameters (a Reader over a finite context) and is expanded at each `use`. Definitions are in document order and a body may name only schemas defined before it, checked at the definition, so the schema graph is a DAG and a schema cannot call itself. A schema declares its KIND and its body must generate exactly that kind (through `for` and nested `use`), so a use sorts like the forms it generates; a cell with states and edges is two schemas. `schema` is refused inside a generator or another schema, and instantiation nests at most 4 deep. `schema` and `use` are forms of a **machine** source only: the repository already uses `(schema (what ...))` as a data clause in `fsm/rune-lowering-catalogue-v1.config.rune`, and in any non-machine source the two words stay ordinary data (`make test-expand` pins this on that file).
- **Scribe.** A `schema` sorts immediately after the rosetta, ahead of every use; a `use` takes the rank of its schema's KIND; a `for` takes the rank of what it generates. Stable sorting keeps the order inside a kind.
- **Hygiene, by structure.** A loop variable or schema parameter is an entry of an expansion-time Reader environment and is read only through `(val x)`. A bare atom is always a literal, so a variable can never collide with a state, event, signal or string, and there is no second namespace in the atom space and no sigil. A variable cannot shadow an enclosing variable and a name cannot be bound twice in one binding list; an unbound `(val x)` is refused. **Alpha invariance** is a tested law: renaming every binder and parameter consistently, even to words the source uses as literals, leaves Scry's IR byte-identical. A generated name is checked against every other name by Scry's own duplicate and reachability checks after expansion.
- **Bound arithmetic.** `add` and `sub` take a literal and must land in 0..4095; whether the result names a real state is decided by Scry's existing checks (an edge to an undeclared state is refused), so no separate range declaration exists to drift.
- **First order only.** A schema parameter is a literal, an atom, a range or a set. A schema is never a parameter (that would be a function space, which the profile refuses).
- **Expansion is a fold.** The expander is a catamorphism over the finite source syntax (the free construction); it never unfolds. A `for` is a monoid action: splicing is concatenation, associative, with `(set)` as the empty splice.

## 5. Worked example (Level 0), as implemented

```text
(machine expand-chain
  (rosetta ...)
  (initial q0)
  (for ((i (range 0 5)))
    (state (name q (val i)) (rosetta (intent (text "represent step " (val i))) ...)))
  (for ((i (range 0 4)))
    (edge (from (name q (val i))) (to (name q (add (val i) 1)))
      (rosetta (intent (text "advance " (val i) " to " (add (val i) 1))) ...)
      (precondition (text "step " (val i) " is complete"))))
  (for ((i (range 0 1)))
    (for ((k (set left right)))
      (state (name cell (val i) (val k)) (rosetta ...))))
  (for ((i (range 0 3)) (k (set a b c d)))          ; lockstep: four states
    (state (name pair (val i) (val k)) (rosetta ...))))
```

This is the test fixture (`src/ocaml/test/expand_fixtures.py`). The oracle is an **independent expander** (`expand_oracle.py`, written from this specification and not from the OCaml): Scry's IR for the source written with `for` must be **byte-identical** to Scry's IR for the oracle's expansion of the same source, at five sizes, and every refusal case must be refused with its stated message, and each injected fault in the expander must be caught. Because Scry embeds the expanded source as `rune-source`, the IR equals the IR of the flat machine exactly, and every later phase (Weave, Invoke, Engrave, the Rust lens) sees only ordinary source: Level 0 changes only Scry.

The earlier draft proposed regenerating `fsm/rune-finite-input-advanced-test.machine.rune` as a `for`. That file is irregular (rejecting edges interleaved with the chain, numbered edge prose) and a finite-input source needs the Stage0 authorization, so it is not a regular generator target. The fixture above replaces it; no repository FSM is rewritten by Level 0.

## 6. Cells, functions, products

**Level 3 is a new profile, not a refinement of machine-kernel-v1.** An atom executed natively and a joint edge over a product instance are a second step law over the product, not a table lookup. L10 admits it only as an implementation of the one specification: its steps must equal the expanded denotation at every width where the table is enumerable (exhaustive per atom at `add8` and `add16`), the compositional argument must cover wider products, and the replay law must hold. Profile revision 5 states this; the machine-kernel-v1 object, step law and Oracle entry are untouched.

- **A cell is a schema, not a keyword.** `u2` is two schemas, because a schema generates one kind: `(schema u2-states state () (for ((v (range 0 3))) (state (name v (val v)) ...)))` and `(schema u2-edges edge () (for ((a (range 0 3))) (for ((b (range 0 3))) (edge (from (name v (val a))) (to (name v (val b))) (on-symbol write (val b)) ...))))` (two nested generators make the product; several bindings in one `for` walk in lockstep). A cell is a node of 4 states whose write edges are guarded by distinct symbols, therefore exclusive and derivable as compelled.
- **A function above the bound is an atom.** `add8` has 65,536 input states and would exceed the bound. It is `(atom add 8)`: an irreducible **Atom** in the sense of Pies ADR-0186 (a `mu` terminal that halts and grounds well-foundedness). Its canonical meaning is the schema in the catalogue Rune; the oracle expands that schema *offline* and compares it exhaustively with the image's instruction. Weave never expands it.
- **A wide product is never enumerated.** A 64 byte block is 2^512 states. Its **canonical form is the pair (component nodes, product constructor)**, and the expanded table is its denotation only. A product edge is a **tuple of component edges** (a synchronous move): `(joint (edge-of a E1) (edge-of b E2))`, the product in the category of transition systems (Winskel; Arnold and Nivat). This corrects profile revision 4, which spoke as if the canonical form were always the expanded table; it is for enumerable parts only. The width bound is separate from the expansion bound.

## 6a. Level 3 is designed as FSMs first (2026-12-02)

Level 3 (atoms, products, joint edges) is a new profile with its own step law, so before any grammar, IR or code exists the law and its two obligations are three design FSMs, each a body confirmed by Scry, woven, engraved to a Mach-O image and walked end to end by `make test-machine-data-fsms`:

| FSM | What it fixes | Laws it carries |
| --- | --- | --- |
| `RuneProductStepV1` | one attempt over a product instance: bind, select the one compelled joint edge by exact meet, step each component as a synchronous tuple, apply each atom by its catalogue builtin, join the declared effects, build the next instance, check the certificate, settle | monoid: the encoding of a product is the concatenation of component encodings (a homomorphism of bit strings) and the step is the pairing of per-component functions; Holofractal: the instance is (object digest, state, product bytes), the object is never mutated; non-Turing: every atom is total, the certificate bounds the attempt for every answer sequence |
| `RuneAtomEquivalenceV1` | the oracle that grounds an atom: expand the schema offline, compare every lowering on every row, check composition by the free-composition theorem and coordinate maps by their index maps, inject faults, record the receipt | free: a composition atom is determined by its generators; the oracle must be able to fail; the fidelity phase is computed from receipts, never stamped |
| `RuneProductDenotationV1` | the L10 equivalence obligation: the product step equals the `machine-kernel-v1` step of the expanded denotation on every instance and stream wherever enumerable, the chunked replay law holds in every chunking, and equality at every width follows from the components | coalgebra: the denotation is the unfolding of the same step functor, so equal steps give bisimilar behavior; free: the joint step is the pairing of one function per component, and a map into a product of sets is determined by its components (components may read one another, so the composition is synchronous and not a categorical product of independent machines, which is why equality is also confirmed on the expanded table) |

**Decided in the walk-through (2026-12-02), step 1: the instance.** The canonical instance is `(object digest, state, tuple of component states)`; its one canonical encoding is a **bit-packed** string: each component is its state index in `ceil(log2 states)` bits, most significant bit first, first component first, zero-padded to a byte boundary. Concatenation of bit strings is a monoid, so the encoding of a product of products is the concatenation of encodings (a homomorphism, with the empty product as unit); a projection is a bit slice; a rotate or shift is a fixed bit-index map. Out-of-range indices and set padding bits are refused with no repair. The reason for packing from the start is that wide words are products of `u1` nodes, so a `u32` is 32 bits, not 32 bytes. The certificate names the product width in **bits**.

**Decided, step 2: selecting the joint edge.** The joint edges of a control state are a **case over one declared scrutinee**: they partition the states of one component (as sets or intervals) or the input symbol, so exactly one is compelled for every instance and the step is total. Exclusive and exhaustive by construction, and Weave checks the partition in time linear in the number of branches without enumerating the product. A case is the unique elimination out of a sum (the universal property of the coproduct), so product holds the data and sum drives the branch; a nested decision is another control state, not a richer guard.

**Decided, step 3: updating the product.** A joint edge is **synchronous**: every atom is evaluated on the pre-step tuple (and the input symbol) first and nothing is written; then every component takes exactly one value (a literal, its own old value, a copy of another component's old value, or one atom's result), none missing and none twice. The pre-step tuple is a read-only Reader environment, a component is written only by its own entry, and the order of the entries is immaterial. In `RuneProductStepV1` `atoms-applied` therefore precedes `components-stepped`.

**Decided, step 5: the certificate's cost.** Each catalogue atom declares an integer **cost** (a design choice, recorded as a DESIGNED ground separate from the atom's fidelity, and not yet populated in `fsm/rune-lowering-catalogue-v1.config.rune`). The cost of an attempt is the sum, over the atoms of the selected joint edge, of those costs plus one per component written; the sealed bound is the maximum of that sum over every joint edge of the object, together with the question bound. Sequence adds and choice takes the maximum, the same law as the refinement bound, and the bound is computed from the object before execution. The certificate therefore carries: the product width in bits, the component layout (offset, width, state count), the scrutinee of each control state, the atom list with widths and costs, the cost bound and the question bound.

**Decided, step 9: the reply.** A product attempt returns the `machine-kernel-v1` reply (kind byte and indices) with, after an advance, the next product appended in the canonical packed encoding at exactly the certificate width with zero padding. One reply shape at every scale: a kernel machine is the product with no extra bits, and the reply of an enumerable product equals the reply of its denotation byte for byte. A reply of the wrong length or with a set padding bit is a transcript fault.

**Decided, atoms step 2: the offline budget.** A generator atom is compared exhaustively against its expanded schema, never sampled, and the table may have at most **2^33 rows** in this catalogue version (`add16c`, two u16 and a carry, is the largest generator). A larger atom must be a composition of generators within the budget; raising the budget is a new catalogue version and never an in-place change. Exhaustiveness is therefore a closed claim, and everything above the generators rests on the free-composition and natural-over-product theorems plus the generators' receipts.

**Decided, atoms step 1: naming.** A joint edge names an atom **only through an entry of the closed, versioned catalogue** that carries an admitted fidelity phase and a declared cost; an unlisted name refuses `UnknownAtom`, and an atom is never defined in a source. **Decided, atoms step 2: the expanders.** The canonical schema of an atom is expanded by two independent expanders written in **different languages**, which share no code with Weave or the lowerings, and their table digests must be equal; the receipt names the languages. Which languages is **deliberately left open**: OCaml and Ada/SPARK are candidates (SPARK can prove the absence of runtime errors, which suits a total, bounded oracle; GNAT is not installed in this environment, and a test-oracle toolchain does not touch the standalone build and run path).

The two earlier design FSMs `RuneScryExpansionV1` and `RuneRefinementCheckV1` have been revised to match the implemented Levels 0 to 2a (lockstep bindings and `(val x)` instead of `zip` and sigils; a nested machine with `(exits ...)` instead of a `(refine ...)` form; the generated-form and iteration counters; the one-kind rule; the machine-only words). In the refinement FSM the states up to `read-only-proved` are the decided claim that Scry implements (Level 2a); `quotient-bound` and `refinement-sealed` are Level 2b and Deferred to the machine-data-v1 Weave.

**Decided, surface step 1: component types.** `(component NAME TYPE)` declares one node of the product, with TYPE either `(u N)` (one node of 2^N states, N from 0 to 64, `bool` being `(u 1)`, and `(u 0)` the one-state **terminal object**: zero bits, it carries no information and completes the finite limits) or `(enum A B ...)` (one node of K states, K at least 1, so `(enum a)` is also terminal and an empty `(enum)` is refused because a product containing it would have no instance). A word is a node, as at every other scale; rotates, shifts, xor and add are catalogue atoms on it and the oracle, not the source, derives them from `u1` products. Generators (`for`, `schema`) produce `component` forms like any other kind.

**Decided, surface step 2: reading and writing.** An edge writes with `(next COMPONENT EXPR)`, where EXPR is a literal, `(old COMPONENT)`, `(symbol)` (the input symbol read) or `(atom NAME OPERAND ...)` whose operands are only those three (depth one: a nesting is a composition atom of the catalogue). `(old c)` is the one read form and always names the pre-step value, so the synchronous model is visible in the syntax and no expression can see a half-updated tuple; it is distinct from the expansion-time `(val x)`. A component with no `(next ...)` keeps its value (a keep is the identity, and the object stores only the changes; see the object layout below). The scrutinee of a control state is `(on-symbol SYMBOL VALUE)` (existing) or `(on-value COMPONENT SET)` with SET a set or an interval; the edges of one state must partition one scrutinee.

```text
(machine sha-round
  (input-symbol block-word (u 32))
  (component a (u 32)) (component b (u 32)) (component t (u 32)) (component phase (enum load mix done))
  (initial s0) (state s0 ...) (state s1 ...)
  (edge (from s0) (to s1) (on-symbol block-word any)
        (next t (atom add32 (old a) (symbol)))
        (next a (atom rotr32 (old b) 7))
        (next phase mix) (rosetta ...))
  (edge (from s1) (to s0) (on-value phase (set mix))
        (next b (old t)) (rosetta ...)))
```

**Object layout (decided 2026-12-02).** A `machine-data-v1` object is the existing `RUNEFAB1` container unchanged in shape (magic, version, `rune`, profile id and version, profile digest, payload kind `machine-data-table`, machine name, source digest, payload length, payload digest, payload) with its own profile id and digest, so one container serves every profile; the sealed plan digest at the end of the payload is derived and any inspector recomputes it and refuses a mismatch. The payload is flat, indexable tables, never a tree or an expression:

1. **Components**, in declared order: `(name, kind, parameter)` with kind `u` and N bits (N from 0 to 64) or `enum` and K names (the value names follow as identifiers, the index being the value). The state count, bit width `ceil(log2 states)` and bit offset (a prefix sum) are **derived on load** and never stored, because `2^64` does not fit a u64 and one source of truth per fact avoids disagreement; the certificate states the total product width, which must equal the sum.
2. **Control states**, each with its scrutinee: a component index or the input symbol.
3. **Edges** in a fixed order, each with from, to, the **canonical interval list** that compels it (closed intervals over the scrutinee's value range, sorted, disjoint and merged; the edges of one state tile the whole range; checked by one sorted sweep, linear in the intervals, never enumerating 2^N), the **sparse entry list** (only non-keep entries, sorted by component index, an explicit keep refused so omission is the one encoding of keep), and the declared effect set (sorted, unique).
4. **Entries**: component index, then a value kind (literal, copy of `(old c)`, the symbol, or an atom result) and its operands, each operand a literal, `(old c)` or the symbol.
5. **Atoms**: one row per distinct catalogue entry used: name, version, **entry digest**, operand and result widths, declared cost. A different catalogue entry digest refuses `AtomMismatch`; the computed fidelity phase is **never stored**, every runner recomputes it from the receipts of that exact entry and the certificate lists the recomputed phases.
6. **Certificate**: product width in bits, the scrutinee of each control state, the atom list with widths and costs, the cost bound and the question bound.

Every value (a literal, an interval bound, an enum index) is encoded as `ceil(N/8)` bytes big-endian for its slot's type, with high bits zero and stray bits refused: the same rule as the packed instance, so one canonical encoding applies at every scale and there is no variable-length integer. A count above the profile's bounds, an identifier that is not legal, an unsorted, overlapping or adjacent interval, an explicit keep, or a reserved byte set is a malformed object and refuses; nothing is repaired. Nothing in the object is a function value or an expression tree, so it stays a finite, flat cell array (the six-slot cell of 6b).

**Review complete (2026-12-02).** The three FSMs, the surface and the object layout have been walked through decision by decision against the Holofractal, monoid, free and cofree, algebra and coalgebra, and non-Turing laws and recorded above. **Not yet implemented, by design:** no grammar, IR, object, Weave profile or image exists for any of this. Proposed implementation order, each step earning the next under the growth rule: (1) populate the catalogue costs and the first generator receipts, which needs the two offline expanders in different languages (the language choice and any toolchain install are decided at that step); (2) Scry grammar for `component`, `on-value`, `next`, `old` and `atom`, with an independent oracle; (3) the `machine-data-v1` Weave profile and object, qualified against the expanded `machine-kernel-v1` denotation (`RuneProductDenotationV1`); (4) Invoke and the VM, with the replay and scheduler-independence laws; (5) the Engrave target. Level 3 stays a successor profile; `machine-kernel-v1` is untouched.

**Implemented, step 1 (2026-12-02): the first native lowering, `add16c` on aarch64.** The bridge to the native instruction sets is the catalogue itself: an atom is a finite function with a canonical schema, and each lowering of it (the VM built-in, an aarch64 instruction sequence) is compared with that schema on every row. The new body `RuneAtomNativeLoweringV1` emits and evaluates one native lowering and decides nothing; `RuneAtomEquivalenceV1` still grants the receipt. For `add16c` the lowering is five straight-line words of the existing closed encoder (`movz x5 #0xFFFF; add x3 x0 x1; add x3 x3 x2; lsr w4 w3 #16; and x3 x3 x5`; contract: inputs x0 x1 x2, results x3 x4, scratch x5), each word equal to the system assembler. A decoder proves the sequence has no branch, call, load, store or stack effect, reads only inputs or earlier writes, writes only its contract, and is at most 16 words, so the atom stays total. The evaluation image is a Mach-O built by the same container as every other native cell; it holds the words verbatim and a row loop that chooses nothing from a value, writes the 3-byte rows of each chunk, and the oracle digests those bytes with the same function as the schema digest. Running it on all 2^33 rows gives the schema digest (about 3 s on 24 cores), and four injected faults (carry from bit 15, no carry in, mask 0xFFFE, a skewed operand index in the harness) each change it. The receipt `exhaustive-add16c-aarch64` grounds that lowering only and goes stale when the sequence, the encoder, the container, the schema entry or the oracle changes. The other fourteen atoms and every other target stay quantum; reuse is deliberate: no encoder, container, digest or fold was written for this.

**Implemented, step 2 (2026-12-02): the Scry grammar of the data forms.** Designed first as `RuneScryDataFormsV1`. Scry reads `(component NAME TYPE)` on the root machine (TYPE `(u N)` with N from 0 to 64, or `(enum A B ...)` of one or more distinct non-integer names, so a literal and an enum value never read alike), and on an edge `(next COMPONENT EXPR)` and `(on-value COMPONENT SET)`. EXPR is a literal inside the component's range, `(old C)` of a component of identical type, or `(atom NAME OPERAND ...)` over integer literals and `(old C)` at depth one; a component is written at most once per edge and an explicit keep `(next c (old c))` is refused, because omission is the one encoding of keep. SET is `(set V ...)` or, for a `u N`, `(range LO HI)`; every edge of a state that has a scrutinee names the same component, and a state is scrutinised on all its edges or none. Scry checks each form **locally** and **with no catalogue and no table**: whether an atom exists, its widths and its fidelity, and whether the edges of a state tile the range of the scrutinee are decided by Weave (the partition in time linear in the intervals). The ranges are decided on decimal strings in Scry and on Python integers in the oracle, so the 2^64 bound is checked by two routes. The forms are carried in the typed IR (`(components ...)` after the input block, `(data (on-value ...) (next ...)...)` in a transition, writes sorted by component) only when present, so the IR of every other source is unchanged; Scribe places components with the declarations. **Deliberately not in this step:** components on a nested machine (a refinement body stays states and plain edges), and any profile that admits the forms: the kernel Weave and the Rust projection refuse a machine that carries them, by their closed head lists, and weave the same machine without them. `make test-data-forms` checks 1600 generated machines against the independent oracle (28 laws, all named alike), named cases, Scribe, the closed refusals, and 15 mutants of Scry.

**Decided and implemented, step 2b (2026-12-02): the input symbol, option A+.** A data machine reads its input through the **existing finite-input declarations** `(input-symbol TYPE (bytes W))`, `(input-stream (vector N TYPE))` and `(input-cost ...)`: one input mechanism at every scale (Holofractal), and a stream is the free monoid on symbols, so the chunked replay law is its concatenation law. Three additions only. (1) The wildcard label `(on-symbol TYPE any)`, which matches every symbol and sits **alone among the symbol edges of its state** (a literal beside it would overlap). (2) `(symbol)`, read in a `(next C ...)` or as an atom operand **only on an edge that carries a symbol label**, as one **big-endian** value of at most **8 bytes** (W above 8 is refused for a data machine, because a component is at most `u 64`); written directly it needs a component of exactly `(u 8W)`. (3) **Reading states and compute states.** The finite-input profile P0 requires every edge to carry a label, so a step per symbol and no internal step; a data machine needs internal steps (a round of a hash consumes no input). In a machine **with components** a state therefore either reads (every edge labelled) or computes (none is, and it is scrutinised by `on-value` or has one edge); a state is never both and is never scrutinised by the symbol and a component at once. P0 itself is untouched: a machine without components is validated exactly as before, and a machine with components leaves the P0 path (it is a `machine-data-v1` source, not a P0 recognizer), so the strict P0 IR codec is neither extended nor weakened. A symbol is a plain value, so a branch on its range goes through a copy into a component and a later `on-value` (a nested decision is another control state). **Not decided here, left to the Weave profile:** whether the compute subgraph between two symbols must be acyclic (a per-symbol step bound) and how the finite-input wire (tags 06 and 08) is admitted beside the machine-kernel question kinds. `make test-data-forms` now also checks 37 laws over generated machines with input (every new law is produced by the generator and named alike by the oracle) and 22 mutants of Scry.

**Implemented, Scry limits v3 (2026-12-02).** Designed first as `RuneScryLimitsV3`; see the bound fixed point in `req/machine-data-profile-v1.md`. The limits of Scry are one named table in `scry.ml` (source 8 MiB, IR 16 MiB, string 512 KiB, atom transport string plus 2, nodes 2^22, lists and atoms 2^21, depth 32, with Identifier 128 and HexPayload 8194 unchanged because they are classes of their own), the front door carries Scry's own input and output under the same caps (`composition_core.ml`), and `make test-scry-limits` accepts each limit exactly, refuses it plus one, accepts a real machine padded to exactly 8 MiB (5 s, 260 MB), refuses an expansion past the IR cap and catches 19 mutants of the constants. The nodes bound is implied by the lists and atoms bounds (2^21 plus 2^21 is 2^22), as it was in v1, so it is not separately testable.

**Implemented, step 3a (2026-12-02): the machine-data-v1 Weave, object, inspector and reference step law.** The profile FSM `RuneWeaveMachineDataV1` was revised to the decided design first (request, IR admitted, product bound, scrutinees tiled, atoms resolved, certificate sealed, object published; Scry owns generators and the refinement claim, so schema instantiation and refinement checks left it). `rune weave --profile machine-data-v1 --entry E IR -o OBJ` (`frontdoor/machine_data.ml`) admits canonical Scry IR into a table of components, control states and edges, derives the product layout (state counts, bit widths and offsets by prefix sum, never stored, total at most 2^20 bits), derives the scrutinee of each state from its edges and decides by **one sorted sweep** that the edges tile its whole range exactly (each edge a canonical interval list, adjacent values merged), and publishes the RUNEFAB1 container with its own profile id and payload kind `machine-data-table`, holding flat tables and a certificate (width in bits, cost bound, question bound, stream bound) with a sealed plan digest that the inspector recomputes. The reference step law is `Machine_data.step`: select the compelled edge, read every write from the **pre-step** tuple, give each component exactly one value; the instance is packed bit by bit and unpacking refuses a wrong length, an index at its state count and a set padding bit. The Weave's own limits are derived, not borrowed from the kernel: IR and object 16 MiB, u16 indexes, a product of at most 2^20 bits. **Deliberately not in this slice:** atoms (an atom refuses `UnknownAtom`, reason: catalogue resolution against entry digests and the fold of fidelity phases is the next slice), effects, gates, emitted signals and preconditions (refused as not carried), Invoke and Engrave. **Findings recorded:** a reading state must tile the symbol range (so it needs `(on-symbol T any)`; a literal-only reading state is refused as untiled), a state with several unscrutinised edges is refused (no choose rung on the data rail), and a data machine's `rungs` and `postconditions` are non-semantic prose bound through the source digest. `make test-machine-data-weave` compares the Weave with an independent Python plan and denotation (435 generated machines, 14,791 sampled steps equal, 152 faulty machines refused), checks every flipped payload byte and a forged seal are refused by the inspector, and catches 14 mutants of the module.

## 6b. The canonical node cell (the Lisp symbol rhyme)

A Lisp heap is an array of fixed-width cells; a cons cell has two fields and a traditional symbol has five (name, package, value, function, property list; recalled from memory, implementations vary). The owner observed that the symbol cell rhymes with the FSM and its rosetta. It does, and it fixes the shape of the canonical node, so the direct access table is literally a cell array and moving up, down, or across a refinement is one indexed read.

| # | Lisp symbol cell | Rune node field | Where it lives today |
| --- | --- | --- | --- |
| 1 | name | **identity** (name and digest) | state and event names in the table; digests bind lineage |
| 2 | package | **scope** (parent index; the folded ancestor context) | not yet; needed for `refine` (Reader context, Pies ADR-0186 section 6) |
| 3 | value cell | **state**: the node's state | the **initial state** is in the object (`(initial q0)`); an *instance* is (object digest, current state) and each step returns the next instance (pure update, never mutation) |
| 4 | function cell | **body**: edges, a refinement, or an atom | the edge table; `refine` and `atom` extend it |
| 5 | property list | **rosetta** (closed, required, journalistic) | every state, edge, gate carries one; open in Lisp, closed here (L15) |
| 6 | *(none in Lisp)* | **effects**: the declared capability set (join) | carried by the edge that bears it (`bears`), never performed |

What the rhyme says:

- **Lisp-2 is already our design.** The object holds code (function cells) and the initial state; a run takes an instance and returns the next one, so the value is updated functionally and the object never changes (Lisp's `setq` mutates the value cell, ours returns a new cell). An instance is content addressed as (object digest, state), which is a durable checkpoint (Oracle L07, L12). A facade reads a value and never writes a body. No write-through is the same discipline as keeping the value and function cells apart.
- **Rosetta is the plist, with the one change that matters to the Boolean rail:** a closed, required property set, so nothing is open-ended and no field is ignored. Lisp's plist is an open association list; ours is a fixed record.
- **Effects are the sixth cell Lisp does not have.** Lisp allows side effects anywhere. The node carries the declared effect set so that capability is a join and safety a meet (Engram AX-1), and Rune never performs it.
- **Interning is hash-consing is content addressing.** A symbol is interned so that `eq` is identity; our digest is the same idea, and it also forbids cycles.
- **Defined at the woven object, not at Engrave.** The cell is a property of the neutral `.rune.obj`, which a VM loads and decodes into cell arrays by index (the object is a content-addressed container, with a header naming profile, payload kind, source, and payload digest). Fixed-width native records are an **Engrave** lowering concern (Mach-O or ELF layouts, 16 byte edge records) and are deferred until Engrave; they do not constrain the object or the cell.

Design points this exposes (decisions are in section 10):

- **Effects on the node or on the edge.** Pies puts effects on the node. The kernel carries them on the edge (`bears`), which is implemented and keeps the per-step certificate simple. Recommendation: keep edge-scoped effects, and treat an edge as a cell of the same shape (identity, scope, no value, body = from, to, gate, rosetta, effects).
- **State is in the cell, as the initial value.** The slot holds the initial state in the object; the current state travels in the instance (request and reply). For a product, the registers are part of the **instance value**: an engraved image is stateless per execution (request in, reply out), so the request carries the state and the product state bytes (the width the certificate names) and the reply carries the next product state. The image's own memory is only a static zero-filled working region sized by the certificate. Nothing is written into the object or kept between executions.
- **Header tag.** A Lisp symbol also has a type tag in its header. The cell has six slots plus a tag (kind or polarity: state, edge, gate; and tier). The claim is six slots plus a tag.
- **Scope is new.** Today a machine is flat. `refine` introduces a parent index, so the object table gains one field per cell and the certificate gains a depth bound.

## 6c. Precedent and falsifiers for the cell

Precedent (recalled, not re-verified): the Lisp symbol (five cells plus a header); a BEAM process (id, code, state, mailbox, links, dictionary) and the BEAM file (a chunked container loaded and decoded into shared immutable tables); the Moore machine (a state plus a transition-and-output structure); Pies ADR-0186 (rosetta, effects, body, plus the folded Reader context). Object-format symbol records (the ELF and Mach-O symbol tables) are an **Engrave-time** precedent only, and are not used to justify the cell.

The six-slot cell is a hypothesis. It is falsified by any of:

1. **Coverage.** Map every IR head in the corpus (every Scry-accepted machine in `fsm/`; 136 files today) to exactly one slot of exactly one cell kind; any leftover field forces a seventh slot or shows that `body` is itself a record.
2. **Round trip.** Rebuild the current `RUNEFAB1` object bytes and plan digest from cells, byte for byte; any information outside a slot breaks it.
3. **Uniform indexed cells.** A state, an edge, a gate, an atom, and a refinement each decode to one cell shape addressed by index, with variable parts only through indices. (Fixed byte width is an Engrave concern.)
4. **Same shape at every scale.** A refinement's `exits` and `rank` are expressible as body index ranges; if they need extra slots, the Holofractal claim fails.
5. **Purity.** The object digest never changes across any run, and replay equals the whole run (the chunked-replay law).
6. **Acyclicity.** A content-addressed cycle cannot be constructed.
7. **Size.** The cell table is not materially larger than today's object.
8. **A seventh slot.** A system in which a seventh slot is essential (for example a type slot in Smalltalk-style objects) is a counterexample unless the header tag covers it.

Tests 1 and 2 are executable against the existing corpus and are the first to build.

## 6d. The woven object runs in a BEAM-like VM

The woven `.rune.obj` is the portable program. It is loaded by a VM the way BEAM loads a module: decoded once into shared, immutable cell tables; each machine instance is a small value `(object digest, state)`; a step is the attempt law over the instance and an answer stream. Engrave is a separate, later lowering of the same object to a target.

- **The VM is a hosted Invoke.** Its contract is the Invoke contract: attempt level, prefix-closed, and the chunked-replay law. A `MissingExchange` reply is a blocked `receive`: the instance parks until the answer arrives as a message, then resumes.
- **BEAM parallels.** Objects are shared and immutable like loaded modules and literals; an instance is the process state (cheap to checkpoint, migrate, or restart crash-only); reductions map to the sealed step bound; isolation holds because nothing mutates anything else.
- **Catalogue atoms are the VM's built-in functions.** The VM supplies each catalogue atom (`add`, `rotr`, ...) natively, as BEAM supplies BIFs, and Engrave later lowers the same atom to a target instruction. **One catalogue, two lowerings**, each qualified by the same exhaustive oracle against the schema that defines the atom. The VM's built-ins are therefore part of the trusted base and carry computed evidence phases like any other lowering.
- **Hot code change.** BEAM keeps current and old module versions and migrates state with `code_change`. For Rune, moving an instance from one object digest to another would be an **explicit morphism** between the two objects (an exit-exact refinement or a bisimulation proof), never an implicit migration. Left as a future point.
- **One kernel (L10).** A VM that implements the attempt law is another implementation of the one specification. It is lawful only under the equivalence law: equal results to the reference Invoke and to every Engrave target on the whole stream corpora, and the replay law. Three implementation paths, in order:
  1. **Path A, external process** (Pies ADR-0397): the VM calls the reference Invoke or an engraved image per attempt, with a timeout and a closed refusal set. No second implementation.
  2. **Native interpreter** in the VM host language, qualified by equivalence and replay oracles. A real second implementation, so it needs its own qualification receipts.
  3. **A NIF**, only when Pies's recorded earn-condition fires.
- **Nothing is built now.** This section only fixes where the cell lives and which contract the VM must meet.

## 7. Refinement surface (Level 2, implemented as a Scry decision)

A refinement needs no new kind of thing. A nested `(machine NAME ...)` is already a state of its parent that stands for a sub-FSM, so it **is** the refinement body of that state, and it declares what it promises with one clause:

```text
(machine scry-phase                      ; a state of the parent, and a sub-FSM
  (rosetta ...)
  (initial request-received)             ; the entry
  (exits (settled-ok ir-branch)          ; (EXIT-STATE COARSE-DESTINATION): the body's terminal states and the
         (refused-source held)           ;  parent's edges out of this state that each one realizes
         (refused-ir held))
  (state request-received ...) (state source-read ...) (state ir-built ...)
  (state settled-ok ...) (state refused-source ...) (state refused-ir ...)
  (edge ...) ...)
```

- **The claim is decided, never trusted.** Scry checks it exactly over the finite graph and refuses with a typed message (`make test-refine`):
  1. **Rank.** The authored order of the body's states is its rank, and every edge goes to a strictly later state. A cycle, a self loop or a back edge is refused, so every run halts within the number of its states.
  2. **Exits.** The declared exits are exactly the terminal states of the body (every body state is reachable, which Scry already requires of every nested machine). An undeclared terminal state, an exit that is not terminal, an exit that names no state and an exit declared twice are each refused.
  3. **Coverage.** Every exit names a coarse destination: the parent must have an edge from this state to it.
  4. **No vacuity.** Every coarse edge out of this state is named by some exit, so it has a realizing path; two coarse edges to the same destination make the map ambiguous and are refused.
  5. **Read only.** A body edge can only name a state of the body (the existing endpoint check), and the body carries states and plain edges: gates, signals, relations, conditions, finite input, and an effect, invoke, gate or precondition on a body edge are **Deferred** and refused. A root machine may not declare `exits`.
- **Nothing is woven from the body.** Exactly as for any nested machine today, the typed IR lists the nested machine as a state of its parent, so Weave encodes the **coarse** machine and a refined source weaves under `machine-kernel-v1` unchanged. The refinement informs and never authorizes (a lossy view, exit-exact, with no write-through). Binding the body into an object (a quotient digest, the effect join over paths and the work bound over the longest path) is Level 2b and belongs to `machine-data-v1`, which is **Deferred**.
- **Simplifications from the first draft**, all recorded: the body is the nested machine itself (no `(body NAME)` reference and no cross-file bodies, so there is no second namespace); the entry is the body's `initial`; the rank is the authored state order (as `RuneEngraveTargetLayersV1` already does) so there is no `(rank (order ...))` list that could disagree with the state list; exits are pairs, not arrows.
- **No syntax for writing through a view.** Absence is the enforcement: a body edge cannot name a parent state, and an unknown clause refuses.
- **Laws.** The paths of the body form the free category and a coarse edge is the composite of a path, so the exit map is the decided image of a free-category functor. The exit-exact check is a bisimulation up to silent steps over a finite acyclic graph, and rank makes the body a recursive coalgebra, so halting is calculable without a variant search. The refinement is a DAG by construction (a machine cannot contain itself).

## 8. IR and provenance

Expansion happens in Scry and its output is ordinary IR. **No new IR field and no schema digest in the IR.** The IR's `rune-source` holds the **expanded** source, so every consumer of the IR (Weave, the lens, the Rust projection) needs no knowledge of the generator; the authored source is bound by the lineage (source id, IR id, object id), which already names its bytes. An earlier recommendation to embed the unexpanded source was withdrawn for this reason: it would force every `rune-source` consumer to implement the expander. Profile revision 4 proposed recording a schema digest as provenance; that is withdrawn, because a populated IR field would have to be enforced or refused by every later phase (L15), for no gain. Provenance is the source file, which Scry already binds.

## 9. Staging, so every level is useful and testable

| Level | Adds | Phase touched | Profile needed | Oracle |
| --- | --- | --- | --- | --- |
| 0 | `range`, `set`, `for` (lockstep bindings), `val`, `add`, `sub`, `name`, `text` (**implemented**) | **Scry only** (output is ordinary IR) | none: existing Weave, Invoke, Engrave unchanged | independent Python expander; expanded IR equals the hand-written chain; injected faults |
| 1 | `schema`, `use` (**implemented**) | Scry only | none | same oracle (independent Python expander, IR byte-equal at five sizes, 15 refusal cases, injected faults); DAG, kind, arity, first-order and bound refusals |
| 2a | nested machine with `(exits ...)` (**implemented**) | Scry only (the claim is decided; the coarse machine is woven as before) | none | independent decision procedure; 600 generated claims agree with Scry; 10 injected faults |
| 2b | bind the body into an object: quotient digest, effect join, work bound, `input` admission | Scry + machine-data-v1 Weave | machine-data-v1 | **Deferred** |
| 3 | `atom`, `joint`, product constructor | Scry + Weave + lowering catalogue | machine-data-v1 + catalogue | exhaustive generator checks, projection checks |

Levels 0 and 1 change **only Scry's grammar** (Oracle L04 and L14 for Scry) and nothing downstream. They can be built, qualified, and used to write the profile's own Runes shorter (the two design FSMs are currently generated by a script outside the repo; Level 0 would let them be authored as source).

## 10. Decisions of record (owner, 2026-12-01)

1. **Level order.** Decided: Level 0 (built), then Level 1, before any profile work.
2. **Expansion-time arithmetic.** Decided: `add` and `sub` with a literal, results in 0..4095.
3. **`name` and `text` builders.** Decided: the only string operations; collisions are checked after expansion.
4. **Atoms as Pies Atoms.** Decided (Level 3, new profile, equivalence obligation): accept `(atom KIND ARG ...)` for irreducible primitives whose canonical schema lives in a catalogue Rune and is checked offline.
5. **Wide products.** Decided: accept that their canonical form is (components, product constructor) and the expanded table is only a denotation (section 6).
6. **VM path** (section 6d). Decided: start at Path A (external process) and add a native interpreter only when it earns its qualification; confirm the catalogue as the single source for both VM built-ins and Engrave instructions.
7. **Canonical node cell** (sections 6b and 6c). Decided as a hypothesis: adopt the six-slot cell plus tag (identity, scope, state, body, rosetta, effects), with the initial state in the object, instances as (object digest, state), and effects edge-scoped (agreed); add the scope slot when `refine` lands.
8. **Bound.** Decided: leave 4095 until the first component (SHA-256) shows what it needs.

**Implemented, step 3b-i (2026-12-02): atom resolution against the catalogue.** Designed first as `RuneWeaveAtomResolutionV1`. `frontdoor/atom_catalogue.ml` reads the closed catalogue and the receipts (both Scry IR, named by the caller and never defaulted), **recomputes** the digest of every entry from its kind, type and schema clauses, keeps a receipt only while its entry digest, its lowering source digest and its oracle digest equal the ones recomputed or built in, folds the fidelity phase as the meet over grounds, and resolves a list of atom names to entry digest, receipt, lowering, cost and widths, or refuses `UnknownAtom`, `MissingLoweringImplementation`, `AtomMismatch` or `InvalidCatalogue`. The source digests are **generated at build time** from the very files the binary is built from (`atom_bindings.ml`, by `atom_bindings_gen`, with the same functions as `test/atom_receipts.py`), so a receipt goes stale in the Weave exactly when it goes stale in qualification. `make test-atom-resolution` compares the OCaml reading with the independent Python readings (`atom_receipts.py`, `evidence_fold.py`) on the shipped catalogue and on 64 catalogues and receipts with one fault each (every digest field of every receipt, and altered schemas), checks the cases by name, and catches 12 mutants. **Finding:** an atom with two results (`add16c`) cannot be written by `(next C (atom ...))`, which writes one component, so it refuses `AtomMismatch` until a result projection or a composition atom exists; `and1`, `or1`, `xor1`, `not1`, `eq8` and `lt8` are the six atoms usable today. **Not in this step:** the use of the resolution by the object, the certificate and the step law (3b-ii).

