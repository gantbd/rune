# Weave's role after Smith (design, v0)

Status: **design-only.** Owner direction: Weave targets the output language and replicates none of the downstream toolchain. **The only guarantee is that `rune weave` produces valid target code, or the neutral object.** Smith is retired and archived (`archive/rust/smith`).

## 1. The guarantee, and what it excludes

`rune weave` has two outputs and no third:

1. **The neutral object** (`.rune.obj`), for a profile: `rune weave --profile P --entry E INPUT`. Unchanged.
2. **Valid target code**, for a target language: `rune weave --target T INPUT`. Exactly one output: the source text of language T for the typed IR.

"Valid" means the language's own front end accepts the text: it parses (and, where the language has a checker that needs no project, type-checks). It does **not** mean the program builds in someone's project, is formatted to anyone's taste, passes their tests, or runs. Weave never runs the target's compiler; a target language's own tools are test oracles only, as the assembler is for the encoders.

What Weave is therefore **not**, and Smith's matching verbs are dropped:

| Smith verb | Disposition |
| --- | --- |
| `build`, `compile` (to a binary), `native-candidate` | downstream build; not Weave. A consumer runs its own compiler on Weave's text. `rune engrave` is the only path to an executable. |
| `fmt` | not Weave. It keeps its value as its own verb, `rune scribe` (`req/scribe-and-augur-v0.md`). The target language's own formatter formats Weave's target text. |
| `lsp` | not Weave. Its own verb, `rune augur` (`req/scribe-and-augur-v0.md`). |
| `roundtrip`, `put`, `language` | editing tooling; not Weave. A consumer that edits text edits the target text or the `.rune` source. |
| `compatibility` | not a verb. Its one valid use is inside the guarantee: if T cannot express an authored semantic, Weave refuses with a typed reason and emits nothing; it never emits code that silently drops meaning (L15). |
| `parse` | already `rune scry` (consumer contract section 3). |
| `codegen` | the one job that stays: `weave --target T`. |

## 2. Targets: a closed table

`rune weave --list-targets` prints the closed list of target languages, one row each (`LANGUAGE`, `implemented|designed`, the validity oracle's name), like Engrave's list. A language outside the list refuses `UnknownWeaveTarget`; a `designed` one refuses `MissingTargetImplementation`; nothing falls back.

| Language | Today | Need |
| --- | --- | --- |
| `rust` | implemented (`weave --target rust`, machine and domain forms) | live: a consumer compiles the Rust text itself |
| `markdown` | designed | live: a consumer asks for Markdown; as a one-way projection only (no `put`) |
| `typescript`, `elixir`, `gleam`, `erlang`, `nif`, `mermaid`, `plantuml`, `d2`, `nl` | designed | none found; stay `designed` until a consumer names one |

Rust remains a Weave target only (and a test oracle), per the standing decision.

## 3. The oracle that can fail

For each implemented language:

- **Validity.** The emitted text for a corpus of machines is accepted by the language's own front end (for Rust, a parse or `--emit=metadata` check) in a test; mutants of the emitter that produce invalid text are caught.
- **Determinism.** Same IR, same bytes.
- **Fidelity or refusal.** Every authored semantic is either present in the text or the target refuses; a differential against Invoke on the machine's behaviour where the language can run it.
- **Hermetic.** Weave reads only its input and writes only its output; no network, no host tool.

### Status

Implemented: the closed list (`rune weave --list-targets`, equal to `fsm/rune-weave-targets-v1.config.rune`), the typed refusals, and `rust` under a validity check (the emitted module is accepted by `rustc --emit=metadata -D warnings`, and the output is deterministic); `run_weave_targets_v1_tests.sh` also catches 6 resolver mutants. `markdown` and the other languages stay `designed`.

## 4. Order

1. `weave --list-targets` and the closed table, with the refusals above (no new language).
2. Bring `rust` under the table with the validity oracle.
3. A further language only when a consumer names it.

## 5. For the owner

- Is Markdown a Weave target at all (one-way text), or is it a consumer's own concern? Recommended: leave it `designed` and build it only if a consumer asks for the text itself.
