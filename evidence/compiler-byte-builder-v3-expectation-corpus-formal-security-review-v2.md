# Compiler byte-builder v3 expectation corpus — formal/security review v2

Verdict: **TEST HOLD / SUCCESSOR REPRODUCED / C1–C5 NOT EXECUTABLY CLOSED / CANDIDATE CLOSED**.

## Exact subject

- reviewed corpus successor: `a8d33e33e27388e831f7141369e1ef2a3fe16792`;
- authority document SHA-256:
  `6dbb512fb59bf0eedd39a0cb6be0ec4800ce48cbda467912a2f4ab4e62b4872d`;
- transitive manifest SHA-256:
  `18a547b6c6714d923b8d1f78d2e6e1127321fb0d50788f4d8db0261ff7c98021`;
- expected corpus SHA-256:
  `03f9dcc4360408fbdf1a51facef1bf585d0a0f0c3e77da996f47ad9deccd7547`;
- qualification campaign receipt SHA-256:
  `ef9f6e9b089b27f3f7ea551f3849137d966da805030652b7886873ceab6170b6`;
- prior formal/security HOLD:
  `9f5385a73015af2ef1c18b8830616760b65d46a1` / SHA-256
  `4c12ad0c26413d446645234692bcf09062807059909be85535c16a19fa9538fd`.

No candidate or product implementation, generated product artifact, CompilerRune
subject, C0, BSM2, backend, or target code was inspected or executed.

## Reproduction result

Fresh extraction of the immutable successor reproduced:

- Ruby model A PASS and OCaml model B PASS at exact expected SHA-256
  `03f9dcc4360408fbdf1a51facef1bf585d0a0f0c3e77da996f47ad9deccd7547`;
- exactly 146 output lines and 15,337 bytes;
- campaign PASS and byte-identical receipt SHA-256
  `ef9f6e9b089b27f3f7ea551f3849137d966da805030652b7886873ceab6170b6`;
- complete builder-bearing fabric SHA-256
  `c8b5f58d49b50cd608649b9baeaa30e9cd915e1867805c5fa563995bb2e542ce`;
  and
- exact case, oracle, campaign, manifest, authority, Scry, and restoration bytes.

The executable v1/v2 restoration replays are substantive and pass. The remaining
campaign sections deterministically reproduce their claims, but do not execute the
claimed laws. Exact reproduction is not sufficient when the preimage is a copied
classification or a tautological mutation.

## C1 — output-row mutation is not model mutation

The campaign loads already-generated expected rows, edits one field, verifies only
that the edited row differs, hashes it, and records `killed`. It does not mutate either
independent transition system, public checker, evaluator, resource proof, custody
model, or fault model; nor does it execute a test against a mutant.

This cannot prove that a named implementation fault necessarily produces the edited
row. For example, a hidden second physical buffer can leave the public slot counter
unchanged; incrementing the expected slot field does not establish detection of that
fault. Likewise, mapping duplicate-owner and hidden-clone to the same manually edited
refusal row does not exercise distinct faulty ownership graphs. The procedure proves
only that unequal strings compare unequal, so the charter's actual mutant-execution
and kill-to-invariant obligation remains open.

## C2 — ambient metamorphisms are labels, not perturbations

The added zero-append and helper-movement semantic cases are useful. However, the
campaign's environment, path, declaration-order, scheduling, and tail-poison rows are
constructed as literal `name:semantic-unchanged` strings. No environment, checkout
path, declaration ordering, schedule, or private-tail byte is varied, and no resulting
semantic byte sequence is recomputed and compared. Therefore the required
noninterference metamorphisms are asserted rather than executed.

## C3 — numeric tag minimum is not a total fault-collision model

The 256 pair entries are generated as `a:b:min(a,b)`. Fault tags identify phase
classes, not one global temporal ordinal across every program. A generic tag-14
transfer can occur before a later tag-4 push in one path, despite `4 < 14`; different
operations can repeat phase classes. The correct first boundary depends on a sealed
program path and current lawful state, not numeric tag alone.

No pair derives the winning snapshot, saturation, quarantine set, terminal evidence,
or proof that the later boundary was unattempted. Observer/capture/evidence cells are
likewise literal classification strings with no semantic terminal before/after
comparison. Thus neither pairwise collision order nor observer noninterference is
executed.

## C4 — full fabrics are sealed but not independently classified

The exact complete builder-bearing fabric and five hostile variants improve custody.
Both oracles, however, read the fabric bytes, apply simple textual mutations, and
re-emit the expected `ok` or refusal atom supplied by `cases.bbqi`. Neither parses the
complete fabric grammar, checks root ordering/complete input, performs static affine
and resource proof, invokes public Scry, or independently derives the classification.

The expected classification is therefore shared input, not an independently derived
oracle result. Complete fixture custody closes only half of C4; exact public outcome,
refusal position, and full-source model-to-Scry correspondence remain open.

## C5 — boundary labels still bypass the relevant law

New wrong-version, tag-order, duplicate-tag, capability, helper-depth, fold-bound,
unsupported-operation, and wrong-endian rows are useful fixture bytes. The `source`
handler nevertheless hashes each fragment and copies its supplied expected atom; it
does not parse or evaluate those boundaries. The simplified operation model still
treats transfer/helper/join/fold as equivalent owner-name moves and does not replay
the complete finite graph, call/fold substitution, root/occurrence identities, or
ordinary-value coexistence resource proof.

Several charter mutant and placement families also remain absent. More importantly,
adding their names without an independently executable checker would not close the
gap. The successor needs one candidate-blind executable law/model that derives these
outcomes, rather than another expected-label table.

## Gate and nonclaims

The successor is reproducible counterevidence and may be reused only as partial
fixture/restoration custody. Expectation-corpus GO and TEST GO remain held. A fresh
successor must execute model mutations, real perturbations, path/state-aware fault
collisions, and independent complete-fabric/source classification. A fresh independent
review is required before any code-opening gate.

Candidate, implementation, CompilerRune, C0, BSM2, Scry/Invoke implementation,
state-fold, Smith, Engrave, backend, target, VM, DDC, admission, release, push, and
production remain closed. Reproducible labels cannot substitute for falsifiable Bool
evidence.
