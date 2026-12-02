# Machine Data Profile v1 (revision 5: data is nodes, refinement is a Reader fold)

Status: **design-only candidate. No implementation, Scry grammar change, Oracle admission, or release until its canonical Profile and TEST Runes pass independent review.** Owner decision of record (2026-11-30): a Rune FSM must describe and compile itself without OCaml or Rust in the build or run path; Rune is **not** Turing complete and halting must be calculable on the Boolean rail that Maybe and Mu depend on.

Encoded as Runes (design qualification only, dogfooded through Scry, Weave and Engrave): the canonical Profile Rune is `fsm/rune-weave-machine-data-v1.machine.rune` and its TEST Rune is `fsm/rune-machine-data-v1-tests.machine.rune`; `make test-machine-data-design` confirms both and walks their engraved images end to end. The Oracle grounding stays at v7; a successor is deferred until review (open point 5).

Revision 5 (2026-12-01, owner-approved review) makes four corrections and adds nothing: (a) **the canonical form of an enumerable machine is an ordinary `machine-kernel-v1` table; a wide product is canonical as (components, product constructor) and its expanded table is only its denotation**, so section 2 below holds for enumerable parts only; (b) **a run is a finite, certificate-bounded unfolding** (an element of the truncated cofree comonad), not an element of a coinductive carrier, which reconciles principle 1 with a machine that steps to a next instance; the source, the typed IR, the object table and the expansion remain inductive folds; (c) **Level 3 (atoms, products, joint edges) is a new profile with its own step law**, qualified as equal to the expanded denotation wherever the table is enumerable (section 10 no longer claims the step law is unchanged beyond that); (d) the surface is Level 0 implemented (`req/machine-data-surface-v1.md`, 1.1). The laws every construct is checked against are: Holofractal (L12: one shape at every scale, faithful lowerings authoritative, refinements lossy and informing), monoid (splice, path concatenation, effect join, safety meet, evidence meet, product with a terminal unit), free and cofree (expansion is the free fold; the certificate and question plan are the computed cofree presentation), algebra and coalgebra (never mixed in one phase), and non-Turing (every bound known before execution).

Revision history: r1 added registers, `set`, `emit`, and computed guards and failed the Holofractal law (L10, L12, L15). r2 made data nodes. r3 modelled facades as peer observation. **r4 follows the owner's clarifications and the prior-art archaeology** (Pies ADR-0186, ADR-0264, ADR-0275, ADR-0397; Engram axioms AX-1, 2, 6, 7, 8, 12, 19, 32; Axon PRINCIPLES): a facade is a **refinement**, a higher-level edge standing for a path through a lower graph; there is no peer coupling, no lockstep, and no new kind of thing.

Citation discipline (Engram): a design conclusion may not wear a theorem's clothes. Every claim below is marked **[theorem]** (an external result), **[designed]** (a choice), or **[observed]** (to be measured by an oracle that can fail). Where a result is only analogy, it says so.

## 1. Governing principles (owner)

1. **Homoiconic, one constructor.** Source, typed IR, object table, and a machine's own state are nodes. The carrier is inductive (`μ`), never coinductive (`ν`). [theorem: initial-algebra semantics, Goguen et al. 1977; Pies ADR-0186 §1]
2. **Not Turing complete; halting calculable.** Every run of a Boolean-rail machine halts within a bound known before execution, for every answer the ports could give. [designed, grounded in 3]
3. **Finite categorical completeness without function spaces and without fixpoints.** (Completeness here means all finite limits; finite colimits are only partial, and `req/machine-data-completeness-audit-v1.md` states which structure is present, which is deferred and which is refused, with the lattice closure of every bounded lattice the design uses.) Products (records, arrays), sums (enums, options, results), terminal (one state) and initial (none) nodes, equalizers (postconditions). A cartesian closed structure with recursion is a lambda calculus; it is refused. [designed; the exclusion follows from 2]
4. **Bounded lattices.** Safety folds by **meet**, capability by **join**, and a child never widens its parent. [theorem: Denning 1976; Engram AX-1; Axon PRINCIPLES "bounded lattices"]
5. **Facade = read-only refinement.** A node may stand for a lower graph that informs it and is never mutated by it.

