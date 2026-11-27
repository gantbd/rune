# DirectC0BuilderDevV1 pre-run independent review v1

Status: **DESIGN HOLD on exact pre-run authority; directionally approve the
minimal DEV experiment after narrow closure; no source or execution authority**.

## Immutable subjects

This independent formal/security review examined:

- pre-run DESIGN commit `d0a9fff64a02f7eb777de2c84c379c239620fe8c`;
- `req/smith-rust-affine-byte-builder-direct-c0-dev-prerun-v1.md`, SHA-256
  `9d79c432d38466a8e18c6224eef144dfc0be136e18c91295eddf509c1c4712bc`;
- `fsm/smith-rust-affine-byte-builder-direct-c0-dev-prerun-v1.machine.rune`,
  SHA-256
  `424e0ae485f454878dfe0325075bf99744e04111beeb59e9d7446d52517ef97e`;
- candidate-blind TEST-outline commit
  `88f5aba559980de07e42702c7e4399e1e8f6458f`;
- `req/direct-c0-builder-dev-v1-independent-test-charter-outline.md`,
  SHA-256
  `26984888943db03d32a6e6d5a2f22af48f8b9e518731a91f9aef6b2399b27193`.

Reported Scry/path evidence is 8 states, 13 edges, zero missing and zero
unreachable states for DESIGN. No C0 source, candidate, TEST execution, or
implementation was inspected or authorized.

## Concurrences

The proposal is appropriately narrow for DEV:

- Ruby avoids the additional OCaml compiler/link artifact chain and is an
  acceptable host choice if its larger platform TCB is honestly accepted.
- Generator inputs exclude TEST fixtures, oracle implementation, expected
  manifests, hidden cases, candidates, repository state, clock, randomness,
  network, and ambient discovery.
- Output is exactly four named regular files in fresh create-only roots; the
  payload manifest excludes itself and covers every other payload.
- Run B cannot observe Run A. Equality covers complete bytes, names, sizes,
  modes, kinds, counts, and independently recomputed manifests. No third run,
  normalization, repair, majority vote, or baseline update is permitted.
- Independent TEST receives a read-only candidate only after A/B equality and
  cannot feed results back into generation.
- PASS still promotes zero files. All artifacts remain nonauthorizing and
  quarantined pending a separate candidate-freeze decision.
- The packet explicitly forfeits executable implementation-Rune lineage,
  self-projection, fixed-point, DDC, restoration, admission, release,
  production, and push claims.

The experiment is not generalized C0 or backend work. Its ceremony is
proportionate to introducing an acknowledged host seed; removing the custody
and independence gates would hide rather than reduce trust.

## Exact HOLD conditions

### P1. Ruby's executable identity does not close its runtime read authority

The packet binds `/usr/bin/ruby` and observes framework/library versions, then
states those dependencies are not fully content-addressed. Section 5
nevertheless claims reads are limited to the “frozen Ruby/runtime.” No exact
path/kind/content manifest defines that runtime, loader, framework, library,
locale, and platform read closure. The TEST outline separately requires
complete transitive binary and platform identities.

The successor must choose one honest law:

1. content-address and pre/post-check the complete runtime/platform read
   closure; or
2. name the macOS build and an exact bounded platform-root manifest as an
   indivisible external TCB, narrow the content-addressed claim, and obtain the
   sponsor's explicit acceptance of that larger authority.

An acknowledged risk paragraph does not make an unenforced read allowlist
exact.

### P2. The effect boundary has policy but no frozen enforcement authority

The “host supervisor” is unnamed. No executable, configuration, supported OS
primitive, authority identity, or receipt codec proves read confinement,
create-only writes, zero network/IPC/device/clock/random access, one process,
file-descriptor closure, wall/CPU/RSS/file limits, termination, descendant
absence, or cleanup disposition. Prior containment work in this repository is
counterevidence that process/effect closure can be inferred from prose.

Before source authorship or execution, freeze a supported supervisor mechanism
and independently qualify the exact allow/deny/evidence behavior. Failure to
enforce one requested boundary is HOLD; it may not be converted into sponsor
risk acceptance while retaining a hermeticity claim.

### P3. Generator identity inside its own lineage is currently circular

`lineage.json` must contain the complete generator identity. The generator may
read only the authority/baseline input set and may not read its own source. The
command carries only input and output roots. Embedding the generator's own
SHA-256 inside its source creates a self-hash fixed point; omitting it violates
the lineage law.

Use a noncircular custody path: the supervisor verifies the frozen source, then
provides the exact generator identity through a separately sealed manifest or
literal argument that the output lineage binds. That manifest is provenance,
not semantic authority, and must be identical for A and B.

