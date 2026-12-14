# `rune scribe` and `rune augur` (design, v0)

Status: **design-only.** Smith's formatter and language server keep their value but are not Weave's business. Each becomes its own Rune verb. Names chosen by the owner (2026-12-01): **scribe** (the fair copy in the standard hand) and **augur** (reads the signs and speaks them to the editor). Smith is archived at `archive/rust/smith` (`src/fmt.rs`, `src/lsp.rs`); those files are the behavioural reference, not code to port blindly.

Both verbs are **derived from Scry and may never disagree with it**: neither judges a source, neither writes anything Scry would refuse, and neither has a side channel into Weave or Engrave.

## 1. `rune scribe`

Precedent, taken from both: **gofmt** has no options, one canonical style that is nobody's favourite and everybody's agreement, and `-l` to list what differs. **rustfmt** rewrites in place by default, takes many files, and has `--check` for CI. Rune takes the union and refuses the knobs: no configuration file, no style options.

```text
rune scribe FILE|DIR...           rewrite each file in place, atomically (a DIR means every *.rune under it, in sorted order)
rune scribe --check FILE|DIR...   write nothing; list on stdout each file that is not canonical; exit 2 if any is
rune scribe -o OUT FILE           write one file's canonical form to OUT without touching FILE (never replaces; reuses OUT only on exact byte equality)
```

**All or nothing.** Every named file is first read and passed through Scry; if any is refused, nothing is written, the refusal names the file and Scry's reason, and the exit is 2. A run that writes writes only after all inputs are valid. Exit 0 means every file is now (or already was) canonical.

**Layout.** Width-based, one canonical layout: a form that fits in 96 columns stays inline; one that does not breaks with its head on the first line and each remaining clause on its own line, indented two. A `(rosetta ...)` always breaks one clause per line.

**Section order is the disclosure order.** Agents read `.rune` files, so the canonical order lets a reader stop at any depth and still hold a true, complete picture of what it has read so far:

| Depth | Sections | A reader who stops here knows |
| --- | --- | --- |
| 0. what and why | `rosetta` | the purpose, the outcomes, the authority |
| 1. the bounds | `permits`, `ref`, `condition` | what the machine may touch and depend on |
| 2. the space | `initial`, `component`, `exits`, `state` | where it starts, the product it carries and every place it can be (the data forms rank with `initial`, decided in `5e84d131`; the independent checker `scribe_check.py` now ranks them so) |
| 3. the dynamics | `edge` | every way it moves, in authored order |
| 4. the detail | `gate`, `signal`, then any other section | why an edge fires and what it emits |

The sort is *stable* and reorders sections only. The order **inside** a section is never changed, because it can be meaning: states are ranked by authored order (the halting rank of a body), and edges are scanned in authored order by the step law. A source with a form scribe does not recognise keeps it, after depth 4, in its authored place relative to other unknown forms.

