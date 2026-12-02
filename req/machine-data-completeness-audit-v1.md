# Machine Data: categorical completeness and bounded lattice closure (audit v1)

Status: **audit of the design and of what is implemented, 2026-12-02.** It answers two questions the profile makes and the Oracle (C08, L11) disclaims proving in full: is the structure finitely complete in the categorical sense without function spaces or fixpoints, and is every lattice the design relies on a bounded lattice that its operations leave closed. Every claim below is marked **[tested]** (an exhaustive or differential oracle that can fail runs in `make test-completeness`), **[implemented]** (in the toolchain, covered by another test), **[designed]** (in the FSMs and the surface, not built) or **[deferred]**. Where it is only analogy it says so.

## 1. The category

Objects are nodes (finite sets of states); morphisms are total maps; a machine step is a morphism from the total state to the next total state and an output. The control graph generates a free category: a path is a composite, `keep` (an empty entry list) is the identity, and path concatenation is associative with the empty path as unit [designed, and the refinement bound already uses it].

| Structure | Required for | Where it lives | Status |
| --- | --- | --- | --- |
| **Terminal object** (empty product) | finite limits | a component of `(u 0)` or `(enum a)`: one state, zero bits; the empty product is the unit of the packed encoding | the packed laws cover width 0 and the empty product [tested]; `(u 0)` is allowed in the surface (finding F5, decided) |
| **Binary products** | finite limits | the components of a machine; the packed bit string | bijection, injectivity, projection as a slice, concatenation as a monoid homomorphism, associativity, unit and refusal of every non-canonical form [tested, reference; the Weave implementation is to be differential-tested against it] |
| **Equalizers** | finite limits | a guard: the interval Boolean algebra over one scrutinee; an equality of two components is an atom into a `u 1` component followed by a case on it (two steps) | the algebra is closed under meet, join and complement with canonical form [tested, reference] |
| **Pullbacks** | finite limits | derived (product then equalizer), never a separate form | follows from the three above |
| **Finite limits, so completeness** | the profile's principle 3 | the three rows above | **holds** for the exposed fragment |
| **Initial object** (empty sum) | finite colimits | an uninhabited node is **refused as a component**: a product containing it has no instance. It appears only as the empty case analysis | absent by design, documented |
| **Binary coproducts** | finite colimits | `(enum ...)`: a sum of units. A sum with a payload (option, result) is a tag component plus a payload component with a canonical-zero invariant, **not** a first-class form | [deferred] to a successor; domain-native-v1 already has options and results in its own profile |
| **Coequalizers** | finite colimits | the quotient of a refinement body onto its coarse edges (Level 2b); Level 2a decides the exit map exactly | [deferred] |
| **Finite colimits, so cocompleteness** | | | **partial**: sums of units only |
| **Exponentials and fixpoints** | the lambda calculus, Turing completeness | none: no function value in the object, `for` and `use` are bounded and acyclic, schemas are first order, atoms are depth one, a run halts within the certificate | absent by design [tested: the generator, refinement and replay oracles each refuse the opening] |
| **Associativity and unit of the product** | monoidal structure | `pack(a ++ b ++ c)` equals the concatenation in any bracketing, and the empty tuple is the unit | [tested] |

So the honest claim is: **the design is finitely complete (all finite limits) and only partially finitely cocomplete (sums of units; coequalizers and payload sums deferred), with function spaces and fixpoints refused on purpose.** The profile says "finite categorical completeness", which is exactly the limits half; this audit makes the colimit half explicit so it is never read as claimed.

## 2. The lattices

