# Compiler byte-builder v3 TEST charter — formal/security review v2

Verdict: **CHARTER HOLD / T1–T4 CLOSED / ONE UNREACHABLE-CASE CLASSIFICATION REMAINS**.

## Exact subject

- charter successor commit: `6b0e8dbbe86b938777a5294bfe2c89d5859f4ea8`;
- charter SHA-256:
  `27c9c9ef20701e1b1bae9fa3f9d9b2072bc763bc16cd86e98dbf639872e020c8`;
- FSM SHA-256:
  `977396f79e23ffd658d5fafe396b98f92eb780a309acd893e56ee4ace8def6fe`;
- Scry IR SHA-256:
  `98b5f19da704ecf9e99a8b9f60597c154afc73bdb680bec184738d4d11a80fe7`;
- prior formal/security charter HOLD:
  `9c6f29fd251aff4f88f895772f177e55b85c03ea` / SHA-256
  `f76d081df660f81a8054bc0771857bfe1d182a946a1fe13681f0392852ce90f6`;
- corrected decision v2:
  `54813daac32ca21ca91072881b43318d0a86b154` / formal/security GO
  `2bf58b8d870507fe5d8abebe0017c03707d14529`.

No implementation, candidate, design-dependent expectation corpus, or generated
artifact was inspected. TEST remains independently owned and candidate-blind.

## Prior findings closed

The successor materially closes T1 through T4:

- builder semantic trace and added trace capacity are exactly zero; protected region/
  generation correlation is nonsemantic, nonpublic, and nonauthorizing;
- `builder-empty` is the sole owner-creation operation and consumes exactly one finite
  preauthorized creation event; replacements do not create a second owner;
- multiple distinct lawful builders require exact aggregate static count, slots,
  `sum(4+N_r)` bytes, ordinary-value coexistence, and zero/one/max/max+1 cases without
  reclamation or convenient live-concurrency reduction; and
- deterministic counters are separated from external variable MELT rates/latencies,
  whose tests are provenance/bounds/noninterference rather than exact timing bytes.

The successor binds the corrected decision, both prior charter/design HOLD chains,
keeps the proposed design as counterevidence rather than accepted authority, and
holds exact corpus/TEST GO/candidate work pending a reviewed design successor.

## C1 — unreachable corruption is still placed in the Bool corpus/collision plane

Corrected decision v2 proves that admitted `L`, `delta`, and `N` are each at most
`u32::MAX`, so `checked_add_u64(L,delta)` cannot overflow. It also derives
`MaxBuilderBytesV3` with a `min(u32::MAX, ...)`, so
`MaxBuilderBytesV3>u32::MAX` cannot occur under admitted law. Observation of either is
protected qualification counterevidence/HOLD, never a public Rune refusal.

The charter nevertheless:

- lists dynamic checked-add overflow and `MaxBuilderBytesV3>u32::MAX` among illegal
  traces that the future corpus must reject;
- places checked-u64 overflow in the arithmetic maximum-plus-one cell; and
- gives overflow a collision position before `Lnext<=N`.

Without an explicit protected-only classification, independent corpus authors can
encode these as public refusal/evaluation vectors or collide them with
`BoundExceeded`, contradicting decision v2.

The charter must state that both cases are protected model/mutant invariant failures:
they emit no Rune value, refusal, evaluation record, or semantic trace and have no
semantic collision position. The public runtime maximum-plus-one case is exactly
`Lnext=N+1`, which returns the existing `BoundExceeded` after admitted arithmetic.
Defense-in-depth checked addition still executes before the bound comparison, but an
overflow observation stops qualification as counterevidence rather than selecting a
Bool outcome.

## Gate

A narrow immutable charter/FSM successor must close C1 before charter GO or exact
expectation authoring. The builder design may continue independently in DEV but cannot
use this ambiguity to choose TEST meaning. Corpus, TEST GO, candidate, implementation,
CompilerRune, C0, BSM2, state-fold, Smith/backend, DDC, admission, release, and
production remain closed.

