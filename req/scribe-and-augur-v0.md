# `rune scribe` and `rune augur` (design, v0)

Status: **design-only.** Smith's formatter and language server keep their value but are not Weave's business. Each becomes its own Rune verb. Names chosen by the owner (2026-12-01): **scribe** (the fair copy in the standard hand) and **augur** (reads the signs and speaks them to the editor). Smith is archived at `archive/rust/smith` (`src/fmt.rs`, `src/lsp.rs`); those files are the behavioural reference, not code to port blindly.

Both verbs are **derived from Scry and may never disagree with it**: neither judges a source, neither writes anything Scry would refuse, and neither has a side channel into Weave or Engrave.

## 1. `rune scribe`

```text
rune scribe FILE.rune [-o OUT.rune]     write the canonical layout
rune scribe --check FILE.rune           exit 0 if already canonical, exit 2 if not; writes nothing
rune scribe --in-place FILE.rune        replace the source atomically (explicit; never the default)
```

**Layout (from the reference).** One canonical, width-based layout: a form that fits in 96 columns stays inline; one that does not breaks with its head on the first line and each remaining clause on its own line, indented two. A `(rosetta ...)` always breaks one clause per line. A machine's children are placed headline-first (rosetta, permits, refs, initial, states, edges, gates, signals, then anything else) by a *stable* sort that reorders sections and never the order inside a section.

**Laws (each is a test that can fail).**

1. **Idempotent.** `scribe(scribe(x)) = scribe(x)`.
2. **Meaning-preserving.** `scry(scribe(x))` is byte-identical to `scry(x)`. This is the defining oracle; it also proves the section reorder is harmless.
3. **Scry first.** Input must pass Scry. A source Scry refuses, including any source with a comment (comments are forbidden in a rune and are Scry's error, never silently erased), is refused with Scry's reason, exit 2, nothing written.
4. **Total and bounded.** Pure function of the bytes; output at most a fixed multiple of the input; no host reads other than the input file.
5. **No replacement.** `-o` follows Weave's publication rule: written without replacing, or reused only on exact byte equality; `--in-place` is the one explicit exception and is atomic (write a sibling, then rename).

**Oracle.** The corpus of every `.rune` in the repository: laws 1 and 2 over all of them; mutants of the printer (wrong indent, reordered clause within a section, dropped form, changed width) each caught; a differential against the archived Rust `fmt` on the corpus where its output is defined, with every difference either fixed or recorded as an owner decision.

## 2. `rune augur`

```text
rune augur            serve the Language Server Protocol over stdin and stdout
```

**Surface (from the reference, in priority order).** `initialize` and document sync; **diagnostics** (Scry's refusals mapped to source ranges, nothing else); **formatting** (scribe's exact output); document symbols (outline of states and edges); hover (a form's rosetta or declared meaning); completion (the closed vocabulary Scry accepts at that position); references and rename (by name, only where Scry resolves the name).

**Laws.**

1. **Never disagrees with Scry.** The diagnostics for a document are exactly Scry's verdict on its current text; an augur that reports clean on a source Scry refuses, or the reverse, fails the oracle.
2. **Formatting is scribe.** The formatting result equals `rune scribe` on the same text byte for byte.
3. **Read-only and hermetic.** No write to any file, no network, no process other than Scry's own library path; state is the open documents and nothing else, bounded in count and size.
4. **Closed vocabulary.** Completion and hover draw only from the language's closed grammar and the open document; never from prose or a corpus.
5. **Refuse, do not guess.** A request outside the supported list returns the protocol's method-not-found; a document too large for the bound returns an error and is not partially served.

**Oracle.** A scripted LSP client over stdio replays recorded sessions: the diagnostics equal Scry's for every step; formatting equals scribe; mutants (diagnostic dropped, a stale document served, formatting differing by one byte, a write attempted) each caught; a test asserts the process opens no file for writing and no socket.

## 3. Order

1. `scribe` (smaller, and augur's formatting depends on it): the layout spec as a checked document, the printer, laws 1 and 2 over the corpus, `--check`.
2. `augur` diagnostics and formatting only, with the recorded-session oracle.
3. The remaining augur features, one at a time, each with its own oracle.

## 4. Growth rule

Each verb enters under the standing rule: a named need (a consumer or an editor), totality with a bound, a version, and an oracle that can fail. Both are Scry-bound and add no language construct. The Oracle (`rune oracle`) must teach both verbs when they land.

## 5. Open for the owner

- `--in-place` (replace the source atomically) is the Go-style convenience; if replacement of an authored file is not wanted from a tool, drop it and keep only `-o` and `--check`.
- Whether the section reorder (headline-first) is wanted as the canonical layout, since it is a reorder and not only whitespace; the oracle proves it harmless, not that it is desired.
