# Admission and Oracle roadmap, version 1

This note keeps the standing goal and its state in one place, so that work resumes from it after any break. It is a plan and a status, not a profile; the rules it points to live in the files it names.

## The goal

Rune becomes a self-hosting, engravable native language whose source is `.rune` finite state machines. The OCaml toolchain stays the eternal differential oracle and is never retired. Rune is non-Turing, holofractal and monoidal.

The immediate product is a locked room: an agent whose only tool is Rune, with the Oracle as its teacher. Separation of duties holds (the designer is not the builder, the tester, the operator or the observer), and every step is observable.

## The law

By the time Scry admits a `.rune` to `.rune.ir`, there are no downstream surprises on the language side. Scry's admission is complete, exact and deterministic: the first refusal is exact (L10), nothing is written on refusal, and what Scry admits no later phase refuses for a reason of the language. Caps are parameters of a named profile version, never laws. Growth takes a named need, a bound, a profile version and an oracle that can fail; the list of exceptions only shrinks.

## What the Oracle teaches

An agent learns from three sources that agree because they share one source each: the refusal of Scry (rule, subject, facts, text), the topic `machine-data` (the closed teaching table of every named rule) and the topic `authoring` (how to write a machine that Scry admits). The text of a refusal is a pure function of its rule and integer facts, content-free by design.

## State

- Named refusals: every node-grammar refusal of Scry names its rule and subject (337 rules in the table, slices 8 to 17; see `req/machine-compose-v1.md`).
- Not yet named, only shrinking: the Stage0 command line, which belongs to the bootstrap. The reader, the bounds and the public atoms (slice 16), the generator expansion (slice 17) and the world, config, flow and suffix refusals (slice 18) are named, and the admission property finds no refusal without a rule.
- The law as a whole has no test of its own yet (see the next steps).
- Defence in depth that no source reaches: the composition stage paths of Invoke and Engrave, three unreachable branches of Scry, and `edge-input-unlabelled` (Stage0 only).
- The Oracle has the `authoring` chapter for machines, compositions, gates and effects. Chapters for the other dialects, and a worked refusal-to-fix walkthrough are not written. The refusal table is split into eight tables of at most 64 entries, each an Oracle topic with a view bound of 32 KiB, and each admitted by Scry as a grounding.
- The locked room: Scry, Weave, Invoke, Engrave, scribe and augur are verbs. `rune scribe` also takes edit sentences (`rune scribe add edge from A to B ... in FILE`, `req/scribe-edit-v1.md`, 2026-12-15 and 12-16): states, signals, conditions, relations, gates, edges with their input, data, gate and effect clauses, components, exits, the input declarations, permits, compositions (stages, inputs, runs, products, lets, output), `add form` for the rest, and a place for each made form, and `within machine NAME` for the nested machines and their exits. 189 admitted machines and compositions of the repository are rebuilt from nothing by sentences and equal their canonical layout. The `authoring` chapter of the Oracle teaches them with examples that the tests run. Not yet: a report in Rune, a batch as a Rune file (both wait for the canonical record of a refusal), and the other dialects. Observation exists per phase; per-step RED, USE and golden signals do not. The agent-facing surface is outside this repository and not audited. The inspector-memory and effects decisions are open.
- Self-hosting: not begun beyond the differential oracles and the native engravings that exist.

## The testing strategy

Built in the side quest of 2026-12-13, and the way to work from now on:

- **Quick tier**, `make test-quick`, no mutants, safe after every edit: the standalone gate, the teaching table, the refusal corpus (about 24 seconds for 239 cases), the Oracle topics, the admission property (60 cases for each of three seeds) and the mutation hygiene lint.
- **Refusal corpus** (`src/ocaml/test/corpus/refusals`): one faulty source for each case with its rule, subject and facts beside it, read by one runner. The coverage law holds with it: every rule of the teaching table has a case or stands in `UNCOVERED` with a reason, and the list may only shrink (270 of 337 rules have a case today).
- **Admission property** (`admission_property.py`): lawful machines of machine-data-v1, each changed by one random edit of its text. Scry must refuse with a rule or admit, and what it admits Weave must weave. 740 cases, 339 admitted and woven, none refused by Weave. The refusals that carry no rule are listed in `corpus/UNNAMED_REFUSALS`, which may only shrink and is empty now (the reader refusals it found were named in slice 16).
- **Mutation hygiene**: a mutant runs in a private clone (`mutant_lib.sh`, or `isolate.sh` for the suites that edit in place and restore), so a stopped or concurrent run cannot overwrite the working tree; a lint holds the rule.
- **Full tier**: `make self-assess` on a snapshot copy of the tree (never in the tree that is being edited), with the targets after the first failure run under `make -k`.

