# Direct-C0 runtime examiner v9 preimplementation — independent custody review v2

Status: **GO for nonexecuting examiner implementation authorship only.** Binding,
receipt instantiation, qualification, main/candidate execution, and bootstrap-seed
authorship remain unreachable and unauthorized.

## Exact subject

- profile authority commit `cc497b199519c7954091d996ef9338acc3460bcd`;
- profile requirement SHA-256
  `c697f2d34c21525b1fd81dad1a4499de921eefe94af6724bcb14bc9defe593a5`;
- profile FSM SHA-256
  `b793d2b5605bdcdf9eed7b22eb9afdeef009a6a6e5224c0897f879d86caa0338`;
- reviewed TEST successor commit `bf7c88471aa679353dc1d260a3bf2af60156f5b8`;
- charter `req/direct-c0-runtime-examiner-v9-preimplementation-test-charter-v2.md`,
  SHA-256 `b6b66e7209e4651ad7a929538f94e8a7fc73a9d854532341b259e5fcda3da342`;
- normative FSM
  `fsm/direct-c0-runtime-examiner-v9-preimplementation-test-v2.machine.rune`,
  SHA-256 `237f80fe9e57261755b5cd627ba8dae5bf0179f24b996b765f260f7ed69c65ca`;
- nonnormative GO spine
  `fsm/direct-c0-runtime-examiner-v9-preimplementation-test-v2-go-spine.machine.rune`,
  SHA-256 `b31d7da8452c022daade4d05ff235e7f4666c263518731f467263e84daf71b44`;
- committed PreimplementationTestSchema9 hex authority SHA-256
  `1e28230ed455253a687737c3d64b34ac899acb3269dd59ec7d98f50d5ac7fb32`;
- DCMB9 refusal/boundary registry SHA-256
  `fc69aa5648e5edda3de9e330b61e3a83b429e7839317269f3e2504e26b7052f9`;
- standing DEV request SHA-256
  `7d78b95f847e3aab548901c9865a0eed4c4b2079f42d206fdb50b41fecc237a4`;
- standing DEV completed/read-back receipt SHA-256
  `1b24388893b847056aefdf6d5945116c8ced26c8429e79f4f9c8402b6c821ee1`;
- predecessor custody HOLD `1a7b713ce5691a761ba1bc9c702f0756dff09163`,
  evidence SHA-256
  `eba86b71e46428c85c2b70277a12d820f1a51b5796d3cc77472c176f3dc1cd13`.

No quarantined draft or implementation source content was inspected. No constructor,
schema helper, examiner, candidate, compiler, verifier, adapter, test, or other
executable was run.

## A1/A2 closure — exact standing authorization

The successor freezes both sides of the authorization transaction:

- the exact request object at expected Chronos revision 39;
- the completed read-back receipt advancing to revision 40;
- graph SHA-256
  `ef455e623ded986345096d2ef4ffeea0c5bd4629822851a33a07147cf1d06a9c`;
- operation ID `b411b411b411b411b411b411b411b411`;
- one mutation dispatch, zero mutation retries, zero owner errors/refusals, complete
  readback, and seven graph tasks in dependency order; and
- explicit nonclaims for done, deploy, rollout, release, production fitness, and
  human GO.

DCAU9's decision-evidence operand is exactly the SHA-256 of that receipt. The prior
shared-profile Option-1 evidence is explicitly rejected as examiner-authorship
authority in the charter, FSM success edge, and HOLD edge. Two encoders therefore
have one exact decision object and cannot substitute the older nonopening decision.
This closes custody A1 and A2 without requesting another discretionary sponsor gate.

## Schema and capability review

1. **Roles.** RoleRows9 has exactly seven rows in fixed kind/ordinal order, binding
   class `00`, cardinality one. It contains no locator, implementation identity,
   binding, decision, receipt, candidate byte, placeholder, wildcard, or default.
2. **Sole byte authority.** The committed hex file—not the Ruby helper or prose—is
   the sole PreimplementationTestSchema9 authority. The helper is reproduction-only;
   disagreement is HOLD and cannot mutate or repair committed bytes.
3. **Fixtures and operations.** The committed schema binds one exact 26-byte DCMF9
   fixture and 24 ordinaled DCMS9 rows, including exact DCMB9 identities and expected
   run/semantic/archive/derivation cells. The independent 40-case registry freezes
   executable constructor/selector grammar and zero/max/max+1, malformed, ordering,
   bounds, digest, output, count, overflow, and trailing dispositions.
4. **First refusal and halt.** DCMB9 admits only ASSERT_INPUT, bounded sequential
   SPLICE, and END. `instructions_remaining` strictly decreases; decoding and checked
   arithmetic precede mutation; first refusal yields no derived bytes or authority
   advancement and cannot repair or retry in the same run.
5. **Numeric custody.** The successor makes work explicit:
   `P=141+65*S+sum(N_i)`,
   `W=P+I+sum(D_i+N_i+L_i)+O`, and
   `M=P+current_max+next_max+65536`. With the frozen ceilings it derives exact
   per-run `Wmax=17,230,267,403`, `Mmax=50,463,755`, and exact 27-run aggregate
   work `465,217,219,881`, using checked U64 arithmetic and sequential release.
6. **No future bytes.** Preimplementation authority contains no implementation
   locator/size/digest, BindingSet9, IdentityDecisions9, dependent receipt bytes,
   symbolic digest, or late-fill placeholder. Post-binding derivation remains a
   separately reviewed future gate.
7. **Capability order and terminals.** Role contradiction/unavailability exits from
   `schema-draft`; mutation failures exit from `roles-frozen`; review failures exit
   before schema TEST GO; authorization failures exit before DCAU9. Contradiction and
   unavailability remain disjoint. Authorship-permitted, held-quarantined, and
   infrastructure-held are absorbing.
8. **Absolute nonexecution.** The sole success path is roles -> mutations -> DCST9
   schema TEST GO -> DCAU9 scope `00`. The authorship-permitted state has no outgoing
   edge. Binding, identity observation, receipt instantiation, qualification,
   main/candidate execution, bootstrap-seed authorship, admission, promotion,
   release, production, and push are absent from this machine.

## Verdict

**GO for nonexecuting examiner implementation authorship only**, after the canonical
schema TEST itself satisfies its frozen release gate and emits exact DCST9 result 00;
DCAU9 must then bind the exact standing receipt above. This GO does not authorize
inspection or execution of a preexisting quarantined draft, binding, invocation,
qualification, candidate access, receipt instantiation, bootstrap seed, admission,
release, production, promotion, push, or a self-hosting completion claim. Any new
category or any drift from the exact committed authorities is HOLD.
