# Machine Data Profile v1 (revision 3: data is nodes, coupling is observation)

Status: **design-only candidate. No implementation, Scry grammar change, Oracle admission, or release until its canonical Profile and TEST Runes pass independent review.** Owner decision of record (2026-11-30): a Rune FSM must describe and compile itself without OCaml or Rust.

History: revision 1 added registers, `set`, `emit`, and computed guards as new kinds of thing and failed the Holofractal law (L10, L12, L15). Revision 2 made data nodes. Revision 3 adds the owner's four principles (below) and replaces joint stepping with **read-only observation through a lossy facade functor**, which changes the coupling model, the guard algebra, the evidence levels, and the lifecycle driver.

## Governing principles (owner)

1. **Homoiconic, one constructor.** Source, typed IR, object table, and a machine's own state are the same kind of thing: nodes. Data is code is node is graph. Macros are a consequence (a machine from graph to graph), not a primitive.
2. **Finite categorical completeness.** Every construct has its finite universal construction within the bound: products (records, arrays), sums (enums, options, results), the terminal node (one state) and initial node (none), equalizers (postconditions). **No function spaces and no fixpoints**: a cartesian closed structure with recursion is a lambda calculus, which would make Rune Turing complete. *This reading of "completeness" is a proposal for the owner to confirm.*
3. **Bounded lattices.** Effects, tiers, gates, evidence levels, and certificates are bounded lattices with a top and a bottom. Meet and join are exact and pre-known.
4. **Facade.** A node may be a lossy facade (a functor onto a quotient) of an underlying FSM that informs it and is never mutated by it.

Oracle C08 and L11 disclaim a proof of full lattice or categorical completeness. Read as *honest maturity*: the principles above are design constraints; the Oracle claims only what is qualified at stated scales. Whether to amend that text (which re-pins the digest chain) is a decision for the owner as Mu.

## The one idea

**A value is the state of a node. A function is a node. A program is a graph of nodes. A bounded array is a product of nodes. A view is a facade of a node.**

- `bool`, `u8`, … are nodes (2, 256, … states). A record or array is their product; an enum or option is their sum.
- A total function (add, xor, rotate, compare) is a node whose edges are its table. Wide operations derive by composition: `add32` is a ripple of `add8` nodes and a carry node.
- The canonical form of any machine with memory is an ordinary `machine-kernel-v1` table over the product state. Scry, Weave, Invoke, and Engrave learn nothing new about storage.

## Coupling: observation, never mutation