Generators (`req/machine-data-surface-v1.md`): a `for` takes the rank of the forms it generates (the expander admits one kind per generator); a `schema` sorts right after the rosetta, ahead of every `use`; a `use` takes the rank of the KIND it states (`(use KIND NAME ARG ...)`; Scry refuses a KIND that is not the schema's declared one, so no table of schemas is needed and a rank is a function of the form alone, decided 2026-12-04). Because Scry embeds the *expanded* source, the IR law is unchanged.

**Laws (each is a test that can fail).**

1. **Idempotent.** `scribe(scribe(x)) = scribe(x)`.
2. **Meaning-preserving.** `scry(scribe(x))` is byte-identical to `scry(x)`. This is the defining oracle; it proves the reorder never moves meaning, and a mutant that reorders states or edges is caught by it.
3. **Scry first.** Input must pass Scry. A source Scry refuses, including any with a comment (comments are forbidden in a rune, rule `comment-forbidden`, and are Scry's error, never silently erased), is refused with Scry's reason, exit 2, nothing written.
4. **Disclosure order.** In the output, every depth-0 form precedes every depth-1 form, and so on; checked on the corpus.
5. **Total and bounded.** A pure function of the bytes; output at most a fixed multiple of the input; no host reads other than the named files.
6. **Atomic.** Replacement writes a sibling file and renames it; a crash leaves the original or the new file, never a mixture.

**Oracle.** Laws 1, 2 and 4 over every `.rune` in the repository; mutants of the printer (wrong indent, a section moved a depth, two edges swapped, two states swapped, a form dropped, the width changed, a comment erased) each caught; a differential against the archived Rust formatter on the corpus where its output is defined, every difference fixed or recorded as an owner decision; and a test that a refused file in a multi-file run leaves every file unchanged.

## 2. `rune augur`

```text
rune augur            serve the Language Server Protocol over stdin and stdout
```

**Surface (from the reference, in priority order).** `initialize` and document sync; **diagnostics** (Scry's refusals mapped to source ranges, nothing else); **formatting** (scribe's exact output); document symbols (outline of states and edges); hover (a form's rosetta or declared meaning); completion (the closed vocabulary Scry accepts at that position); references and rename (by name, only where Scry resolves the name).

**Laws.**

1. **Never disagrees with Scry.** The diagnostics for a document are exactly Scry's verdict on its current text; an augur that reports clean on a source Scry refuses, or the reverse, fails the oracle.
2. **Formatting is scribe.** The formatting result equals `rune scribe` on the same text byte for byte.
3. **Read-only on user paths, hermetic.** No document path, and no file beside one, is ever written; no network; no process other than Scry's executable. The one thing it writes is a copy of the open text inside a private scratch directory it creates and removes (Scry reads files), nothing else. State is the open documents and nothing else, bounded at 64 documents of 1 MiB.
4. **Closed vocabulary.** Completion and hover draw only from the language's closed grammar and the open document; never from prose or a corpus.
5. **Refuse, do not guess.** A request outside the supported list returns the protocol's method-not-found; a document too large for the bound returns an error and is not partially served.

**Oracle.** A scripted LSP client over stdio replays recorded sessions: the diagnostics equal Scry's for every step; formatting equals scribe; mutants (diagnostic dropped, a stale document served, formatting differing by one byte, a write attempted) each caught; a test asserts the process opens no file for writing and no socket.

### Status

Implemented: `initialize`, full document sync, diagnostics, and formatting. Diagnostics carry Scry's own message and its position, converted from Scry's 1-based byte column to the protocol's UTF-16 columns; a refusal Scry gives no position for anchors to line 1. A ranged change (the server declares full sync) or an oversized or 65th document is refused with a diagnostic and never served, and a stale document refuses formatting. `run_augur_v1_tests.sh` drives a scripted client over every `.rune` in the repository (diagnostics equal `rune scry` for all 239, formatting equals `rune scribe` for all 183 that Scry accepts) and catches 7 server mutants. Hover, completion, outline, references and rename are not implemented and answer MethodNotFound.

## 3. Order

1. `scribe` (smaller, and augur's formatting depends on it): the layout spec as a checked document, the printer, laws 1 and 2 over the corpus, `--check`.
2. `augur` diagnostics and formatting only, with the recorded-session oracle.
3. The remaining augur features, one at a time, each with its own oracle.

## 4. Growth rule

Each verb enters under the standing rule: a named need (a consumer or an editor), totality with a bound, a version, and an oracle that can fail. Both are Scry-bound and add no language construct. The Oracle (`rune oracle`) must teach both verbs when they land.

### Status of `scribe`

Implemented (`rune scribe`, `--check`, `-o`). The repository's own FSMs are scribed: every Scry-accepted `fsm/*.rune` is canonical except 87 listed in `src/ocaml/test/scribe_frozen.txt`, which a frozen custody chain pins by file digest or by typed-IR digest (the BCM4, byte-chunk, P10, direct-c0, finite-input and Smith chains and everything they pin). Scribing those would change digests that are meant to be immutable, and the BCM4 literal image cannot be re-pinned at all (its hard-coded signature prefix commits to the exact image bytes). `run_scribe_repo_v1_tests.sh` fails on any other non-canonical FSM and on a stale list entry. In dev, every other pin moves to the latest.

## 5. Decided, and what is still open

Decided by the owner (2026-12-01): `scribe` follows gofmt and rustfmt (in place, `--check`, no knobs); the section order is a progressive-disclosure order for agent readers.

Open, recommended no for now: **the typed IR (`.rune.ir`) has its own fixed top-level order** (`states, initial, events, compass, narrative, rune-source, rungs, postconditions, transitions`) and is also read by agents. That order is Scry's output; every object, digest and pin is bound to it, so reordering it is a new IR version that re-pins everything, not something `scribe` does. If the IR should also disclose progressively (for example narrative and compass before the mechanical lists), that is a Scry decision to take on its own, with the cost of the re-pin counted.
