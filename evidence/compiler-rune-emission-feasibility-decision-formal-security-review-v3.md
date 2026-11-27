# CompilerRune emission feasibility decision — formal/security review v3

Verdict: **OPTION B DIRECTION GO / PACKET HOLD ON ONE EVIDENCE-TYPE AMBIGUITY**.

## Exact subject

- authoritative successor commit:
  `80ddb2289d3b50261fcffea3b2235b0debf5b0fe`;
- contract SHA-256:
  `eff468067590b43187c4d31fcf7af77669a844f517493040a14d65b334af4c8d`;
- FSM SHA-256:
  `710455e91ee798b61fbf68e5daef1a2a29e134cc32cb1018a241317573368d13`;
- Scry IR SHA-256:
  `8431c9161975715526f3ebd4fd2fd3f14ad53cb0aac39569437c234f6ac0ae33`;
- identity-correction receipt:
  `5545904629c36977b317ed67f25687d3d3d59523` / SHA-256
  `551110188f5eac91e96b7b6e812364c65b9be9a971544a7bf85dc9d1b3e7d082`.

The previously reported expansion
`80ddb22d9cce3c6ca8bd5b8c78ec2febad5f9b60` is not a Git object and has no
authority. No implementation, candidate, subject, expectation, or generated
artifact was inspected.

## Fresh closure review

The successor closes the substantive builder and host-outcome findings:

1. the builder uses the existing little-endian bounded-byte prefix and retains
   zero-copy canonical freeze;
2. static type/profile admission and dynamic builder bound refusal are distinct,
   reachable planes with no second impossible runtime maximum branch;
3. evaluator bootstrap depends only on Scry, Invoke, and the two independent
   evaluator models; unsupported targets hard-refuse and do not broaden this tranche;
4. HostProjection admits no InfrastructureRefused outcome and therefore cannot
   fabricate a host analogue for self profile/binder/evaluator/result failure; and
5. `1 <= N <= MaxBuilderBytesV3 <= 4294967295`, while
   `builder-empty<1>` followed by freeze represents logical empty bytes as the legal
   existing type `(bounded-bytes 1)`. `N=0` is an outer admission refusal, not the
   nonexistent result type `(bounded-bytes 0)`.

The FSM adds exact vetoes for regression of these closures. No semantic narrowing,
hidden reclamation, state-fold, backend dependency, or v1/v2 change was found.

## Residual H6 — BSR2 is conflated with external host failure evidence

The successor correctly says an inability to produce one canonical HostCompile
Success/Refused result is an external qualification failure that produces no BSM2.
It then says that failure is retained as `BSR2/external evidence counterevidence`.

BSR2 is separately defined as the fixed refusal record for attempted BSM2
construction/decoding and inherits a closed structural code/field registry. It has no
atom for host tool, harness, or projection-execution failure. The slash therefore
permits independent implementations to classify the same external event either as a
BSR2 structural refusal or as separately typed external evidence. That is not one
canonical outcome.

Exact closure is wording-only and does not change architecture:

- actual HostCompile inability is separately typed external qualification evidence
  only; it produces neither BSM2 nor BSR2 and cannot change a HostCompile result;
- BSR2 is emitted only for an attempted BSM2 encoder/decoder structural refusal under
  its closed registry; and
- neither artifact is promoted into evaluator evidence.

## Sponsor recommendation

The sponsor should select **Option B direction: a fresh-version, statically bounded,
affine, write-once byte builder; no state-fold**. This remains the shortest lawful
critical path and is now substantively sound. The selection authorizes only the
corrected design and candidate-blind TEST tranche. It does not open implementation,
CompilerRune, corpus success goldens, C0, Smith/Engrave/backend work, DDC, release, or
production.

Option A remains available as nonauthorizing, time-boxed research only if its complete
fit certificate can be produced without delaying Option B. It is not recommended as
the critical path because the required certificate is effectively the complete
current-law compiler and every positive-family simultaneous resource proof.

The packet receives final design GO only after H6 is removed in one immutable
successor and independent non-regression review. All prior vetoes remain binding:
no v1/v2 mutation, limit raise, semantic narrowing, success-to-refusal substitution,
hidden allocation/reclamation, builder alias/read/seek/overwrite/escape, state-fold,
compiler privilege, or target/backend bootstrap prerequisite.

