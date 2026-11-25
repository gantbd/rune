# Finite-input Smith custody v1 — primitive 7 design

Status: design candidate only. The canonical Rune sources are normative; this
packet explains their bounded primitive-7 reading. It authorizes no primitive
8 table, executable projection, target code, host verdict, or additional Rune
kind.

## Canonical TEST Rune

`fsm/rune-p2p7-smith-custody-test-v1.machine.rune` is the ordinary Rune TEST
use. Its exact bytes remain frozen:

- raw SHA-256 `bafd8d1d353eb722a0b3187be31f8823ba9b6588ba3be7f983ce7531b082036a`;
- SourceBytesId `8ae008c064645f49451eab5d9ee492910821910999ae33c78a2186bfed91ee7b`;
- canonical IR raw SHA-256 `c64f068bb551cbe45ce1f3c911c9c2a4c5b8fd05ecbf6c2b013699d8e75e2048`;
- SemanticIrId `873a617418ce873c6c98a45a9a9c436f930417d37e67f826baace3b715735072`.

The Rune consumes the immutable bounded `p2p7-candidate-evidence-chunk-v1`
symbol stream atomically. Its reachable `accepted` state means that every
literal field in the independently frozen evidence word was consumed in order,
including four exact roundtrips, four exact custody reports, four exact
`Refused(UnsupportedSemantic=16)` results, and ten hostile-mutant results. It
does not accept a host pass flag, callback, report path, or candidate verdict.
The P1 whole-result oracle proves its execution and restoration separately.

## Canonical Smith CODE Rune

`fsm/smith-finite-input-custody.machine.rune`, raw SHA-256
`337670f359546fb630884aeeee476922a233c2167b94ee98ee1594307f472706`,
is the isolated primitive-7 lifecycle:

`validated-finite-input -> retained-finite-input -> failed`.

Its initial state is `validated-finite-input`: reachability embodies the
already-established admission fact. The primitive-7 command refuses before
machine entry unless it recomputes the exact G1 digest, recognizes one of the
four frozen primitive-7 SemanticIrIds, and fully decodes the finite-input IR.
It has no generic-validation event or classifier branch. The first and only
nonterminal edge canonically re-encodes and proves byte and ID equality before
constructing the custody report. The terminal edge makes that report
observable and then returns exactly `UnsupportedSemantic` tag 16 with zero
target bytes. There is no edge to compatibility, lineage, projection, success,
or primitive 8.

The generic `fsm/smith.machine.rune` remains byte-identical to the admitted
parent at raw SHA-256
`45928c7d3013be9fe76afa55cec748e599138fae3ab9561ae97eb15fb9492c15`.
Primitive 7 is a separate command/lifecycle, not a host-selected branch inside
generic Smith. Failure of primitive-7 admission is terminal and cannot fall
back to generic validation.

The Smith Rune is one ordinary Rune. `TEST` and `CODE` name uses only. Rosetta
text explains but does not supply a field, identity, report value, or verdict.
Temporary Stage0 authority is only the exact G1 bytes with SHA-256
`12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a`
and its enumerated primitive 7.

## Primitive-7 report and refusal

For each frozen input, the report is the exact canonical JSON object already
embedded as literal evidence in the TEST word. Its fields are schema,
operation, Stage0LawDigest, SemanticIrId, input byte count/raw digest,
roundtrip byte count/raw digest, the `finite-input-v1` obligation, and the
typed projection refusal. Every value is recomputed from admitted bytes; none
is accepted from the request. Report bytes are diagnostic data, never target
bytes. The refusal result is always `UnsupportedSemantic=16`; target output is
the empty byte string.

Malformed, noncanonical, overbound, overflowed, identity-substituted,
law-substituted, unlisted, or host-augmented input refuses before report or
target output. Report construction cannot turn refusal into success. A report
is available only after exact roundtrip proof, and the terminal refusal cannot
be bypassed.

## Bounds and halting

Primitive 7 reads a regular IR file bounded by the temporary 4 MiB transport
cap. Canonical decode and encode each fold over a finite syntax tree bounded by
the admitted bytes; report construction visits a fixed field count; byte
comparison and hashing visit bounded byte vectors. Measures are respectively
remaining input bytes/nodes, remaining output nodes, remaining report fields,
and remaining bytes. Every loop strictly decreases its measure or refuses on a
checked bound/overflow. The lifecycle has three transitions and no cycle.

## Design acceptance

All five reviewers must verify on one immutable commit:

1. the frozen TEST source/IR identities and whole-result P1 execution remain
   byte-identical;
2. the custody Smith source passes ordinary Scry and contains the exact linear
   two-edge lifecycle with no alternate exit, while generic Smith is
   byte-identical and has no custody branch;
3. the evidence word has four exact report fields and four exact tag-16
   projection refusals, no expected/pass authority field, and full consumption;
4. the four reports recompute their IR IDs, raw byte hashes/counts, equal
   roundtrip hashes/counts, G1 digest, obligation, and refusal;
5. every hostile mutation refuses with zero target bytes, restoration
   reproduces all exact bytes, report data cannot select behavior, and a
   finite-input request cannot fall back into the generic Smith command;
6. primitive 8, RFTB projection, code generation, execution, effects, consumer
   policy, evidence sealing, and supply-chain expansion remain absent.

Only unanimous design PASS permits a Stage0 primitive-7 implementation. That
implementation remains a replaceable projection of these Rune machines and G1
law; it is not semantic authority.

