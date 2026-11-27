# DirectC0 baseline observer v2 qualification v1

Status: **mechanical custody observer qualified for one authorized v3 A/B baseline
attempt; no build or semantic claim**.

## Immutable observer identity

- source/executable path:
  `/private/tmp/direct_c0_baseline_observe_v1.sh`;
- exact source bytes SHA-256:
  `9a5a1c613b92ff05a9d0cbb1a3bcd4644553a0fb69dbcd61ac5ad3415462e639`;
- interpreter `/bin/zsh`, 1,357,312 bytes, SHA-256
  `3fbc7a357f2cc9ee90b975f76c27744c19a051a5922fe59c5c8a3ac7a981ffc5`;
- DCTREE4 encoder SHA-256
  `cd2d1d469a83332feb4455f1bc0235ad7563ee2e25816b3b0c582d55a2af8de1`.

Invocation identity framing is exactly:

```text
"DirectC0BaselineObserverV2\0" ||
Digest32(observer_source_sha256) ||
Digest32(zsh_sha256) ||
"/bin/zsh\0/private/tmp/direct_c0_baseline_observe_v1.sh\0" || mode
```

The exact identities are:

- `mode="--self-test"`, frame length 157, invocation id
  `ffdaa1187c87954b46368e41794978923228a09e86a556d166b92b9642e90a5a`;
- `mode="--run"`, frame length 151, invocation id
  `66bf40b25aebe109e3883d82c3b5e7054c94dc3ffa8838182d31ac35eb380f2b`.

The prior reserved zsh `status` variable is absent. Process return is captured only
in task-specific `task_exit_code`.

## Synthetic non-build qualification

The self-test ran before any v3 baseline root existed. It invoked no Cargo, rustc,
rustfmt, linker, source materialization, or network operation.

Observed exact results:

```text
zero command exit: 0
zero stdout: 17 bytes
zero stdout SHA-256: d6a213f9c98a071c53b2600e9093f930c35549997ab83df3942de07d495e703c
zero stderr: 0 bytes
seven command exit: 7
seven stdout: 0 bytes
seven stderr: 17 bytes
seven stderr SHA-256: 24be08489e9fa526689118bf98cf07630bc5fbe8369459e455794f390874dd22
```

The fixed self-test root was initially absent, created once, deleted after capture,
and independently observed absent. Output reported exactly:

```text
SELF_TEST_PASS
SELF_TEST_CLEANUP_PASS
```

## Authority boundary

This qualification authorizes only the already-directed mechanical baseline
observation in fresh roots
`/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v3-a` and `...-v3-b`.
It does not authorize candidate or overlay input, retry, codec/design change,
privileged tracing, admission, promotion, or production.
