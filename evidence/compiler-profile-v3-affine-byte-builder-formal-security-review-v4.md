# Compiler Profile v3 affine byte builder — formal/security review v4

Verdict: **DESIGN HOLD / CORPUS AND CANDIDATE CLOSED**.

## Exact subject and counterevidence

- design subject: `e15ddd234545b5fa928b733e5cfbdc9c4cdec8c8`;
- contract SHA-256:
  `a808889d9825c832490d8f0f17b0a16b93d3a012cdc27b51f59320bbf6131bea`;
- prior formal/security DESIGN GO:
  `476f8de682bb70e6acd7c4b323a056c88ed2cd48` / SHA-256
  `1cae3ac3dffd0ad753dc4e5bfc7b1e47c5518e1686a330261c59edd6d6b37b62`;
- independent corpus-derivation HOLD:
  `98a665822e815baa4f1adc95e34103d7cac97d82` / SHA-256
  `8d29d70f151593dfdad0dfa31b402c6bd02506779428db3dc1ceec3aad82ddc4`.

Candidate-blind expectation derivation revealed two exact protected-fault/counter
ambiguities not visible at the prior design review. Prior GO is superseded as PASS;
all other reviewed design law remains counterevidence-quality but cannot authorize a
corpus seal.

## E1 — tag 5 straddles the atomic byte-work charge boundary

`B_r` increments only after complete `delta` precheck and one all-or-zero atomic work
charge. Fault tag 5 currently combines byte-work precheck and charge infrastructure
fault. It therefore cannot determine whether the protected terminal snapshot has:

- precharge `B_r` unchanged; or
- successful full charge followed by prewrite fault, `B_r += delta` and `M_r`
  unchanged.

The successor must give those sides distinct closed phases/dispositions or otherwise
freeze an equivalent exact split. Partial `0 < charged < delta` is forbidden. Neither
phase produces a Rune result; any live owner is invalidated and its region quarantined.

## E2 — tag 10 straddles the freeze commit boundary

`C_r` and `F_r` increment after zero-copy freeze retype logically commits. Fault tag 10
currently combines freeze retype and immutable-owner handoff. It cannot determine
whether the protected terminal snapshot has:

- pre-retype fault: `C_r` and `F_r` unchanged; or
- post-retype-commit/pre-handoff fault: `C_r` and `F_r` incremented, with the pending
  bounded value invalidated/quarantined and no visible value.

The successor must split or equivalently totalize both sides of the commit boundary.
No fault may publish bounded bytes, reuse the region, decrement accounting, translate
to a Rune refusal/success, or recursively repair evidence.

## Gate

A narrow immutable design/FSM successor and fresh independent reviews are required
before expectation corpus freeze. No corpus, TEST GO, candidate, implementation,
CompilerRune, C0, BSM2, state-fold, Smith/backend, DDC, admission, release, or
production authority opens from this review.

