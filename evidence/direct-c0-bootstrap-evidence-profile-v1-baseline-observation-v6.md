# Direct-C0 bootstrap evidence profile v1 baseline observation v6

Status: **INFRA-HOLD / AUTHORITY PREFLIGHT ONLY**

This is the exact result of the consumed v5 authority preflight. No A/B root
was created and Cargo was not invoked.

## Authority

- Observation-only successor:
  `72828a5d8fd188d4eed124f33be824a1fb15bc75`
- Profile/FSM SHA-256:
  `0ab202c70f509eceeac8fc4d2c9c5016076ec723e012e8b2f27409cc51228c38` /
  `f033bb6f0bc7ca0e22db6db8633a598a62b34db0693870fe5ff6e6eb0fc2df89`
- Qualified observer commit:
  `a7f8c804e48277de1d4e48999588de3cd4200bfe`
- Observer evidence/source SHA-256:
  `a8585311b60d216e8d47af61cea79fd7ef903b166f2ad87148bf02217573568f` /
  `9c5ebefeb916a6024535fb53b6de334a93403acce19e8e0649f1315802f9aa6c`
- Observer run identity:
  `9471ed77323b8d1e997fa7d911bad8e090c46141be0d422a7203351c7ed310fb`

## Single-use disposition

The shared v5 authority and separate authority-evidence paths were initially
absent, materialized once, and consumed. The v5 A/B paths remained absent for
the entire observation because preflight did not pass.

## Exact materialized identities

Exact DCTREE4 objects and complete ordered rows are attached under
`evidence/artifacts/direct-c0-baseline-observation-v5/`.

| subject | rows | bytes | DCTREE4 SHA-256 |
|---|---:|---:|---|
| complete authority | 2411 | 339106 | `720b3ea9bea352321976adc7725806c9608521b16aba9e33efa7d66fe026ee6f` |
| complete toolchain | 187 | 17925 | `507427978dcfe326017d2044fa7b80f6de3085e581633132c7b790c8dfd82546` |
| complete Cargo home | 2222 | 294757 | `799b8467e89d102f9de4b8db8d3ed64833e9a52fd89dbf6815b8c50bfbe33b7f` |

All four exact constituent paths passed regular-file kind, read-only mode,
size, and full-digest validation:

- `toolchain/bin/cargo`
- `toolchain/bin/rustc`
- `toolchain/bin/rustfmt`
- `toolchain/lib/librustc_driver-eea6b8737cd03a8e.dylib`

The complete toolchain identity then failed an observer-only predecessor digest
comparison. Observer source line 18 defined
`EXPECTED_TOOLCHAIN_DCTREE=834c2748...65b9`; lines 160--163 compared the fresh
complete tree to it. Line 19 and lines 161/165--166 similarly imported Cargo-home
digest `d4a3c7c3...2e76`, but execution stopped at the toolchain comparison first.
Those values came from the consumed v4 failure observation and were not frozen
v5 profile constituents.

## Ordering proof

After the preflight stopped, exact existence checks showed:

```text
PRESENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-authority
PRESENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-authority-evidence
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-a
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-b
```

Therefore zero A/B roots were allocated, zero Cargo attempts occurred, and no
output, target, DCCARGO4, or DCBUILD4 identity exists.

## Cleanup receipt

After commit `7f3fe52` sealed every exact attachment, the authority and evidence
paths were made owner-writable solely for reverse cleanup and removed. A final
check returned:

```text
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-authority
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-authority-evidence
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-a
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v5-b
```

All v5 paths are consumed and must never be reused.

## Verdict

**INFRA-HOLD.** The authority bytes were available and constituent validation
passed; the observer added an unauthorized predecessor full-tree equality
condition. A successor may validate every exact profile constituent, then emit
the freshly derived complete tree identities without importing failure-tree
digests.

No candidate, overlay, provisional source, network, retry, A/B allocation,
Cargo invocation, normalization, codec/profile change, privileged tracing,
admission, or promotion occurred.
