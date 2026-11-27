# CompilerRune emission feasibility decision — formal/security review v4

Verdict: **DESIGN DECISION GO / RECOMMEND OPTION B BUILDER ONLY**.

## Exact authority

- reviewed commit: `592bb4f331c79567a521ac93206dc69c2dae79d4`;
- contract `req/compiler-rune-emission-feasibility-decision-v1.md` SHA-256:
  `c97c17f041e02528e88cbd5da5c5750f8f0d27f02aad2cf3c1f9dcc174492c33`;
- FSM `fsm/compiler-rune-emission-feasibility-decision-v1.machine.rune` SHA-256:
  `710455e91ee798b61fbf68e5daef1a2a29e134cc32cb1018a241317573368d13`;
- Scry IR SHA-256:
  `8431c9161975715526f3ebd4fd2fd3f14ad53cb0aac39569437c234f6ac0ae33`;
- governing feasibility review:
  `0584e5c3246719ca4d83449a975794a4e436ee0b` / SHA-256
  `cdf0932adf1a80a430a7d5231dd8c5d544c40f4b039cbda5c92ceb3f3c391574`;
- prior formal/security HOLDs:
  `e35eb13848b0f42450f3ea38923f2c64eae95cbf`,
  `b41f2bd`, and `b9e688e`.

The invalid reported expansion
`80ddb22d9cce3c6ca8bd5b8c78ec2febad5f9b60` remains rejected and has no
authority. No implementation, candidate, CompilerRune subject, expectation, or
generated artifact was inspected.

## Fresh closure and non-regression

The final successor closes every material decision-level finding:

1. the exact `M^2 + 11M + 8` emission lower bound and 8,186/8,187 threshold remain
   unchanged and correctly framed as counterevidence to assumed compactness, not a
   universal impossibility theorem;
2. Option A remains lawful only with the complete candidate-independent fit
   certificate, all positive families, simultaneous lifetime peaks, exact boundaries,
   two independent evaluators, and adversarial certificate checking;
3. Option B is a fresh evaluator/profile version with one public affine, write-once,
   statically bounded byte builder and no state-fold;
4. the builder prefix is the existing canonical little-endian `u32`, preserving
   zero-copy freeze into existing bounded bytes;
5. `1 <= N <= MaxBuilderBytesV3 <= 4294967295`; a logical empty result is
   `builder-empty<1>` frozen to legal `(bounded-bytes 1)`, while `N=0` is an outer
   admission refusal;
6. static type/profile maximum refusal and dynamic `L' > N` builder refusal are
   distinct reachable planes with no impossible second runtime maximum branch;
7. bootstrap qualification depends on Scry, Invoke, and the two independent evaluator
   models only; Engrave, Smith, backends, and target projections are later gates and
   unsupported targets hard-refuse;
8. HostProjection admits only canonical Passed or SourceRefused and never fabricates
   RSR1, evaluation, evaluator counters, saturation, or infrastructure outcomes;
9. actual HostCompile inability is separately typed external qualification evidence
   only and produces neither BSM2 nor BSR2; and
10. BSR2 is exclusively the closed structural refusal for attempted BSM2 construction
    or decoding and has no host tool, transport, or harness-failure atom.

The last change is wording-only and makes two previously ambiguous evidence channels
disjoint. The contract and FSM hashes independently reproduce, and the immutable diff
is clean.

## Sponsor-ready recommendation

Choose **Option B: one fresh-version bounded affine write-once byte builder, with no
state-fold**.

Why: Option B directly removes the proven quadratic retained-prefix emission cost,
is available to every lawful Rune artifact rather than privileging CompilerRune,
keeps execution finite and statically reserved, and preserves v1/v2 exactly. Option A
is not the shorter critical path: its admissible experiment is the complete
current-law compiler/resource certificate and every positive-family simultaneous
peak proof.

Tradeoff: Option B adds a new public evaluator/profile law and therefore requires an
independent candidate-blind contract, TEST charter, byte/resource/lifetime models,
mutants, threat/privacy analysis, instrumentation, and restoration before any
implementation. The decision GO authorizes that next design/TEST tranche only.

Option A may continue as time-boxed nonauthorizing research if its complete
certificate can be produced without delaying Option B. A failure of Option A is
counterevidence, not permission to narrow the compiler or raise limits.

## Binding nonclaims and vetoes

This GO does not authorize implementation, evaluator amendment, CompilerRune,
subject/golden freeze, C0, BSM2 admission, Smith, Engrave, backend work, DDC, release,
or production. Human Mu selection remains an external immutable receipt.

Any downstream design is vetoed if it changes v1/v2 bytes or behavior, raises a
ceiling, narrows required CompilerRune duties, converts required success into refusal,
permits hidden allocation/reclamation, exposes partial bytes, admits clone/alias/read/
seek/overwrite/escape, adds state-fold without a separate proved need and Mu decision,
creates a compiler-only escape hatch, broadens the bootstrap to target/backend work,
or conflates structural, semantic, and external qualification evidence.

