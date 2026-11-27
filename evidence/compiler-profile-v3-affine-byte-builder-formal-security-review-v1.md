# Compiler Profile v3 affine byte builder — formal/security review v1

Verdict: **DESIGN HOLD / CANDIDATE AND IMPLEMENTATION CLOSED**.

## Exact subject and review boundary

- design commit: `528c75d42bc45b9a4598513bcbc2233598db6d68`;
- contract `req/compiler-profile-v3-affine-byte-builder.md` SHA-256:
  `680b9f248de2bca38e9a7dbce4a768669741f3720ab9f4756124feb169154682`;
- FSM `fsm/compiler-profile-v3-affine-byte-builder.machine.rune` SHA-256:
  `d93e899d5c7a68e5b2798aaa97aa321e1c460581b7a97cc3a4d4112d4d4f0c9a`;
- Scry IR SHA-256:
  `91b6428204a5d92a9fbe06c69fc752f6eaa09416053266b13b67c9f1e2d7f3dd`.

The committed FSM independently Scry-checks. No implementation, candidate,
CompilerRune subject, design-dependent TEST corpus, or generated artifact was
inspected. The review is from frozen public authority and does not reuse a prior PASS.

## Materially sound design shape

The design is directionally strong and materially closes the intended architecture:

- a unique Fabric-v3 root and exact one-row 54-byte capability manifest whose hash
  independently reproduces;
- one public direct affine builder type, four operations, two closed refusal atoms,
  and a builder-only internal helper boundary;
- canonical little-endian bounded bytes, zero-copy freeze, private unused tail, no
  second buffer, and unchanged v1/v2 law;
- exact owner creation, move, branch/fold/helper transfer, consume, and freeze rules;
- static multi-root counting and checked aggregate slots/bytes/work across sequences,
  branches, acyclic calls, and bounded folds without reclamation;
- one preauthorized creation event per executed empty, finite acyclic halting, and no
  state-fold, dynamic growth, ambient allocator, compiler privilege, backend, or
  target leakage;
- deterministic transition counters separated from external clock/scheduler MELT;
  and
- strong candidate-blind threat, mutation, fault, privacy, instrumentation, lift,
  restoration, and nonclaim obligations.

These closures do not waive the four derivability blockers below.

## D1 — the design cannot supersede two exact decision laws

Frozen decision authority `592bb4f331c79567a521ac93206dc69c2dae79d4`
requires fixed-width semantic builder trace events containing a region-generation
digest and defines checked builder-length overflow as public
`FormulaOverflow(builder-length, ...)` refusal.

The design instead adds no semantic builder trace or trace capacity, correctly keeps
generation out of public evidence, and treats checked length overflow as unreachable
counterevidence/HOLD because admitted operands are at most `u32::MAX` and addition is
in `u64`.

The new privacy and reachability choices are recommended, but a child design cannot
override its exact parent authority by saying it is superseded. A content-addressed
decision successor with fresh independent GO must remove the semantic generation
trace and unreachable FormulaOverflow branch before this design can receive GO.
Alternatively the design must implement the older exact law, which is not
recommended. TEST cannot select between conflicting authorities.

## D2 — exact builder work omits charged refused attempts

The design defines:

```text
BuilderWork(r) = E_r + M_r
```

where `E_r` is successful builder operations and `M_r` is successfully committed
payload bytes. Evaluation separately charges every builder expression node before
depth/children/checks and retains that charge on refusal. Therefore a push attempted
at `L=N`, a parent whose later child refuses, and any other post-node-charge terminal
consume work absent from `E_r+M_r`.

The successor must distinguish at least attempted/charged builder nodes, committed
builder transitions, charged payload bytes, and committed payload bytes. It must give
exact success, child-refusal, bound-refusal, work-refusal, and qualification-fault
equations so conservative proof, evaluation record, and hooks agree at every
terminal. No average/final-only accounting is admissible.

## D3 — qualification hooks lack exact increment boundaries

The eight hook names are appropriately nonsemantic, but their transition laws are not
total. `builder_operations_attempted` is undefined for a parent whose child refuses;
`builder_operations_committed` does not say exactly which empty/push/append/freeze
logical commit increments it; `builder_payload_bytes_committed` is ambiguous across
payload write, prefix commit, owner-generation commit, and injected physical fault;
and `builder_bound_refusals` is not explicitly restricted to the admitted dynamic
post-child `Lnext>N` boundary.

Each counter needs one exact increment point, inclusion/exclusion of every refusal and
fault phase, checked overflow behavior, and terminal value. Rates and latencies remain
external variable MELT and need no canonical bytes.

## D4 — the protected physical-fault disposition is incomplete

The design totalizes faults between payload and prefix writes as quarantine, but its
required qualification schedule also names region reservation/initialization,
generation validation, helper transfer, after prefix commit, successor-owner commit,
freeze retype, cleanup, settlement, and tail handling. The law does not assign every
boundary exactly one protected disposition such as no region, unchanged live owner,
quarantined nonreusable region, authoritative frozen value, or completed settlement.

This matrix is external qualification/custody law, not a new Rune result or refusal.
It must preserve no partial visible value, no reuse after uncertain mutation, no
semantic retry/translation, and one exact boundary at which a completed logical
transition becomes authoritative. TEST must be able to derive fault expectations
without inventing product semantics.

## Gate and nonclaims

The successor must bind this review and the independent design HOLD, close D1 through
D4, and receive fresh independent review. The TEST charter also remains held for its
own successor and cannot seal design-dependent corpus bytes against this subject.

No candidate, implementation, evaluator change, CompilerRune, C0, BSM2, stage
manifest, state-fold, Smith, Engrave, backend, target, DDC, admission, release, push,
or production authority opens from this review. Formal sponsor evidence remains a
later admission gate and is neither inferred nor waived by DEV work.

