# Smith restoration Option 3 VM boundary — formal/security review v5

Verdict: **CONCUR LOCAL-VZ NO GO / NARROW ARCHIVAL L3 HOLD / NO EXECUTION**.

## Exact subject

- successor commit: `ae7d0eb57cf11796c261a7d4ffd891bb4ff2c7e3`;
- design SHA-256:
  `755c6c7b942698288d7bde2bde6550259d68b37758acfd645bacd76b70a35eea`;
- self-check SHA-256:
  `45f418a3a47f4baae99261e9e898e24358ac2e6e2723041e2dd0c2d2ea1ff180`;
- unchanged TEST/FSM SHA-256:
  `7377cfe0fb13f454f9d066fc8162590dbec25e3fccf425a9f192828b632846bd` /
  `1999f4176bc01490f6a3695d13615008f721e2a4aec49a233bf1fae775665a0a`;
- predecessor HOLD:
  `82a20f9ad9a8d43c52e7823403d98440db61f04c` / SHA-256
  `925b67faecf11123b9ee526f8fb15b9b55b16999ca981415b5b29ca092c21308`.

L1 value-in-policy checking, L2 six device tuple legality, and L4 separate signature/
build exceptions materially close. Local-VZ NO GO and its closed FSM do not regress.
The following narrow identity/VMR totality defects remain.

## M1 — input payload and input-disk identity are not independently rooted

`VMF1` contains `ConfigurationId`; `ConfigurationId` hashes VMC1; VMC1's input
DeviceRow hashes the input disk. The input disk is then said to be built from the
“exact VMF1 input bytes.” If that phrase means complete VMF1 bytes, the identity is a
fixed point. If it means only the `Bytes(input)` payload field, the law must say so and
give that payload and derived disk independent IDs/codecs before ConfigurationId is
computed. Independent encoders may not infer the intended reading.

## M2 — tag 17 selects a nonexistent policy dimension

VMR fixture tag 17 uses `device-row-count` and says its limit is the applicable encoded
BoundsPolicy min or max. Neither the twelve-field BoundsRecord nor BoundsPolicyRecord
contains device-row-count. The closed registry fixes six rows, so the law must use an
exact fixed limit of six with its own boundary rows, or add and bind another policy
dimension. No applicable encoded value currently exists.

## M3 — capacity rows match competing limit laws

Tags 13--15 are resource rows for output, terminal, and diagnostic capacity, so the
first VMR rule assigns the policy min/max. They also match the next capacity rule,
which assigns the corresponding BoundsRecord value and calls it a “maximum.” A
BoundsRecord value is the admitted bound and need not equal the policy maximum. The
same refusal can therefore encode two different limits. Freeze disjoint row classes
and first-match order; distinguish policy admission from invocation capacity.

## M4 — overflow and timeout observations are not representable/typed exactly

The corpus requires u64-overflow rows, but `VMR1.observed` is u64 and cannot contain
the overflowing mathematical value. Overflow must be a structural predecode refusal
with an exact representable detail/sentinel and ordering, not an “exact rejected
value.”

The quarantine rule begins with reason `deadline`, then assigns `stop_ns` for the
stop-timeout fixture and `drain_ns` for serial drain timeout. The registry also has
distinct stop, terminal, and diagnostic reasons, but it does not state which exact
reason/fixture pairs are legal. “Monotonic elapsed ticks” is not explicitly nanoseconds
despite nanosecond limits. Freeze the reason mapping, u64 nanosecond conversion and
overflow behavior, and zero law for every other row.

## Non-regression

The local feasibility theorem remains final: local VZ lacks a supported independent
stop-and-wait-empty owner after controller loss. The FSM still has no downstream edge.
M1--M4 affect only whether the archival prior art may be losslessly folded into a
future external-hypervisor successor.

No execution, provisioning, provider selection, VM, image, process, build,
implementation, acquisition, expectation, candidate, or admission occurred.
