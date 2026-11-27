# CompilerRune emission feasibility decision — formal/security review v1

Verdict: **DIRECTIONAL CONCUR ON OPTION B / HOLD ON THE CURRENT DECISION BYTES**.

## Reviewed authority

- decision commit: `9f7d3f620a07aca0439f7d2b67c7803f3560afd2`;
- decision contract SHA-256:
  `ccc0482ce071068e22f43344a9201de9461eaafcd0e6a955e6a1b90ea032275f`;
- decision FSM SHA-256:
  `09119d344302003071181a7922853bdb4f15bc65c4d746bbbaae65455ba55b15`;
- Scry IR SHA-256:
  `45f7cf573e65bf4b1ff89033fc1ae1bb3798c4dbfe18eeabf1066598845dd463`;
- governing formal/security feasibility HOLD:
  `0584e5c3246719ca4d83449a975794a4e436ee0b` / SHA-256
  `cdf0932adf1a80a430a7d5231dd8c5d544c40f4b039cbda5c92ceb3f3c391574`.

No implementation, subject, candidate, expectation, or generated artifact was
reviewed.

## Mu decision in plain language

Option A remains lawful, but it is no longer the recommended critical path.
Its apparently small experiment is actually the complete proof: exact
CompilerRune, every positive family, simultaneous peak lifetimes, two independent
certificate evaluators, and adversarial certificate checking. Constructing all of
that before learning whether the compiler fits is close to doing the held compiler
work under the old resource law. It is useful if it falls out cheaply from an
already-complete design, not as the principal unblock.

Option B is the recommended architecture direction because it directly removes the
proven quadratic retained-prefix cost with one public, finite, statically bounded,
affine operation family. It is reusable, does not privilege CompilerRune, preserves
v1/v2, and need not introduce a general mutable workspace. This is a sponsor choice
of direction only. The exact packet cannot yet be ratified because four exact gaps
below make its claimed byte and gate law non-total.

## Exact HOLD conditions

### H1 — zero-copy freeze contradicts the existing bounded-byte codec

The decision stores the builder's four-byte logical length as canonical
big-endian `u32`. Compiler Profile v2 freezes bounded-bytes as a **little-endian**
`u32` count followed by payload. The decision then requires `builder-freeze` to
retype the same region as the existing canonical bounded-byte owner with zero
copies. Those claims cannot all be true for general lengths. A successor must use
the exact existing little-endian prefix or explicitly pay for and bound a canonical
conversion; it may not call the current bytes canonical while changing them.

### H2 — one advertised runtime refusal is unreachable

The source type requires `N <= MaxBuilderBytesV3`. A successful checked append
first requires `L' <= N`; therefore `L' <= MaxBuilderBytesV3` follows. The next
runtime check for `L' > MaxBuilderBytesV3` and its
`ProfileCapacityExceeded(builder-bytes, ...)` outcome are unreachable. Static
`N=Max+1` belongs to type/profile admission, while dynamic `L'=N+1` belongs to the
builder bound. A successor must give each zero/max/max+1 witness one reachable,
typed layer and remove or justify no impossible semantic branch.

### H3 — the critical path is broadened to unrelated projection backends

The assessment says every supported target and Engrave must qualify the primitive
before CompilerRune may consume it. The governing bootstrap expressly excludes
backend/native projection, and the current objective is evaluator/bootstrap
feasibility. Public-language compatibility requires unsupported Smith/target paths
to refuse exactly and requires later target qualification before those targets
claim support; it does not require every backend to become a prerequisite for the
interpreter/bootstrap proof. The successor must separate evaluator admission from
later target support so this tranche does not reopen the Smith/backend program.

### H4 — BSM2 host infrastructure rows are not total

The typed split between `HostProjection` and `SelfEvaluation` is correct. Host
`Passed` and `SourceRefused` can lawfully carry CompilerOutcome and output/refusal
without fabricated RSR1, evaluation, or evaluator counters. However, the packet
also permits host infrastructure refusal using "already-authorized host projection
evidence present at the failing layer" without defining a closed host layer/atom
registry or exact presence combinations. BSM1's infrastructure layers are
self-evaluator layers and cannot be inherited by implication. A BSM2 successor must
either freeze the complete host infrastructure registry/presence/collision order or
exclude such rows and keep that evidence in a separately typed envelope.

