# Direct-C0 runtime examiner v6 — independent custody review v1

Status: **HOLD for examiner implementation.** The v5 settlement cycle is closed,
but qualification remains recursive and its unavailable branch is not byte-total.
No quarantined implementation draft was inspected or executed.

## Exact subject

- profile successor commit: `6613f79b20781b8da71eb9813e6996245b61f760`;
- profile requirement `req/direct-c0-bootstrap-evidence-profile-v3.md`, SHA-256
  `cca6bd59f70deedb3d91b6c89393f21a49d9ddadb292e16e41ef1db9c2bc3e75`;
- profile FSM `fsm/direct-c0-bootstrap-evidence-profile-v3.machine.rune`, SHA-256
  `7b1d3649bd3af12a78b7db84d74ffbdb89e9168006322dcea5606e543b003120`;
- examiner TEST successor commit: `e15ba06a1260b67df99a4822197627d3c20df8ec`;
- examiner charter `req/direct-c0-runtime-examiner-v6-independent-test-charter.md`,
  SHA-256 `41bcfb8979463ec856077b52593abd9a32f260f3b94c81bda5e4ab9ea3be9ff5`;
- normative examiner FSM
  `fsm/direct-c0-runtime-examiner-v6-independent-test.machine.rune`, SHA-256
  `c5e14dd1043d5b1a3192f30aaba1ef3906c04ea7324a55bf3fc56b0310e0b499`;
- nonnormative GO spine
  `fsm/direct-c0-runtime-examiner-v6-independent-test-go-spine.machine.rune`,
  SHA-256 `d05744e900ffee11e2d6e4f59c7ae3271f874fbf3f88779d3b57526a1a364c32`;
- qualification registry
  `req/direct-c0-runtime-examiner-v6-qualification-registry.json`, SHA-256
  `5db06f59eff5f36f1405f8038f41e8a3d14d88928a460373c9263407882aeb95`;
- prior custody HOLD commit `13c54f0c0a028495575cd04bdb05a5f415fcc76c`,
  evidence SHA-256
  `53526b727d97a143acb6197caa3bd42224f0f37078e0342d4ffa1a7d88fef404`.

No implementation, candidate/provisional source, executable, verifier, adapter,
fixture, build, or generated output was inspected or run.

## Closed prior blocker and preserved laws

The prior X1 terminal cycle is closed exactly. Sequences `0..282` form the only
preterminal prefixes. The immutable preterminal owner contains those prefixes,
DCPT6, and already-existing subject/denial/stage1 evidence, while excluding DCP6,
sequence 283, DCC6, sequence 284, ArchiveTree6, DCO6, and the sidecar. DCP6 follows
the sealed tree at sequence 283. DCC6 depends only on prior bytes and settles at
284. ArchiveTree6 and DCO6 are postterminal, excluded from DCC6, and verdict-inert.
There is no terminal fixed point or mutation-after-seal in this chain.

The successors also preserve candidate blindness, qualification-before-public
ordering, equal stage-08 DCA5 before the one-shot sealed reveal, six subjects, 266
operations, exact DCK5/DCTREE5/DCCARGO5/DCBUILD5/DCS5 custody, predecessor-bound
frames/events, three absorbing terminals, permanent quarantine, no retry, and no V5
codec reinterpretation.

These concurrences do not open implementation because Q1 and Q2 remain material.

## Q1 — DCQ6 positive transcript identity is recursive (HOLD)

DCQ6 contains `positive_run_a` and `positive_run_b`. The profile calls them
byte-identical positive transcript identities. The charter requires each positive
run to emit a byte-identical **complete positive transcript identity** and a
GO-quarantined terminal identity. But the only complete positive examiner transcript
defined by these authorities is the 285-frame success transcript, and that transcript
contains DCQ6 itself at sequence 1.

Consequently, each positive transcript identity depends on DCQ6 while DCQ6 depends
on both positive transcript identities. Running the same full examiner recursively
also requires its own prior DCQ6 qualification. No separate qualification-fixture
transcript codec, transcript range, inner mode, prequalified receipt, or acyclic
domain is defined. An implementation would have to invent one, omit sequence 1,
accept a fixed point, or special-case its self-test. Each choice changes Boolean
authority.

Binding closure requires an exact nonrecursive positive-run subject: its codec,
included/excluded frames and events, start/end sequence, terminal receipt law, and
identity equation must be frozen outside the DCQ6 value it qualifies. It must still
exercise the intended complete examiner behavior without reading public A/B or
sealed candidate evidence.

## Q2 — post-identity qualification unavailability has no exact terminal bytes (HOLD)

The profile defines DCQ6 result `02 unavailable` as INFRA-HOLD, and its FSM permits
an unavailable positive transcript, mutant registry, mutant outcome, or qualification
owner after identities are frozen. The qualification registry also includes a
`DCQ6.result = 02` perturbation.

The only exact byte-level qualification-INFRA transcript, however, is DCQI6's
three-frame **identity-missing** branch. DCQI6 has only seven missing-identity kinds,
and that branch forbids DCQ6. The examiner FSM's only prequalification INFRA edge is
also specified as this DCQI6 missing-identity transcript. It defines no distinct
frame/event/DCC6 fields for an unavailable positive run, mutant execution/outcome,
or qualification owner after all identities exist. The profile FSM mentions such an
edge in prose but supplies no corresponding codec instance or exact ordering.

Therefore an implementation cannot decide, without invention, whether to fabricate
DCQI6, emit DCQ6 result 02, which ordinal/stage to bind, or what exact terminal
transcript to produce. Binding closure requires one exact noncolliding branch for
post-identity qualification unavailability, including its receipt type, stage,
ordinal registry, DCXP6/DCX6 sequence, DCC6 fields, and precedence relative to an
available contradiction. It must not reuse the identity-missing DCQI6 meaning.

## Verdict

**HOLD for examiner implementation.** The terminal/preterminal/archive custody fix
is accepted, and the inherited public/sealed and evidence laws remain intact. A
successor must close Q1 and Q2, bind this counterevidence, and receive fresh
independent custody review before implementation comparison or execution. This
review opens no candidate, source-authorship, admission, release, production,
promotion, push, platform, compiler, or Mu gate.
