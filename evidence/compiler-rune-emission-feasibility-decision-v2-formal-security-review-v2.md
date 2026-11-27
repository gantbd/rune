# CompilerRune emission feasibility decision v2 — formal/security review v2

Verdict: **DECISION GO / BUILDER DESIGN REMAINS SEPARATELY HELD**.

## Exact authority

- reviewed decision commit: `54813daac32ca21ca91072881b43318d0a86b154`;
- contract `req/compiler-rune-emission-feasibility-decision-v2.md` SHA-256:
  `488c038dcc430e116be4ef9685cc06ec645065cbf7da83d6aa62f80052321b00`;
- FSM `fsm/compiler-rune-emission-feasibility-decision-v2.machine.rune` SHA-256:
  `d964918334a61ee30ef98e7685794fe74e6822c10ac1d131fa31d921ae3f02f1`;
- Scry IR SHA-256:
  `4afb7a4cf26f667f721c459075bb28dc359c3dad89ed8247e68c21a742cfac22`;
- prior formal/security HOLD:
  `b9a46f0fba1abb0e8f6d50d36e7f3074bd32e549` / SHA-256
  `b67d6d5351e419f9d188d720792f3388602d72ccf10144c6de2cacc4a75e0cbe`.

No implementation, candidate, CompilerRune subject, or design-dependent TEST corpus
was inspected.

## Fresh verdict

The identity-only successor binds the exact formal/security counterevidence commit
`0f8f0ad6ffa3a25638dffd963adbe02ee0357916` and SHA-256
`a128e10d08c14aac72f5d507682b0dc41eb34befa95930c65d92e02a04228a06`.
The prior provenance HOLD is closed without changing the reviewed semantic law.

The decision correction is exact and nonweakening:

- generation and region identity never enter semantic trace, public evidence, or
  identity; protected ephemeral freshness is qualification-only;
- no builder semantic trace/capacity is invented;
- each empty consumes one statically bounded creation event and creates one owner;
- replacements preserve one owner, freeze consumes it, and finite creation participates
  in the constructive halting measure;
- static arithmetic retains the Compiler Profile `BoundExceeded` domain;
- admitted `u32 + u32` length overflow in `u64` is unreachable counterevidence, not an
  imported transducer refusal;
- attempted node work and atomically charged payload-byte work are distinct from
  committed operations, bytes, and freezes; and
- physical-fault divergence between charged and committed bytes remains protected
  custody evidence with no Rune result.

Every other Option B exclusion remains normative. The correction authorizes only a
fresh builder-design and independent TEST rereview in DEV. It does not resolve the
builder design's hook-transition or protected fault-disposition HOLDs and does not
open corpus, candidate, implementation, CompilerRune, C0, BSM2, state-fold, Smith,
Engrave, backend, DDC, admission, release, or production.