Oracle C08 and L11 disclaim a proof of full lattice or categorical completeness. Read as honest maturity: 1 to 5 are design constraints; the Oracle claims only what is qualified at stated scales. Amending that text is the owner's decision as Mu (open point 5).

## 2. The one idea

**A value is the state of a node. A function is a node. A program is a graph of nodes. A bounded array is a product of nodes. A view is a refinement of a node.**

- `bool`, `u8`, ... are nodes (2, 256, ... states). A record or array is their product; an enum or option is their sum.
- A total function (add, xor, rotate, compare) is a node whose edges are its table. Wide operations derive by composition: `add32` is a ripple of narrower adds and a carry node.
- The canonical form of a machine with memory is an ordinary `machine-kernel-v1` table over the product state. Scry, Weave, Invoke, and Engrave learn nothing new about storage.

## 3. Refinement (the facade)

A node `A` of a machine may be **refined**: `A = A0 > A1 > ... > B`, a lower FSM with an entry `A0` and a set of declared **exits**. The higher edge `A -> B` is a **big-step** edge, whose meaning is a complete run of the lower FSM from `A0` to an exit. The lower inner steps are silent from above (weak and branching bisimulation treat them as silent steps; Milner).

- **Free and Kleisli structure.** The paths of a graph form the free category; a functor out of a free category is determined by its values on generators. A coarse edge is a Kleisli arrow `A -> T(B)` of the (bounded) path monad; composition by bind is path concatenation. [theorem: universal property of free categories; Mac Lane] This is the owner's "monadic fold of the higher state".
- **Reader reading.** The refinement body is **parametric in the folded higher context**, a read-only environment injected from above (a Reader arrow): one definition, many contexts. [designed; Pies ADR-0186 §6 and §7] The body never writes the context. Context guard rails fold down by **meet**.
- **Present and informs, not mutated.** The view is a catamorphism, a unique lossy fold out of an initial algebra. [theorem: Meijer, Fokkinga, Paterson 1991; Engram AX-2] A lossy `get` makes `put` partial, so there is **no write through a facade**: any attempt to propagate a coarse change into the lower graph is **refused**. [theorem: view-update problem, Bancilhon and Spyratos 1981; Foster et al. 2007; Engram AX-12]
- **Mutation is always self-transition.** A cell is written by its own edge, conditioned on state it is handed. Nothing mutates anything else. Effects stay declared outputs and are never performed by Rune.
- **Well-founded.** No node re-opens an ancestor (Pies T5). A refinement may not contain the node it refines. The refinement relation is a DAG, so the direct access table gives constant-time movement in any direction (down to the body, up by the parent index, across to a sibling) with no pointer chasing.
- **Soundness, decided and exact.** For finite machines the following are **decided**, never inferred or sampled (Rice applies only to non-trivial semantic properties of programs, and these are finite-state properties; Engram AX-6, Clarke-Emerson-Sifakis):
  1. every path from `A0` reaches a declared exit (halting, below);
  2. every exit maps to a declared coarse edge (coverage);
  3. every coarse edge has at least one realizing path (no vacuous edge);
  4. the view's quotient digest is bound.
  The check is partition refinement (Paige and Tarjan), polynomial in the table. A refinement must be **exit-exact** (2 and 3 both); a one-sided simulation would let the coarse graph claim edges the body cannot realize, a weaker authoritative projection (L12).
- **Effects.** A coarse edge's pre-known effect set is the **join** over its paths. The receipt records the exact path taken.
- **Bounds.** A coarse edge's work bound is the longest path in its body; sequence adds, choice takes the maximum. Ceilings (budgets) fold down by meet.

## 4. Halting, calculably

