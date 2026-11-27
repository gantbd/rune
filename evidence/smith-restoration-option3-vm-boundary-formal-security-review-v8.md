# Smith restoration Option 3 VM boundary — formal/security review v8

Verdict: **ARCHIVAL HOLD / PRIOR GO SUPERSEDED AS COUNTEREVIDENCE / LOCAL-VZ NO GO FINAL**.

## Exact subject and correction

- successor commit: `8fae1ea7c3bd3264b9395ff5e652587df2cb7184`;
- design SHA-256:
  `a83767f52765e7620c393903245f6283688b970989b3ec9c7939f8161271f706`;
- self-check SHA-256:
  `85b169d54fa51ded538547afd58013f400668fd10a7031d5012ac5eee7c43b4a`;
- prior formal review `a52b640` / SHA-256
  `35fc954329a3bf1f18b33aefb8ca30475e66fc9fd4fd443a5f76177ea086804f`
  is superseded as PASS and retained only as counterevidence.

## O1 — local underflow rule conflicts with global normalization

Tag 37 side 0 now correctly requires `MeasureV1(kind=1,value=0)` when encoded min is
zero. However the unchanged global normalization below the timeout rules states that
kind 1 is for checked arithmetic max+1 and that “A non-overflow row may not use kind
1.” A checked-underflow row is not an overflow row. The design therefore both requires
and forbids kind 1 for the same zero-minimum `min-1` fixture.

Replace the global sentence with one exact law that permits kind 1 only for the two
explicit checked-arithmetic cases: tag37 side0 when min=0 (underflow) and tag37 side3
when max=u64::MAX (overflow), while requiring kind0 for every representable boundary.
Every other kind1 use remains illegal.

## Non-regression

All other archival closures remain accepted. The local-VZ feasibility theorem remains
terminal NO GO and the FSM has no downstream edge. This correction creates no
provider, TEST, implementation, or acquisition authority.

No execution, provisioning, provider selection, VM, image, process, build,
implementation, acquisition, expectation, candidate, admission, release, or
production action occurred.