## Next steps, in order

1. (done, see above; remaining: shrink `UNCOVERED`, extend the property to every dialect, and a tier of the suites that a diff affects) A testing strategy that pays for itself: a coverage law (every rule has a corpus case or sits on a shrinking exception list), one refusal corpus with a single fast runner, mutation only in clones (a lint forbids in-place restore), three tiers (fast, affected, full on a snapshot with `make -k`), and a property test of the law (one edit to a lawful machine is refused with a rule or admitted, and an admitted machine is never refused by Weave for a reason of the language).
2. Name the remaining Scry refusals: done except the Stage0 command line (bootstrap).
3. Language-side checks of Weave into Scry: measured done on 2026-12-14 for machine-data-v1 (all 13 authoring mistakes of the earlier gap measurement, including gaps and overlaps in a tiling, compute cycles, duplicate unconditional or end edges, a reading state without a symbol edge, an output of 33 bytes, a component above 1 Mi bits and an atom width mismatch, are refused by Scry with a rule; the admission property finds no Scry-admitted machine that Weave refuses). Done in slice 19 (see req/machine-compose-v1.md): the refusal of Scry is total, except that the data checks of a machine wait for a fault in its forms. Open: give the first refusal one order across phases (today the order is that of the checks of each phase, and agrees only for one fault), make the refusal of Scry total (decided 2026-12-14: a single refusal is partial information, and L10 asks for an exact first refusal and zero partial output, which a total list keeps: the first entry is the exact first refusal, nothing is written, and the list is bounded by the source because each fault is one rule, one subject and integers; there is no cap; a fault that only follows from an earlier one is marked as a consequence, not listed as independent), and extend the admission property to the other dialects and to compositions.
4. Oracle chapters for the other dialects and a worked walkthrough (the split of the refusal table by family is done).
5. Per-step RED, USE and golden signals, then the inspector and effects decisions.
6. Self-hosting steps that remove a non-Rune dependency from the room.

After version 1 (decided 2026-12-14): remove the fixed ceilings of Scry (`rune-scry-limits-v3`), first the source size, which a consumer outside this repository has already reached. The bound of a run becomes the input itself, plus an optional budget that the caller sets for one run (default none), so a cap is a parameter of the run and never a law. Needs an iterative reader for nesting depth, and custody that streams or takes the size from the file; the bounds of Weave and the other phases are a separate question.

## Habits learned

- A full self-assess takes about 90 minutes and stops at the first failure: run it on a snapshot copy, with the remaining targets under `make -k`, and never edit a tree while a suite that mutates it runs.
- A mutant must build; an unused variable is an error, so guard a mutation with `&& false` or `ignore`.
- Re-pin the digest of the teaching table in `oracle_core.ml` and in `run_oracle_topic_v1_tests.sh` whenever the table changes.


## Composition admission property (2026-12-16)

`make test-composition-admission-property` takes the cascade composition, changes it by one random edit of its text (750 cases, three fixed seeds) and asks Scry, then Weave under `machine-compose-v1` with the stage objects. Scry refuses with a rule or admits; what it admits, Weave binds, except for a stage that names another machine than its object (a fact of the binding, since the objects are not in the source) and what the independent reference (`compose_ref.py`) also refuses with the plans of the stages: a stream of a run longer than `cut * max`, an instance wider than the stage.

The first run found two classes that Scry could decide, and Scry now does: `composition-slice-outside` (a slice that ends beyond what its source can hold: an input, a literal, a `cat` of those, or the declared `bound` of a run, which is an upper bound of the length that Weave derives) and `composition-stream-over-product` (a product over a stream whose length the source fixes, made of inputs, literals, `cat` and `slice`, longer than `cut * max`). Both are sound and not complete: a run is as long as the least of its plan and of its declaration, so a slice or a stream of a run that only the plan shows too long is Weave's. The list `KNOWN` in the property names what is left, and may only shrink.

## Reader refusals report every fault (2026-12-17)

The lexical bounds (atom transport, string, nesting, cardinality) and the atom taxonomy (identifier, hex payload, digest, decimal, semantic string) each make one pass over the source and now report every rule they find, each rule once, in the order met; the first is the exact first refusal and the rest follow as `also`. Still first-fault only: the parse error (no form exists to go on) and the generator (`Rune_expand` returns one error). Corpus case `total-report-atoms-of-two-classes-wrong`; a mutant that keeps only the first atom fault is caught. Two lexical bounds together need a source too large for the corpus, so that case stays with `run_scry_limits_v3_tests.sh`.

