# Weave takes over Smith's role (design, v0)

Status: **design-only.** Owner direction: `rune weave` is what Smith was. Smith is retired and archived (`archive/rust/smith`); this note says which of its jobs `weave` takes, which go elsewhere, and in what order, under the growth rule (a named need, totality and a sealed bound, a profile version, an oracle that can fail).

## 1. What Smith was

One tool with eleven verbs and thirteen output targets, projecting typed IR (Scry's output) into other forms.

| Smith verb | What it did | Home in Rune |
| --- | --- | --- |
| `compile TARGET` | scry then codegen, end to end | `rune weave --target T SOURCE` (Weave runs Scry as it already does for profiles) |
| `codegen TARGET` | typed IR to target text | `rune weave --target T INPUT.rune.ir` |
| `build` | several targets at once | repeat `weave --target`; no new verb |
| `compatibility TARGET` | read-only: which authored semantics the target preserves or cannot enforce | `rune weave --target T --check`: prints the verdict, writes nothing (this is also the L15 rule: a target that cannot be faithful refuses) |
| `roundtrip --target markdown` | project to Markdown, edit, put back | a pair: `weave --target markdown` and `weave --put` (see section 3) |
| `put` | apply an edited projection back to source | `weave --put` |
| `parse` | canonical comment-free s-expression of a source | already `rune scry` (consumer contract section 3) |
| `fmt` | canonical source text | decision needed (section 4) |
| `language`, `lsp` | editor support | not Weave; decision needed (section 4) |
| `native-candidate` | arm64 native object | superseded by `rune engrave` |

## 2. Targets: a closed table, as Engrave has

Weave gets a closed list of projection targets, `rune weave --list-targets`, each row with a readiness (`implemented` or `designed`), exactly like the Engrave table. A target outside the list refuses; a `designed` target refuses `MissingTargetImplementation`; nothing falls back.

| Target | Kind | Today | Live need found |
| --- | --- | --- | --- |
| `rust` | executable codegen | implemented (`--target rust`) | yes (a legacy consumer compiles to it) |
| `markdown` | documentation projection, invertible | designed | yes: the main consumer use is `roundtrip --target markdown` |
| `mermaid`, `plantuml`, `d2` | diagram projections, one way | designed | none found |
| `nl` | natural-language projection, one way | designed | none found |
| `typescript`, `elixir`, `gleam`, `erlang`, `nif` | executable codegen | designed | none found |
| `domain-rust`, `domain-test-rust` | domain artifacts | implemented as `weave --profile` / `--target rust` domain forms | yes |

Rust stays a Weave target only (and a test oracle), per the standing decision. The rows with no found need stay `designed` and are not built until a consumer names one.

## 3. The invertible pair (`markdown`)

`markdown` is the one projection a consumer edits and gives back, so it carries a law the others do not: for every source `S`, `put(project(S), S) = S` and `project(put(P, S)) = P` for every edited projection `P` the put accepts (the lens laws; the existing `ir.rs` tests `lens_getput` and `lens_putget` state them). `put` refuses what the lens cannot place; it never guesses. The oracle is the two laws over a corpus plus mutants, in the style of the other tests here.

## 4. Decisions for the owner

1. **Which targets to build first.** Recommended: `markdown` with `put` (the largest live use), then `rust` conformance through the new table; leave the rest `designed`.
2. **`fmt`.** Canonical source text is not a projection of IR (it keeps the author's form). Options: a `rune scry --fmt` mode, or drop it. Recommended: `scry --fmt`, since Scry already parses and canonicalizes.
3. **`language` and `lsp`.** Editor support is a separate surface; recommended: out of scope for the toolchain core until a named editor need.
4. **Oracle for executable targets.** `compatibility` is the semantic-preservation check; recommended: carry it over as `--check` and require it to pass before any executable target becomes `implemented`.

## 5. Order

1. This table and `--list-targets` (data and a refusal path; no new target).
2. `weave --target markdown` and `--put` with the lens laws as the oracle.
3. `--check` for `rust`, then any further target a consumer names.
