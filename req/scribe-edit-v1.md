# `rune scribe` edit sentences (v1)

Status: **implemented (first drop 2026-12-15; the data, gate, effect, input, composition sentences and placement 2026-12-16).** `src/ocaml/frontdoor/scribe_edit.ml`, wired in `run_scribe` (`composition_core.ml`); tests in `src/ocaml/test/run_scribe_edit_v1_tests.sh` with the independent checker `scribe_edit_check.py`; taught by the `edit*` entries of the Oracle topic `authoring`.

## 1. Why

An agent whose only tool is Rune should not spend tokens on layout, and should not be able to leave a machine that Scry refuses. Scribe already owns the one canonical layout and already refuses what Scry refuses (`req/scribe-and-augur-v0.md`). The edit sentences give it the other half: say what changes, in words, and get the canonical file or the whole refusal. They read as English because the same surface serves an agent and a person reading the log.

## 2. The sentences

One canonical spelling for each; no synonyms, so the Oracle teaches one thing and the tests hold one case. A run is `rune scribe [--dry] SENTENCE [then SENTENCE]... in FILE`. A file holds one machine or one composition; a sentence for the other kind is refused.

| Sentence | Meaning |
| --- | --- |
| `new machine\|composition NAME because TEXT with KEY TEXT ...` | a file that is not there yet; the rosetta of the root, every key given (or all of it, `rosetta FORM`) |
| `add state\|signal\|condition\|relation\|machine NAME [containing FORM]...` | `(KIND NAME ROSETTA FORM...)`; a `machine` is a nested machine, which later sentences reach with `within machine NAME` |
| `add gate NAME requiring FORM [containing FORM]...` | `(gate NAME ROSETTA (criteria FORM) FORM...)` |
| `add edge from A to B [CLAUSE]...` | `(edge (from A) (to B) ROSETTA FORM...)`, the forms in the order of the clauses |
| `add component NAME as FORM` | `(component NAME FORM)` |
| `add exit STATE to DESTINATION`, `remove exit STATE` | a pair of the `(exits ...)` form of a nested machine |
| `add form FORM`, `remove form FORM` | one root-level form written whole, and the one equal to it |
| `add stage NAME of MACHINE`, `add input NAME of N bytes` | `(stage NAME MACHINE)`, `(input NAME (bytes N))` |
| `add run NAME of STAGE [instance E] [stream E] [bound N]` | `(let NAME (run STAGE ...))` |
| `add product NAME of STAGE [cut N] [max N] [stream E] [bound N]` | `(let NAME (product STAGE ...))` |
| `add let NAME as E`, `add ref KIND TARGET` | `(let NAME E)`, `(ref KIND TARGET)` |
| `remove state\|signal\|component\|condition\|relation\|gate\|stage\|input\|let\|run\|product NAME` | that form |
| `remove edge from A to B [containing FORM]...` | the one edge that matches; two matches are refused with their number |
| `set initial to NAME`, `set permits to EFFECT...`, `set output to E` | replaces the form of that head, or adds it (the output is always last) |
| `set input symbol T to N bytes`, `set input stream to K of T`, `set input cost to A B C D` | the three input declarations, replaced as above |
| `within machine NAME SENTENCE` | the sentence, made inside the nested machine of that name (the prefix may be repeated for a machine inside a machine) |
| `rename state A to B` | the state and every `from`, `to`, `initial` and exit that names it |

The rosetta of a made form is placed first, among the forms that the clauses say, unless a `rosetta FORM` clause puts it where it is written, so a form that states its clauses before its rosetta is said as it is. A clause of an edge is one of `emitting S`, `on symbol T`, `on end`, `setting C to V` (V a word or a form such as `'(symbol)'`), `when C is between LO and HI`, `when C is one of 'V V ...'`, `gated by G`, `reads|writes|creates|destroys D`, `containing FORM`. A place ends a sentence: `first` (just after the rosetta), `last` (the default; a composition keeps its output last), `before` or `after` a target, which is `KIND NAME` or `edge from A to B`.

A name is one argument of the command line, so a state called `to` or `first` needs no quoting (only the word `then` between sentences is reserved). A rosetta of a made form takes every key from the rosetta of its root; `because TEXT` sets the intent and the outcomes, `with KEY TEXT` sets one key (`with values` takes atoms separated by spaces), and `rosetta FORM` gives the whole rosetta. `new` has no parent to copy from, so it must give all eleven. `then` joins sentences; the whole run is applied to the tree and admitted once.

## 3. Laws

1. **Only an admitted result is written.** The tree is laid out by the printer of `Scribe`, a copy goes through Scry, and the file is replaced atomically only when Scry admits it. A refused run leaves the file byte-identical, leaves nothing beside it, exits 2 and prints Scry's whole report (every fault, roots and cascades) after the words `EditRefused`.
2. **Every output is canonical.** The printer is the one `rune scribe format` uses; `rune scribe --check` passes on every file a sentence writes, and the layout is a fixed point.
3. **A sentence changes what it says.** Delta laws, held by an independent checker with its own reader: add and remove change one child, rename changes the names and nothing else, `set initial` leaves one `initial`, and a state added and removed again returns the file.
4. **Completeness.** Machines built from nothing by sentences (30 seeded chains of states, signals, components and edges) equal the same machine written down directly and laid out by `rune scribe -o`; and every machine and composition of the repository that Scry admits (189) is converted by an independent script into sentences, built from nothing in one run, and equals its own canonical layout (`make test-scribe-edit-corpus`: 5,976 forms by a named sentence, 123 by `add form`, the latter being the generators `(for ...)` and the top-level forms of the domain artifacts).
5. **The Oracle teaches only what runs.** Each `Example:` of an `edit*` entry of the authoring chapter is run on a base machine by the test and does what the entry says; an `Example, refused:` is refused and changes nothing.
6. **No new file kind.** No sidecar, temp file or report file is left; `--dry` prints the result and writes nothing.
7. **`format` is unchanged.** `rune scribe FILE...` is `rune scribe format FILE...`; its layout is pinned by the golden hashes as before.

## 4. Why admission is whole-machine

A machine needs its states, its initial state, its edges and its signals together: a state that no edge reaches is refused, an edge to a state that is not declared is refused, a signal that no edge emits is refused. So a half-built machine is not admitted, and one sentence at a time cannot build one. A run of sentences joined by `then` is one admission, and the Oracle says so in its first entry (`edit`). The edit tool is the constructive side of the first-refusal rule: a faulty file cannot be made by it.

## 5. Not yet

- A sentence for a generator (`for`, `schema`, `use`) and for the top-level forms of the domain artifacts; each is `add form`, the one escape, and the 123 in the repository are of these kinds.
- A report in Rune (`rune scry --format rune`) and a batch written as a Rune file of the same sentences. Both are one design with the canonical record of a refusal: a dialect that Scry validates, a table that the Oracle teaches, corpus cases and mutants. They wait for that decision (roadmap, step 1 of the lingua franca), and `then` already joins a batch in one admission.
- Edits of the other dialects (world, config, flow, manifest), after the non-turing core is finished.
