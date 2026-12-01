# Machine Data Surface v1 (schema and refinement syntax)

Status: **design-only candidate.** It specifies the author-facing surface for `req/machine-data-profile-v1.md` (revision 4). **No Scry grammar change is made until the owner approves this document**, and the Oracle stays at v7 (machine-data-v1 is Deferred there). Nothing here widens an Implemented profile.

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
(range LO HI)                    closed inclusive integer interval; LO and HI are literals; size <= expansion bound
(set A B ...)                    closed enumerated set of atoms or literals
(for VAR RANGE-OR-SET FORM ...)  splice FORMs once per element; VAR is visible in FORMs only; depth <= 3
(zip SEQ SEQ)                    pair two closed sequences of EQUAL size, else refused: (for (i x) (zip ...) FORM ...)
(add X K) (sub X K)              index arithmetic: X is a VAR or literal, K a literal; result must stay in the declared range
(name PART ...)                  build an identifier from atoms and integers: (name q i) -> q7
(text PART ...)                  build a string from strings and integers (rosetta and precondition text)
(schema NAME (PARAM ...) FORM ...)   a Reader arrow over a finite context; PARAM is a literal, an atom, a RANGE, or a SET
(use NAME ARG ...)               instantiate; a schema may `use` only schemas defined EARLIER in the file
(atom KIND ARG ...)              a reference to a closed catalogue primitive (add, rotr, xor, ...); never expanded
(refine NODE (body MACHINE) (entry STATE)
        (exits (EXIT -> COARSE-EDGE) ...) (rank (order STATE ...)))
```

Rules that keep it non-Turing and its halting calculable:

- **Total and static.** Every expression is over closed finite sets with literal offsets. An index leaving its range, an open range, a name collision, a duplicate edge, or a bound exceeded is a **Scry refusal at expansion**, with the first refusal as its typed record.
- **No recursion.** `use` is ordered, so the schema graph is a DAG (T5). A schema cannot use itself or a later schema. Nesting of `for` and `use` is bounded (proposed 3 and 4).
- **No `eval`, no mutation, no I/O.** Expansion is a pure function from source bytes to IR bytes.
- **Expansion bound.** The total number of generated states and edges is computed **before** expansion from range sizes and refused above the admitted bound (4095 today; to be raised until the compiler fits, profile section 5).
- **Hygiene.** A VAR cannot shadow another VAR or a declared name. A generated name is checked against every other name.

## 5. Worked example (Level 0): the existing chain as a `for`

```text
(machine rune-finite-input-advanced-test
  (rosetta ...)
  (input-symbol evidence-symbol (bytes 32))
  (input-stream (vector 11 evidence-symbol))
  (initial q0)
  (for i (range 0 11)
    (state (name q i)
      (rosetta (intent (text "represent exact accepted prefix length " i)) ...)))
  (state rejected (rosetta ...))
  (for (i lit) (zip (range 0 9) (set LIT1 LIT2 ... LIT10))      ; equal sizes, else refused
    (edge (from (name q i)) (to (name q (add i 1)))
      (on-symbol evidence-symbol lit)
      (rosetta ...)))
  (edge (from q10) (to q11) (on-end) (emit test-passed) (rosetta ...)))
```

The 32 byte symbol literals form an authored `set`; the only place two finite sequences are walked together is `zip`, which requires equal sizes. The two edges into `rejected` and the final `on-end` edge are written directly. Expanded, it is byte-for-byte the machine already in `fsm/` today, which is the Level 0 oracle: the expander's output must equal the hand-written file's canonical IR.

## 6. Cells, functions, products

- **A cell is a schema, not a keyword.** `u2` is `(schema u2 () (for v (range 0 3) (state (name v v) ...)) (for (a b) (zip ...) (edge (from (name v a)) (to (name v b)) (on-symbol write b) ...)))`. A cell is a node of 4 states whose write edges are guarded by distinct symbols, therefore exclusive and derivable as compelled.
- **A function above the bound is an atom.** `add8` has 65,536 input states and would exceed the bound. It is `(atom add 8)`: an irreducible **Atom** in the sense of Pies ADR-0186 (a `mu` terminal that halts and grounds well-foundedness). Its canonical meaning is the schema in the catalogue Rune; the oracle expands that schema *offline* and compares it exhaustively with the image's instruction. Weave never expands it.
- **A wide product is never enumerated.** A 64 byte block is 2^512 states. Its **canonical form is the pair (component nodes, product constructor)**, and the expanded table is its denotation only. A product edge is a **tuple of component edges** (a synchronous move): `(joint (edge-of a E1) (edge-of b E2))`, the product in the category of transition systems (Winskel; Arnold and Nivat). This corrects profile revision 4, which spoke as if the canonical form were always the expanded table; it is for enumerable parts only. The width bound is separate from the expansion bound.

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

1. **Coverage.** Map every IR head in the corpus (121 machines) to exactly one slot of exactly one cell kind; any leftover field forces a seventh slot or shows that `body` is itself a record.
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

## 7. Refinement surface

```text
(refine scry
  (body RuneScryPhaseV1)
  (entry request-received)
  (exits (settled-ok -> ir-branch)
         (refused-source -> held)
         (refused-ir -> held))
  (rank (order request-received source-read ir-built settled-ok refused-source refused-ir)))
