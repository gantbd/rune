# CompilerRune emission feasibility decision — formal/security review v2

Verdict: **OPTION B DIRECTION GO / DECISION PACKET HOLD ON ONE BSM2 RESIDUAL**.

## Exact subject

- successor commit: `53eeb884cd7acb559a120b6d8209030f036ed474`;
- contract SHA-256:
  `b69e5a957283c59a5482b532bd6fa0ef108f0e743e112e10bc8bbad64ac4cac2`;
- FSM SHA-256:
  `df6d7039bde71ab4531d05c6eb9f0f3bc0ffcfa6c025bd692bf2e9a5a45e3fcc`;
- Scry IR SHA-256:
  `8e01f080df4c3d5fca681430c46546e04231512e8e1811a85092d21bbda395d1`;
- formal/security baseline review:
  `e35eb13848b0f42450f3ea38923f2c64eae95cbf` / SHA-256
  `5c1e4fd2d5a440c0aaeabfee5b7083a33c387c59922b7ba2934abc62324d7235`.

No implementation, candidate, subject, expectation, or generated artifact was
inspected.

## Fresh closure review

### H1 — closed

The builder length prefix is now the exact existing canonical little-endian `u32`.
The write-once region can therefore be retyped as the existing bounded-byte owner
without changing canonical bytes or copying payload. The unused reserved tail remains
private and unreachable and is not promoted into value identity.

### H2 — closed

Static `N > MaxBuilderBytesV3` is an outer type/profile admission refusal before any
owner, reservation, work, or trace. For an admitted `N`, dynamic `L' > N` is the sole
builder-operation bound refusal. The previously unreachable second runtime maximum
branch is removed. Zero, exact bound, bound-plus-one, profile maximum, and static
profile-maximum-plus-one now occupy distinct reachable planes.

### H3 — closed

The bootstrap dependency is narrowed to Scry, Invoke, and two independent evaluator
models. Engrave, Smith, backends, and target projections are later independent gates.
An unsupported target must hard-refuse; it does not block evaluator/bootstrap
qualification. This preserves the governing no-backend tranche.

### H4 — residual HOLD

The typed BSM2 split remains correct for host success/source refusal and self
evaluation. The added closed host infrastructure table is not consistent with the
governing bootstrap, however. Bootstrap commit
`aa8e9577885231f544bac8932c17cc12f8363bd0` states that
`HostCompile_v2(S)` returns only the canonical `Success` or source `Refused`
projection and that profile, binder, evaluator, and result errors are harness failures
with no host analogue. The successor nevertheless admits one
`HostProjection InfrastructureRefused` row at layer 1, atom
`BoundOnlyProfile`. That creates exactly the host profile-error analogue the parent
excludes.

The same paragraph says failures that cannot produce a canonical host projection are
external qualification failures and produce no BSM2, which is the consistent rule.
`BSR2` is the versioned structural refusal for attempted BSM2 bytes; it must not be
silently overloaded as an execution/tool failure envelope unless its closed registry
separately authorizes that meaning.

A successor closes H4 by removing every HostProjection InfrastructureRefused BSM2
row. HostProjection has exactly two semantic dispositions: `Passed` and
`SourceRefused`. A host tool/harness/profile failure is separately typed external
qualification counterevidence, produces no BSM2, and never changes or fabricates a
HostCompile result. SelfEvaluation retains its exact BSM1 infrastructure law. BSR2
remains only the exact versioned BSM2 construction/decoding refusal unless a separate
authority explicitly extends it.

### H5 — zero builder bound has no existing result type

The successor admits `(byte-builder N)` for `0 <= N <= MaxBuilderBytesV3` and
names static `N=0` as legal. `builder-freeze` returns the existing canonical
bounded-byte type of the same authored bound. Compiler Profile v2 and the byte
substrate admit `(bounded-bytes UINT)` only for authored bounds
`1..4294967295`; `(bounded-bytes 0)` is not a type. Thus the advertised zero-bound
builder cannot freeze into its claimed result.

A successor must require
`1 <= N <= min(MaxBuilderBytesV3, 4294967295)` and test a zero-length logical value
under an admitted positive bound, for example `N=1, L=0`. Alternatively it would
need an independently justified new zero-bound byte type, which is unnecessary and
would broaden this tranche. Static `N=0` must then refuse at the exact outer
type/profile position before reservation.

## Sponsor recommendation

The sponsor may choose **Option B direction: one fresh-version, bounded, affine,
write-once byte builder; no state-fold**. This architectural choice is sufficiently
clear and is the recommended critical path. It authorizes only correction and
candidate-blind design/TEST preparation; it does not admit the current packet bytes
as a complete builder/BSM2 authority and does not open implementation. H4 and H5
must close in a fresh immutable successor before design GO.

Option A remains lawful, nonauthorizing, time-boxed research if its complete fit
certificate can be produced without delaying Option B. It is not the recommended
critical path because its required proof is effectively the full current-law compiler
and every positive-family simultaneous resource ledger.

## Preserved vetoes

The successor may not change v1/v2 bytes or behavior, raise a resource ceiling,
narrow CompilerRune duties, turn required success into refusal, introduce hidden
reclamation/allocation, permit builder read/seek/overwrite/clone/alias/escape, add
state-fold, privilege CompilerRune, require target/backend completion, fabricate host
evaluator evidence, or open implementation/corpus success goldens/C0/backend/DDC/
release/production before their independent gates.

