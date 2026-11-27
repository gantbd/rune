# Direct-C0 baseline observer v6 qualification v1

Status: **MECHANICAL OBSERVER GO / BUILD NOT RUN**

This successor removes the unauthorized v5 predecessor-tree comparisons. It
validates every exact profile constituent, derives complete tree identities as
attachments, and otherwise preserves the v5 observation law.

## Authority and identity

- Profile authority: `72828a5d8fd188d4eed124f33be824a1fb15bc75`
- Profile/FSM SHA-256:
  `0ab202c70f509eceeac8fc4d2c9c5016076ec723e012e8b2f27409cc51228c38` /
  `f033bb6f0bc7ca0e22db6db8633a598a62b34db0693870fe5ff6e6eb0fc2df89`
- V5 HOLD: `eae97e7d20b51b1838164bd73d66a5710b6c2e74`
- Observer source size/SHA-256: `11403` /
  `8e4a97a903caf23fe7db5ceea107cd479c73b628b6bc8e37ca9e7a0b7ac38ce0`
- `/bin/zsh` size/SHA-256: `1357312` /
  `3fbc7a357f2cc9ee90b975f76c27744c19a051a5922fe59c5c8a3ac7a981ffc5`
- DCTREE4 encoder SHA-256:
  `cd2d1d469a83332feb4455f1bc0235ad7563ee2e25816b3b0c582d55a2af8de1`
- Syntax check: PASS

Invocation identity preimage is:

```text
"DirectC0BaselineObserverV6\0" ||
Digest32(observer_source) || Digest32(/bin/zsh) ||
"/bin/zsh\0/private/tmp/direct_c0_baseline_observe_v6.sh\0" || mode
```

- self-test ID:
  `8eb38d36978bf8c580226387942ad573cee04ee762540aca26460ea70df4de52`
- run ID:
  `63be30b550ae3a5ce9771c23b5ddd7fc2be72bd6c4594d4c52cfbb9f7c4bffec`

## Non-build qualification

The self-test proved, before synthetic A/B allocation:

1. an exact correct shared constituent is accepted;
2. the same constituent with a wrong digest is rejected;
3. two independent DCTREE4 derivations of the same immutable authority are
   byte-identical;
4. shared bytes remain unchanged;
5. exit `0` and exit `7` are captured exactly with bounded channels;
6. authority, derivation evidence, and both roots are removed and absent.

Self-test stdout size/SHA-256: `210` /
`e4d892934882d233d117d30ea4516fbab149e95f1f239d77c88fe7c07dcf48ba`.
Stderr was empty.

```text
SELF_TEST_PASS zero=0 seven=7 shared_before=a372a0b59454e5e3e9ff3dc7a940cf4ba20e657adfe1344e5c73a51b919487a1 shared_after=a372a0b59454e5e3e9ff3dc7a940cf4ba20e657adfe1344e5c73a51b919487a1
SELF_TEST_CLEANUP_PASS
```

## Run gate

The observer materializes a fresh v6 authority, makes it read-only, validates
the four exact tool paths/kinds/modes/sizes/hashes from the profile, proves no
authority entry is writable, derives complete authority/toolchain/Cargo-home
DCTREE4 attachments, and records their content identities. It compares no
complete-tree digest with v4/v5 failure evidence. Only then may it allocate the
fresh v6 A/B roots and invoke the exact shared `toolchain/bin/cargo` once each.

No v6 authority/evidence/A/B path was materialized and no build ran during this
qualification. No candidate, overlay, provisional source, network, retry,
normalization, codec/profile change, privileged tracing, admission, or promotion
occurred.
