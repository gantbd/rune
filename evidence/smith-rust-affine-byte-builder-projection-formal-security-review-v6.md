# Smith Rust affine byte-builder core projection — formal/security review v6

Verdict: **DESIGN GO / TEST AND IMPLEMENTATION REMAIN CLOSED**.

## Exact subject

- reviewed successor:
  `f9ded69831248e4dca0963e4c9416652d1c5f3bc`;
- contract SHA-256:
  `6abf91f760d5bd8dd9f9e88dc07c27588ddfcb9565ce1ddbfca8f3825a3a31a4`;
- unchanged FSM SHA-256:
  `75dbfdf0a71d3353fe42bba309e1418ca632adb8f932f1b72fdef801252c9ff6`;
- independently reproduced unchanged Scry IR SHA-256:
  `9a1130583f6adfd51b7f23fe88533e37dd9373a3b6f77112a66f4a1c036d47ee`;
- controlling Q7 HOLD:
  `0ecb9c0b8f835e21c67ef5f2fe9f52be875761d8` / SHA-256
  `a2b87fbd5d63877ce845077d9a069e42ee0af0273df22b56bb24f75eab59f929`.

The successor is a direct child of the controlling HOLD. Contract and FSM hashes
reproduce, Scry accepts and reproduces the reported IR, and `git diff --check` is
clean. No candidate, implementation, generated Rust, TEST expectation, or restoration
execution was inspected.

## Q7 closure

The successor makes the inherited type constructors exact and disjoint:

```text
T(n)=R(10,n,[]) for the closed scalar registry
NT(n)=R(14,n,[]) for admitted named types
CountersType=NT(BuilderCountersV1)
RefusalType=NT(BuilderRefusalV1)
```

`u8` and the other admitted scalars retain tag 10. `BuilderCountersV1` and
`BuilderRefusalV1` now use tag 14, matching the frozen Rust target schema. The
`BuilderOutcomeV1` fields and all constructor uses therefore derive one well-typed
RAST1 without a new node, helper, renderer, or target primitive.

## Non-regression and gate

The change is typing-only. R1–R4 remain closed; typed overflow, semantic
`BoundExceeded`, Scry/Smith separation, BBR/RTR/BBE ownership, shared-prefix lifetime
and zero-copy behavior, exact counters, unsupported-form hard refusal, bounded
halting, restoration separation, and all no-weakening/nonclaim boundaries are
unchanged.

The exact successor receives **DESIGN GO**. This is nonopening: TEST,
implementation, candidate generation, generated artifacts, restoration execution,
admission, release, push, and production remain closed. This review authorizes no
handwritten Rust, Rune/Scry/Smith modification, helper/refactor, backend,
CompilerRune, C0, BSM2, state-fold, DDC, expanded campaign, or semantic broadening.