```

- `body` names a machine in the same file or an earlier one (DAG); a body may not contain the node that refines it.
- `exits` is the exit partition: a map from terminal states of the body to coarse edges of the refined node. Weave checks coverage and non-vacuity (profile section 3).
- `rank` is a strict total order of states; **every edge of the body must go to a strictly later state**, so no cycle is possible. A bounded loop is a `for` over a counter, which produces exactly such an ordered chain.
- There is **no syntax for writing through a view.** Absence is the enforcement: any attempt to name a body state as a coarse-edge destination or to assign across the boundary is an unknown form and refuses.

## 8. IR and provenance

Expansion happens in Scry and its output is ordinary IR. **No new IR field and no schema digest in the IR.** The schema is source, and source identity is already bound in the lineage (source id, IR id, object id). Profile revision 4 proposed recording a schema digest as provenance; that is withdrawn, because a populated IR field would have to be enforced or refused by every later phase (L15), for no gain. Provenance is the source file, which Scry already binds.

## 9. Staging, so every level is useful and testable

| Level | Adds | Phase touched | Profile needed | Oracle |
| --- | --- | --- | --- | --- |
| 0 | `range`, `set`, `zip`, `for`, `add`, `sub`, `name`, `text` | **Scry only** (output is ordinary IR) | none: existing Weave, Invoke, Engrave unchanged | independent Python expander; expanded IR equals the hand-written chain; injected faults |
| 1 | `schema`, `use` | Scry only | none | same oracle; DAG and bound refusals |
| 2 | `refine`, `rank`, `exits`; `input` admission | Scry + machine-data-v1 Weave | machine-data-v1 | independent checker, rank and exit-exactness faults |
| 3 | `atom`, `joint`, product constructor | Scry + Weave + lowering catalogue | machine-data-v1 + catalogue | exhaustive generator checks, projection checks |

Levels 0 and 1 change **only Scry's grammar** (Oracle L04 and L14 for Scry) and nothing downstream. They can be built, qualified, and used to write the profile's own Runes shorter (the two design FSMs are currently generated by a script outside the repo; Level 0 would let them be authored as source).

## 10. Open points for the owner

1. **Level order.** Recommended: build Level 0, then 1, before any profile work, because they change only Scry and are immediately useful.
2. **Expansion-time arithmetic.** Is `add` and `sub` with a literal acceptable, or must offsets be written as explicit `zip` tables (no arithmetic at all)? Recommended: `add` and `sub` only.
3. **`name` and `text` builders.** Acceptable as the only string operations? They cannot introduce a loop.
4. **Atoms as Pies Atoms.** Accept `(atom KIND ARG ...)` for irreducible primitives whose canonical schema lives in a catalogue Rune and is checked offline.
5. **Wide products.** Accept that their canonical form is (components, product constructor) and the expanded table is only a denotation (section 6).
8. **VM path** (section 6d): start at Path A (external process) and add a native interpreter only when it earns its qualification; confirm the catalogue as the single source for both VM built-ins and Engrave instructions.
7. **Canonical node cell** (sections 6b and 6c): adopt the six-slot cell plus tag (identity, scope, state, body, rosetta, effects), with the initial state in the object, instances as (object digest, state), and effects edge-scoped (agreed); add the scope slot when `refine` lands.
6. **Bound.** Raise the expansion bound and the product width bound now, or leave 4095 until the first component (SHA-256) shows what it needs.
