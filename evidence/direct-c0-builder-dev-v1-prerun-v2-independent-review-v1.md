# DirectC0BuilderDevV1 pre-run v2 independent review v1

Status: **DESIGN GO for the bounded disposable DEV pre-run shape; no source,
execution, TEST, candidate, or promotion authority**.

## Immutable subject

This independent formal/security rereview examined commit
`40b69dff02a0e97c84c457441f6e366e6bef6843`:

- `req/smith-rust-affine-byte-builder-direct-c0-dev-prerun-v2.md`, SHA-256
  `b91063badbd2f4c62a8c36fc6f7f065a2b75244429d4064e7b3028dacef38d91`;
- `fsm/smith-rust-affine-byte-builder-direct-c0-dev-prerun-v2.machine.rune`,
  SHA-256
  `ffa4943e32052fe1a678aaac4ef391a47fcb48fe5290a60f43d310d42ad3077d`.

It was reviewed against prior formal/security HOLD
`04b67355b813d29f75dbaab69c2bd1f9aa227317` and its P1-P6 findings.
No generator/comparator source or executable result was inspected or
authorized.

## Verdict

**GO.** The v2 successor closes the custody, codec, identity, attempt-budget,
resource-claim, and baseline ambiguities necessary to review a future bounded
DEV generator without widening the critical path.

The sponsor has explicitly classified macOS/Ruby/loader/frameworks,
supervisor/evidence adapters, kernel, filesystem, CPU/hardware, incomplete
effect observation, and Ruby-oracle common mode as one accepted external DEV
TCB. This review therefore does not reopen P1/P2 as containment work and does
not infer hermeticity.

## Closure of prior findings

- **P1/P2 — honest external TCB:** the successor withdraws the false complete
  runtime-manifest and enforcement claims, names the indivisible platform TCB,
  and makes deterministic undetected breach explicit sponsor risk. Observable
  breaches remain HOLD.
- **P3 — noncircular generator identity:** custody constructs `DC0G1` from the
  already frozen source bytes, verifies it before each run, and supplies it as
  a separate input. The generator neither reads nor embeds a self-hash.
- **P4 — disjoint budgets:** A and B are distinct single-use production slots;
  B becomes reachable only after exact A success; failed A cannot be retried or
  replaced. Current mutant execution authority is exactly zero and later TEST
  must freeze a separate finite budget.
- **P5 — honest bounds:** the unimplementable primitive-step and peak-live
  equations are withdrawn. Static source/input/output bounds remain exact;
  CPU/wall/RSS/descriptor/process ceilings are observations, not proof of
  enforcement.
- **P6 — clean baseline:** the exact baseline commit, root tree, complete
  `ls-tree` digest, Rust subtree, and Smith subtree are bound. TEST must
  materialize that tree fresh and overlay only the three manifest-listed
  candidate payloads. Current dirty or ambient files cannot participate.

Independent reproduction confirmed the reported baseline root/subtree objects,
complete-tree digest, and all eight DC0I1 source sizes and SHA-256 values.

## Mechanical exactness

`DC0I1`, `DC0G1`, canonical lineage JSON, `DC0P1`, comparator order/reason
registry, and `DC0C1` are sufficiently exact for later source and comparator
qualification. Complete-input decoding, fixed path sets, raw-byte ordering,
mode/kind/link/xattr rules, self-manifest exclusion, first-mismatch evidence,
and unavailable-digest sentinels prevent partial or digest-only equality.

A/B success requires equality of the entire four-file payload, including paths,
kinds, modes, sizes, bytes, manifests, and lineage. TEST identities and bytes
remain absent during generation and become visible only after successful
comparator equality. Every outcome promotes zero files.

Future generator, comparator, sponsor-risk receipt, and independent TEST
authorities remain separate mandatory gates. This GO does not pre-approve their
bytes or implementation choices.

## Exact residual risk

The sponsor is accepting that a deterministic defect or compromise in the
hand-authored generator, Ruby/platform TCB, comparator/supervisor, kernel,
filesystem, CPU/hardware, or common Ruby lineage with the oracle can make A, B,
comparison, and bounded TEST agree. Two-run equality detects instability and
undeclared variation; it does not provide DDC, semantic completeness, or
trusting-trust reduction.

Even a future DEV PASS will establish only reproducible bounded behavior for a
quarantined seed-derived candidate. It will not establish canonical
implementation-Rune lineage, Smith self-projection, a compiler fixed point,
restoration, admission, release, production, or push.

## Nonclaims

This review authorizes no generator or comparator source, Ruby execution,
mutant execution, TEST run, candidate, Rust, repository overlay, promotion,
Smith/Rune/Scry change, constructor, containment project, general C0,
CompilerRune, BSM2, backend, VM, DDC, restoration, admission, release,
production, or push.
