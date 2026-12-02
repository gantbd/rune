# Consumer contract v0

Status: **in force for the commands and binaries listed here, as tested by `src/ocaml/test/run_consumer_contract_v0_tests.sh`.** Anything not listed is not a contract: it may change without notice. Rune is a standalone toolchain; this contract is public and names no consumer.

## 1. Binaries

`bin/` holds exactly these, refreshed by `make link`. `rune` is the one public entry point; the others are corpus helpers with their own frozen usage.

| Binary | Role |
| --- | --- |
| `rune` | `oracle`, `scry`, `weave`, `invoke`, `engrave` |
| `rune_loader`, `ref_resolve`, `lattice_check`, `fold_check` | corpus helpers (usage lines in section 4) |
| `corpus_check`, `flow_export`, `distinguishability_prover`, `machine_path_check`, `preservation_prover`, `t6_prover`, `invoke` | toolchain internals; present, not a contract |

There is no `bin/scry` and no `bin/smith`. Use `rune scry`.

## 2. Verbs and exit codes

| Command | Meaning |
| --- | --- |
| `rune oracle [--format rune]` | the teaching surface; exit 0 |
| `rune scry SOURCE -o OUT.rune.ir` | validate `.rune` source and write canonical IR; refusal exits 2 and writes nothing |
| `rune weave --profile P --entry E INPUT [-o OUT]` | IR to `.rune.obj` (the neutral object) |
| `rune weave --target T --out-dir DIR INPUT` | valid target-language text for language T; Weave's only other output. Only `rust` is implemented |
| `rune weave --list-targets` | the closed list, one tab-separated row per language: `LANGUAGE`, `implemented\|designed`, the validity oracle's name or `none` |
| `rune invoke ...` | interpret an admitted object (see `rune` usage) |
| `rune engrave [--os OS] [--arch ARCH] OBJECT.rune.obj [-o OUT]` | native executable for the host pair, or the named pair |
| `rune engrave --list-targets` | the closed list, one row per line |
| `rune augur` | the language server: Language Server Protocol over stdin and stdout; diagnostics equal `rune scry`'s verdict, formatting equals `rune scribe`; any other request is `MethodNotFound`; exits 0 after `shutdown` then `exit`, 1 on `exit` alone |
| `rune scribe FILE\|DIR...` | rewrite `.rune` source to its canonical layout in place, atomically; all files are proven first and a refusal changes none |
| `rune scribe --check FILE\|DIR...` | write nothing; list on stdout each file that is not canonical; exit 2 if any is |
| `rune scribe -o OUT FILE` | write one file's canonical form to OUT; never replaces a different file |

**Exit codes (v0).** `0` success. `2` every refusal and every malformed invocation; an unknown subcommand prints usage and exits 2. No other code is used by these verbs.

**`--list-targets` rows** are tab-separated: `OS/ARCH`, `TRIPLE`, `implemented|designed`, comma-separated profiles. Only `implemented` rows produce an executable.

**Typed refusals of `engrave`** print one line on stderr, `rune: engrave: CODE: orientation`, publish nothing, and exit 2. Codes: `UnknownEngraveTarget`, `MissingTargetImplementation`, `UnsupportedProfileOrEntry`, `NeutralObjectRefused`, `InvocationMalformed`, `InputSuffixMismatch`, `OutputSuffixMismatch`.

Known v0 irregularity, kept honest: `scry` reports a refusal as `rune scry refused: ordinal=N;detail=N;phase=N`, a different shape from `engrave`. A machine-readable (JSON) refusal is a v1 candidate; v0 promises only the exit code and that nothing is published.

## 3. Reading canonical source structure

A consumer that needs the comment-free, canonical s-expression of a `.rune` file (for example to read its `rosetta` or `citation` forms) runs `rune scry FILE.rune -o FILE.rune.ir` and reads the IR. The IR keeps `rosetta`, `foundations` and `citation` forms. Differences from a plain re-emit that a consumer must handle:

- non-ASCII text is written as decimal byte escapes (`\226\128\148` for an em dash), not as UTF-8;
- Scry **validates** the source, so an invalid file is refused where a plain re-emit would have printed it;
- the output is a file, never stdout; Scry accepts regular-file input and output only.

## 4. Helper usage (frozen v0)

```text
rune_loader ENTRY.rune --namespace NS=DIR [--namespace NS=DIR ...]
ref_resolve NAMESPACE:barename --namespace NS=DIR [--namespace NS=DIR ...]
fold_check FOLD.rune TAG [TAG ...] [--roles-dir DIR]
fold_check FOLD.rune --list-rules [--role ROLE] [--roles-dir DIR]
lattice_check LATTICE.rune NS:ROLE NS:ROLE [NS:ROLE ...] --namespace NS=DIR [--namespace NS=DIR ...]
```

Each prints its usage line and exits 2 when run with no arguments.

## 5. Migration from the retired names

| Retired call | Use |
| --- | --- |
| `rune/bin/scry FILE` | `rune scry FILE -o FILE.rune.ir` |
| `rune/bin/smith parse FILE` | `rune scry FILE -o FILE.rune.ir`, then read the IR (section 3) |
| `rune/bin/smith codegen` and `compile` (text output) | `rune weave --target T --out-dir DIR` (`req/weave-as-smith-v0.md`; only `rust` is implemented, any other listed language refuses `MissingTargetImplementation` and an unlisted one `UnknownWeaveTarget`) |
| `rune/bin/smith fmt` | `rune scribe` (`req/scribe-and-augur-v0.md`) |
| `rune/bin/smith lsp` | `rune augur` (`req/scribe-and-augur-v0.md`; diagnostics and formatting only) |
| `rune/bin/smith build`, `roundtrip`, `put`, `language`, `compatibility` | none: Rune does not replicate the downstream toolchain. Weave's only guarantee is valid target code or the neutral object. |

## 6. What is not promised

Process-level concurrency, output ordering across files, the text of `oracle`, the bytes of any diagnostic other than the typed `engrave` lines above, and any command not in this document.
