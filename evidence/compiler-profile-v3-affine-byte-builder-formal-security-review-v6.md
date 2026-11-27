# Compiler Profile v3 affine byte builder — formal/security review v6

Verdict: **DESIGN GO / EXPECTATION CORPUS, TEST GO, CANDIDATE, AND IMPLEMENTATION CLOSED**.

## Exact authority

- reviewed design commit: `59db276b649d3b4ad797f8b85f6558c92952a599`;
- contract `req/compiler-profile-v3-affine-byte-builder.md` SHA-256:
  `840dc72f41238d3ec9b6f027f3ef7719b6e68e0792214327a36ed7d6f459e409`;
- FSM `fsm/compiler-profile-v3-affine-byte-builder.machine.rune` SHA-256:
  `4c7873dab8617adfcd0de3d7a280319674fcf0c66fa05d97baad01866c4d99be`;
- Scry IR SHA-256:
  `491c455633e7b351328e93dfbdea54ab5d129dcb9356cb1593ca18a5cea72fff`;
- controlling formal/security E4 HOLD:
  `82f07943d98e27ee6a68ef61981abc07845e2f0a` / SHA-256
  `57e59df04c99aa9fe7ad3d3fd1afd7689d138f64e84f23ce506d54345de177bd`;
- aligned independent E4 HOLD:
  `5acb57f41ecfaf298635d47bac2949e6b070b439` / SHA-256
  `7840cdbd5d325e7c593cc31f95dab9a48b92d735fecdb2a3d370b376e656078a`.

No implementation, candidate, expectation corpus, CompilerRune subject, or generated
artifact was inspected.

## Fresh closure verdict

The successor closes E4 with two qualification-only boundaries:

- tag 14 is the generic nonmutating affine transfer during generation validation and
  before acceptance; it preserves the exact lawful current `Ht`, invalidates the
  source generation, quarantines its sole region/slot, and creates no receiver owner
  or value;
- tag 15 is after validation and before receiver handoff; it preserves the same exact
  `Ht`, invalidates source and pending receiver generations, quarantines their one
  shared region/slot, and permits no owner, value, retry, salvage, or reuse; and
- a tag offered outside its exact phase injects no fault and makes qualification HOLD,
  so push/append successor boundaries remain exclusively tags 9–10 and cannot be
  conflated with local binding, slot, branch, fold, or `builder-only` helper transfer.

`Ht` is derivable as the exact lawful current deterministic counter vector immediately
before validation. Validation and handoff alter only protected ownership metadata and
cannot change `H`. The additions expose no generation, region identity, payload, tail,
path, clock, or target data and create no Rune success/refusal, semantic trace, or
public evidence atom. Quarantine remains opaque, permanent for the qualification run,
externally confirmed, nonrecursive, and unable to manufacture a normal terminal.

The successor binds both E4 counterevidence chains and updates the governing FSM from
fourteen version-2 phases to exactly sixteen version-3 phases. E1–E3 remain closed:
atomic all-or-zero byte-work charge, distinct pre/post freeze-retype commitment,
complete lawful counter snapshots, fail-closed quarantine, and sticky inherited
collection saturation are unchanged.

Fresh review found no regression in the capability/codec, affine single-owner law,
zero-copy same-region freeze, aggregate resource and finite-halting proof, refusal
order, privacy, deterministic instrumentation versus external MELT separation,
threat/mutant obligations, or v1/v2 restoration. There is no hidden allocation,
reclamation, capacity increase, semantic narrowing, state-fold, compiler-only escape,
backend authority, or weakened invariant.

## Gate and nonclaims

DESIGN GO permits independent TEST to resume candidate-blind expectation derivation
and freeze the exact models, vectors, mutants, fault schedules, threat/instrumentation
assertions, and restoration evidence required by the controlling charter. It is not
TEST GO and opens no candidate or implementation.

CompilerRune, C0, BSM2, stage manifest, state-fold, Smith, Engrave, backend, target,
VM, DDC, native compiler, admission, release, push, and production remain excluded.
Formal sponsor evidence remains a later admission prerequisite and is neither inferred
nor waived by this DEV design verdict.
