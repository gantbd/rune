# DirectC0BootstrapEvidenceProfileV1 baseline observation v2

Status: **CONTRADICTION HELD before build A; no retry**.

This run supersedes only the preflight boundary of v1 evidence
`b53d8750108c6e203db6d06cc9be019ed345b659`: internal linker argv/environment
is residual runtime telemetry rather than pre-build authority. All other subject,
input, isolation, DCTREE4, no-retry, cleanup, and nonclaim laws remained exact.

## Frozen subject and inputs

- baseline commit `389954d2b61696fbc1551237abe2e8f84f39f3ba`;
- baseline tree `10df794113f3a400334e3eca96fa3fc302e5aadf`;
- supplied full-tree-list digest
  `8825b2612f0ca794b3f0d7de9309957845785897b8763266bef56332c21b084a`;
- target `aarch64-apple-darwin`;
- exact cargo/rustc/rustfmt/rustc-driver and two sysroot identities from the v1
  evidence, all reproduced;
- top-level linker `/Library/Developer/CommandLineTools/usr/bin/clang`,
  124,676,976 bytes, SHA-256
  `1590ac950a3d627817d09ade5cb60b2115f17a72182a3141e010b4bcc482a0c9`;
- SDK `/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk`, version 27.0,
  build 26A425; and
- all 39 authorized crate archives present with SHA-256 equal to their exact
  baseline `Cargo.lock` checksum; excluded Windows-only archives were not selected.

The observation harness SHA-256 was
`3757052a007b3bb03d31369853eba1f30c0e3296fe435041644c745083dc53dd`.
The DCTREE4 encoder SHA-256 was
`2115b6814800139573dbbed4a84022b416d880f4737ede256856dd9424ef206f`.

No candidate, provisional source, builder overlay, prior target tree, seed
attachment, compiler change, or platform change entered the run.

## First refusal

Root A was initially absent and was created once. The exact baseline Git tree was
materialized without overlay into:

```text
/private/tmp/direct-c0-bootstrap-evidence-profile-v1-a/input/work
```

Before any DCTREE4 identity or Cargo invocation, complete-tree kind validation found
15 exact Git mode-120000 entries under `bin/`. The DCTREE4 law admits only kind 00
directory and kind 01 regular-file and explicitly rejects symlinks.

The first entry in raw-path-byte order was:

```text
path: bin/corpus_check
Git mode: 120000
kind: symbolic link (unadmitted)
link bytes/target: ../src/ocaml/_build/default/corpus_check.exe
```

The complete ordered rejected set was:

```text
bin/corpus_check
bin/distinguishability_prover
bin/flow_export
bin/fold_check
bin/forge
bin/lattice_check
bin/ley
bin/machine_path_check
bin/preservation_prover
bin/ref_resolve
bin/rune_loader
bin/scry
bin/smith
bin/t6_prover
bin/term
```

Exact observed physical symlink rows, in raw-path-byte order, were:

