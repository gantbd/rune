# Machine Data Profile v1 (revision 2: data is nodes)

Status: **design-only candidate. No implementation, Scry grammar change, Oracle admission, or release until its canonical Profile and TEST Runes pass independent review.** Owner decision of record (2026-11-30): a Rune FSM must describe and compile itself without OCaml or Rust; machines carry bounded typed data.

Revision 2 follows the owner's review against the Holofractal law: *the canonical Rune has no memory, but every node can itself be an FSM, so memory is expressible; data is code is node is graph (the Lisp lesson).* Revision 1 added registers, `set`, `emit`, and computed guards as new kinds of thing. That broke the lesson, and it failed the Holofractal law (below). This revision adds **no new kind of thing**.

## Review of revision 1 against the laws

| Law | Finding on revision 1 | Consequence |
| --- | --- | --- |
| L12 Holofractal (finite obligations survive Source → IR → object → artifact; no weaker projection; identity lowering lawful only when payload and obligations are byte-identical) | A register, a `set` action, and a computed guard were new IR fields with meaning that Scry, Weave, Invoke, and Engrave would each have to re-implement. The compact register in the image would be a *weaker projection* of nothing, because no canonical node form existed to preserve. | Every construct needs a canonical form made only of nodes; any compact encoding is a lowering that must be proven equal to that form. |
| L15 (FSM is canonical; a populated field is enforced or refused) | `data`, `do`, `emit`, `input-stream`, computed tier: five new fields to enforce in four phases. | Admit none; reuse the fields that exist. |
| L10 (no duplicated kernel, no normalization) | Expressions would have been a second evaluator beside `Machine_kernel.attempt`. | One kernel. Functions are nodes the kernel already runs. |
| Boundary (Boolean rail, calculable, pre-known) | Held. | Held. |
| Lisp lesson | Violated: three syntaxes (machine, data, expression). | One syntax: node. |

## The one idea

**A value is the state of a node. A function is a node. A store is a step. A program is a graph of nodes. A bounded array is a product of nodes.**