### P4. “Exactly two attempts” conflicts with the TEST one-attempt and mutant laws

DESIGN requires successful A followed by successful B and the sponsor to
authorize exactly two attempts. The TEST outline requires “no ... second
generator after any outcome” while also requiring A/B reproduction. It also
requires at least ten live mutant families, which are additional executions
but have no distinct bounded execution budget or custody disposition.

Freeze separate counters and identities:

- two production-seed attempts, A then B, each attempted at most once and B
  reachable only after A's exact success;
- a finite, predeclared independent TEST-mutant campaign whose outputs can
  never enter A/B or candidate authority; and
- no retry or replacement within either class.

The current wording makes either Run B or the mutants unauthorized.

### P5. The logical work cap is not an executable resource law

`64*input + 256*output + MaxProjectionWork` is arithmetically bounded, but
“charged primitive steps” has no instruction/operation registry, counter
placement, overflow rule, observation method, or terminal receipt. Loop ranges
alone do not prove the Ruby source stays within that work equation. The peak
storage equation similarly uses `3*output` without an exact live-region
lifecycle.

The future source packet must freeze a complete logical charge table and
checked counter, or remove the semantic work-cap claim and rely honestly on
independently enforced wall/CPU/RSS/output containment. It must separately bind
generator-owned peak bytes and opaque Ruby-runtime memory.

### P6. Postgeneration build closure needs the complete baseline tree

The generator sees only baseline `main.rs` and Cargo files, but the candidate
imports and builds with the rest of Smith. The request names baseline commit
`389954d2`, yet the TEST handoff does not freeze a complete selected-tree
manifest, build input closure, or rule that every nongenerated source byte
comes from that exact tree. Without it, the same four payloads can compile or
behave differently against ambient Smith files.

Independent verification must construct a fresh tree from the exact admitted
baseline object, overlay only the reproduced payloads under a sealed custody
law, and bind all tool/dependency/platform/build inputs. No current dirty tree
may participate.

## Bounds and equality assessment

The numerical envelope is internally plausible:

```text
64*524288 + 256*524288 + 4194304 = 171966464
262144 + 2*524288 + 3*524288 = 2883584
```

Source/input/output caps, one Ruby process, no child, 60 CPU seconds, 90 wall
seconds, 1 GiB RSS, 16 descriptors, and exact file caps are suitable DEV
ceilings once P2/P5 make them enforceable and observable. A/B complete equality
is strong reproducibility evidence. It does not establish semantic correctness
or trusting-trust resistance.

## Residual risk after closure

Even a corrected packet leaves an exact, sponsor-owned residual:

- the complete Ruby generator is a hand-authored semantic implementation and
  therefore a trusted stage-0 compiler for this capability;
- Ruby, its dynamic platform closure, the supervisor, kernel, filesystem, CPU,
  and hardware can deterministically produce the same compromised bytes twice;
- the independent oracle shares Ruby/runtime lineage, creating common-mode
  implementation risk despite role and byte separation;
- bounded DEV rows and mutants demonstrate only their covered behavior, not the
  complete semantic domain; and
- no canonical implementation Rune, Rune/Scry/Smith lineage, self-reprojection,
  fixed point, DDC, or admission-strength restoration exists.

Two-run equality detects instability and undeclared variation. It does not
reduce a deterministic malicious seed. The sponsor receipt must state this
plainly and authorize only the two quarantined DEV generation attempts after
the supervisor, generator source, and independent TEST packet are separately
frozen and reviewed.

## Sponsor-ready decision

**HOLD the current pre-run bytes.** The direction is the recommended minimal
DEV bridge, but P1-P6 must close in one narrow successor. None requires a
general backend, VM, constructor tranche, CompilerRune, or production campaign.

After closure, recommend sponsor approval only for:

1. freezing and reviewing one bounded Ruby generator;
2. running exactly A and B under the qualified supervisor;
3. comparing their complete sealed manifests;
4. handing equal bytes to independent bounded DEV TEST; and
5. retaining all outcomes in quarantine with zero promotion.

Do not authorize source authorship or execution from this review. Do not infer
that a future DEV PASS advances self-hosting; it advances downstream
feasibility and creates counterevidence for the eventual canonical route.

## Nonclaims

This review authorizes no generator source, Ruby execution, mutant execution,
candidate, implementation Rune, Smith/Rune/Scry change, TEST expectation,
promotion, restoration, admission, release, production, push, constructor,
general C0, CompilerRune, BSM2, backend, VM, or DDC.
