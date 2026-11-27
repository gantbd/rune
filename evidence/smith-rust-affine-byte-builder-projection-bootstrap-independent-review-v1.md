# Smith Rust affine byte-builder projection bootstrap independent review v1

Status: **AUDIT CONCUR; OPTION C CONDITIONALLY RECOMMENDED FOR DEV CANDIDATE
CREATION ONLY; HUMAN MU DECISION REQUIRED; IMPLEMENTATION REMAINS CLOSED**.

## Immutable subject

This independent formal/security review examined commit
`4fc349a1`, including:

- `evidence/smith-rust-affine-byte-builder-projection-bootstrap-audit-v1.md`,
  SHA-256
  `535f1a9ee06b9b28e944b8664c9c5977d948bb2af1a78a44ed221f1656a74e42`;
- `req/smith-rust-affine-byte-builder-projection-bootstrap-decision-v1.md`,
  SHA-256
  `10c218e0f5cc68bd41211e4f9a007ed2f4e20210d68eb24271d35db46d3912ea`.

The review was read-only. It authored no implementation, expectation, seed,
candidate, compiler change, or admission receipt.

## Independent audit finding

**CONCUR.** The repository and its history contain no admitted seed or hook
that can forge `SmithRustAffineByteBuilderProjectionV1` while preserving the
controlling laws.

Independent history searches for `invoke_builder_v1`, `BuilderCountersV1`,
and `C0-builder-v1`, together with inspection of the admitted Smith ancestry,
found only recent design, evidence, and TEST authorities for the builder. The
current Smith Rust projector emits the Actor supervisory shape. The workspace,
domain, Rune Author, finite-table, Actor Invoke, native-AOT, and self-hosting
authorities either orchestrate existing materials, cover a different closed
algebra, depend on a handwritten host body, are outside the admitted ancestry,
or are design precedent without implementation authority. Smith itself begins
in repository history as handwritten Rust. No earlier canonical executable
Smith implementation Rune, admitted builder seed, or bootstrap fixed point was
found.

Combining those mechanisms would not synthesize the missing implementation. It
would create an unreviewed interpreter, adapter, renderer, or backend. The
audit's ANDON is therefore the honest Boolean result.

## Precedent and trust meaning

The proposal follows established bootstrap practice: a small, audited stage-0
seed creates a self-hosting stage, after which exact reproduction constrains
accidental divergence. Reproducible-build and provenance practice support
binding source, tools, environment, effects, and outputs. The repository's
admitted self-hosting topology is relevant design precedent for C0 and fixed
points.

Those precedents do **not** erase the trusting-trust problem. Byte-identical
self-reprojection proves a fixed point under the chosen seed and toolchain; it
does not prove the seed was benevolent or semantically correct. Diverse double
compiling, or explicit human acceptance of the residual seed risk, remains an
admission-strength concern.

## Options

### A. Keep implementation closed until an already admitted route exists

**Pros:** introduces no new trust and preserves every current boundary.

**Cons:** the audit proves no such route exists; this leaves the critical path
stopped without producing new evidence.

**Disposition:** safe but nonprogressing.

### B. Handwrite or patch the Rust implementation directly

**Pros:** shortest path to executable bytes.

**Cons:** removes the canonical executable source, defeats Smith projection and
self-reprojection, creates an unaudited adapter, and violates the explicit
no-handwritten-substitute boundary.

**Disposition:** **OBJECT**.

### C. Admit one narrowly bounded `C0-builder-v1` generation

**Pros:** smallest visible trust exception; retains an executable canonical
Rune, Scry validation, deterministic projection, exact provenance, a mandatory
fixed point, and independent downstream gates. It makes unavoidable bootstrap
trust explicit rather than hiding it in a patch.

**Cons:** trusts the complete C0 source plus its compiler/runtime and host
environment for generation zero. Exact self-reprojection detects divergence,
not a deliberately self-reproducing defect. It requires new human authority.

**Disposition:** **recommended for DEV candidate creation only**, subject to
all conditions and vetoes below.

### D. Build a generalized CompilerRune, backend, VM, or widened domain route

**Pros:** could later amortize bootstrap machinery across targets.

**Cons:** materially enlarges the semantic and trusted surface, reopens work
explicitly excluded from this tranche, and delays the walking skeleton.

**Disposition:** defer; capture as roadmap work, not a prerequisite here.

### E. Require a diverse implementation/DDC before any DEV candidate

**Pros:** strongest near-term defense against trusting trust.

**Cons:** disproportionate to nonauthorizing DEV candidate creation and creates
a second compiler route before the first walking skeleton exists.

**Disposition:** defer to admission, unless the sponsor refuses any residual
seed trust even in DEV.

## Binding conditions for Option C

1. **Canonical executable source first.** Freeze one closed implementation Rune
   that executably defines the exact BBQ decode, Scry-proof binding, supported
   scan, BBA derivation, RAST construction, BBR refusal, verification,
   promotion, and observation laws. Narrative strings are not implementation.
