# DirectC0TargetOwnerDevV3 pre-authorship independent review v1

Status: **DESIGN HOLD; TEST HOLD; new-category ANDON; fresh bootstrap source
authorship remains closed**.

## Immutable subjects

This independent formal/security and custody review examined only:

- DESIGN V3 commit `0663434af9de99118283bca170b46d083e09b635`;
- DESIGN V3 contract SHA-256
  `71bf275cd332d660bbf5c7484fd5f085b6a3994dd818bb730454db24c916a57c`;
- DESIGN V3 FSM SHA-256
  `d38bd00e13b1436ea093d14178c4448ff1d55bc39feaf2561ea8f3988ae07a13`;
- independent TEST V3 commit
  `d4288f7a22b94a88c19310667daba1273f80575c`;
- TEST charter SHA-256
  `8fcd3c1317c158fcba13549c93e469ea5ee8d3dc41b060b780de8405408cfdc5`;
- normative TEST FSM SHA-256
  `7d088907781a060f0784ef234d62ede617f8b1a336d63189ab0e6f5fad6498b5`;
- non-normative GO-spine SHA-256
  `4b4bc8a921fc05d3dc77f01f9e9df65ba597f2c02653ae30a389eb78a080b6df`;
- public subject authority, 18,805 bytes, SHA-256
  `79f18e64fc65f49cfd17d6d94dab549abacb2c39e47d755d878544a1ea890389`;
- sealed TEST authority, 266,286 bytes, SHA-256
  `f2f8ad2142a6effd11005d27cea3900ad4eb6e588d24aee8219cebf4ff01a275`;
- prior custody HOLD `dae6615bb255eafe81ce2341c3b1dbc00557bfc8`;
  and
- inherited S1-S6 and target-owner assessment
  `0ed1a998470af0eb7b9eb5cb07eaf1e429bd4a44`.

No candidate or provisional bootstrap source was inspected. No candidate, seed,
A/B, mutation, Cargo, stage-1, verifier, or adapter was executed.

## Closed prior findings

- D1 closes: the generator interface is exactly five Ruby `ARGV` values with one
  positional grammar.
- The public/sealed split removes expectation, mutation, receipt, and output identity
  bytes from seed and stage-1 input authority.
- The sealed registry now has exactly 266 content-addressed byte-replacement
  programs with exact bases, offsets, deletions, insertions, derived lengths, and
  derived digests.
- Sparse tags remain exactly partitioned into 62 admitted and 194 refused U8 values.
- `DC0A2` is correctly nonterminal; final `DC0C2` follows postgeneration TEST,
  stage-1 comparison, evidence sealing, and quarantine.
- The three terminal verdicts remain absorbing. The separate GO-spine proof is the
  correct checker accommodation; no return edge is authorized.
- A/B ordering, sealed release, stage-1 ordering, permanent quarantine, and broad
  nonclaims are directionally preserved.

H1 remains the explicitly accepted one-time Mu attachment. None of these closures
waives the exact contradictions below.

## New-category ANDON: codec authority collisions

### A1. DESIGN and TEST assign identical codec IDs to incompatible byte grammars

The DESIGN and sealed TEST authority use the same IDs while specifying different
complete encodings:

- DESIGN `DCCARGO3` is seven fixed `Digest32` fields after magic/version: Cargo,
  rustc, rustc-driver, loader/sysroot, registry manifest, environment frame, and
  build argv. TEST instead defines `U32(count)` followed by sorted
  `(Path,U64(size),Digest32)` rows.
- DESIGN `DCBUILD3` rows are
  `(Path,U8(kind),U32(mode),U8(identity_rule),U64(max_size),Digest32)`.
  TEST instead defines `(Path,U8(kind),U32(mode),U64(size),Digest32)`.
- DESIGN `DCTREE3` has `U32(row_count)` immediately after version. TEST inserts
  `Text(role)` before the count.

One ID therefore selects multiple decoders and identity equations. Independent
owners cannot reproduce the same Boolean artifact. This is a new authority/codec
category, not a candidate implementation issue.

### A2. Inherited receipt layouts are extended without successor magic/version

V2 already freezes `DCR2`, `DCT2`, and `DCS1` version-2 byte layouts. V3 says:

- `DCR2` now carries `Bytes(DCK3)` and its digest before terminal bytes;
- `DCT2` now carries the counter digest after target rows; and
- `DCS1` now carries two counter digests and a compare byte.

V3 does not mint successor receipt names/versions or restate one complete canonical
codec for each. The same inherited magic/version would therefore admit both the old
and new layout. New successor codecs are required; decoder inference is forbidden.

## Remaining pre-authorship custody blockers

### C1. Concrete stage-1 closure authority is explicitly required but absent

The DESIGN requires complete nonempty `DCCARGO3`, registry/cache `DCTREE3`, and
`DCBUILD3` bytes and identities before source reveal. Neither immutable subject
contains those concrete objects. The sealed TEST authority contains only conflicting
codec descriptions and observation labels. By the DESIGN's own law, absence is
infrastructure HOLD, not permission to author against host-discovered values.

### C2. Frozen examiner executables are self-checkers, not the complete examiner

The verifier source validates the public/sealed JSON shape, materializes mutation
bytes, checks some digests, and runs one synthetic negative check. The adapter source
creates synthetic DCK3/DCE3 receipts and compares one in-memory pair. Neither owns
the actual A/B joint-tree observation, 266 postgeneration candidate invocations,
stage-1 lifecycle, DCCARGO3/DCBUILD3 enforcement, terminal settlement, or final
quarantine transition.

The charter repeatedly assigns those effects to an independent orchestrator, but no
exact orchestrator source/executable/invocation identity is frozen. Thus the runtime
examiner can still be selected after source shape is known. T1 is narrowed but not
closed by naming only the two self-test helpers.

The verifier also does not independently validate every sealed expected-channel,
terminal-descriptor, codec, executable, and stage-1 equation; content-addressing the
JSON cannot substitute for a total examiner owner.

## Exact next gate

Freeze one narrow DESIGN/TEST successor that:

1. gives each `DCCARGO3`, `DCBUILD3`, and `DCTREE3` identity exactly one complete
   shared byte grammar;
2. mints complete successor codecs/versions for the DCR/DCT/DCS receipts carrying
   DCK3 data;
3. seals concrete nonempty Cargo closure, build allowlist, and tree authority bytes
   required before source;
4. binds one complete executable orchestrator/examiner identity covering A/B,
   postgeneration operations, stage 1, terminal settlement, and quarantine; and
5. retains the present public/sealed separation, exact five-argument interface,
   six subjects, 266 exact operations, sparse tags, no retry, and nonclaims.

This is a custody and identity closure only. It requires no candidate source,
platform-hardening program, broader campaign, or semantic expansion.

## Verdict and nonclaims

**DESIGN HOLD; TEST HOLD; source authorship closed.**

This review authorizes no source authorship or reveal, code, source inspection,
generator, orchestrator, verifier, adapter, execution, A/B run, mutation run,
Cargo/stage-1 build, artifact, restoration, admission, promotion, release,
production, push, or self-hosting claim.
