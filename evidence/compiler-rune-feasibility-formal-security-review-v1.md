# CompilerRune feasibility — formal/security pre-review v1

Verdict: **FEASIBILITY HOLD / OPTION A FIRST WITH A HARD EXIT / OPTION B ONLY AS A NEW EXPLICIT LAW**.

## Exact authority and reproduced lower bound

- evaluator-v1 SHA-256:
  `87cb5b3e687c5f4c9f73998a4786c14bee2a82dda370664e7247679e4126bc1a`;
- compiler-profile-v2 SHA-256:
  `17b41c37e400ec1f1149abf5cd10c1bb1c3f5305016cc9e6da56ebc475d818bb`;
- compiler-byte-substrate-v1 SHA-256:
  `0fdd1ab6c94eac5208594a2cae7b875a9303531ceec6a8e1b7fb0a91d0a51b65`;
- compiler-bootstrap-v2 SHA-256:
  `302d2f658e07d3e80aba8435286bd006ea577aac13ad9a425a476cbff77085fa`;
- independent feasibility packet commit:
  `0e096caef5b4ba1637947883e3be8ea3c0a57ef1` / SHA-256
  `c2518792f77d9c923de81e059210d3de8e7d16fce97cf893a2ea62e50314c740`.

Evaluator v1 appends every completed expression value and every fold-item binding to
one monotonic arena, with no reclamation. A bounded-byte value of length `i` occupies
`4+i` arena bytes. For the smallest current fold emitter that starts empty and whose
body is `bytes-append(slot(acc),slot(item))`, iteration `i` retains:

- item binding: `1`;
- evaluated accumulator slot: `4+i`;
- evaluated item slot: `1`;
- completed appended accumulator: `4+i+1`.

The initial empty value occupies 4 bytes and the completed enclosing fold appends one
final `4+M` value. Therefore:

```text
A_emit(M)
  = 4 + sum(i=0..M-1, 1+(4+i)+1+(4+i+1)) + (4+M)
  = M^2 + 11M + 8

S_emit(M) = 1 + 4M + 1 = 4M + 2
```

At the immutable 64 MiB arena ceiling:

```text
A_emit(8186) = 67,100,650; 8,214 bytes remain; slots = 32,746
A_emit(8187) = 67,117,034; exceeds by 8,170 bytes; slots = 32,750
```

The arithmetic and threshold reproduce exactly. This excludes source arguments,
tokens, parse nodes, declarations, name/type/call resolution, resource proof state,
lookup intermediates, lineage, output traversal, and other expression results. Thus
8,186 is an upper bound for this emitter in an otherwise empty invocation, not a
practical compiler-output allowance.

The result is not a universal impossibility proof: a different public construction
could have a different recurrence. It is a conclusive HOLD on assumed compactness and
on freezing success expectations without an exact construction/resource certificate.

## Precedents

The applicable precedents are proof-carrying resource certificates and WCET-style
path accounting for Option A; and finite streaming transducers, affine/linear
ownership, region-scoped state, and write-once bounded builders for Option B. None
permits an implicit allocator optimization to change the language's visible resource
law. Physical efficiency is admissible only when the Boolean lifetime, cost, refusal,
and trace semantics are public and independently testable.

## Option A — exact compact certificate under current law

Option A freezes a complete CompilerRune subject that uses only the currently admitted
v2 algebra, then derives a machine-checkable resource certificate before corpus
success goldens or evaluator implementation open.

Required proof obligations:

1. exact CompilerRune source, canonical fabric, and emitted payload bytes, lengths,
   digests, and source-to-fabric derivation;
2. a constructive expression-level arena/slot/work/depth/call recurrence for every
   successful CompilerRune, HeldOutRune, metamorphic, and accepted HostCompile family;
3. peak-live totals including decoded CompilerInput, all fold-item bindings, token and
   flattened parse state, declaration/name/scope/type/codec/function/call-graph tables,
   lookup intermediates, resource proof state, lineage, emitter, final fold copy, and
   output traversal;
4. exact zero/max/max+1 traces and first-refusal order for bytes, slots, work, depth,
   calls, source, result, and collection bounds;
5. one lexicographic halting measure covering source cursor, finite tables, acyclic
   calls, folds, resolver passes, emission, and every refusal path;
6. generality evidence: changed names, declaration order, equivalent decomposition,
   added unused declarations, boundary-sized values, and HeldOut structures must follow
   the same law; no source digest, identity, shape allowlist, or frozen-fragment match;
7. two independent certificate derivations with exact trace agreement; and
8. a proof that every required positive subject fits with nonzero headroom after all
   compiler state, rather than merely satisfying `M<=8186`.

