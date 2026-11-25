# Finite-input RFTB-v1 TEST/CODE design packet

Status: P2.8 design only. No table generator, executable target, native code,
interpreter, effect, or consumer behavior is authorized by this packet.

## Closed projection

Primitive 8 is the single total projection already fixed by the exact G1 law
bytes (SHA-256
`12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a`).
It accepts one fully admitted, canonical finite-input SemanticExecutionIR and
returns exactly the backend-neutral `FiniteInputTableArtifactV1` byte sequence
defined in `req/finite-input-design-v1.md`, plus the external
`ArtifactId = HashFramed("rune-finite-input-table-artifact-v1", [(1, bytes)])`.
ArtifactId is never embedded. Any unsupported version or semantic form refuses;
there is no callback, default, source recovery, target selection, or host
chooser.

The exact three projected subjects are the CODE Rune and the two frozen TEST
Runes. The overlap mutant is a refusal fixture, not a projected artifact.
Projection is bounded by 16,777,216 artifact bytes, 65,535 states, signals, and
transitions, 128 UTF-8 bytes per nonempty canonical atom, U8 literal lengths,
and checked fixed-width arithmetic. Source order fixes vectors, ordinals, and
indices. The fold measure is the lexicographic tuple of remaining states,
signals, transitions, labels, and emits; every successful append decreases one
finite component and every failure is terminal.

## TEST-first authority

The independent oracle under
`src/ocaml/test/fixtures/finite-input-p2p8-oracle/` was authored before any
candidate projection. It fixes three exact RFTB byte strings and external
ArtifactIds, independently decodes and byte-identically re-encodes them, and
checks malformed, noncanonical, version, identity, field, index, bound, cost,
and trailing-byte refusals. Its evidence word is consumed by the one ordinary
Rune `fsm/rune-p2p8-rftb-test-v1.machine.rune`; only full exact consumption and
explicit OnEnd reaches `test-passed`. No host verdict field exists.

The new TEST Rune is intentionally RED under the current exact P0 allowlist.
Its admission requires separate exact-source bootstrap authority; this packet
does not silently extend that authority.

## CODE lifecycle

After TEST design PASS, the canonical CODE Rune may express only:

`validated-finite-input -> projected-rftb-v1 -> verified-rftb-v1`

or an absorbing typed refusal. Projection constructs all fields in canonical
order from the admitted IR, then independent decode/full-consumption/re-encode,
identity recomputation, and field comparison establish the verified state.
No target bytes other than RFTB-v1 exist.

## Required gate

Formal, composition, TEST/oracle, bootstrap/TCB, and adversarial reviewers must
all verify one immutable commit. Mutations must cover every identity field,
version, magic, atom, vector count/order/uniqueness, ordinal, state/signal index,
label tag/length, costs, bound, truncation, noncanonical representation,
ArtifactId, and trailing byte. Every mutant must die, restoration must reproduce
the exact bytes and identities, and a clean rerun must pass. Primitive 8 remains
design-only until this TEST gate and the subsequent CODE gate both pass.

## Exclusions

Exactly one Rune kind remains. TEST and CODE are uses only. Evidence sealing,
receipts, custody chains, workspace or observer identity, code generation,
native objects, loaders, interpreters, effects, children, consumer policy,
optimization, additional targets, and supply-chain production hardening are
outside P2.8.