The generator (`for`, `schema`, `use`) goes the same way: an item that is refused is left out and the walk goes on with its siblings, each rule is reported once, in the order met. Where a refused schema definition leaves the first definition of the name in force, a later use is judged against that one, so a second fault such as `use-arity` may follow `schema-twice`; it is a fault against the definition that stands, and the report says so by naming it. Corpus case `total-report-generator-faults-of-two-kinds`; a mutant that stops the walk at the first fault is caught. Only the parse error is still first-fault: no form exists to go on.

## UNCOVERED shrinks to 20 (2026-12-17)

Ten refine rules (nine now have a corpus case built from the refine fixtures; `refinement-body-forms` stays with the refine suite) and the six semantic-grammar rules moved into the corpus. What is left: two shared admission rules (`component-count`, `width-product`), five limits too large for a corpus, two suffix rules carried by a file name, the finite-input guards (`edge-input-unlabelled`, `ir-refused`, `ir-not-canonical`, the three `bcm4-*`), two command-line options, `tiling-gap-open` (a cascade) and `refinement-body-forms`.

## Finite-input suites repaired (2026-12-17)

`scry -` (and a pipe, and a directory) is refused by the named rule `source-transport`: transport is bounded regular files only. The P0 suite expects that refusal where it expected byte-equal stdin validation. The P1 suite no longer holds the Scry source, the two dune files and the P0 test script by digest from the P0 manifest (those change for other reasons and are held by running the suites); the manifests themselves are untouched, because later manifests pin them. All four finite-input suites pass.

## The refusal report in Rune (2026-12-17, slice 27)

`rune scry --format rune SOURCE` prints the report of every fault of SOURCE as one Rune form on standard output, writes nothing beside it, and exits as Scry does (0 admitted, 1 or 3 refused). The form is the dialect `refusal-report` (suffix `.refusal-report.rune`), which Scry validates like any other:

    (refusal-report report
      (rosetta ...)
      (source-sha256 <sha256 of the bytes of the source; zero when the source was not read>)
      (fault (rule R) (subject KIND IX) (facts F...) (at LINE COL) [(after R...)])...)

An admitted source has a report with no fault. The text of a refusal is not stored in the report: the teaching table renders it from the rule and its facts, so the two cannot differ.

What Scry admits as a report (ten rules, taught in the `dialects` table, a case each in the corpus): the form and one digest; every rule is a rule of the table and its facts fill exactly the slots of its entry; the kind of the subject is one of a closed list; each fault that follows from others names exactly the causes the table gives that the report also holds; the first fault is a root; the rest keep the one order of every report (roots, then cascades, each by line, column and rule); no fault is written twice. The one order now holds for every refusal that finds several faults, not only for those of a machine: the reader's bounds, the atom taxonomy and the generator sort their rest by position as well. A column of a parse error counts from 1, as every other position does (Parsexp counts from 0).

Reading of the properties. Merging two reports is a union followed by the dedup and the order: associative, commutative and idempotent, with the empty report as identity, so reports of one source form a join-semilattice; the set of possible faults is finite for a profile (a closed rule list, bounded facts), so it is a finite bounded lattice, which is complete and cocomplete as a category. The meet, the faults two reports share, is what the differential comparison of the oracle and Rune takes. These hold per profile because the caps are per profile.

Tests: `run_refusal_record_v1_tests.sh` with the independent reader and printer `refusal_record_check.py`: for each of the 392 cases of the corpus the report equals the `.expect` file, names the digest of the source, is printed again byte for byte from what the reader found, and is admitted by Scry; 12 mutants of the emitter and the validator are caught. Not yet: the subject as a path through the containment spine (the subject is still `KIND IX`, flat, so a fault inside a nested machine does not yet say where), `rune scribe` layout for this dialect, and a chapter of the Oracle that teaches the report.

## MELTS, first slice (2026-12-17)

`rune melts record` produces `rune.melts/1`, profile `boolean-single/1`, from a machine woven to a kernel object, with the kernel's own step as the decision; both branches verify with an independent reader and with the reader of the consuming team, unchanged. Identities are name paths (`machine:M/state:S`, `machine:M/edge:S>T`, ...), the same key the refusal report will use for the subject of a fault. See `req/melts-v1.md`; the Rune canonical form, the observation map and the Rune semantic player are next.

**Rule (2026-12-17): the Oracle teaches every capability.** The topic `observing` teaches `rune melts record`; each example of it is run by its test and each refusal it cites is the code the command prints. The next MELTS slices (the Rune form of the bundle, the observation map, the semantic player), the refusal report and the batch file each ship their entries and runnable examples, and are not done until they do.