A node `n` of machine A may be a **facade** `F(B)` of an underlying machine B (reached through the object's **direct access table**, so B is a table index, not a pointer). While A is in `n`:

- B is **present and informs**: A's gates may use predicates over `F(B's state)`.
- B is **never mutated by A**. A reads; it does not write, call, or advance B.
- A **leaves `n`** when its transition conditions hold, and those conditions are *external*: they read B's observed state (e.g. B reached a terminal state). This is the statechart composite state, with the substate machine read only to its parent.
- B steps on **its own** edges, whose guards are in turn external conditions (observations of others). **Nothing mutates anything else.** Mutation is always self-transition conditioned on what is observed. A "store" into a cell is the cell's own edge, guarded by the writer's observed output, so the deterministic rail never performs an effect on another machine, and effects stay declared outputs.

**The facade is a lossy functor.** `F` maps B's states onto a quotient (the view), and it is a *simulation*: every concrete B transition maps to a view transition or to a stutter. It is a categorical coalgebra morphism for the Moore or Mealy functor, and the view is declared with a digest. Soundness (the simulation obligation) is a finite check on B's table.

**Fold and direction.** A facade of a facade is functor composition `F∘G`. The fold of the higher state through the chain computes the view in one read; the chain must be acyclic as a *definition* and is bounded in depth, sealed in the certificate. Direction is free: observer to underlying (down), a node observing the machine that contains it (up), a peer (sideways). All are the same table lookup through the same transducer, `attempt`. Across ticks a cycle is fine (A observes B, B observes A).

**Semantics: lockstep.** Every machine computes its next state from the **previous tick's snapshot** of the states it observes. Within a tick there is no ordering and no feedback, so a cycle of observation is well defined, total, and deterministic, with no scheduler to bless. The canonical meaning of a set of coupled machines is the synchronous product table with these snapshot reads; the facade structure is its compact, inspectable form.

**The monad and the comonad.** Reading context (extract the state, extend a view over a chain) is comonadic; wrapping a read in `Succeeded | Refused | Unknown` and folding it into the observer's step is the monadic part the owner names. Which presentation the canonical document should use is left to the owner; the obligations below hold in both.

## Two kinds of functor (reconciling facade with L12)

The Holofractal law forbids a weaker authoritative projection. A facade is lossy on purpose, so the two must stay distinct and named:

| Kind | Direction | Loss | Authority | Obligation |
| --- | --- | --- | --- | --- |
| **Lowering** (compact image of a cell or function) | canonical nodes → registers or instructions | none | authoritative | identity and composition preserved; equal to the expanded graph at stated scale |
| **Facade** (view) | underlying machine → quotient for the observer | declared | **informing only**, never authoritative | sound simulation; view digest bound; the observer's decisions depend only on the declared view |

A facade never replaces its underlying machine, never appears in an artifact as if it were the underlying behavior, and always carries the digest of its quotient. That is why it does not violate "no weaker authoritative projection."

## Protocol: observations are answers

An observation is an answer in the existing transcript, one more kind beside Evaluate, Settle, and Choose: `Observe(machine index, view digest, tick) → view state`. The descriptor binds the observed machine, the view, and the tick, so a stale or substituted snapshot is refused as `TranscriptRefused` exactly like any mismatched exchange. The question plan lists, before any run, every observation a machine may request: which machine, which view, how deep.

This replaces my earlier "named host conditions". In the lifecycle driver, `scry-ok`, `weave-ok`, `oracle-ok` become **views of the phase machines' terminal states** (Oracle L16: every phase settles at one FSM terminal), collapsing refusal categories (lossy by design), instead of facts the host invents. The host stays a Maybe-port clock and runner; Rune decides.

## Schema and macros

A schema is not a new evaluator. It is a **Scry-phase machine** from graph to graph: parameters range over closed finite sets, expansion is structural over a finite graph, and the expansion size is computed and bounded before expansion (proposed 4095 states and edges). The canonical IR is the expanded graph; the schema digest is provenance. Surface syntax is left open until the idea is approved.

## Lowering catalogue and the evidence lattice

A lowering is a named, versioned entry in a closed catalogue: `(lowering NAME schema-digest target)`. An unlisted lowering refuses. The **evidence level** of an entry is an element of a bounded lattice:

```text
exhaustive  (top)
compositional    exhaustive on every generator + structural preservation of a bounded composition
corroborated     deterministic corpus and boundary values, not a proof
unqualified (bottom, refused)
```

A composite's level is the **meet** of its parts' levels and its composition's level, computed and sealed in the certificate. `u1`, `u2`, `u8`, and `add8` with carry are exhaustive (2^17 cases). `add32` as four stages is compositional (the stage lemma exhaustive, the composition a bounded structure). A corpus never raises a level, it only corroborates.

## Guards: exact, not conservative

Predicates over a node's states form a finite powerset Boolean algebra; comparisons on a wide integer form an interval algebra closed under meet. Two guards of a compelled state are **disjoint exactly when their meet is bottom**, decidable by the DNF Scry already computes. Revision 1's "conservative prover that refuses what it cannot prove" is withdrawn.

## Step law, bounds, certificate

The step law is `machine-kernel-v1` / Actor Profile v2, one kernel, unchanged. The certificate adds: product width in bytes, cell kinds and function kinds used, schema expansion sizes, lowering entries and their evidence level, facade chain depth and view digests, snapshot width, and steps per input symbol. All are recomputed by every runner. Refusals stay the pre-known set.

## Versioning

`machine-kernel-v1` is frozen. `machine-data-v1` is a successor with its own object kind and its own Oracle L14 entry, added only after review. The domain language is unchanged; D2a and D2b stay rolled back.

## Qualification (oracles that can fail)

1. **Schema expansion**: independent expander (Python), same expanded graph and digest, faults injected (off-by-one range, dropped or reordered edge).
2. **Lowerings**: exhaustive equality on generators; compositional check on wide kinds; faults injected in the compact side (wrong carry, rotate amount, signedness) that the oracle must catch; product lowerings checked by the universal property (each projection is a morphism).
3. **Facades**: the simulation obligation checked on B's table; a lying view (claims a transition B cannot make, or drops a refusal category it declared) must be refused.
4. **Lockstep**: coupled machines equal the synchronous product table on every state vector and every snapshot, in the reference VM and in the engraved image.
5. **SHA-256 as a node graph**, equal to `shasum`, `Finite_input_sha256`, and published vectors (every length across 55, 56, 63, 64, 65; random inputs).
6. **Then** the s-expression printer, Weave, Engrave, Scry, each byte-equal to its OCaml counterpart on the corpus, and the **bootstrap**: stage one compiles the toolchain's Rune source to stage two; stage two compiles it again; byte-identical; OCaml then leaves the build and remains an oracle. A node observing its own containing machine is well defined under lockstep, which is the shape of the fixed point.

## Admission gates

| Gate | How this revision meets it |
| --- | --- |
| Named need | Self-compilation. |
| Total, bounded, certified | Static product width, schema bound, facade depth bound, lockstep; functions are loop-free tables. |
| Profile version | New `machine-data-v1`; nothing Implemented widened. |
| Oracle that can fail | Expander, lowering, simulation, lockstep, SHA-256, and bootstrap oracles with injected faults. |
| L10 one kernel | No evaluator beside `attempt`. |
| L12 Holofractal | Canonical form is nodes; lowerings are faithful and catalogued; facades are declared, sound, and never authoritative. |
| L15 | Every new field is a node construct or an enforced observation answer; none is ignored. |
| L16 | Each phase machine settles at a terminal state; views of them are the facts. |
| Non-Turing | No function spaces, no fixpoints, depth and expansion bounded. |

## Open points for the owner

1. **Confirm "finite completeness without function spaces."**
2. **Lockstep (snapshot) versus interleaved stepping.** Recommended: lockstep.
3. **Is a facade node a state of A that *contains* B (statechart superstate), or a separate literal that observes B?** The text above is written the first way; the plan and kernel differ little.
4. **Evidence for wide integers**: compositional (recommended), or composed of `u8` nodes in the image.
5. **Oracle C08 and L11 text**: amend, or keep the principle in the design and the disclaimer in the claim.
6. **Monad or comonad presentation.**
7. **Schema surface syntax**, deliberately open.
