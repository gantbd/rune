# Direct-C0 baseline observer v4 qualification v1

Status: **MECHANICAL OBSERVER GO / BUILD NOT RUN**

This freezes only the mechanically scoped observer successor authorized by the
MD. It parameterizes the exact v4 shared authority and fresh A/B paths. It does
not change the evidence profile, codec, baseline, package sets, build command,
or verdict law.

## Authority

- Corrected observation draft:
  `b9db427fa3ceef34010817a9f4187858a841a9cc`
- Profile path/SHA-256:
  `req/direct-c0-bootstrap-evidence-profile-v1.md` /
  `774b35a2129cf18d111a43c893028ca2125eff0be73352ccc3bd8f554fa56720`
- FSM path/SHA-256:
  `fsm/direct-c0-bootstrap-evidence-profile-v1.machine.rune` /
  `7d1fb974c6094a35ffc237ba80eb5a49b19f0c95bee58fc7b4da73ad89b6b1b3`
- Identity-correction receipt:
  `366e2be829b94c838bf0598a0ae5aabbbfac34b5`
- Rejected nonexistent identity:
  `b9db427cddc468429e8d403e61ab1d1c07945cd8`

## Frozen observer

- Source attachment: `direct_c0_baseline_observe_v4.sh`
- Source size/SHA-256: `8438` /
  `810c8199e3a55b81cb1b07b83068830681a3def01719eb17d3abf33513f84c6f`
- Interpreter: `/bin/zsh`, size `1357312`, SHA-256
  `3fbc7a357f2cc9ee90b975f76c27744c19a051a5922fe59c5c8a3ac7a981ffc5`
- DCTREE4 encoder SHA-256:
  `cd2d1d469a83332feb4455f1bc0235ad7563ee2e25816b3b0c582d55a2af8de1`
- Syntax check: PASS

Invocation identity preimage is:

```text
"DirectC0BaselineObserverV4\0" ||
Digest32(observer_source) || Digest32(/bin/zsh) ||
"/bin/zsh\0/private/tmp/direct_c0_baseline_observe_v4.sh\0" || mode
```

- `--self-test` identity:
  `a0663d04d62bcec15b3db3bd9bac99797d6800fdcbcb768a48f90f8486bda37b`
- `--run` identity:
  `1496370e324680a098ce2506c0bf8287ead8d7e813f8b58f195812dd091e9d81`

## Non-build qualification

The self-test used three initially absent synthetic paths: one shared authority
and two isolated run roots. It verified:

1. both run roots read the same absolute shared marker;
2. the shared marker digest was unchanged before/after;
3. exit `0` and exit `7` were captured exactly in the task-specific
   `task_exit_code` variable;
4. stdout/stderr remained within the frozen bound;
5. all three synthetic paths were removed and proven absent.

Exact stdout attachment size/SHA-256: `210` /
`d2a673b9e45c8476a7457dc946489182e735028d4e88ec47c9cc60b6a9c63aa9`.
Stderr was empty.

The frozen result was:

```text
SELF_TEST_PASS zero=0 seven=7 shared_before=69758bf3be2115467cbe32ccef8f2907a23dc216d8ee83939d7b0575e568cc90 shared_after=69758bf3be2115467cbe32ccef8f2907a23dc216d8ee83939d7b0575e568cc90
SELF_TEST_CLEANUP_PASS
```

## Scope

The run path creates exactly one shared authority root containing the toolchain
and Cargo home, includes index metadata for all 43 locked external packages,
retains archives/source for exactly the 39 admitted target-used packages, makes
the authority read-only, then creates the two exact fresh v4 roots. Both build
commands use the shared absolute cargo, rustc, and Cargo home.

No v4 authority/root was materialized and no build was executed during this
qualification. No candidate, overlay, provisional source, network, retry,
normalization, codec/profile change, privileged tracing, admission, or promotion
was performed.