- A `u8` is a node with 256 states, `v0 … v255`. Reading it is being in a state; writing it is taking an edge to a state. Nothing else is storage.
- A `bool` is a two-state node. A record or fixed array is the **product** of its component nodes: its state is the tuple of their states. A bounded sequence is a fixed array plus a length node.
- A total function (add, xor, rotate, compare) is a node whose edges are its table: from the input-tuple state to the result state. `add8` has 65,536 input states and 256 results; `add32` is the ripple composition of four `add8` nodes and a carry node. Wide operations are **derived by composition, not primitive**.
- A computed guard is **`invoke` of a function node**: the existing one-level read-only verdict (Succeeded or Refused), with its static closure (acyclic, bounded depth, child effects inside the parent's permits) already specified in Actor Profile v2. No new literal tier.
- `emit` is an **effect**: the existing declared, never-performed output `(creates output)` carried by the edge, now with a value tuple named by the edge's destination. `set` is the edge itself into the new product state.
- Input symbols are **answers in the transcript**, a Boolean-rail answer kind beside Evaluate, Settle, and Choose, bound by descriptor. The machine consumes no ambient input and cannot read ahead of what the transcript supplied.
- Iteration is the machine taking its own edges; every cycle is a graph cycle, so it is visible in the table.

Therefore the canonical form of a machine with memory is **an ordinary `machine-kernel-v1` table over a product state**. There is nothing for Scry, Weave, Invoke, or Engrave to learn.

## The single construct: schema expansion, with a canonical expanded form

Writing 65,536 edges by hand is not usable, and the Lisp lesson says the answer is a macro, not a new evaluator. The one addition is a **bounded schema**: a finite generator of nodes and edges whose **expansion is the canonical form**.

- A schema is `(schema NAME (params …) body)` where parameters range over closed finite sets (`(range 0 255)`, a previously declared node's states) and the body is ordinary nodes and edges. There is no recursion, no loop, and no schema inside a schema's own expansion.
- Scry expands schemas into plain nodes and edges and records, in the typed IR, both the **expanded graph and the schema identity digest**. The canonical IR is the expanded graph; the schema digest is provenance. Weave, Invoke, and Engrave see only the expanded graph, exactly as today. Authoring size is small; canonical size is what the certificate bounds.
- The expansion size is computed before expansion and refused above the admitted bound (proposed 4095 states and edges, as in v2). A product too large to enumerate (a 64 byte block is 2^512 states) is **never expanded**; see lowering.

This is the only new surface construct. It enters under the growth rule: named need (SHA-256, tables, printers, encoders as FSMs), total and bounded with the expansion size as its cost certificate, a profile version, and an oracle that can fail.

## Lowering: compact representation as an identity lowering

An engraved image cannot hold a 2^512-state machine as a table. It holds the same machine as **registers**: a product state is stored as bytes, a function node is stored as the machine instruction it equals. This is a *lowering*, and the Holofractal law says when a lowering is lawful: finite per-scale equality of named semantic obligations, no weaker authoritative projection.

- Each **cell kind** (`bool`, `u8`, `u16`, `u32`, `u64`, array, sequence) and each **function kind** (add, sub, xor, and, or, not, rotate, shift, compare) is defined in Rune as a schema over nodes. That schema is its canonical meaning.
- A lowering is a **named, versioned entry in a closed catalogue**: `(lowering NAME schema-digest target)`. The catalogue is data in the profile, not a runtime decision; an unlisted lowering is refused.
- Each entry is qualified **by finite per-scale equality**, as the Oracle states (C08 and L11: it does not prove unbounded recursion or universal self-similarity):
  - `u1`, `u2`, `u8`: **exhaustive** equality of the expanded graph and the compact image over every state and every edge;
  - `add8`, `sub8`, `xor8`, and so on: **exhaustive** over all 2^16 input pairs (and carry);
  - wider kinds (`u16`, `u32`, `u64`): defined as compositions of narrower nodes, with the composition's equality to the compact instruction qualified on all boundary values plus a fixed deterministic corpus, and **reported as that evidence level, never as exhaustive**. A target that cannot meet a stated level for a kind refuses that kind.
- The sealed certificate lists, per object, the cell kinds, function kinds, lowering entries, and evidence level each relied on, so that a reviewer reads before running which compact forms the image trusts and how strongly.

## Step law and bounds

Unchanged: `machine-kernel-v1` / Actor Profile v2 attempt law, one kernel. Product state and invoke of function nodes are just states and children. Per-step cost certificate is the existing one plus the product width in bytes and the invoke closure of function nodes. Because function nodes are loop-free total tables, their cost is a constant of their kind, so nothing depends on data. Refusals stay the pre-known set; indexing out of range cannot occur because an index is a node state of a bounded cell kind (an array index of type `u6` cannot be 64).

## Cost certificate additions

Product width in bytes; the set of cell kinds and function kinds used; the expansion size of every schema; the lowering entries and their evidence level; steps per input symbol (longest acyclic chain of non-consuming edges, proven at Weave). All recomputed by every runner.

## Versioning

`machine-kernel-v1` is frozen. The profile `machine-data-v1` is a successor with its own object kind and its own Oracle L14 entry added only after review. The domain language is unchanged; D2a and D2b stay rolled back.

## Qualification (oracles that can fail)

1. **Schema expansion** is checked by an independent expander (Python): same expanded graph, same digest, on every schema and on injected faults (off-by-one range, dropped edge, reordered edge).
2. **Each lowering** by the finite per-scale equality above, with injected faults in the compact side (wrong carry, wrong rotate amount, signed instead of unsigned) that the exhaustive oracle must catch.
3. **SHA-256 as a node graph** (first slice): its output equals `shasum`, `Finite_input_sha256`, and published vectors on the empty string, every length across 55, 56, 63, 64, 65, and random inputs, in the reference VM and in the engraved image.
4. **Then** the s-expression printer (`self/sexp/hum_reference.py` is its specification), Weave, Engrave, Scry, each byte-equal to its OCaml counterpart on the corpus.
5. **Bootstrap:** stage one built by the OCaml toolchain compiles the Rune source of the toolchain to stage two; stage two compiles it again; byte-identical; then OCaml leaves the build and remains an oracle.

## Admission gates

| Gate | How this revision meets it |
| --- | --- |
| Named need | Self-compilation (owner decision, 2026-11-30). |
| Total, bounded, certified | Product width and schema expansion are static; functions are loop-free tables; sealed certificate. |
| Profile version | New `machine-data-v1`; nothing Implemented widened. |
| Oracle that can fail | Expander, per-lowering, SHA-256, and bootstrap oracles, with injected faults. |
| Holofractal (L12) | Canonical form is nodes only; compact forms are catalogued identity lowerings qualified at stated scales. |
| One kernel (L10) | No evaluator beside `attempt`. |
| Lisp lesson | One syntax: node. Data, function, store, program are the same thing at different scales. |

## Open points for the owner

1. **Wide integers.** Is evidence by boundary values plus a deterministic corpus acceptable for `u32` and `u64` lowerings, given the Oracle disclaims universal claims, or must wide kinds stay compositions of `u8` nodes in the image (slower, fully exhaustive)? The recommendation is the first, flagged by level in the certificate.
2. **Does composition by product exist today?** The kernel takes the machine's current state from the host, so a product state is a larger state index in the table. If the canonical language wants product composition written as nested child machines advancing together (not only read-only `invoke`), that is a second semantic gap beyond schemas and needs its own review. This revision assumes the expanded product table and does not need it.
3. **Input symbol answer kind.** Add `Read(symbol)` to the transcript, or model the input as a node supplied by the port as a Boolean-rail answer. Recommended: the transcript answer.
4. **Schema surface syntax** is deliberately left open until the owner approves the idea.