2. **No language weakening.** Scry must validate the exact source under existing
   law. Every missing kind or constructor requires a separate, prior DESIGN and
   TEST admission with exact codec, totality, halting, resource, effect, and
   refusal laws. There is no temporary helper or compiler-only escape.
3. **Closed C0 authority.** C0 may read only the exact Rune, exact Scry IR, and
   enumerated tool inputs. Its complete source, host language, compiler/runtime,
   transitive dependencies, OS/architecture, environment, working directory,
   locale, command, filesystem allowlists, channel bytes, exit, resource bounds,
   and identities must be frozen. Network, clock, randomness, shell discovery,
   ambient configuration, callbacks, and undeclared reads/writes are forbidden.
4. **One generation, one attempt law.** The authority permits exactly one
   bounded generation. Any retry law must be frozen before execution and may
   not become “rerun until equal.” C0's execution capability is revoked after
   the authorized terminal outcome.
5. **Exact fixed-point chain.** C0 plus the canonical Rune and Scry IR emits Rust
   source `S0`. The frozen admitted toolchain builds stage `B0`. `B0` reprojects
   the same Rune/IR to `S1`. Complete bytes, length, and digest must satisfy
   `S0 == S1`; normalization or patching is forbidden. The same toolchain then
   builds `S1` as `B1`. If the build law claims reproducible artifacts, `B0` and
   `B1` must also be byte-identical; otherwise their exact identity distinction
   and reason must remain explicit. A second `B1 -> S2` projection should be
   required when its bounded cost is admitted, with `S2 == S1`.
6. **Fail closed.** Any unsupported construct, Scry failure, tool failure,
   timeout, resource refusal, environmental difference, source mismatch, or
   artifact mismatch yields zero promoted candidate bytes, sealed evidence,
   quarantine, and an ANDON. No output may be repaired by hand or by an
   unbound formatter.
7. **Quarantine and custody.** C0, `S0`, `B0`, and all provisional artifacts are
   evidence, not admitted tools. Their storage, read authority, revocation,
   nonreuse, and terminal quarantine/discard states must be exact. Only the
   self-reproduced candidate may proceed to independent review.
8. **Candidate-blind verification.** Expectations, smoke rows, and refusal
   bytes must remain derived from frozen design/TEST authorities rather than
   candidate output. Run only the authorized bounded DEV verifier, SmokeV3,
   frozen rustfmt/rustc checks, and targeted Smith regressions at this gate.
9. **No gate collapse.** This exception authorizes candidate creation only.
   Independent candidate review, 25-row restoration, admission, release,
   production, push, generalized C0, CompilerRune, BSM2, backend, VM, and DDC
   remain closed.
10. **Admission residual.** Before admission, require a diverse implementation
    route/DDC or an explicit human Mu receipt accepting the remaining
    trusting-trust risk. DEV fixed-point evidence alone cannot satisfy this.

## Veto conditions

The independent formal/security owner must veto execution or promotion if any
of the following occurs:

- the canonical Rune cannot express the complete implementation after only
  separately admitted constructors;
- any constructor, tool, expectation, or seed authority is inferred during the
  run or depends circularly on candidate values;
- C0 or a stage has ambient, network, temporal, random, shell, callback,
  unbounded-resource, hidden-read, or hidden-write authority;
- C0, its complete toolchain/dependency closure, or its effect boundary is not
  content-addressed and independently auditable;
- emitted Rust is patched, normalized, or formatted outside the frozen chain;
- `S0 != S1`, a required `S1 != S2`, or a claimed reproducible artifact
  identity differs;
- seed or provisional stage capability survives the exact one-generation
  authority or can be reused as an admitted Smith;
- failure exposes or promotes any candidate bytes;
- candidate review, restoration, or admission is treated as implied by the
  bootstrap fixed point; or
- the accountable human sponsor has not issued the exact Mu authority.

## Sponsor recommendation

Approve **Option C** as an explicit, content-addressed, one-generation DEV
bootstrap exception, but only after a nonauthorizing proposal containing the
conditions above receives the sponsor's exact Mu receipt. This is not a
weakening: it identifies and minimizes the trust that already must exist to
cross from canonical executable Rune to the first self-hosting Smith stage.

Do not approve direct handwritten Rust or a generalized backend side quest.
Do not describe exact self-reprojection as proof that C0 is trustworthy. Keep
admission and production closed until diverse-compilation evidence exists or
the sponsor explicitly accepts the residual risk.

## Nonclaims

This review does not authorize C0, a Rune language extension, Smith/Rune/Scry
changes, implementation, candidate bytes, TEST expectations, restoration,
admission, release, production, push, CompilerRune, BSM2, backend, VM, or DDC.
It does not claim that self-reprojection removes trusting-trust risk.
