# Direct-C0 baseline observer v5 qualification v1

Status: **MECHANICAL OBSERVER GO / BUILD NOT RUN**

This freezes only the mechanically scoped observer successor authorized by the
MD. It corrects the shared Cargo path, validates the shared authority before
creating either A/B root, and otherwise preserves the observation law.

## Authority

- Observation-only successor:
  `72828a5d8fd188d4eed124f33be824a1fb15bc75`
- Profile path/size/SHA-256:
  `req/direct-c0-bootstrap-evidence-profile-v1.md` / `16467` /
  `0ab202c70f509eceeac8fc4d2c9c5016076ec723e012e8b2f27409cc51228c38`
- FSM path/size/SHA-256:
  `fsm/direct-c0-bootstrap-evidence-profile-v1.machine.rune` / `21658` /
  `f033bb6f0bc7ca0e22db6db8633a598a62b34db0693870fe5ff6e6eb0fc2df89`
- Consumed v4 evidence:
  `6e2226734fa5b9c988ab0817f3067308393af3f5`

## Frozen observer

- Source attachment: `direct_c0_baseline_observe_v5.sh`
- Source size/SHA-256: `10772` /
  `9c5ebefeb916a6024535fb53b6de334a93403acce19e8e0649f1315802f9aa6c`
- Interpreter: `/bin/zsh`, size `1357312`, SHA-256
  `3fbc7a357f2cc9ee90b975f76c27744c19a051a5922fe59c5c8a3ac7a981ffc5`
- DCTREE4 encoder SHA-256:
  `cd2d1d469a83332feb4455f1bc0235ad7563ee2e25816b3b0c582d55a2af8de1`
- Syntax check: PASS

Invocation identity preimage is:

```text
"DirectC0BaselineObserverV5\0" ||
Digest32(observer_source) || Digest32(/bin/zsh) ||
"/bin/zsh\0/private/tmp/direct_c0_baseline_observe_v5.sh\0" || mode
```

- `--self-test` identity:
  `533bca8ede362206ceea5d3a9964bd2a7309de499b65ccb6861f1d7c147a367e`
- `--run` identity:
  `9471ed77323b8d1e997fa7d911bad8e090c46141be0d422a7203351c7ed310fb`

## Non-build qualification

The self-test used an initially absent synthetic shared authority and proved it
was validated before either synthetic A/B root was allocated. It then verified
both roots read the same absolute shared marker, the marker digest remained
unchanged, exit `0` and exit `7` were captured exactly, captures were bounded,
and the authority plus both roots were removed and proven absent.

Exact stdout attachment size/SHA-256: `210` /
`d8324717de72de8eb7156154919537d0787951304e4e2229d36a0af162e572d3`.
Stderr was empty.

```text
SELF_TEST_PASS zero=0 seven=7 shared_before=ea6f9c691d549c3524bc3f1615fab20ef3dff008ec435b1102df6114c1637856 shared_after=ea6f9c691d549c3524bc3f1615fab20ef3dff008ec435b1102df6114c1637856
SELF_TEST_CLEANUP_PASS
```

## Run-path gate

Before A/B allocation, the observer:

1. materializes only the exact shared toolchain and Cargo home;
2. makes the authority read-only;
3. encodes the complete authority, toolchain, and Cargo-home DCTREE4 objects
   into a separate evidence staging path;
4. validates cargo, rustc, rustfmt, and rustc-driver exact path, regular-file
   kind, read-only mode, size, and complete digest;
5. validates complete toolchain and Cargo-home DCTREE4 identities and absence
   of any writable authority entry;
6. only then creates the fresh A/B roots.

The exact Cargo executable is
`v5-authority/toolchain/bin/cargo`. A/B share the absolute read-only Cargo home,
rustc, and toolchain; their work/output/scratch/evidence remain isolated.

No v5 authority/evidence/A/B path was materialized and no build was executed
during this qualification. No candidate, overlay, provisional source, network,
retry, normalization, codec/profile change, privileged tracing, admission, or
promotion was performed.
