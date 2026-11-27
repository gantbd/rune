# Compiler byte-builder v3 TEST charter — formal/security review v3

Verdict: **CHARTER GO / DESIGN-DEPENDENT CORPUS AND CANDIDATE REMAIN CLOSED**.

## Exact authority

- reviewed charter commit: `3fcc85fbb240095a8a9594348b35943d0c453f71`;
- charter SHA-256:
  `1898f60955046fb38d4808910ec44e61aab386a4fc79a9ff8ef5c5e0177ddd57`;
- FSM SHA-256:
  `977396f79e23ffd658d5fafe396b98f92eb780a309acd893e56ee4ace8def6fe`;
- Scry IR SHA-256:
  `98b5f19da704ecf9e99a8b9f60597c154afc73bdb680bec184738d4d11a80fe7`;
- prior formal/security review:
  `2e32305316a4baa12ffba2ad2a0f71e24d2d4950` / SHA-256
  `beb6a38c3c53687b4ac3f5abb81b2bb22c036c8e22c26fc035dc519901c7aec0`.

No implementation, candidate, design-dependent expectation corpus, or generated
artifact was inspected. Independent TEST ownership and candidate blindness remain
intact.

## Fresh verdict

All formal/security charter findings are closed:

- builder semantic trace and added trace capacity are exactly zero;
- region and generation correlation is protected, ephemeral, nonsemantic, and
  nonauthorizing;
- `builder-empty` alone consumes one finite preauthorized creation event and creates
  one owner; later operations replace or consume it without a second owner;
- multiple distinct lawful builders require checked aggregate static counts, slots,
  retained `sum(4+N_r)` bytes, ordinary-value coexistence, and zero/one/max/max+1
  cases without reclamation assumptions;
- deterministic counters are separated from external variable MELT rate/latency;
- `MaxBuilderBytesV3>u32::MAX` and admitted checked-u64 length overflow are correctly
  classified as protected design/model/candidate contradiction and qualification
  HOLD, with no Rune result, refusal, evaluation record, semantic trace, or collision
  position; and
- the public runtime maximum-plus-one case remains exactly `Lnext=N+1` producing the
  inherited `BoundExceeded` after admitted arithmetic.

The charter binds the corrected decision authority, prior HOLD chains, and keeps the
predecessor design as counterevidence rather than accepted law. Its lifecycle does not
permit exact expectation sealing until a separate builder design binds this charter,
closes attempted/committed work, deterministic hook transitions, and protected
physical-fault dispositions, and receives independent design GO.

## Gate and nonclaims

Charter GO authorizes candidate-blind design-dependent expectation authoring only
after exact design GO. It is not TEST GO and opens no corpus seal, candidate,
implementation, CompilerRune, C0, BSM2, state-fold, Smith, Engrave, backend, DDC,
admission, release, push, or production. Formal sponsor evidence remains a later
admission prerequisite and is neither inferred nor waived by DEV work.

