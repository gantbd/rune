# Smith restoration Option 3 VM boundary — formal/security review v6

Verdict: **NARROW ARCHIVAL HOLD / LOCAL-VZ NO GO FINAL / NO EXECUTION**.

## Exact subject

- successor commit: `e5a075c627cb380d2f19f5bc628dbaf94c583455`;
- design SHA-256:
  `eed2c9aac20a6e713c6cce21eaf9e5bd1891c22b751037ba43d070ce44e03d12`;
- self-check SHA-256:
  `91004113dc3263ef7c7e1d56647085265d053bda02cfd4071e0cfe2b79a86d04`;
- unchanged TEST/FSM SHA-256:
  `7377cfe0fb13f454f9d066fc8162590dbec25e3fccf425a9f192828b632846bd` /
  `1999f4176bc01490f6a3695d13615008f721e2a4aec49a233bf1fae775665a0a`;
- aligned predecessor HOLDs:
  `eb3bd6ab2cf6b079ecfe553ae088cd06ead64c28` / SHA-256
  `248bb2feb1c6c711f457c3c6ea7a251dc632b88eefc18aea16ff61aeee2e1abc`
  and `8270497683eb64203d91c96de08161e8afac58c4` / SHA-256
  `6bbc6403118a0159731a5bcd313685045ec133800e283b8f11a8f43636649c3d`.

Input payload identity, fixed device count, workload-versus-policy separation,
capacity laws, overflow representation, dedicated timeout reasons/limits, and checked
nanosecond conversion materially close the predecessor findings. One boundary row is
still not total.

## N1 — checked underflow has no legal policy side

The corpus requires `min-1` for every u64 policy field. `MeasureV1(kind=1,value=0)`
can represent checked arithmetic underflow, but tag 37 defines side 0 as below-min
with an exact observed value and side 3 only as checked overflow. When an encoded
minimum is zero, mathematical `min-1` cannot be represented by exact u64 kind 0 and
has no legal underflow side. Independent encoders must either reject it, misuse the
overflow side, or silently omit the required row.

Freeze either a distinct checked-underflow side or an exact side-0 rule permitting
kind 1 only when `min=0`, with exact limit, collision order, and prohibition on kind 0.
The overflow and underflow cases must remain distinguishable.

## Non-regression

All other named K/L/M closures concur. The local-VZ feasibility result remains
terminal NO GO and the FSM has no downstream edge. N1 affects only archival codec
totality and cannot reopen provider, TEST, implementation, or acquisition authority.

No execution, provisioning, provider selection, VM, image, process, build,
implementation, acquisition, expectation, candidate, admission, release, or
production action occurred.
