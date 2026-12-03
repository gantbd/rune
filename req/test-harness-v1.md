# Test harness v1: the mutation engine

Status: **implemented for six suites; ten suites still use the older in-place pattern.** Written 2026-12-03.

## Need

A suite that requires its checks to catch injected faults ("mutants") used to rewrite the source file under test, rebuild, run the whole
suite and restore it. Four faults followed from that, and each occurred in this repository:

1. **Serial and slow.** Mutants ran one after another, each running the whole generated corpus: a full `make self-assess` took over half
   an hour, and the machine-data Weave suite alone took about thirty minutes.
2. **Unsafe to interrupt.** A killed run left a mutant in the working tree (`machine_data.ml` kept `if false && …`), and the next run
   failed for a reason unrelated to its own change.
3. **No concurrency.** Two suites could not run together because both edited sources, so the rule "never run two suites at once" existed.
4. **Slow to the first failure.** A caught mutant still ran every remaining case.

## Design (`src/ocaml/test/mutant_lib.sh`)

- **The tree under test is never edited.** Each mutant is applied to a private copy-on-write clone of the working tree (`cp -c` on APFS,
  about 2 s for 1.2 GB; `cp -R` elsewhere). The clone keeps `_build`, so dune finds it relocatable and rebuilds only what the mutation
  touches. A killed run leaves temporary directories and nothing else.
- **Parallel.** Mutants run `MUTANT_JOBS` at a time (default 6) and are reported in the order recorded.
- **Fail fast.** In a mutant run the first failing check ends the suite (`quiet`/`MUTANT_CHILD`); the baseline still runs everything.
- **One interface.** A suite records `mutant "description" 'OLD' 'NEW' [ARG [FILE]]` and `mutant2 …` (a check made twice, removed in both
  places); OLD must occur exactly once. `run_mutants` runs and reports them. A suite defines `root`, `script`, `tmp`, `build` and
  `suite`, then calls `mutant_init "$@"`.
- **Results.** 1 caught, 0 survived, 5 did not build, 4 the mutation did not apply exactly once. Anything but "caught" fails the suite.
- **One lesson.** A mutant child must not run the top-level `dune build` on the original tree: concurrent builds in one root block on
  dune's lock and the run hangs. A child builds only in its own clone.

## Measured (same machine, same corpora, same mutants caught)

| Suite | Mutants | Before (about) | After |
| --- | --- | --- | --- |
| machine-data Weave | 22 | 30 min | 6 min 43 s |
| machine-data Engrave | 14 | 15 min | 3 min 30 s |
| machine-data Invoke | 7 | 15 min | 1 min 43 s |
| atom resolution | 12 | several min | 50 s |
| data forms | 22 | several min | 1 min 27 s |
| Scry limits v3 | 19 | several min | 1 min 28 s |

## Not done

Ten suites still mutate in place and keep the old pattern: atom receipts, Augur, engrave targets, expand, ISA subset, refine, Scribe,
target table, weave targets and the x86-64 encoder. The rule against running two of those at once stands until they move. Targeted
checks per mutant (a named case instead of the corpus) remain a further step where a fail-fast corpus run is still too slow.