| Lattice | Carrier and order | Bottom | Top | Meet | Join | Used for | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **Capability** (`permits`) | subsets of the four verbs, plus an absent clause meaning unbounded; inclusion | `(permits)`, the empty set | absent (equal as a denotation to all four verbs) | intersection, with the top as identity | union, with the top absorbing | the scope fold: a child never widens its parent; an edge effect must lie in the meet | meet [implemented and differential-tested on nested machines against the reference]; the law set [tested] |
| **Tier** | bool < maybe < mu | bool | mu | minimum | maximum | a gate's tier is the join over its literals | join [implemented]; laws [tested, reference] |
| **Groundedness** | quantum < designed < observable < derived < axiom | quantum | axiom | minimum | maximum | an entry's computed fidelity phase is the meet over its grounds | fold [implemented, `evidence_fold.py`]; laws and fold monotonicity [tested, reference] |
| **Cost** | naturals up to the certificate bound; sequence adds with saturation, choice takes the maximum | 0 | the bound, where saturation is a refusal | minimum | maximum | per-attempt cost and the refinement work bound | sequence is a monoid with unit 0, distributes over choice, never shrinks, and the bound absorbs [tested, reference]; implementation [designed] |
| **Guard** | finite unions of closed intervals over `[0, 2^N)`, canonical sorted and merged; inclusion | empty | the full interval | intersection | union | the case partition of a scrutinee | a Boolean algebra: closed, distributive, complemented, De Morgan, canonical [tested, reference]; implementation [designed] |
| **Expansion counters** | naturals up to 4095 forms, 16384 iterations, depth 3 and 4 | 0 | the cap, where reaching it is a refusal | | | the generator bounds | [implemented, tested by `make test-expand`] |
| **Exit partitions** | partitions of a body's terminal states under refinement | the discrete partition | the single block | common refinement | coarsest merge | the quotient of a refinement (Level 2b) | [deferred] |

All three of the orders the profile names stay distinct and are never conflated: the truth order, the information order and the groundedness order. Quantum is a design coordinate and not a fourth tier of the Boolean rail.

## 3. Findings

| # | Finding | Disposition |
| --- | --- | --- |
| F1 | **`(permits ...)` silently dropped any atom it did not recognize.** `(permits frobnicate)` became the empty capability and `(permits read frobnicate)` became `(permits read)`, with no refusal, so a typo narrowed a bound unannounced. This broke the rule that a populated field is enforced or refused and never ignored. | **Fixed.** An unknown verb, a repeated verb and a non-atom are typed refusals. The corpus used `permits` once, so nothing else changed. Pinned by the differential test and by faults that put the drop back. |
| F2 | The capability lattice is over verbs only. The domain in `(reads domain)` is not bounded by `permits` (the depth-zero grant of ADR-0191). The Level 3 effect set is therefore a finite subset of verbs times domains whose verb component alone is bounded by scope. | Documented. A bound on domains is a separate, deeper grant and is **deferred**. |
| F3 | The top has two spellings: no `permits` clause, or all four verbs. They are equal as denotations. | Documented: the lattice is over denotations, and the law checks compare denotations. Nothing in the object depends on the spelling. |
| F4 | An entry with no grounds is `quantum`, which is **not** the empty meet (that would be the top). It is the dominance rule: an ungrounded support makes the whole quantum. | Documented and tested explicitly (`an ungrounded entry is the top` is a caught fault). |
| F5 | A component of one state (`(u 0)`, a terminal object) is needed for the limits to be complete and is harmless. The surface says `(u N)` up to 64 and does not say whether 0 is allowed. | **Decided 2026-12-02: `(u 0)` is allowed** (N runs from 0 to 64) and `(enum a)` is equally terminal; an empty `(enum)` stays refused. The packed laws already cover width 0 and the empty product. |
| F6 | Payload sums, coequalizers and the exit-partition lattice do not exist. | **Deferred**, now stated, so cocompleteness is not read as claimed. |
| F7 | The cost sum can exceed its bound. | Specified: costs and bounds are fixed-width, the sum is checked, and a sum above the bound refuses at Weave, so the bound is the top and saturation is a refusal. The reference saturates and the law is tested. |
| F8 | A guard is closed under every Boolean operation **within one scrutinee** only. A conjunction across components is not expressible. | By design: a case is the elimination of one sum, and a nested decision is another control state. A restriction, not a gap. |
| F9 | The interval algebra and the packed encoding exist only as reference definitions. | They are the oracle the Weave implementation must match; the Level 3 implementation order already puts that comparison in step 3. |

## 4. How it is checked

`make test-completeness` (`src/ocaml/test/run_completeness_v1_tests.sh`):

1. every structure in section 2 and the packed product satisfy their laws exhaustively over small carriers;
2. twelve injected faults in the reference (a union for a meet, a top that does not absorb, a tier join by minimum, an ungrounded entry at the top, an evidence meet by maximum, a non-saturating cost, unmerged adjacent intervals, a lost last complement segment, an accepted padding bit, an accepted index at its count, a width other than `ceil(log2)`, an accepted wrong length) are each caught;
3. Scry's capability fold agrees with the reference on 400 generated nested machines, and an unknown, repeated or non-atom verb refuses;
4. four injected faults in Scry's capability fold are caught.