- **Variant.** Halting is totality plus a strictly decreasing variant in a well-founded order. A cyclic graph has no variant; a monotone fuel is the only fix. [theorem: Floyd 1967; Dijkstra 1976; Engram AX-7]
- **Rank.** Every refinement body carries a **rank**, a monotone map from its states into a finite chain, and every edge must strictly increase it. Weave checks this edge by edge. A bounded loop is the same machine **unrolled over a counter node**, so the rank is the counter.
- **Recursion.** The body's coalgebra must be recursive (well-founded). On a finite graph that means acyclic over the product state. [theorem: Capretta, Uustalu, Vene 2006; Pies ADR-0186 T1 and T5]
- **Step and run.** A single attempt always halts. A *run* is only guaranteed to halt for refinement bodies. Machines that cycle across attempts are unchanged.
- **Quantifier.** The bound holds for **every** answer sequence from the ports. The longest path does not depend on the answers.
- **Only recursion admitted.** Least-fixed-point iteration on finite-height bounded lattices (reachable exits, DNF, effect closure), which terminates in at most the lattice height. [theorem: Knaster-Tarski with Kleene iteration] Its iteration count is in the certificate.
- **Fuel.** The sealed step certificate is the static fuel. Under admission, exhaustion cannot occur. If a host exceeds the certificate, it is a refusal recorded as USE saturation (Oracle L16), the analogue of Engram's `budget_exhausted -> mu`.

## 5. Self-hosting, in three claims

The diagonal argument forbids a universal evaluator of a subrecursive class from lying inside that class. The honest consequence is a split.

| Claim | Status | Basis |
| --- | --- | --- |
| **Describe**: a Rune FSM represents its own toolchain | admitted | self-representation is possible (homoiconic data) |
| **Compile**: Rune FSMs translate source bytes to object bytes | admitted | translation is a total transducer bounded by input size |
| **Evaluate**: a universal evaluator of the same stratum | **not claimed** | an evaluator of bound-B machines is a machine of bound B' > B |

- **Bound fixed point.** The compiler's own table must fit the bounds the compiler enforces (states, edges, product width, expansion size). The 4095 limits are therefore a chosen constant to be raised until the compiler fits; this is a finite, checkable condition.
  **Done for Scry (2026-12-02), `RuneScryLimitsV3`:** the lexical and output limits are now derived rows of one table, not constants: source 8 MiB, IR 16 MiB, quoted string 512 KiB, syntax nodes 2^22 with lists and atoms 2^21, each by the next strict binary over the measured corpus (largest source 1,895,331 bytes, largest string 8,189). A machine of exactly 8 MiB is accepted in about 5 s and 260 MB; growth is roughly quadratic (9.7 MB took 6.5 s, 19.4 MB took 24 s), so the cap is the point that stays within reason, and removing the quadratic phases is the way to raise it. The v1 profile is frozen history. **Not done:** Weave's typed-IR input (262,144 bytes) and object (262,492 bytes) bounds, the kernel object bound and the expansion bound (4095 forms) are separate policies and still small; the Weave step derives its own.
- **Evaluators.** The primary evaluator is the **engraved native image**. An independent reference evaluator stays as a **test oracle**, never in the build or run path.
- **Bootstrap.** Stage one (built by the OCaml toolchain) compiles the Rune source of the toolchain to stage two; stage two compiles it again; byte-identical; OCaml then leaves the build and run path and remains the **eternal differential oracle** (never retired; kept buildable and re-qualified on every change by the standing parity loop, `RuneOracleParityV1`). The fixed point is artifact equality across generations, not a node containing itself.
- **Citation checked (2026-11-30).** Brown and Palsberg, *Breaking Through the Normalization Barrier: A Self-Interpreter for F-omega* (POPL 2016), show a self-interpreter for the strongly normalizing System F-omega **is possible**, because static typing excludes the diagonalization gadget. Engram AX-6 cites it for the opposite direction and should be corrected. The 2024 follow-up *The Normalization Barrier Revisited* shows the barrier still holds when the type checker is built into the interpreter and reports errors on ill-typed input. The classical result for a subrecursive class (no primitive recursive universal function, by the diagonal) is unchanged; a dissenting arXiv preprint (2103.02489) is a minority position and is not relied upon. **Consequence for Rune:** Invoke and Weave inspection include admission (a checker), which is the case where the barrier holds, so the three-claim split stands; a self-interpreter of the typed-representation kind is not needed and not claimed.

