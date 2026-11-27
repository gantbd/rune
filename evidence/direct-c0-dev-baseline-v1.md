# Direct-C0 DEV baseline v1

Status: **DEV BASELINE GO / NONADMITTING**

This freezes the first successful reproducible baseline target result after the
MD-authorized reusable DEV resolver loop. It is not a Mu receipt, candidate
opening, source-authorship authorization, restoration proof, admission, release,
or production claim.

## Immutable subject

- Baseline commit: `389954d2b61696fbc1551237abe2e8f84f39f3ba`
- Baseline tree: `10df794113f3a400334e3eca96fa3fc302e5aadf`
- Cargo.lock Git blob: `0fdefaf569f0481bdeb20fe87db89cea4dca430f`
- Cargo.lock size/SHA-256: `16163` /
  `a82398d37856a21d88338c4898bdcf1caa71b9b81e73654825a665ab69e9ec83`
- Canonical closure: 74 rows (68 registry, six path, zero git), 10083 bytes,
  SHA-256 `6ade0598d6d468051094736bbc0541c702239a8a011fc7e39f73b8943bb48d3a`

The six path rows are the baseline workspace packages `forge`, `ley`,
`pies-term`, `rune-author`, `shared`, and `smith`. The attached
`dev-loop.config` is the exact derived closure.

## Resolver result

Metadata attempt 1 correctly failed offline because the local cache lacked
`anstyle-wincon 3.0.11`. The complete local cache audit found five missing
lock-pinned archives: `anstyle-wincon 3.0.11`, `once_cell_polyfill 1.70.2`,
`serial-windows 0.4.0`, `shared_library 0.1.9`, and `winreg 0.10.1`.

Under explicit mechanical provisioning authority, those five archives were
downloaded only from `https://static.crates.io/crates/<name>/<name>-<version>.crate`
and admitted only after exact Cargo.lock checksum verification. All other
archives came from the existing local Cargo cache and were reverified. The final
archive manifest contains exactly 68 rows; size/checksum manifest SHA-256 is
`7ba8d39a2ebd1b418ea5dd3b356924e7c36a0675f62f69bc574b348cba4ff60e`.
The exact index manifest SHA-256 is
`4b677ab4d0aa72f9a990638e16d227badd862a3ac9e1fc71c9a247c12ac34b95`.

Unchanged metadata command:

```text
$AUTHORITY/toolchain/bin/cargo metadata --locked --offline --format-version 1 --manifest-path $WORK/src/rust/Cargo.toml
```

Attempt 2 passed with exit 0, zero stderr, and a 307316-byte JSON result SHA-256
`888b7f27d676e0dbd261fc7cf28e583621aa4bc5a7f0a5c52b7d781ec885c5a2`.
An independent package-set comparison matched all 74 expected identities; its
5651-byte projection SHA-256 is
`afc2dcc871eb81f4e7c6b6bc9ec4f28bd4d9e315a75b45804aca037d032d2425`.

## Build result

Every clean build used the same frozen baseline, tool/cache closure, cleared
environment, offline/locked mode, target `aarch64-apple-darwin`, top-level linker
and SDK, and this command shape:

```text
$AUTHORITY/toolchain/bin/cargo build --locked --offline --release --target aarch64-apple-darwin --manifest-path $WORK/src/rust/Cargo.toml --package smith --bin smith --target-dir $BUILD
```

Four clean builds completed successfully: two isolated target directories and
two sequential clean rebuilds at the same target path. Reported build times were
8.09s, 7.73s, 7.16s, and 7.48s. Every resulting Smith executable is byte-identical:

- size: `3971600`
- mode: `0755`
- SHA-256: `54878df50395225549bdb3008bbe61697e4cf9f693fc1b05ac2ac2c50a396b08`

The attached `binary-comparison.txt` records all four size/hash/cmp results; its
SHA-256 is `55155b9bb148a5f026ddef20becc75730f0c7a6d9e00566e556e7b1910d76e79`.
The attached `smith` is one exact representative.

## Honest output-tree disposition

Complete Cargo target trees were retained and compared without exclusion or
normalization. Their DCTREE4 identities were:

- isolated A: `671f5bb966ddbebc848ad623ae4f93966834af0ba00b67f45e59146f64ee78f3`
- isolated B: `54f106f88b393a6caa991270034903ed2d4269e6312c41f0b914a2c55f9b1c0d`
- same-path C: `d78c7b298a2d5e0d7183db6078d0da525748384d935c18877bb7a67dc69fbe92`
- same-path D: `3a3d84c1cecad1b57f4a9feef782d13d568d3114a9c1694f62568a96c3dac9c3`

All had 557 rows and 68132 encoded bytes, but were not byte-identical. Differences
are Cargo/rustc intermediate state such as `.rustc_info.json`, dep-info, and
build-script `root-output`; final Smith bytes are identical. This DEV milestone
claims reproducible target executable only. Admission-grade complete-tree
reproducibility remains HOLD and is a backlog concern, not silently normalized.

## Input snapshots and custody

Post-run exact DEV snapshots:

| subject | rows | bytes | DCTREE4 SHA-256 |
|---|---:|---:|---|
| reusable authority | 6947 | 1129683 | `bff7727f69152d69447c52ef1ceb6f71d16d367826e6c43e9eee604ba0d080c0` |
| toolchain | 187 | 17925 | `834c274876c0954cf9573be3a02e8a59268bac58dd946c4e62b32b98f38765b9` |
| populated Cargo home | 6758 | 1035438 | `cb60c95ef5b01d3480c08e26fa34b477d9fd9c77f92d962eb1dbdb8d260e640c` |
| baseline work | 487 | 47497 | `e21e719161af0c08711c5c9954de72cbe7e620c4b61af5364c458a55c0b6b81c` |

Tool manifest SHA-256:
`48c2133bacfaaf1160d36242e6d14e691a37dfd201b0f7ddaea3834bc2393c78`.
The rolling DEV log SHA-256 is
`32c41cba04afb6a24b6004ada27be234cd34427dcf7427c45b496eca265273fe`.

## Verdict and nonclaims

**DEV BASELINE GO:** the exact baseline Smith target executable is reproducible
across four clean builds, and the offline metadata package set matches the full
74-row lock closure.

This does not authorize Direct-C0 source attachment, candidate authorship or
execution, stage 1, bootstrap promotion, admission, restoration, release,
production, or any trust exception. All Mu gates remain closed pending explicit
human-sponsor decision. No Boolean law was weakened.
