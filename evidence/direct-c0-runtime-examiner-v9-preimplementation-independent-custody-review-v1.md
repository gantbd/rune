# Direct-C0 runtime examiner v9 preimplementation — independent custody review v1

Status: **HOLD for nonexecuting examiner authorship.** The schema is bounded and
nonexecuting, but its sole DCAU9 authorship capability is neither computable from an
exact decision object nor authorized by the cited Option-1 decision.

## Exact subject

- profile successor commit `cc497b199519c7954091d996ef9338acc3460bcd`;
- profile requirement `req/direct-c0-bootstrap-evidence-profile-v6.md`, SHA-256
  `c697f2d34c21525b1fd81dad1a4499de921eefe94af6724bcb14bc9defe593a5`;
- profile FSM `fsm/direct-c0-bootstrap-evidence-profile-v6.machine.rune`, SHA-256
  `b793d2b5605bdcdf9eed7b22eb9afdeef009a6a5224c0897f879d86caa0338`;
- TEST schema commit `632adca3126574928c907872bd11b511d8151914`;
- TEST charter `req/direct-c0-runtime-examiner-v9-preimplementation-test-charter.md`,
  SHA-256 `ee484bb2a1aa262ba1c4d0e21a348161de0bbef78834aa1dc5f91c856c0d616f`;
- normative TEST FSM
  `fsm/direct-c0-runtime-examiner-v9-preimplementation-test.machine.rune`, SHA-256
  `49dbc0d3a3daf4d74ebbe0f4a25414c56bcc321296f9bfb3f22f1a441238eca7`;
- nonnormative GO spine
  `fsm/direct-c0-runtime-examiner-v9-preimplementation-test-go-spine.machine.rune`,
  SHA-256 `cd9c0bcb908ccc11dab5c824e803fe37923f72962a68c3bd6c1b74ed35685c28`;
- constructor object identity
  `test/fixtures/direct-c0-runtime-examiner-v9/build_preimplementation_test_schema_v9.rb`,
  SHA-256 `b3e0be41d2af68ba972689b97158cc52d121cadf5d395a393ccc24fcb629662d`.

The constructor content, quarantined examiner draft/source, candidate/provisional
source, implementation artifacts, and generated outputs were not inspected. No
constructor, implementation, candidate, compiler, verifier, adapter, test, or other
executable was run. The constructor object was only content-hashed.

## Concurrences

The reviewed authority is otherwise suitable for a bounded nonexecuting schema:

1. RoleRows9 has exactly seven ordered identity-free roles, class `00`, cardinality
   one. No locator, artifact digest, binding decision, receipt, placeholder, wildcard,
   or implementation-selected value enters the preimplementation schema.
2. One DCMF9 and 24 ordinaled DCMS9 rows bind exact fixture and DCMB9 identities,
   expected run/semantic/archive cells, and derivation kinds. The stated constructor
   has one exact argv and forbids file, environment, clock, random, network, shell,
   candidate, and implementation input.
3. DCMB9 is finite and non-Turing: one ASSERT_INPUT, zero or more bounded sequential
   SPLICE instructions, one END, count `2..1024`, checked bounds, exact deleted-byte
   digests, fixed refusal codes, and a strictly decreasing instruction measure.
4. Per-run and 27-run aggregate instruction/input/output/work ceilings use checked
   unsigned arithmetic. First refusal returns no derived bytes, advances no
   authority, and has no same-run repair or retry.
5. The TEST FSM ends only in authorship-permitted, held-quarantined, or
   infrastructure-held. The authorship state has no outgoing edge; binding,
   observation, receipt instantiation, qualification, main/candidate execution, and
   bootstrap-seed authorship are absent from this TEST machine.

These concurrences do not authorize authorship because A1 and A2 affect the sole
success terminal.

## A1 — DCAU9 has an unfrozen digest operand (HOLD)

DCAU9 is the structural successor of DCAU8 and therefore contains
`Digest32(option1_decision_evidence)`. Both the profile and charter say exact DCST9
GO plus “frozen Option-1 evidence” mechanically derive DCAU9. Neither reviewed
commit identifies that evidence by exact object, path, byte length, byte digest, or
receipt identity.

Accordingly two independent encoders cannot compute the same DCAU9 from the reviewed
authority alone. Selecting a historical conversation, prose sentence, commit, or
receipt would be an implementation-selected future identity and would violate the
schema's own no-default law. The DCAU9 terminal is therefore not exact.

## A2 — the identifiable Option-1 decision explicitly forbids this authorship (HOLD)

The only exact Option-1 authority bound in this profile lineage is shared profile V2
commit `2d4e3406be08b107f71323a512045da85fdb3471`. Its status states that the human
sponsor chose Option 1 to close **only** the shared Boolean evidence authority and
that source authorship and examiner implementation remain closed. Its nonopening law
states that examiner implementation/authorship requires a separate human-sponsor Mu
gate.

The later profile's assertion that this existing Option-1 decision mechanically
authorizes nonexecuting examiner implementation authorship reverses that exact
decision. Narrowing authorship to nonexecution does not make authorship part of a
decision that expressly excluded examiner implementation. A schema TEST or reviewer
cannot mint the missing human authority.

## Binding closure conditions

Before fresh review, a successor must bind one exact human-sponsor decision receipt
whose bytes unambiguously authorize only scope `00` nonexecuting examiner
implementation authorship. DCAU9 must bind that receipt's exact identity, reject the
older nonopening Option-1 evidence as an authorship source, and preserve the current
terminal FSM with no binding or execution edge. If no such receipt exists, DCAU9
must remain unreachable and the schema may be retained only as nonauthorizing TEST
design.

## Verdict

**HOLD for nonexecuting examiner authorship.** The role, mutation, fixture, numeric,
halting, refusal, identity-separation, and execution-unreachability laws otherwise
concur. This review authorizes no draft/source inspection, authorship, binding,
invocation, candidate access, receipt instantiation, qualification, execution,
admission, release, production, promotion, push, bootstrap seed, or self-hosting
transition.
