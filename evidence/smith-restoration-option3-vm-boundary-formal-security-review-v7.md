# Smith restoration Option 3 VM boundary — formal/security review v7

Verdict: **ARCHIVAL GO / LOCAL-VZ NO GO FINAL / NO DOWNSTREAM AUTHORITY**.

## Exact subject

- successor commit: `8fae1ea7c3bd3264b9395ff5e652587df2cb7184`;
- design SHA-256:
  `a83767f52765e7620c393903245f6283688b970989b3ec9c7939f8161271f706`;
- self-check SHA-256:
  `85b169d54fa51ded538547afd58013f400668fd10a7031d5012ac5eee7c43b4a`;
- unchanged TEST/FSM SHA-256:
  `7377cfe0fb13f454f9d066fc8162590dbec25e3fccf425a9f192828b632846bd` /
  `1999f4176bc01490f6a3695d13615008f721e2a4aec49a233bf1fae775665a0a`;
- predecessor HOLD:
  `e379adaf9c6caf93741b21f56a3be1e814687f81` / SHA-256
  `ed2a9659886d2935c136958474ab9c35bb416b5d2463fb7e6328cc51d3dca52d`.

## Final closure

Tag 37 side 0 now has exactly two disjoint forms: exact below-min when min>0, or
checked-arithmetic-failure only when min=0. Side 3 is checked overflow and side 2 is
exact above-max. Limits are the corresponding encoded minimum/maximum, and every
other side/kind combination is illegal. The required zero-minimum `min-1` row is
representable without wrap, saturation, or an invented u64 value.

All preceding K/L/M closures remain intact: total framing and digest types; artifact
and locator authority; twelve bounds plus policy; device tuple cross-bindings; input
payload/disk identity; disjoint policy/workload measurements; device-count law;
representable overflow; typed stop/drain/wall timeouts; distinct stop events and
forced-stop qualification; and disk-evidence versus semantic-promotion separation.

## Scope and terminal theorem

This GO applies only to the coherent archival prior art. It creates no expected
corpus, artifact admission, provider selection, TEST GO, implementation authority, or
qualified boundary.

The local-VZ theorem remains terminal NO GO: after controller loss there is no
supported public independent owner that can stop the VM and prove empty. The FSM still
ends at `local-option3-no-go` with no downstream edge. A future external-hypervisor
successor must establish fresh authority and cannot inherit a PASS identity from this
archive.

No execution, provisioning, provider selection, VM, image, process, build,
implementation, acquisition, expectation, candidate, admission, release, or
production action occurred.
