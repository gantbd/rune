# Pies machine reconciliation into Rune

Status: **inventory complete; staged semantic admission required**.

## Governing rule

Rune is the later authority. Pies is architectural history and prior art. A
Pies machine is not copied merely because Rune lacks the same filename. Each
candidate must be compared with Rune's current grammar, theory, groundings and
machines, and the stronger semantically coherent version wins. Admission folds
useful obligations into one Rune-owned artifact with provenance back to Pies;
it does not create public/private or old/new parallel authorities.

The admission sequence is:

1. inventory and semantic-overlap detection;
2. Scry validation under the current closed grammar;
3. comparison with current Rune machines and SME groundings;
4. explicit keep, merge, supersede, translate or refuse disposition;
5. Smith presentation round-trip and applicable path proof;
6. threat, test and instrumentation contracts before implementation; and
7. one bounded commit whose evidence names the original Pies source.

## 2026-11-19 inventory result

The following Pies families were checked with Rune's current `bin/scry`.

| Family | Result | Disposition |
| --- | --- | --- |
| `arch/spec/security/{audit,identity}.machine.rune` and `realm.realm.rune` | 3/3 structurally accepted | Compare with Rune identity/security groundings; merge only missing executable structure. |
| `arch/spec/security/standard/*.machine.rune` | 12/12 structurally accepted | Strong candidates for missing standards coverage; do not duplicate Rune's stronger STRIDE/threat material. |
| `arch/spec/audit/*.machine.rune` | 12/12 structurally accepted | Admit corpus-integrity subset first so later migrations can detect overlap, orphans, missing evidence and supersession drift. |
| `arch/spec/tool/{scry,forge,ley,ley_lsp,smith,smith_lsp,gate}.machine.rune` | 7/7 structurally accepted | Rune-owned Smith is already stronger and supersedes the Pies Smith lifecycle. Assess Scry, Forge, Ley and LSP lifecycles as self-hosting gaps. |
| `arch/spec/tensor/smith-t6*.machine.rune` | 0/3 accepted | Prior art only. Two use the superseded `(terminal …)` clause; `smith-t6.machine.rune` is syntactically unclosed. Translate the sound factorization obligation into current Rune semantics; never relax Scry or copy invalid source. |

Structural acceptance proves grammar only. It does not prove that a machine's
theory, citations, state meaning, threat assumptions or implementation claims
remain current.

## Recommended admission order

### 1. Corpus-integrity rail

Assess and, where still stronger than current facilities, admit:

- `semantic-overlap.machine.rune`;
- `orphan-rune.machine.rune`;
- `coverage-gap.machine.rune`;
- `declared-vs-evidenced-tier.machine.rune`;
- `lifecycle-gate-invariant.machine.rune`;
- `naming-consistency.machine.rune`;
- `supersession-closure.machine.rune`; and
- `declared-but-unreferenced.machine.rune`.

These should protect the corpus migration itself. Repository-layout-specific
audits such as sketch existence, body mentions, comments and wiki links require
fresh Rune applicability review rather than direct admission.

### 2. Security standards

Rune already owns `stride.machine.rune`, `threat-model.machine.rune`,
`cia-triad.machine.rune`, and security/STRIDE/STIX groundings. Compare those
first. The likely genuine additions are:

- attack trees;
- CVSS;
- Dolev–Yao;
- FAIR;
- formal verification;
- information-flow lattice;
- kill chain;
- LINDDUN;
- object capabilities;
- PASTA; and
- Saltzer–Schroeder.

The Pies STRIDE machine is a merge/supersession candidate, not an automatic
addition. Each admitted standard must say when Dendrite should fold it, what
claim it can decide, what it cannot decide, and which tests or observations
make its guidance falsifiable.

### 3. Toolchain self-hosting

The strengthened `fsm/smith.machine.rune` is the current authority for Smith.
Next compare and evolve the Pies Scry, Forge, Ley and LSP lifecycle machines.
Their executable projections must obey the same lineage, refusal, threat and
RED/USE/golden-signal disciplines now required of Smith.

### 4. T6 projection soundness

Retain the useful Pies thesis: a Smith projection must factor through the
authoritative Rune extraction rather than invent a parallel semantic. Recast
that theorem as a current, Scry-valid Rune machine and connect it to executable
qualification. Do not preserve the invalid terminal syntax, syntactic defect,
historical held-quantum scaffolding or any claim that current tools cannot
enforce. T6 strengthens the same preservation law; it does not become a second
compiler or an exception path around it.

## Operational capture

This reconciliation is not on the critical path for the bounded Rust
self-hosting slice except for the Smith machine and T6 obligation. The remaining
families should become Chronos work with owner, provenance, semantic comparison
evidence, priority and explicit dependency. Discoveries remain durable without
silently expanding the current compiler change.
