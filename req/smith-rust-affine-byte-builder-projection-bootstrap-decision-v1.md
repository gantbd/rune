# Smith Rust affine byte-builder projection bootstrap decision v1

Status: **proposed future human trust decision; not authorized by this document**.

## Required decision

No current admitted Smith path can forge `SmithRustAffineByteBuilderProjectionV1`.
Proceeding therefore requires one explicit accountable-human decision to trust
an audited host seed for exactly one bootstrap generation. This is a new
authority and cannot be inferred from the current DESIGN or DEV TEST GOs.

The minimal decision would authorize all and only the following:

1. Freeze a new closed canonical implementation Rune whose executable algebra
   represents the exact BBQ1 decoder, successful Scry-proof binding, supported
   source scan, BBA1 derivation, inherited RAST1 construction, BBR1 refusal,
   target verification, atomic promotion, and content-free observation laws.
   Narrative/precondition strings do not count as executable implementation.
2. Scry that exact source without changing or weakening existing Rune/Scry
   meanings. If the current language cannot represent the algebra, stop again;
   any new Rune kind or semantic constructor requires its own DESIGN and TEST
   admission before this decision can be used.
3. Permit one independently audited, quarantined host seed `C0-builder-v1` to
   consume only the frozen source and Scry IR and emit the first Rust
   implementation. The decision must name the seed language, complete source,
   compiler, dependencies, environment, command, and hashes. This is the sole
   new bootstrap trust; no handwritten patch to the emitted Rust is permitted.
4. Require the resulting Smith stage to reproject the same implementation Rune
   byte-identically. Stage-0/stage-1 disagreement, unsupported semantics, or
   inability to reproject emits zero candidate bytes and renews the ANDON.
5. Before any candidate claim, run only the already authorized bounded DEV
   expectation verifier, BuilderDevSmokeV3, rustfmt fixed-point check, admitted
   rustc command, and relevant targeted Smith regressions. Bind source, Scry IR,
   seed, stage-0 output, stage-1 output, tools, environment, refusal/output, and
   MELT/RED/USE identities.
6. Keep the seed and both stages quarantined. The decision authorizes candidate
   creation only. Independent candidate review, 25-row restoration, admission,
   release, production, push, CompilerRune, generalized C0, BSM2, backend work,
   and DDC remain closed.

## Trust introduced

The unavoidable new trust is the complete `C0-builder-v1` implementation and
its host compiler/runtime for the first generation. Byte-identical stage-1
self-reprojection reduces accidental divergence but does not eliminate a
trusting-trust seed. Admission beyond bounded DEV would still require an
independently implemented diverse route or another explicit human acceptance of
that residual risk. Current self-hosting topology commit
`b5cb7b348e88089e054301698b7723b472f0c3ca` is precedent for this accounting,
not authority to execute it here.

## Why this is minimal

Authorizing a direct handwritten Rust patch would omit canonical executable
source and make self-reprojection impossible. Widening `domain-rust`, Actor
Invoke, native AOT, RFTB, CompilerRune, or a general backend would add more
semantic and trusted surface than this one capability needs. A one-capability,
one-generation, content-addressed seed with mandatory exact self-reprojection is
the smallest honest exception visible in the repository.

Until a human issues that exact decision and all prerequisite language/TEST
authority exists, the controlling result remains ANDON and implementation must
not begin.
