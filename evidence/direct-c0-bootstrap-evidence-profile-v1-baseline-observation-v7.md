# Direct-C0 bootstrap evidence profile v1 baseline observation v7

Status: **INFRA-HOLD**

This is the exact nonauthorizing result of the consumed v6 observation. It
contains no candidate, overlay, provisional source, admission, or promotion.

## Authority

- Profile: `72828a5d8fd188d4eed124f33be824a1fb15bc75`
- Profile/FSM SHA-256: `0ab202c70f509eceeac8fc4d2c9c5016076ec723e012e8b2f27409cc51228c38` / `f033bb6f0bc7ca0e22db6db8633a598a62b34db0693870fe5ff6e6eb0fc2df89`
- Observer: `6f6b2bdc2f5c77438a5c0710a3c10f2e7add97ba`
- Observer evidence/source SHA-256: `05e426d03dd548faa344cc821d02590a330bf393fdb984b7c5342f2286273d49` / `8e4a97a903caf23fe7db5ceea107cd479c73b628b6bc8e37ca9e7a0b7ac38ce0`
- Run identity: `63be30b550ae3a5ce9771c23b5ddd7fc2be72bd6c4594d4c52cfbb9f7c4bffec`

## Authority preflight

All frozen tool constituents passed exact path, regular-file kind, read-only
mode, size, and full digest validation; no authority entry was writable.

| subject | rows | bytes | DCTREE4 SHA-256 |
|---|---:|---:|---|
| authority | 2411 | 339106 | `720b3ea9bea352321976adc7725806c9608521b16aba9e33efa7d66fe026ee6f` |
| toolchain | 187 | 17925 | `507427978dcfe326017d2044fa7b80f6de3085e581633132c7b790c8dfd82546` |
| Cargo home | 2222 | 294757 | `799b8467e89d102f9de4b8db8d3ed64833e9a52fd89dbf6815b8c50bfbe33b7f` |

Only after this PASS were fresh v6 A/B roots allocated.

## Exact execution result

Both roots had byte-identical baseline work DCTREE4
`5dc1dd64087d5f0ab298f0732c1e7bc17b042e4e3c86c642a68f1304f225c85c`
(487 rows, 47497 bytes). Each received exactly one Cargo invocation; no retry.

| field | A | B |
|---|---|---|
| exit | `101` | `101` |
| stdout | 0 bytes / `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` | same |
| stderr | 396 / `9878bd00a6d763c8dfbf8159d7c490397b558e0ee805b1e9c993f73d5a4215c9` | 396 / `f9a5cd9089b75d9023dea74a0308cb34a40e0aba3741f73ed1d5466e013c3d55` |
| output tree | 1 row / 82 / `909d2f26577230b4cc66ae4c8ed04ad5e0ab8e7ac53596c3641abfa07d420722` | 1 row / 82 / `555b7dcce2697cfa1cb066a384807ff07b349008cef3e4c9214ca57d9816f5eb` |

Each output row is only root-local `.rustc_info.json`, retained without
normalization or exclusion. Exact first refusal in both runs:

```text
error: no matching package named `portable-pty` found
location searched: crates.io index
required by package `pies-term v0.1.0 (.../input/work/src/rust/term)`
```

The baseline lock has `portable-pty 0.8.1`, checksum
`806ee80c2a03dbe1a9fb9534f8d19e4c0546b790cde8fd1fea9d6390644cb0be`.
It was absent from the asserted 43 external index rows. Cargo resolves the
workspace graph, so those rows were not a complete offline resolution closure.

No target exists. No DCCARGO4/DCBUILD4 success identity, equality, or correctness
claim is minted. Exact attachments are under
`evidence/artifacts/direct-c0-baseline-observation-v6/`.

## Cleanup receipt

After commit `5ff9fc1` sealed every exact attachment, all v6 paths were made
owner-writable solely for reverse cleanup and removed. A final check returned:

```text
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v6-authority
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v6-authority-evidence
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v6-a
ABSENT /private/tmp/direct-c0-bootstrap-evidence-profile-v1-v6-b
```

All v6 paths are consumed and must never be reused.

## Verdict

**INFRA-HOLD.** Authority and one-shot execution worked; the frozen offline
registry enumeration was incomplete. This is custody/profile failure, not a
Rune/Smith refusal or baseline-source finding.

No candidate, overlay, provisional source, network, retry, normalization,
codec/profile change, privileged tracing, admission, promotion, or production
claim occurred.
