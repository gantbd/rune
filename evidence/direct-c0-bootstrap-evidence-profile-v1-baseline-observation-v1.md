# DirectC0BootstrapEvidenceProfileV1 baseline observation v1

Status: **INFRASTRUCTURE HOLD before root creation or build**.

## Authorized subject

This nonauthorizing baseline-observation preflight bound:

- baseline commit `389954d2b61696fbc1551237abe2e8f84f39f3ba`;
- exact baseline tree `10df794113f3a400334e3eca96fa3fc302e5aadf`;
- supplied full-tree-list digest
  `8825b2612f0ca794b3f0d7de9309957845785897b8763266bef56332c21b084a`;
- target `aarch64-apple-darwin`; and
- Rust target authority `725295f916f5be4ac128d1b7db19de63317ab28f`.

No candidate, provisional source, overlay source, prior target tree, or seed
attachment was inspected or materialized.

## Successful immutable preflight observations

Both required single-use roots were absent before and after preflight:

```text
/private/tmp/direct-c0-bootstrap-evidence-profile-v1-a
/private/tmp/direct-c0-bootstrap-evidence-profile-v1-b
```

The admitted tool binaries were present and reproduced the supplied identities:

| Role | Bytes | SHA-256 |
| --- | ---: | --- |
| cargo | 31,232,696 | `c512bff73c86143b557463f021d0c3d5b0490d97d65040ba59ea2b3427784758` |
| rustc | 412,504 | `b829b733131d4e1673eeebd1f34d06ae1e9ff4977b051313cf42e2a9e79ecf1c` |
| rustfmt | 4,476,008 | `2462eda2ece5926a3b09538850c6c21ffd9100c3bc4573093c9e9b0f60785c6f` |
| rustc-driver | 203,876,200 | `d41766d9ed6e9c7959eeb7678b9a6bb301f70948664cd39a8a0d2d83ad23d54e` |

The two admitted sysroot rows also reproduced:

- compiler-builtins 3,291,616 bytes,
  `10c965331110c1c53556eab71fe6db80f199a71c1f746d68eafba96f4ac841cb`;
- core 2,463,776 bytes,
  `40074b19e085ce8ee9559582a6be145d7bb99de0b12fd095c1d12f21710198e9`.

The observable top-level DEV TCB was:

```text
linker path: /Library/Developer/CommandLineTools/usr/bin/clang
linker bytes: 124676976
linker SHA-256: 1590ac950a3d627817d09ade5cb60b2115f17a72182a3141e010b4bcc482a0c9
linker version: Apple clang version 21.0.0 (clang-2100.3.34.2)
linker target: arm64-apple-darwin25.6.0
SDK root: /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk
SDK version: 27.0
SDK build version: 26A425
```

These identity observations do not claim recursive SDK/platform qualification.

## First unavailable required observation

The profile requires the **actual link argv and environment for both exact builds**
to be observed and frozen. No admitted unprivileged mechanism was available:

- DTrace initialization failed under System Integrity Protection with
  `Operation not permitted`.
- Endpoint Security `/usr/bin/eslogger ... exec` refused client creation because
  an ES client must be superuser.

No frozen supervisor, privilege receipt, or executable observation harness
authorizes superuser Endpoint Security collection. A linker wrapper, `RUSTFLAGS`,
verbose/alternate Cargo command, injected dynamic library, or logging environment
would change the exact admitted command, environment, or top-level linker identity
and therefore cannot substitute for the missing observation.

Per the controlling instruction—preflight INFRA-HOLD if the top-level linker
identity/invocation cannot be frozen—the first unavailable field terminates the
attempt before root creation. It is not a semantic contradiction and no partial
build evidence is promoted.

## Outcome and custody

Outcome: **infrastructure-held**.

- Build A attempts: zero.
- Build B attempts: zero.
- Single-use roots created: zero.
- Baseline materializations: zero.
- Candidate/overlay materializations: zero.
- Cargo/rustc/rustfmt/linker invocations: zero.
- DCTREE4 artifacts: zero.
- Published or promoted authority: zero.
- Both named roots remain absent; no reverse cleanup was necessary.

## Exact next gate

A separately authorized, content-addressed observation owner must be able to capture
the exact child-linker executable, argv, and environment without changing the frozen
Cargo argv/environment or linker identity. Its privilege and effect boundary must be
admitted before either single-use root is created. Otherwise the baseline profile
remains infrastructure-held.

## Nonclaims

This evidence makes no build, equality, reproducibility, Cargo-closure, DCTREE4,
candidate, overlay, stage-1 admission, promotion, production, recursive SDK, or
platform-hardening claim.
