# Citation Structuring — Requirements

Status: **Implemented.** Grammar shipped in `scry.ml`, TDD suite green
(`src/ocaml/test/run_citation_grammar_tests.sh`), full corpus migrated and
re-verified (59/59 files pass). See "Implementation record" below. This
document stays as the requirements record — the reqs → specs → machines →
tests → code discipline `axon/req/REQUIREMENTS.md` established still applies
to how this got here.

Gated task #5 (MCP wrapper) per `rune/req/mcp-wrapper.md`'s "Blocking
dependency" section — narrative/semantic search over citation content needs
citations as structured data, not free text. That prerequisite is now met;
task #5 is unblocked on this specific dependency (see task tracker for any
others).

## Context

Every `.grounding.rune` file's `(foundations …)` and `(standards …)` clauses
were lists of opaque strings. `scry.ml`'s `validate_grounding` only checked
each list was present and non-empty — no internal structure was parsed,
validated, or enforced. Direct inspection of `rune/sme/*.grounding.rune` (54
files; `axon/sme/` had 5 more, 59 total — corrected from an earlier estimate
of 67 in this document's first draft, which miscounted) showed at least two
coexisting citation formats in the wild:

- short key form: `"Feynman-1974 — Cargo Cult Science (Caltech commencement
  address)"`
- full bibliographic form with embedded rationale: `"Parnas, D.L. (1972).
  \"On the Criteria to Be Used in Decomposing Systems into Modules.\"
  Communications of the ACM 15(12) — grounds structural decomposition and
  information-hiding judgment directly; ..."`

`axon/` has 5 more grounding runes; `pies`, `engram`, `dendrite` have none
yet. Whatever gets decided here has a real, nonzero migration cost against
an existing corpus, not just a greenfield format choice.

## Component Requirements

### Structuring approach — new grammar clause

`(foundations …)` and `(standards …)` stop being lists of opaque strings.
Each entry becomes a structured `(citation …)` sub-form, validated by
`scry` at compile time — the same discipline already applied to rosetta
fields, not a best-effort heuristic parse of free text living outside the
compiler's view. Rejected: a separate extraction/indexing tool that
regexes the existing free text, because the corpus already mixes two
incompatible formats (see Context) and a heuristic parser would just
encode that inconsistency permanently instead of resolving it.

### Migration scope — full retrofit

All 59 existing grounding runes (54 in `rune/sme/`, 5 in `axon/sme/`)
migrate to the new form in one pass, verified by `scry`. No permanent
two-format split for narrative search or any other tool to special-case
indefinitely. `pies`/`engram`/`dendrite` have zero grounding runes today,
so this was a closed, boundable migration — not an open-ended one growing
faster than it can be finished.

### Structure depth — key + rationale split only

Two fields per citation, not a full bibliographic schema:
- **key**: the citation reference itself, kept as a single field rather
  than decomposed into separate author/year/title/venue fields — no
  stated use case exists for querying by those individually yet, and
  Akaike's own added-complexity-must-buy-power logic (already cited
  elsewhere in this corpus, see `rune/sme/parsimony.grounding.rune`)
  argues directly against building fields nobody asked for.
- **rationale**: why this citation grounds the judgment at hand — not what
  the citation is (the key already says that), but why *this* source over
  an obvious alternative. A good rationale answers the question a reader
  would actually ask: e.g. citing a functional-composition source rather
  than the Gang of Four's Design Patterns for a judgment about
  decomposition — the useful rationale is "not object-oriented," the
  actual discriminating reason, not a restatement that the source is
  relevant. Rationale earns its cost exactly when it answers "why this one
  and not the other obvious candidate," per this corpus's own `rune/sme/
  parsimony.grounding.rune` discipline — present it when there's a real
  discriminating answer, omit it when the key is already self-evident.

This is where the "two coexisting formats" problem in Context actually
resolves: entries like `"Feynman-1974 — Cargo Cult Science (Caltech
commencement address)"` are just a **key**, no separate rationale beyond
the title. Entries like the Parnas citation carry real appended rationale
text after the citation info (`"... — grounds structural decomposition
and information-hiding judgment directly; ..."`). The split maps directly
onto content already present in the corpus, not a new field being
invented from nothing.

