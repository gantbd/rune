# `rune scribe` edit sentences (v1)

Status: **implemented (first drop, 2026-12-15).** `src/ocaml/frontdoor/scribe_edit.ml`, wired in `run_scribe` (`composition_core.ml`); tests in `src/ocaml/test/run_scribe_edit_v1_tests.sh` with the independent checker `scribe_edit_check.py`; taught by the `edit*` entries of the Oracle topic `authoring`.

## 1. Why

An agent whose only tool is Rune should not spend tokens on layout, and should not be able to leave a machine that Scry refuses. Scribe already owns the one canonical layout and already refuses what Scry refuses (`req/scribe-and-augur-v0.md`). The edit sentences give it the other half: say what changes, in words, and get the canonical file or the whole refusal. They read as English because the same surface serves an agent and a person reading the log.

## 2. The sentences

One canonical spelling for each; no synonyms, so the Oracle teaches one thing and the tests hold one case. A run is `rune scribe [--dry] SENTENCE [then SENTENCE]... in FILE`.

| Sentence | Meaning |
| --- | --- |
| `new machine NAME because TEXT with KEY TEXT ...` | a file that is not there yet; the rosetta of the machine, every key given |
| `add state NAME [because TEXT] [with KEY TEXT]...` | `(state NAME ROSETTA)` |
| `add signal NAME [because TEXT] [with KEY TEXT]...` | `(signal NAME ROSETTA)` |
| `add edge from A to B [emitting S] [containing FORM]... [because TEXT] [with KEY TEXT]...` | `(edge (from A) (to B) ROSETTA [(emit S)] FORM...)` |
| `add component NAME as FORM` | `(component NAME FORM)` |
| `remove state\|signal\|component NAME` | that form |
| `remove edge from A to B [containing FORM]...` | the one edge that matches; two matches are refused with their number |
| `add form FORM`, `remove form FORM` | one machine-level form written whole, and the one equal to it; the escape for every form no other sentence covers |
| `set initial to NAME` | replaces `(initial X)`, or adds it |
| `rename state A to B` | the state and every `from`, `to` and `initial` that names it |

A name is one argument of the command line, so a state called `to` or `then` needs no quoting. A rosetta of a made form takes every key from the rosetta of its machine; `because TEXT` sets the intent and the outcomes, `with KEY TEXT` sets one key (`with values` takes atoms separated by spaces). `new machine` has no parent to copy from, so it must give all eleven. `then` joins sentences; the whole run is applied to the tree and admitted once.

## 3. Laws

1. **Only an admitted result is written.** The tree is laid out by the printer of `Scribe`, a copy goes through Scry, and the file is replaced atomically only when Scry admits it. A refused run leaves the file byte-identical, leaves nothing beside it, exits 2 and prints Scry's whole report (every fault, roots and cascades) after the words `EditRefused`.
2. **Every output is canonical.** The printer is the one `rune scribe format` uses; `rune scribe --check` passes on every file a sentence writes, and the layout is a fixed point.
3. **A sentence changes what it says.** Delta laws, held by an independent checker with its own reader: add and remove change one child, rename changes the names and nothing else, `set initial` leaves one `initial`, and a state added and removed again returns the file.
4. **Completeness of the first drop.** Machines built from nothing by sentences (30 seeded chains of states, signals, components and edges, with and without `containing`) equal the same machine written down directly and laid out by `rune scribe -o`.
5. **The Oracle teaches only what runs.** Each `Example:` of an `edit*` entry of the authoring chapter is run on a base machine by the test and does what the entry says; an `Example, refused:` is refused and changes nothing.
6. **No new file kind.** No sidecar, temp file or report file is left; `--dry` prints the result and writes nothing.
7. **`format` is unchanged.** `rune scribe FILE...` is `rune scribe format FILE...`; its layout is pinned by the golden hashes as before.

## 4. Why admission is whole-machine

A machine needs its states, its initial state, its edges and its signals together: a state that no edge reaches is refused, an edge to a state that is not declared is refused, a signal that no edge emits is refused. So a half-built machine is not admitted, and one sentence at a time cannot build one. A run of sentences joined by `then` is one admission, and the Oracle says so in its first entry (`edit`). The edit tool is the constructive side of the first-refusal rule: a faulty file cannot be made by it.

## 5. Not yet

- Verbs for the data forms of a machine (`on-symbol`, `on-value`, `next`, `old`, `atom`, `emit` bytes), for gates, relations and conditions, and for compositions. Until they exist, `containing FORM` carries any clause of an edge and `add form FORM` any other form of a machine, so every admissible machine can be built by sentences.
- `--before` and `--after` placement; the new form is appended and the printer keeps the order within a kind.
- A report in Rune (`--format rune`), and a batch written as a Rune file of the same sentences.
- Edits of the other dialects (world, config, flow, manifest).