| Path | `lstat` mode (octal) | Target bytes | Literal target bytes | SHA-256(target bytes) |
| --- | ---: | ---: | --- | --- |
| `bin/corpus_check` | `120755` | 44 | `../src/ocaml/_build/default/corpus_check.exe` | `f86a0084eb24ee84a0dd0562b20f62d7c02709a5c1c83bcb193119b1930b12e8` |
| `bin/distinguishability_prover` | `120755` | 57 | `../src/ocaml/_build/default/distinguishability_prover.exe` | `53f4a520208baadcd814657547c9a2bb84a1430e23513e71e709032501c8bb41` |
| `bin/flow_export` | `120755` | 43 | `../src/ocaml/_build/default/flow_export.exe` | `ea66ce0347779766d118da77bf3b0aa86d0c620fdfd80c660fd1700bb3ee6f0e` |
| `bin/fold_check` | `120755` | 42 | `../src/ocaml/_build/default/fold_check.exe` | `2e1a5095ca33ca120593d25a0d253afae798370ac9e83b098cb89d3e59f9531b` |
| `bin/forge` | `120755` | 30 | `../src/rust/target/debug/forge` | `dbf0115da7930e3cb9b39698ece00466a06d70741ee235a0d6ec769dd1e2284f` |
| `bin/lattice_check` | `120755` | 45 | `../src/ocaml/_build/default/lattice_check.exe` | `b3df30ece1678a7fda1ae3dc0ba0437c529a52c26fcd3c06b79e2bcedbb179ec` |
| `bin/ley` | `120755` | 28 | `../src/rust/target/debug/ley` | `b0ec552a880c815eba4076d28c44107a2d5a7ef46ca90dc15bad8904b2c5ec50` |
| `bin/machine_path_check` | `120755` | 50 | `../src/ocaml/_build/default/machine_path_check.exe` | `08269cdaeb838a987f90d2f29c9e12e0112fdcbecec1f14b465bfa91c8a8cfee` |
| `bin/preservation_prover` | `120755` | 51 | `../src/ocaml/_build/default/preservation_prover.exe` | `5ae5ed8f5705b66724ad218dcaa26f5acf066cd1454c50247162ad40077a7743` |
| `bin/ref_resolve` | `120755` | 43 | `../src/ocaml/_build/default/ref_resolve.exe` | `b6bc484bf4decb32ada0fab146c6036a1790f877dd1fdb5ef61c21eba99a119a` |
| `bin/rune_loader` | `120755` | 43 | `../src/ocaml/_build/default/rune_loader.exe` | `d5cc3837b522870f48c9f31163bd076af3fd8b10c9317e63ea0edf44e203823b` |
| `bin/scry` | `120755` | 36 | `../src/ocaml/_build/default/scry.exe` | `65b4e25e70127674bddad5a208913bc6b18e4a3b26098b7247b4b78abf7a616d` |
| `bin/smith` | `120755` | 30 | `../src/rust/target/debug/smith` | `dd90724ad38f7cf926dc53993a5a8caf46904b3b54767b97812028b7aa1f4cc0` |
| `bin/t6_prover` | `120755` | 41 | `../src/ocaml/_build/default/t6_prover.exe` | `0a0a934258e8c22df49ddf903aa279d839b3a3c8ce862b4432cc96325ea54c29` |
| `bin/term` | `120755` | 29 | `../src/rust/target/debug/term` | `0295c2f1653ced705b37a9d5ac7a116434393627b0f9a9409995893a835b0653` |

This is a Boolean contradiction between the exact baseline tree/full-tree custody
subject and the frozen DCTREE4 kind registry. Dropping the paths, following their
targets, rewriting them as files, widening the registry, or encoding link text as a
regular file would change the subject or codec and is not authorized.

## Attempt and custody accounting

- Root A creation/materialization slots consumed: one.
- Root A Cargo build attempts: zero.
- Root B creation/materialization slots consumed: zero; root B remained absent.
- Root B Cargo build attempts: zero.
- DCTREE4 artifacts: zero; validation refused before encoding.
- DCCARGO4/DCBUILD4 attachment values: none.
- Cargo/rustc/rustfmt/linker invocations: zero.
- stdout/stderr build captures: none.
- Target result: none.
- A/B equality claim: none.
- Published/promoted authority: zero.

No repair or retry was attempted. Root A was not reused, and B was not started after
the first decisive contradiction.

## Reverse-cleanup receipt

After this counterevidence and all 15 symlink rows were sealed, custody deleted only
the exact consumed disposable root:

```text
/private/tmp/direct-c0-bootstrap-evidence-profile-v1-a
```

Independent pathname checks then proved both required roots absent:

```text
/private/tmp/direct-c0-bootstrap-evidence-profile-v1-a  absent
/private/tmp/direct-c0-bootstrap-evidence-profile-v1-b  absent
```

No cleanup failure, survivor path, artifact promotion, or second attempt occurred.

## Exact next gate

The accountable authority must choose and freeze one nonambiguous subject law before
another attempt:

1. version DCTREE to admit a canonical symlink row with exact link-text bytes and
   preserve all 15 baseline entries; or
2. freeze a narrower source-input subtree/manifest that excludes `bin/` and issue a
   new complete-tree authority and digest.

Neither choice can be inferred by an observer. A new attempt requires new named
single-use roots and a successor authority; the consumed A root cannot be reused.

## Nonclaims

This evidence makes no build, DCTREE4, DCCARGO4, DCBUILD4, reproducibility, target,
candidate, overlay, stage-1 admission, promotion, production, or recursive
SDK/platform qualification claim.