## 6. Stepping and partial application

- **Contract at attempt level.** An attempt is a pure function of `(state, answer stream)`. The `MissingExchange` reply names the next question and is the **residual** of a partial application; the state and the answers so far are its continuation. The contract is **prefix-closed**.
- **Futamura and s-m-n.** Engrave is the s-m-n specialization of Invoke (the universal machine) on one object. [theorem: Kleene's s-m-n, 1943; Futamura] Universality gives representability and composition, not totality (Engram AX-32).
- **Chunked-replay law (the s-m-n correctness statement).** For every object, state, and complete answer stream, replaying the stream in any chunking, through any number of suspensions, gives the same result as replaying it whole; every intermediate residual names exactly the question the whole run would ask next. **[observed]** Oracle: the existing 1,007 and 1,749 stream corpora, split at every offset and at random multiple offsets, in the reference VM and in the engraved image, with injected faults (dropped chunk, reordered chunk, duplicated chunk, stale residual) that must be refused as a transcript fault.
- **Four hosts, one law.** Engraved AOT, whole-stream Invoke, resumable Invoke, and a BEAM-like supervisor are the same attempt law. A BEAM host would run a process per machine (the answer stream is the mailbox), preempt by reduction count mapped to the sealed step bound, restart crash-only, and treat effects as declared messages to port processes. Descriptors bind position, so arrival order across senders cannot change a result.
- **Scheduler independence (asynchrony without losing determinism).** An attempt is a pure function of the instance and the answer **prefix**, prefix-closed: a Kahn-continuous function on streams [theorem: Kahn 1974, a network of such processes is determinate under every schedule]. The chunked replay law is the test of it, because a chunking is a different arrival schedule. Scheduling is therefore a semantically invisible optimization provided three conditions hold in the object and the profile, never in the scheduler: (1) reads block (`MissingExchange` parks the instance) and a machine has no poll, no timeout and no ambient clock, since time and "nothing yet" are answers of a Maybe port recorded in the stream; (2) every answer is bound to its question by descriptor, so arrival order across senders cannot change a result; (3) a channel between instances has one writer and one reader and is FIFO, and a fan-in that merges by arrival order is a choice, hence an ascent point that is not on the Boolean rail. An attempt is an atomic transaction, so a scheduler preempts only between attempts, which the certificate bounds, and inside one attempt the per-component functions of the pre-step tuple are independent, so a lowering may run them in parallel invisibly. Fairness affects liveness and never results. Peer coupling between instances remains excluded; if channels are ever admitted these three conditions become obligations of that profile and a scheduler FSM is designed then. [designed; oracle in `RuneMachineDataV1Tests`, state `replay-qualified`: random fair schedules over N instances give identical per-instance replies, with injected faults a reordered or duplicated delivery inside a channel, a cross-sender reorder that must be irrelevant, and a poll or timeout that must be refused]
- **Boundary.** Reuse Pies's external-process boundary (ADR-0397 Path A: fork and exec, bounded timeout, closed-world refusal set). A NIF or port waits until its recorded earn-condition fires. **No VM is built now** (earned-only declaration, ADR-0264).
- **No lockstep, no peer coupling.** Composition is by refinement and by product only. Lockstep stays a possible future profile.

## 7. Schema as Reader instantiation

A schema is not a new evaluator and not a macro construct beyond the Reader fold. A node parametric in an injected finite context is **instantiated at each element of a closed finite range** (`(range 0 255)`, a prior node's states), with the range index as the rank. Instantiation is a Scry-phase machine from graph to graph, structurally recursive over a finite graph. The canonical IR is the expanded graph; the schema identity digest is provenance. Expansion size is computed before expansion and refused above the admitted bound. The author-facing surface is specified in `req/machine-data-surface-v1.md`; it supersedes two statements here: no schema digest is recorded in the IR (the source identity already binds provenance), and the canonical form of a wide product is its components plus a product constructor, with the expanded table only as its denotation. Precedent: Lustre V6's statically expanded bounded iterators.

## 8. Lowering, and the evidence fold

Compact registers and instructions in an image are **lowerings** (an engraved image is stateless per execution, so the product state travels in the instance, request and reply; the image holds only a static zero-filled working region sized by the certificate; see `machine-data-fsm-design.md` and `RuneEngraveMachineDataV1`): faithful, authoritative functors from the canonical node form, in contrast to a refinement, which is lossy, informing, and never authoritative.

- A lowering is a named, versioned entry in a closed catalogue `(lowering NAME schema-digest target)`. An unlisted lowering is refused.
- **Evidence is a computed phase, not a stamped level.** Each lowering, refinement, and bound carries `grounds-in` edges, and its phase is the **meet** over them (Engram §1.1). Dominance: a DESIGNED choice taints DERIVED; an ungrounded support makes the whole QUANTUM. Phases:

| Phase | Grounds in | Example |
| --- | --- | --- |
| AXIOM | an external theorem | initial algebra uniqueness; universal property of the free category |
| DERIVED | entailment from axioms alone | no lowering today: any entry resting on an exhaustive run is OBSERVABLE |
| OBSERVABLE | an oracle receipt | exhaustive `add16`-with-carry run (2^33 cases); `add32` is the meet of the composition theorem (AXIOM) and that receipt, so it is OBSERVABLE too |
| DESIGNED | a choice | the 4095 bound. Catalogue **membership** is a choice but is recorded separately and never enters a fidelity ground, so it does not taint an entry's fidelity |
| QUANTUM | nothing yet | a lowering whose oracle is not yet written |

  The certificate lists, per lowering, its edges and the **computed** phase. A QUANTUM entry is held: the image refuses a kind whose phase is QUANTUM (Oracle L14 "Held").
- **Specifics.** `u1`, `u2`, `u8`, `add8`/`sub8` with carry: exhaustive (OBSERVABLE). `add16` with carry: exhaustive, 2^33 cases, feasible natively. `add32` and `add64`: DERIVED by composition from the `add16` stage. Bitwise operations are products of `u1` nodes (naturality over the product gives every width). Rotates and shifts are coordinate permutations (a 32 entry index check). **No multiplication** is needed for SHA-256 (add, rotate, shift, xor, and, not).
- **Trust base, stated.** "Native add equals mathematical add" rests on the ISA and on the existing encoder-versus-clang comparison; this is OBSERVABLE, not AXIOM.
- **Orders, named.** Three orders appear and are never conflated: the **truth order** (false below true), the **information order** (Belnap bilattice; quantum is Both, mu is Neither and is absorbing at the top; Engram AX-19), and the **groundedness order** (QUANTUM below DESIGNED below OBSERVABLE below DERIVED below AXIOM). Evidence meets live in the groundedness order. Effects join in the capability lattice. Quantum is a design-state coordinate, not a fourth rail tier; the Boolean rail never holds a superposition at run time, it refuses.

## 9. Guards and rungs

A guard is a node predicate. Predicates over a node's states form a finite powerset Boolean algebra; comparisons on a wide integer form an interval algebra closed under meet. **Disjointness is exact: meet equals bottom**, decided from the DNF Scry already computes. Pies ADR-0186 holds that determinism need not require proved disjointness (branching defines the rung; choice is the ascent), and that stands: a machine that is not provably compelled is an **ascent point** and is not admitted to the Boolean data rail. A data transducer on the rail must derive as compelled.

## 10. Step law, certificate, versioning

The step law of every machine whose table is enumerable is `machine-kernel-v1` / Actor Profile v2, unchanged: one kernel (L10). A product with atoms (Level 3) is a successor profile whose step law must equal the expanded denotation (see revision 5). The certificate adds: product width in bytes; cell and function kinds used; schema expansion sizes; lowering entries with computed phase; refinement depth, rank maxima, and exit partitions with their quotient digests; fixed-point iteration counts; steps per input symbol. All are recomputed by every runner, and the question plan and certificate are **cofree presentations**: computed, never authored. Their comonad laws (counit, coassociativity) are tested over the shipped operations. The adjunction between the Reader monad and the environment comonad is **not claimed**: Engram records that half as QUANTUM because its only test checks itself.

`machine-kernel-v1` stays frozen. `machine-data-v1` is a successor with its own object kind and its own Oracle L14 entry, added only after review. The domain language is unchanged; D2a and D2b stay rolled back.

## 11. Input and output

The input is a **bounded list node** (the initial algebra truncated at capacity). Consuming it is the rank, so halting follows by structural recursion on the input. `Read(symbol)` is an existing-style transcript answer that is the cons destructor, bound by descriptor. The output is a bounded append-only node; `emit` is a declared effect that carries the value, never performed.

## 12. Qualification (oracles that can fail)

1. **Schema expansion**: independent expander (Python); same expanded graph and digest; faults injected (off-by-one range, dropped or reordered edge).
2. **Refinement soundness**: an independent partition-refinement and reachability checker over the table (and TLA+ refinement mapping as a second oracle); a lying view (vacuous edge, unreachable exit, undeclared exit, a cycle without a rank) must be refused.
3. **Lowerings**: exhaustive generator checks; composition checks; projection checks on products (each projection is a morphism); faults in the compact side (wrong carry, rotate amount, signedness) that the oracle must catch.
4. **Chunked replay** (section 6), including fault injection.
5. **Halting**: Weave's rank check against an independent Python checker; a body with a cycle must be refused.
6. **SHA-256 as a node graph**, equal to `shasum`, `Finite_input_sha256`, and published vectors across every length around 55, 56, 63, 64, 65, and random inputs, in the reference VM and the image.
7. **Then** the s-expression printer (`self/sexp/hum_reference.py`), Weave, Engrave, Scry, each byte-equal to its OCaml counterpart on the corpus, then the **bootstrap**.

## 13. Admission gates

| Gate | How this revision meets it |
| --- | --- |
| Named need | Self-compilation (owner decision, 2026-11-30). |
| Total, bounded, certified | Product width, schema bound, refinement rank and depth, sealed certificate. |
| Profile version | New `machine-data-v1`; nothing Implemented widened. |
| Oracle that can fail | Section 12, each with injected faults. |
| L10 one kernel | No evaluator beside `attempt`. |
| L12 Holofractal | Canonical form is nodes; lowerings are faithful and catalogued; refinements are exit-exact and never authoritative over the lower graph. |
| L15 | Every new field is a node construct or an enforced answer; none is ignored. |
| L16 | Each phase settles at a terminal state; refinement exits are the facts. |
| Non-Turing | No function spaces, no fixpoints beyond finite lattices, rank-bounded bodies. |
| Earned-only (ADR-0264) | Nothing is built before review; QUANTUM entries refuse. |

## 14. Effect on the lifecycle driver

`scry-ok`, `weave-ok`, `oracle-ok` become **exit partitions** of the Scry, Weave and Oracle phase refinements (L16: each phase settles at one terminal), collapsing refusal categories on purpose, rather than facts the host invents. The driver is not changed until the profile is approved.

## 15. Open points for the owner

1. Confirm "finite completeness without function spaces and without fixpoints" (section 1.3).
2. Confirm refinement as a Reader-parametric, exit-exact, read-only body, with schema as its finite instantiation (sections 3 and 7).
3. Confirm the three-claim split of self-hosting and that the bound must be raised until the compiler fits (section 5).
4. Confirm the evidence fold of section 8 (phase computed from `grounds-in` edges) in place of a fixed chain, and the width plan (`add16` exhaustive, wider by composition).
5. Decide whether to amend Oracle C08 and L11 now or via a successor grounding after review (recommended: after review).
6. Brown and Palsberg citation: researched and corrected (section 5). Remaining action: correct Engram AX-6's citation in that repository (owner's call).
7. Schema surface syntax, deliberately open.
