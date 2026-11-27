# Compiler byte-builder v3 expectation corpus — formal/security review v1

Verdict: **TEST HOLD / BYTE CUSTODY REPRODUCED / COVERAGE INCOMPLETE / CANDIDATE CLOSED**.

## Exact subject

- corpus commit: `fed5acd946a5c74200080bd24ec5c1aacf3ed3c9`;
- authority document `req/compiler-byte-builder-v3-independent-expectation-corpus.md`
  SHA-256 `d38fa04c2c50db8f23bcb510054d02681901f55e1f9d572983b67e41645d149d`;
- transitive manifest SHA-256
  `649e9ca646a849bb4d2bfc5b3cb5f4b616ef278b08602d7d7f4d411b533c8c19`;
- expected corpus SHA-256
  `a0dcb8de18997e3e47c028a5e467400871e486935029128fb442d312bb80d3a8`;
- expectation Scry IR SHA-256
  `2c7223b6a3b13f9a8120e3d05a536f24c067ba97b515da84fb17aa69122ae59e`;
- controlling charter commit:
  `3fcc85fbb240095a8a9594348b35943d0c453f71` / SHA-256
  `1898f60955046fb38d4808910ec44e61aab386a4fc79a9ff8ef5c5e0177ddd57`;
- accepted design commit:
  `59db276b649d3b4ad797f8b85f6558c92952a599` / contract SHA-256
  `840dc72f41238d3ec9b6f027f3ef7719b6e68e0792214327a36ed7d6f459e409`.

No product or candidate implementation, generated product artifact, CompilerRune
subject, C0, BSM2, backend, or target code was inspected or executed.

## Reproduction and custody result

Fresh extraction of the immutable subject reproduced:

- Ruby model A PASS with output SHA-256
  `a0dcb8de18997e3e47c028a5e467400871e486935029128fb442d312bb80d3a8`;
- OCaml model B PASS with the same exact output SHA-256;
- `expected.bbq1` at exactly 119 lines and 11,874 bytes;
- all ordinary manifest file hashes and exact Ruby, OCaml, `shasum`, Scry, charter,
  design, FSM, design-review, v1, v2, and v2-vector identities; and
- Scry output SHA-256
  `2c7223b6a3b13f9a8120e3d05a536f24c067ba97b515da84fb17aa69122ae59e`.

The two implementations independently derive identical bytes for the rows they
actually evaluate. The corpus remains candidate-blind. Those facts establish custody
and reproducibility, not charter completeness.

## C1 — mutant kills are asserted, not executed

All 18 `mutant` input rows contain the claimed mutant name, invariant, and killer.
Both oracles merely re-emit those fields as `mutant|...|killed-by|...`. Neither oracle
constructs, applies, executes, or distinguishes a mutant transition system. Therefore
the identical output proves only that both models can copy the same kill assertion.
It does not prove that any nonequivalent mutant is killed.

The charter requires each nonequivalent mutant to be killed by an independently
derived test and makes a survivor or missing kill-to-invariant mapping HOLD. Material
families are also absent from the 18 labels, including mismatched join, live-terminal,
placement and multiple-branch mutants; wrapping/reordered arithmetic; descending,
duplicate, partial, and omitted-commit writes; preserved old owner; reserve-twice/
omit-slot/undercharge; qualification-fault semantic translation and quarantine reuse;
and version upgrade/downgrade/identity aliasing.

## C2 — required metamorphic/noninterference families are absent

Only partition equivalence, one empty-append equivalence, and owner renaming are
evaluated. The charter additionally requires zero-length append at every operation
ordinal; movement across a helper boundary; declaration reorder; helper decomposition;
unused-tail poison variation; locale, time, checkout path, environment order,
filesystem order, and scheduling variation; and behavioral v1/v2 replay with v3
disabled. Static restoration hashes are not behavioral replay, and the three present
metamorphs cannot discharge these obligations.

## C3 — fault/collision schedule is not complete

The corpus emits one hard-coded row for each tag `0..15`. It has no material ordered
fault pairs, collision cases, or pairwise terminal evidence. It also lacks the required
faults around profile/type/binder/work proof, deterministic counter construction,
result/refusal construction and capture, complete-input validation, observer emission,
evidence capture, and cleanup-failure disposition. A sixteen-row tag enumeration is
not the charter's single-fault plus every-material-ordered-pair qualification schedule.

Physical PASS correctly remains deferred, but the candidate-blind schedule and exact
expected dispositions must be frozen before candidate inspection.

## C4 — complete builder-bearing source fixtures are not frozen

The corpus freezes source fragments and one complete no-builder v2-to-v3 lift. It does
not freeze exact complete builder-bearing positive, refusal, boundary, and hostile
fabrics for public Scry/Invoke. The authority document explicitly defers assembling
those fragments until candidate qualification and says an assembly mismatch will then
HOLD.

That is too late for the charter's candidate-blind fixture and expectation gate. The
complete source bytes, root ordering, identities, full-input refusal locations, and
their expected public Scry/Invoke outcomes must be immutable before any candidate is
opened; a later assembly process cannot be allowed to select or repair the subject.

## C5 — remaining boundary families are materially incomplete

The executable rows omit required exact cases including:

- wrong-endian prefix, version mismatch, unknown tag, duplicate field, illegal
  presence, and additional complete-input codec collisions;
- records, enums, collections, closures, globals, comparisons, hashes, trace/refusal
  payloads, multiple consuming branches, and the closed unsupported operation set;
- helper call-depth maximum/plus-one, bounded-fold maximum-plus-one, canonical root
  and dynamic-occurrence identities, branch path maxima, and complete call/fold
  substitution; and
- aggregate resource maxima/plus-one with coexisting ordinary values and the required
  refusal collision pairs/triples.

The abbreviated TEST line model treats transfer, helper, join, and fold as equivalent
name moves and does not itself replay the public grammar, complete finite graph, or
public Scry/Invoke behavior. Public-law algebra may be a primary proof class, but the
charter still requires its checker regressions, resource/refusal boundary vectors, and
sealed candidate inputs.

## Gate and nonclaims

The corpus is admissible counterevidence and a reproducible partial oracle, but it does
not receive expectation-corpus GO or TEST GO. Independent TEST must freeze a successor
that executes actual mutants, closes the required metamorphic and collision schedules,
seals complete builder-bearing fabrics, and supplies the missing boundary families.
A fresh independent review is required.

Candidate, implementation, CompilerRune, C0, BSM2, Scry/Invoke implementation,
state-fold, Smith, Engrave, backend, target, VM, DDC, admission, release, push, and
production remain closed. No missing evidence may be waived, deferred past the
candidate-blind gate, or replaced by a copied claim.