## Settled by direct corpus/toolchain inspection

- **`rationale` is optional, not required.** Measured directly:
  `sme/*.grounding.rune`'s citations split ` — `-delimited segments —
  190 total citations, 171 (90%) are bare key-only (a single ` — `
  between citation-key and title, nothing after), only 19 (10%) carry
  real embedded rationale beyond the title. Forcing rationale text onto
  the 171 bare entries would be new authoring work invented by the
  migration itself, not a reformat of what's already there — exactly the
  cost the corpus's own `rune/sme/parsimony.grounding.rune` role argues
  against adding without a caught-error to justify it. Where a citation
  is bare, the role's own `why`/`how` rosetta fields are presumed to
  carry the argument already.
- **Grammar shape**: `(citation "KEY STRING" (rationale "...")?)` — key
  stays a bare positional string (unchanged from today's free text, just
  no longer floating alone in a flat list), rationale an optional trailing
  clause. Matches this grammar's existing convention for optional clauses
  elsewhere (e.g. `grounding`'s own optional `(concern …)`).
- **Migration is mechanically scriptable**, not a manual per-file pass —
  with one refinement found only by testing against real content (see
  Implementation record): a single ` — ` split point is ambiguous on its
  own. `"Author-Year — Title"` (bare, both halves are the citation, 149
  of 190 measured citations) and `"Full-citation-info — rationale prose"`
  (a citation that already embeds its own quoted title internally, then a
  genuine rationale after one dash — 7 of 190) are indistinguishable by
  segment count alone. The disambiguator that worked: if the
  pre-separator segment already contains an embedded escaped quote
  (`\"..\"`— i.e. it already carries its own title inline), the segment
  after the dash is rationale, not a title. Two or more split points
  remain unambiguous regardless (34 of 190): `key` = all segments but the
  last joined, `rationale` = the last segment.
- **Zero blast radius on `smith`/`ir.rs`.** Checked directly:
  `validate_grounding` in `scry.ml` is validate-only — unlike the
  `machine` dialect, a grounding rune never gets projected into an
  `(actor …)` IR sexp at all, and neither `src/rust/shared/src/ir.rs` nor
  any `smith` codegen target references `foundations`/`standards`. The
  grammar change was isolated to `scry`'s grounding-dialect parser and
  the 59 source files themselves.

## Implementation record

- **Tests** (TDD red → green): `src/ocaml/test/run_citation_grammar_tests.sh`
  + `src/ocaml/test/fixtures/citation-grammar/` — 6 cases (bare key accept,
  key+rationale accept, bare-string-no-wrapper reject, empty-key reject,
  empty-rationale reject, unknown-subclause reject). Confirmed genuinely
  red before the grammar change (rejected for "must be a list of citation
  atoms/strings" — the old code's own message — not a crash or a
  coincidental pass), green after.
- **Grammar**: `validate_citations` in `scry.ml`, called from
  `validate_grounding` in place of the old `atoms xs` check on
  `foundations`/`standards`. Enforces: non-empty key, schema closed to key
  + optional `(rationale …)` only (ADR-0203 skip-not), rationale non-empty
  when the clause is present at all.
- **Migration**: a one-time Python script (scratch, not committed — no
  reuse case once the corpus is migrated and `scry` now refuses the old
  form outright, so new grounding runes are authored directly in the new
  shape). Surgical text splice — only the `(foundations …)`/`(standards
  …)` spans were rewritten; every other byte of each file, including all
  other rosetta content, is untouched. Verified idempotent (a second run
  makes no changes) before running against the real corpus.
- **Corpus migration result**: 59/59 files migrated, 59/59 re-verified
  against `scry` after migration, full `dune runtest` suite green
  (citation-grammar + ADR-0280 suffix + rune-loader + provers), no
  regressions.

## Open Questions

None. Implementation complete per the record above.
