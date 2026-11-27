# Direct-C0 bootstrap evidence profile v1 baseline observation v5

Status: **INFRA-HOLD**

This is the exact result of the consumed v4 observation. It is nonauthorizing
and contains no candidate, overlay, provisional source, admission, or promotion
claim.

## Authority

- Observation draft: `b9db427fa3ceef34010817a9f4187858a841a9cc`
- Profile/FSM SHA-256:
  `774b35a2129cf18d111a43c893028ca2125eff0be73352ccc3bd8f554fa56720` /
  `7d1fb974c6094a35ffc237ba80eb5a49b19f0c95bee58fc7b4da73ad89b6b1b3`
- Identity-correction receipt:
  `366e2be829b94c838bf0598a0ae5aabbbfac34b5`
- Qualified observer commit:
  `b33ec46faa3984ad768c6abccc7421a24adeaa8a`
- Observer evidence/source SHA-256:
  `48de3120b13c7d281cef0d20bf4212e66c60117210afb22fb59071fdc36ae58d` /
  `810c8199e3a55b81cb1b07b83068830681a3def01719eb17d3abf33513f84c6f`
- Observer run identity:
  `1496370e324680a098ce2506c0bf8287ead8d7e813f8b58f195812dd091e9d81`

## Single-use paths

All three paths were initially absent and were materialized once:

- `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v4-authority`
- `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v4-a`
- `/private/tmp/direct-c0-bootstrap-evidence-profile-v1-v4-b`

The authority contained one shared read-only toolchain and Cargo home. A and B
each contained the frozen baseline work tree, isolated scratch/home, output, and
evidence. Each run received exactly one attempted invocation. No retry occurred.

## Materialized path facts

The admitted toolchain materialized executables below `toolchain/bin`, not at
the toolchain root:

| role | relative path | mode | size | SHA-256 |
|---|---|---:|---:|---|
| cargo | `toolchain/bin/cargo` | `0555` | 31232696 | `c512bff73c86143b557463f021d0c3d5b0490d97d65040ba59ea2b3427784758` |
| rustc | `toolchain/bin/rustc` | `0555` | 412504 | `b829b733131d4e1673eeebd1f34d06ae1e9ff4977b051313cf42e2a9e79ecf1c` |
| rustfmt | `toolchain/bin/rustfmt` | `0555` | 4476008 | `2462eda2ece5926a3b09538850c6c21ffd9100c3bc4573093c9e9b0f60785c6f` |
| rustc-driver | `toolchain/lib/librustc_driver-eea6b8737cd03a8e.dylib` | `0444` | 203876200 | `d41766d9ed6e9c7959eeb7678b9a6bb301f70948664cd39a8a0d2d83ad23d54e` |

Sysroot root was `toolchain`; its library subtree was
`toolchain/lib/rustlib`. Cargo home was `cargo-home`. All were read-only before
A/B creation.

## Exact trees and captures

The attached exact binary DCTREE4 objects and ordered diagnostic rows are under
`evidence/artifacts/direct-c0-baseline-observation-v4/`.

| subject | rows | bytes | DCTREE4 SHA-256 |
|---|---:|---:|---|
| authority observation | 2413 | 339254 | `ae1e7400b1bddbaef648b16cc41f8f42f529bd248fe9a55f0bceb257d5053de7` |
| toolchain | 187 | 17925 | `834c274876c0954cf9573be3a02e8a59268bac58dd946c4e62b32b98f38765b9` |
| Cargo home | 2222 | 294757 | `d4a3c7c3a50a15d93750a1aec63dcaddb93d018bbfcef51b83567652bb102e76` |
| A work | 487 | 47497 | `5dc1dd64087d5f0ab298f0732c1e7bc17b042e4e3c86c642a68f1304f225c85c` |
| B work | 487 | 47497 | `5dc1dd64087d5f0ab298f0732c1e7bc17b042e4e3c86c642a68f1304f225c85c` |
| A output | 0 | 13 | `1cc7df8716698bcc93e8d8cb0f8e7c7f17a8f6a4eaa1b328d1f34e6ff81610bc` |
| B output | 0 | 13 | `1cc7df8716698bcc93e8d8cb0f8e7c7f17a8f6a4eaa1b328d1f34e6ff81610bc` |

The authority observation was captured while its evidence subtree was being
created, so it is preserved as exact failure evidence only and is not promoted
as a stable DCCARGO4 input authority.

Both attempts returned:

- exit code `127` (status-file SHA-256
  `743c7850cccfba5e53a9002663ec1ddd1079315a98bdbfdde10e6044f56abefe`);
- stdout 0 bytes, SHA-256
  `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`;
- stderr 114 bytes, SHA-256
  `2fb5ff0609e6f80d36ef42b65ed1cbe6afdcbd9e6e807f222a9d37e372eb1002`.

Exact stderr:

```text
env: /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v4-authority/toolchain/cargo: No such file or directory
```

## First refusal and identity disposition

The profile and frozen observer invoked the literal path
`v4-authority/toolchain/cargo`, but the admitted toolchain materialized Cargo at
`v4-authority/toolchain/bin/cargo`. Therefore neither attempt reached Cargo.

No target result exists. The equal empty output trees prove only equal
pre-invocation failure. No DCCARGO4 or DCBUILD4 success identity was minted, and
no baseline equality or correctness claim follows.

## Cleanup receipt

After commit `853e66a` sealed every exact attachment, the shared authority and
both run roots were made owner-writable solely for reverse cleanup and removed.
A subsequent existence check returned:

```text
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v4-authority
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v4-a
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v4-b
```

All three v4 paths are consumed and must never be reused.

## Verdict

**INFRA-HOLD.** The frozen executable path was wrong. This is an observation
path/custody defect, not a Rune/Smith semantic refusal and not evidence against
the baseline source.

No candidate, overlay, provisional source, network, retry, normalization,
codec/profile change, privileged tracing, admission, promotion, or production
claim occurred.
