# Direct-C0 bootstrap evidence profile v1 baseline observation v4

Status: **INFRA-HOLD**

This is a nonauthorizing baseline observation. It contains no candidate,
overlay, provisional source, admission, or promotion claim.

## Authority and observer

- Baseline commit: `389954d2b61696fbc1551237abe2e8f84f39f3ba`
- Baseline tree: `10df794113f3a400334e3eca96fa3fc302e5aadf`
- Full tree-list digest: `8825b2612f0ca794b3f0d7de9309957845785897b8763266bef56332c21b084a`
- Qualified observer source SHA-256:
  `9a5a1c613b92ff05a9d0cbb1a3bcd4644553a0fb69dbcd61ac5ad3415462e639`
- `/bin/zsh` size/SHA-256: `1357312` /
  `3fbc7a357f2cc9ee90b975f76c27744c19a051a5922fe59c5c8a3ac7a981ffc5`
- DCTREE4 encoder SHA-256:
  `cd2d1d469a83332feb4455f1bc0235ad7563ee2e25816b3b0c582d55a2af8de1`
- Observer self-test identity:
  `ffdaa1187c87954b46368e41794978923228a09e86a556d166b92b9642e90a5a`
- Observer run identity:
  `66bf40b25aebe109e3883d82c3b5e7054c94dc3ffa8838182d31ac35eb380f2b`
- Observer qualification commit:
  `79c53cb0a839e9641a4930c729b9ed699ac396f6`

The synthetic preflight proved exact capture of exit `0` and exit `7`, bounded
stdout/stderr, and reverse cleanup before either fresh v3 root was created.

## Fresh roots and invocation

The roots were initially absent and single-use:

- `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v3-a`
- `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v3-b`

Each run received exactly one invocation, with no retry:

```text
input/toolchain/bin/cargo build --frozen --offline --release --target aarch64-apple-darwin --manifest-path input/work/src/rust/Cargo.toml --package smith --bin smith --target-dir output/build
```

The cleared environment for each root contained only its absolute
`CARGO_HOME`, `HOME`, `TMPDIR`, and `RUSTC`, plus:
`CARGO_NET_OFFLINE=true`, `SOURCE_DATE_EPOCH=0`, `TZ=UTC`, `LC_ALL=C`,
`LANG=C`, `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk`, and
`CARGO_TARGET_AARCH64_APPLE_DARWIN_LINKER=/Library/Developer/CommandLineTools/usr/bin/clang`.

Frozen top-level DEV TCB observations:

- linker path/size/SHA-256:
  `/Library/Developer/CommandLineTools/usr/bin/clang` / `124676976` /
  `1590ac950a3d627817d09ade5cb60b2115f17a72182a3141e010b4bcc482a0c9`
- linker version: `Apple clang version 21.0.0 (clang-2100.3.34.2)`;
  target `arm64-apple-darwin25.6.0`
- SDK public path is symlink `MacOSX.sdk -> MacOSX27.0.sdk`; canonical SDK
  version `27.0`
- host: macOS `26.6.2`, build `25G83`

Internal linker argv and recursive SDK/platform qualification are explicit DEV
residual nonclaims.

## Exact DCTREE4 inputs

A and B are byte-identical for every frozen input tree:

| tree | rows | bytes | DCTREE4 SHA-256 |
|---|---:|---:|---|
| complete input | 2891 | 388037 | `716dfe419ade3a59deb658aaa162b1cb16a20b6a803f2ec6d391d9d985c08b1e` |
| baseline work | 487 | 47497 | `5dc1dd64087d5f0ab298f0732c1e7bc17b042e4e3c86c642a68f1304f225c85c` |
| toolchain | 187 | 17925 | `507427978dcfe326017d2044fa7b80f6de3085e581633132c7b790c8dfd82546` |
| Cargo home | 2214 | 293800 | `3bccd5ec69776d77fefafbbd4e12c1e0384b5a4ef4bd37d7bd6ba853d0ca4ff7` |

The attached `.dctree4` files are the exact binary encodings. The attached
`.rows.tsv` files are the complete ordered diagnostic projections. Symlinks use
kind `02`, mode `0000a000`, literal target length and digest, and canonical
`Bytes(target)`; they are never followed.

## Exact execution result

Both executions stopped at the same first infrastructure boundary:

| field | A | B |
|---|---|---|
| exit code | `101` | `101` |
| stdout bytes/SHA-256 | `0` / `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` | same |
| stderr bytes/SHA-256 | `703` / `823bdea4a44cdd8e1e984d2ff15da39b54be35e4141c3cac6f7bd8f429b244fa` | `703` / `e52a6db12fd15a9113f4ef0cbf23b8c5b7a80a7cb9cdc339e608715fee66332c` |
| output rows/bytes/DCTREE4 SHA-256 | `1` / `82` / `68127a70e30404dd87b90257f6fa1b411f9e6cd550e7383a167c794935d49b68` | `1` / `82` / `803a31759494a691a62ae37219b2a586a8d647ed7b5cd3ae650c1fcc91bced34` |

The exact first refusal in both runs is Cargo's offline resolver failure:

```text
error: no matching package named `anstyle-wincon` found
location searched: crates.io index
```

The baseline lock names `anstyle-wincon 3.0.11`, checksum
`291e6a250ff86cd4a820112fb8898808a366d8f9f58ce16d1f538353ad55747d`.
The admitted Cargo home deliberately excluded its index metadata as a
Windows-only package. Cargo nevertheless requires that metadata while resolving
the locked `anstream -> clap_builder -> clap -> forge` graph offline. Adding it
was outside this run's authority, so both runs stopped without retry.

Each output tree contains only `.rustc_info.json`; its bytes contain root-local
information and therefore differ. No Smith target result exists. No A/B target
equality, DCBUILD4 success, or promoted authority is claimed. The exact status,
captures, output trees, and rows are attached. DCCARGO4/DCBUILD4 attachment
components are preserved, but no success identity is minted on INFRA-HOLD.

## Artifact custody

Exact attachments are under
`evidence/artifacts/direct-c0-baseline-observation-v3/`. The common DCTREE4
binary identities are the values above. Per-run output/capture identities are:

- A output rows SHA-256:
  `4063cc770f4b460ebcf12941fab17d60d9e8334d20415b93af326bd3473a88ab`
- B output rows SHA-256:
  `d7cd5b57a39b9ac39f096d951d670ca4e25526a9b4568b59c5e161120cde7769`
- identical status-file SHA-256:
  `39b8dc3fc8b44765c8e6f1adee04c5b465e555ab791cc42d0d9e810d5b64297c`

## Cleanup receipt

After commit `e088681` sealed every exact attachment, both consumed roots were
made owner-writable solely for reverse cleanup and removed. A subsequent
existence check returned:

```text
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v3-a
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v3-b
```

The sealed common input attachment remained readable with SHA-256
`716dfe419ade3a59deb658aaa162b1cb16a20b6a803f2ec6d391d9d985c08b1e`.
The v3 roots are consumed and must never be reused.

## Verdict

**INFRA-HOLD.** The admitted offline registry is not sufficient for Cargo's
locked dependency-resolution closure. This is an operational custody gap, not a
Rune/Smith semantic refusal and not evidence against the baseline source.

No candidate, overlay, provisional source, network, retry, normalization,
codec change, privileged tracing, admission, promotion, or production claim
occurred.