Pros:

- preserves the current language, evaluator, cost model, and refusal law;
- cheapest valid way to learn whether a genuinely compact compiler already fits;
- produces exact measurements useful even if it fails; and
- adds no new lifetime or aliasing TCB.

Cons:

- likely leaves little headroom and may be brittle under ordinary compiler growth;
- proving one small HeldOut subject does not prove the full compiler or accepted
  success family;
- parser/resolver state may independently remain quadratic; and
- source contortions made solely to fit risk accidental specialization.

Hard exit: Option A fails immediately if the exact emitted payload exceeds the proven
current-law limit, any full peak trace exceeds a frozen bound, any positive family is
omitted, or compactness depends on semantic narrowing/specialization. Raising limits,
dropping required duties, or converting a required success into refusal is not an
Option A repair.

Recommendation: run Option A as one bounded design/certificate tranche because it is
the least-authority experiment. Do not freeze success goldens until it passes in full.
If it cannot produce the complete certificate, stop rather than iteratively shrinking
the claim.

## Option B — minimal versioned bounded bulk/state-fold law

Option B is admissible only as a new profile/fabric and cost-model authority; v1 and v2
remain byte-for-byte and behaviorally immutable. It must address the measured cause,
not grant a compiler-specific escape hatch.

The smallest first design is a finite write-once bounded-byte builder/transducer:

- read-only finite input and strictly advancing index;
- exact declared output maximum reserved before execution;
- write-once append in authored order, no read/index/seek/overwrite of partial output;
- partial builder is affine, cannot escape, alias, enter a value, cross a call, or be
  observed by source code;
- one finalize operation creates the sole canonical bounded-bytes value;
- max+1 refuses before the write and exposes no partial result;
- exact per-step work charge plus public builder reserved/live/committed counters;
- checked arithmetic and a closed zero/max/max+1/overflow refusal order; and
- an exact peak formula covering input, constant-size step temporaries, builder
  reservation/live bytes, finalized value, and output traversal.

If a constructive parser/resolver certificate then proves that growing immutable state
still exceeds the arena, a separately justified bounded state-fold may add affine
iteration-local replacement. Its prior state and temporaries become dead only at one
explicit transition after the next state is fully validated. Escaped references,
nested state folds, callbacks, arbitrary mutation, random access, IO, concurrency, and
unbounded state refuse. Reclaimed bytes/slots and high-water marks must be visible in
the deterministic trace. This second facility must not be added speculatively merely
because conventional compilers normally use mutable tables.

Pros:

- directly changes quadratic retained-prefix emission to an explicit linear bounded
  construction;
- reusable for any lawful program rather than CompilerRune alone;
- retains finite, deterministic, non-Turing execution when carefully closed; and
- creates honest capacity for future compiler growth.

Cons:

- expands the public language/evaluator TCB and demands a new version, codec, cost
  model, oracle, mutants, and restoration proof;
- affine lifetime and failure atomicity are load-bearing and easy to weaken;
- bulk emission alone may not solve parser/resolver state pressure; and
- an overbroad state workspace would drift toward a general mutable VM.

## Veto criteria

Both options are vetoed by any of the following:

- raising the 64 MiB ceiling or relying on more host memory without changing the
  quadratic proof;
- forcing CompilerRune below a size target by dropping parser, resolver, type/resource
  proof, lineage, hostile/refusal, held-out, or fixed-point duties;
- source-identity allowlists, prebuilt fragments, templates, caches, private IR,
  compiler-only intrinsics, host parser/emitter passes, callbacks, files, or network;
- hidden arena reclamation, allocator elision, copy-on-write, mutation, aliasing, or
  chunking absent from the public resource trace;
- changing v1/v2 cost, arena, codec, refusal, or saturation behavior in place;
- partial output on refusal or a builder/state value that escapes its finite region;
- a certificate derived from candidate behavior, a single friendly subject, final
  retained size, average size, or host heap use instead of exact peak live state;
- TEST-authored semantic implementation or design-authored expected bytes; or
- normalizing disagreement, narrowing required success, or treating resource refusal
  as proof of compiler functionality.

## Decision

Current status remains HOLD. Option A is the recommended next bounded proof attempt;
Option B is the recommended nonweakening fallback if and only if Option A fails with a
complete counterexample. Within Option B, bulk write-once construction precedes any
state-fold proposal; state replacement requires its own demonstrated parser-state
need.

Neither option authorizes implementation, corpus success freeze, evaluator amendment,
CompilerRune, candidate inspection, stage execution, DDC, backend, release, or
production work.
