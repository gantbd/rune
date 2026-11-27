# CompilerRune emission feasibility decision v2 — formal/security review v1

Verdict: **DECISION HOLD / SEMANTIC CORRECTION CONCURS / ONE AUTHORITY BINDING MISSING**.

## Exact subject

- decision successor commit: `fac858dcf5c1e0368e9121b704596807ef011a81`;
- contract `req/compiler-rune-emission-feasibility-decision-v2.md` SHA-256:
  `f74b1fd2a0619be3ec90fa8056a1d2911dbf87ab7ea0461bb62091e33ff1c7da`;
- FSM `fsm/compiler-rune-emission-feasibility-decision-v2.machine.rune` SHA-256:
  `d964918334a61ee30ef98e7685794fe74e6822c10ac1d131fa31d921ae3f02f1`;
- Scry IR SHA-256:
  `4afb7a4cf26f667f721c459075bb28dc359c3dad89ed8247e68c21a742cfac22`.

No implementation, candidate, CompilerRune subject, or design-dependent TEST corpus
was inspected.

## Semantic and security assessment

The narrow correction is sound and does not weaken the rail:

1. region and generation identity leave semantic trace/public evidence entirely;
   protected ephemeral freshness remains available only for candidate-blind affine
   qualification;
2. the builder adds no semantic trace capacity or hidden resource plane;
3. one `builder-empty` consumes one statically bounded preauthorized creation event;
   all replacements preserve one owner and freeze consumes it;
4. the halting measure includes finite creation events before calls/folds/expressions/
   work and therefore does not rely on mutable capacity alone;
5. static arithmetic stays in the inherited `BoundExceeded` domain and the impossible
   admitted `u32 + u32` to `u64` overflow is qualification counterevidence, not a new
   Bool refusal;
6. attempted node work `A`, logical commits `C`, atomically charged payload work `B`,
   committed payload `M`, and freeze commits `F` are correctly separated;
7. full byte-work charge is all-or-zero before mutation, so normal Bool paths have
   `B=M`, while protected physical faults may evidence `B>M` without inventing a Rune
   outcome; and
8. state-fold, ceiling increase, reclamation, semantic narrowing, implementation,
   CompilerRune/C0, BSM2, Smith/Engrave/backend, DDC, release, and production remain
   excluded.

This correctly supersedes only the four named v1 clauses. Design D3 hook-transition
and D4 protected-fault totality remain downstream design obligations and are not
silently declared closed here.

## P1 — invoked formal/security authority is not content-addressed

Section 1 says the correction is required by the independent HOLD and by
"formal/security counterevidence against design subject 528c...". It binds the
independent HOLD exactly, but gives no commit, path, or content hash for the named
formal/security counterevidence.

The exact authority is:

- commit `0f8f0ad6ffa3a25638dffd963adbe02ee0357916`;
- path `evidence/compiler-profile-v3-affine-byte-builder-formal-security-review-v1.md`;
- SHA-256
  `a128e10d08c14aac72f5d507682b0dc41eb34befa95930c65d92e02a04228a06`.

An authority packet cannot invoke an unnamed/mutable review. A successor must bind
this exact tuple or remove the reference entirely. No semantic-law change is required.

## Gate

Decision GO remains held only on P1. After an immutable identity-only successor,
fresh review may issue GO and the held builder design may be revised for D1 through
D4. No candidate, implementation, TEST corpus, CompilerRune, C0, BSM2, backend,
admission, release, or production gate opens from this review.

