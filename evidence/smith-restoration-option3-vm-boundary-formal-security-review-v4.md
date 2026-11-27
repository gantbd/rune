# Smith restoration Option 3 VM boundary — formal/security review v4

Verdict: **CONCUR LOCAL-VZ NO GO / ARCHIVAL CODEC HOLD / NO EXECUTION**.

## Exact subject

- successor commit: `6c21c90b87806e1e2a82b0084f687ed3917ce40d`;
- design SHA-256:
  `10d3047b3d5a4c2f164aec757016b241275a812ea6dc5272877cd7ad0ed3ee8c`;
- self-check SHA-256:
  `5005ebb59a8830f98a21589ab2275c224b203502338eb509d369365471dfcc6d`;
- unchanged TEST charter SHA-256:
  `7377cfe0fb13f454f9d066fc8162590dbec25e3fccf425a9f192828b632846bd`;
- unchanged closed FSM SHA-256:
  `1999f4176bc01490f6a3695d13615008f721e2a4aec49a233bf1fae775665a0a`;
- predecessor split verdict:
  `ad95529e55287b0a239b5628a56f25b380b662be` / SHA-256
  `5b0fc8aa80ff6f4d2137e62a7abd38992bb08b6b7e1855dac11011a8bfb64d35`.

The named K1--K4 corrections are materially correct: twelve bounds now occupy 96
bytes; policy min/max have a separate identity; hashing and raw/optional digests are
separated; source locators leave semantic identity; and qualification disk evidence
is distinct from semantic promotion. Four residual totality gaps remain.

## L1 — admitted bounds are not constrained by their policy

`BoundsPolicyRecord` requires each minimum to be <= its maximum, but no law requires
the corresponding `BoundsRecord` value to lie in that inclusive interval. One encoder
can reject an out-of-policy value while another encodes it and derives `BoundsId`.
Freeze the exact per-field check and collision order before any ID is derived.

## L2 — device attachment option states and cross-bindings are undefined

`DeviceRow` encodes `OptDigest32(attachment)`, but the law does not say, per role and
access, whether attachment must be Some or None or what exact bytes its digest names.
It also does not map kernel/initrd/root/input/output/serial roles to the corresponding
artifact identities and VZ configuration objects. Thus two configurations with the
same `ArtifactSetId` can encode different attachment choices without an exact legality
decision. The closed device registry is not yet total.

## L3 — VMR1 observations are not total

`VMR1` contains `observed` and `limit`, but their required values are not defined for
each outcome/reason/fixture/boundary row. PASS, forced-stop qualification, structural
refusal, and quarantine can therefore encode arbitrary values while remaining
otherwise legal. Freeze exact dimensions and zero/inapplicable law plus collision
order so the expected-row bytes are independently derivable.

## L4 — one exception field ambiguously covers two authorities

`ArtifactIdentityRow` has independent optional signature and build-manifest fields but
only one optional sponsor-exception digest. The prose says the exception names “that
exact missing field.” If both signature and build manifest are absent, the record
cannot state unambiguously whether one receipt covers both, only one, or an ordered
set. Use separate exception options per authority or one exact missing-field bitmap
bound by the receipt; reject every impossible combination.

## Non-regression

The local-VZ theorem remains an honest NO GO. The FSM still terminates at
`local-option3-no-go` and has no Mu, TEST-GO, implementation, qualification, or
acquisition edge. None of L1--L4 weakens or reopens that conclusion; they only govern
whether the archived prior art can be reused losslessly by a future external-
hypervisor successor.

No provisioning, VM, image, download, process, build, implementation, acquisition,
snapshot, expectation, candidate, admission, release, or production action occurred.
