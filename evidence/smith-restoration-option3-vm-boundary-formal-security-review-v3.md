# Smith restoration Option 3 VM boundary — formal/security review v3

Verdict: **CONCUR LOCAL-VZ NO GO / HOLD PRIOR-ART CODEC CLOSURE / NO EXECUTION**.

## Exact subject

- successor commit: `dcf54b9ece97e731563a217a90248807fdd7fa6e`;
- design SHA-256:
  `5917e6de8878cf512c1019d7c9129d5d5a93a8791af95737c531928297ab867b`;
- TEST charter SHA-256:
  `7377cfe0fb13f454f9d066fc8162590dbec25e3fccf425a9f192828b632846bd`;
- FSM SHA-256:
  `1999f4176bc01490f6a3695d13615008f721e2a4aec49a233bf1fae775665a0a`;
- self-check SHA-256:
  `3deceefc3dcac616274a510e315c883475d65fe0ee4dc24ba02449cab4dee223`.

## Feasibility theorem — CONCUR

The successor faithfully distinguishes guest-stop delegate, destructive-stop request,
destructive-stop completion, and exact stopped-state observation. It gives successful
adversarial kill-all proof the distinct `QUALIFIED_FORCED_STOP` outcome and never
converts uncertain quarantine into qualification success.

The local controller-loss conclusion is correct on the bound public authority: a live
controller can destructively stop its VZ object and observe exact `Stopped`, but no
supported public unprivileged second owner can acquire that object after controller
loss and perform a stop-and-wait-empty operation. The FSM therefore terminates at
`local-option3-no-go`; it has no Mu, TEST-GO, implementation, or acquisition edge.
This is an honest Boolean NO GO and must not be weakened.

## K1 — bounds record arithmetic and policy authority remain contradictory

The design defines `BoundsRecord` as eleven consecutive `u64` values with an 88-byte
payload, but section 3 lists twelve values: vCPU count, host memory, guest memory,
PIDs, output disk, terminal serial, diagnostic serial, wall, stop, drain, evidence,
and quarantine. The exact payload is therefore 96 bytes if all listed values are
present.

Moreover, expected boundary rows depend on a policy minimum and maximum for every
field, while `BoundsRecord` encodes only one value per field. Those minima/maxima are
not otherwise content-bound. Independent encoders cannot derive the same admitted
range or expected zero/min/max/max+1 rows.

## K2 — digest values and zero sentinels are type-confused

`Digest32(x)` is defined as `SHA256(x)`. `ArtifactRow` and `DeviceRow` then use
`Digest32(signature_or_zero)`, `Digest32(build_manifest_or_zero)`,
`Digest32(sponsor_exception_receipt_or_zero)`, and
`Digest32(attachment_or_zero)`, while their law requires an exact raw all-zero 32-byte
sentinel. Hashing a zero value does not encode a zero digest. The vocabulary needs
separate operations for `Hash32(bytes)` and an already-canonical `RawDigest32` value,
with exact sentinel legality.

## K3 — locator and identity law conflict

`ArtifactSetId` hashes all of `VMA1`, including `source_uri`, while the identity law
states that no path or address enters an ID. An offline provenance locator may itself
be a path/address. The successor must either constrain it to one exact
content-addressed locator grammar whose bytes are intentionally identity-bearing, or
exclude the locator from the semantic artifact-set identity and bind it in separate
custody evidence. It cannot claim both laws.

## K4 — forced-stop disk evidence and semantic promotion are not distinct

The forced-stop sequence includes `output-sealed`, yet the qualification row must not
promote a semantic artifact. Exact evidence still needs the complete disk bytes. The
event algebra must distinguish nonauthorizing disk-evidence sealing from semantic
artifact promotion; only a legal operational PASS may reach the latter.

## Admissible next architecture choices

1. Correct K1--K4 as archival prior-art authority, without reopening local VZ.
2. Author a fresh external-hypervisor/control-plane successor that has a supported,
   independently owned lifecycle API: immutable membership, bounded effects,
   destructive stop, wait-empty, and terminal-state evidence survive workload-
   controller loss.
3. A separately governed sponsor change may narrow the theorem to effect confinement
   plus external HOLD on controller loss, but that is a requirements change and a
   weakening of the current total wall/kill-all theorem; it is not an implementation
   shortcut or implied recommendation.

Docker, local launchd, private SPI, polling, and local VZ quarantine are not admissible
substitutes for a second-owner stop-and-wait-empty authority.

No provisioning, VM, image, download, Docker query, process launch, build,
implementation, acquisition, snapshot, expectation, candidate, admission, release,
or production action occurred.