## Options and tradeoffs

### Option A — exact current-law fit certificate

Precedent: proof-carrying resource certificates and WCET-style path/lifetime
accounting.

Pros:

- no semantic or version change;
- strongest possible evidence if the complete compiler already exists; and
- its ledger remains useful counterevidence if fit fails.

Cons:

- the certificate is the full proof, not a small probe;
- the emitter has only 8,214 bytes of arena headroom at 8,186 output bytes before
  any compiler state;
- every positive family and simultaneous lifetime must exist before the result is
  decision-grade; and
- compactness work can accidentally specialize the compiler to its fixtures.

Admissible use: a strictly time-boxed opportunistic tranche only if exact source,
output, and full state ledgers are already constructible. Hard exit on the first
missing family, unknown lifetime, or exceeded bound. No smaller subject, raised
ceiling, or refusal substituted for required success.

### Option B — new versioned bounded affine byte builder

Precedent: finite streaming transducers, region-scoped write-once construction,
linear/affine ownership, and static resource reservation. Unlike a conventional
dynamic vector, the complete capacity is admitted up front and no pointer, alias,
resize, or partial value is observable.

Pros:

- changes retained-prefix emission from quadratic to one bounded reservation plus
  linear writes;
- is general public Rune law rather than a compiler privilege;
- preserves non-Turing execution through finite source bounds, acyclic calls, and
  existing bounded folds; and
- creates honest headroom for CompilerRune and later lawful producers.

Cons:

- adds a new evaluator/profile version and a load-bearing affine lifetime law;
- requires independent byte, ownership, refusal, fault, resource, privacy, threat,
  mutant, and restoration qualification;
- does not by itself prove parser/resolver state fits; and
- becomes a general mutable VM if read/seek/overwrite/escape/alias or hidden dynamic
  growth is later admitted.

## Binding recommendation

The sponsor should select **Option B direction: builder only**. That choice should
authorize a corrected candidate-blind design/TEST tranche, not implementation. The
successor must close H1–H4, retain the exact affine/write-once/finite bans, preserve
v1/v2 byte-for-byte, and keep state-fold excluded.

State-fold remains a separate future Mu question. It may be proposed only after a
complete parser/resolver resource certificate proves that the bounded builder is
insufficient and identifies the exact retained-state recurrence. There is no present
authority for hidden reclamation, general mutation, arbitrary workspace state, or a
compiler-only escape hatch.

Option A remains available as nonauthorizing research, but it should not block the
critical path unless its full certificate can be produced within one bounded tranche.

## BSM2 disposition

The BSM2 architectural split is directionally correct:

- HostProjection never fabricates RSR1, evaluation, counters, or saturation;
- SelfEvaluation retains those exact artifacts;
- complete CompilerOutcome remains the comparison subject; and
- BSM1 and BSM2 identities never alias.

It is not design-complete until H4 is closed in a separate content-addressed BSM2
contract/FSM and independently reviewed. BSM2 work is separable from the Option B
builder choice; neither gate implies the other.

## Veto criteria

Formal/security veto remains mandatory for any successor that:

- changes v1/v2 bytes, costs, limits, refusal order, or behavior in place;
- uses a noncanonical prefix while claiming zero-copy canonical freeze;
- includes an unreachable refusal or conflates source/profile admission with runtime
  mutation;
- raises the arena ceiling, narrows required compiler duties, or converts positive
  families into refusals;
- permits hidden allocation/reclamation, clone, alias, read, seek, overwrite,
  partial visibility, callback, native registry, path, file, network, or host parser;
- makes Engrave/Smith/backend completion a bootstrap prerequisite instead of exact
  unsupported-target refusal;
- allows host manifests to name evaluator artifacts or undefined infrastructure
  evidence; or
- opens implementation, corpus success goldens, CompilerRune subject, C0, backend,
  DDC, release, or production before their independent gates.

