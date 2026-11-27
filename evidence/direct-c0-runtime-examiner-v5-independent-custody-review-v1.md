# Direct-C0 runtime examiner v5 — independent custody review v1

Status: **HOLD for examiner implementation.** No implementation draft was inspected or
executed. This review is limited to the immutable examiner TEST design at commit
`8f251a10102c0a2029d0231479a9b7e3de725837`.

## Exact subject and authority

- examiner subject commit: `8f251a10102c0a2029d0231479a9b7e3de725837`;
- charter `req/direct-c0-runtime-examiner-v5-independent-test-charter.md`, SHA-256
  `c9f4a7057bb1b41abc8a9f616e9d04a6e345daf9d0b89e51ae1d6238dbbb490d`;
- normative FSM `fsm/direct-c0-runtime-examiner-v5-independent-test.machine.rune`,
  SHA-256 `fb9a3069b52b4474ab0593ecb9eac13a09c7eff689f57946d1f8d19ef3baf522`;
- nonnormative GO-spine
  `fsm/direct-c0-runtime-examiner-v5-independent-test-go-spine.machine.rune`, SHA-256
  `5a3471a9079aec68af346eff1f5167f486cb94916f6c14b3a00efcf5b3124621`;
- shared Boolean profile commit
  `2d4e3406be08b107f71323a512045da85fdb3471`;
- physically split TEST V3 authority commit
  `d4288f7a22b94a88c19310667daba1273f80575c`.

The quarantined implementation draft, candidate/provisional source, and generated
outputs were not inspected. No executable, verifier, adapter, candidate, build, or
test was run.

## Concurrences

The subject preserves the controlling laws in these respects:

1. Identity freezes before any examiner execution. Public profile/manifest and exact
   A/B DCTREE5/DCJ5 bytes are consumed before the sealed capability.
2. An equal DCA5 at stage `08`, with both ordinals `ffffffff` and zero difference
   digests, is required before the single-use port-`03` reveal. Missing, early,
   duplicate, stale, or replayed capability terminates without advancement.
3. Public TEST authority contains six ordered subjects but no sealed expectation;
   sealed expectations, operations, fixtures, verifier values, and receipts remain
   unavailable to A, B, seed, and stage 1.
4. The 284-frame success order is finite and exact. DCK5 counter order, DCTREE5,
   DCCARGO5, DCBUILD5, six DCS5 stage-1 comparisons, chained DCX5 events, and final
   DCC5 are consumed under the version-5 profile rather than redefined.
5. GO-quarantined, held-quarantined, and infrastructure-held have no outgoing edge.
   No retry, repair, replacement, admission, promotion, or self-hosting authority is
   present.

These concurrences are not implementation authority because the following custody
cycle is material.

## X1 — preterminal evidence tree requires its own future terminal (HOLD)

The success order seals the port-`07` evidence-owner DCTREE5 and reaches state
`evidence-sealed` before port `08` emits DCC5 and the final DCX5 event. However, the
charter's “Exhaustive observations” section requires that same evidence-owner tree
to bind the examiner “transcript, and terminal receipt.” Its complete-transcript law
also says the terminal DCX5 is last and binds DCC5.

This cannot refine the shared profile acyclically:

- DCC5 contains `Digest32(examiner_tree_or_Zero32)`;
- the proposed examiner tree contains the later DCC5 terminal receipt; and
- if “transcript” means the complete transcript claimed by the charter, it also
  contains the final DCX5 whose input/output binding contains DCC5.

Thus the port-`07` tree would have to be complete before port `08` while containing
bytes that do not yet exist, and its identity would be a hash preimage containing
that same identity through DCC5. Neither the profile nor TEST V3 authorizes a
fixed-point identity, placeholder, mutation-after-seal, or a second meaning of
“examiner tree.” Any such implementation choice would redefine custody or the
version-5 receipt law.

### Binding closure condition

A successor must state one exact acyclic ownership split. The port-`07` examiner
tree may bind only artifacts and the transcript prefix that exist before settlement;
DCC5 and the final DCX5 must be emitted afterward into a distinct already-authorized
terminal evidence owner, or the shared profile itself must mint a new noncircular
codec and order. It must also define exactly whether “transcript” at port `07` is the
preterminal prefix. No implementation may infer or repair this choice.

## Verdict

**HOLD for examiner implementation.** Capability ordering, candidate blindness,
DCA5-before-reveal, three absorbing terminals, quarantine/no-retry, and verbatim
codec consumption otherwise concur. The HOLD is narrow: resolve X1 in immutable
authority, obtain fresh independent custody review, then implementation comparison
may begin. No candidate/source/admission/Mu gate is opened by this review.
