# Machine Data Profile v1

Status: **design-only candidate. No implementation, Scry grammar change, Oracle admission, or release until its canonical Profile and TEST Runes pass independent review.** Owner decision of record (2026-11-30): machines carry typed data, so that a Rune FSM can describe and compile itself without OCaml or Rust.

## Why this exists (the named need)

The compiler's data work (read bytes, build tables, write bytes) has nowhere to live in Rune today. `machine-kernel-v1` decides; it carries no data. The finite-input profile consumes a bounded stream but only matches literal symbols. A compiler is a bounded transducer with memory, so the machine itself must carry bounded memory and act on it. This profile does that and nothing else. It is the only growth admitted for self-compilation, and it replaces the paused "domain programs" plan.

Rust stays what it is: a weave target from `.rune.ir`, and a test oracle. Neither this profile nor any phase of it may call Rust or OCaml at run time once ported.

## Boundary

Rune is the Boolean rail. This profile adds computation, not judgment. A machine under it computes only decidable, total, bounded functions of its own data and its input. Anything that could be a judgment (is this input acceptable, which route, may this proceed) stays a Maybe port consulted through the existing `machine-kernel-v1` questions. A pure transducer asks no Maybe question at all, so its whole run is on the Boolean rail.

## Model

A machine may declare, in addition to states, edges, conditions, gates, and effects:

- **Data.** `(data NAME TYPE)`, a register of a bounded type: `bool`, `u8`, `u16`, `u32`, `u64`, a record or fixed array of those, or a bounded sequence `(bounded-seq T N)`. The total size of all registers is static and sealed in the object. There is no heap, no pointer, no allocation, and no aliasing: each register is the only storage of its value, and registers are assigned by value.
- **Input.** `(input-stream (vector N SYMBOL))` as in finite-input-v1, with symbols that are bytes or short byte strings. The machine consumes at most one symbol per step.
- **Output.** `(output-stream (vector M SYMBOL))`. `emits` appends symbols; the result of a run is its output stream.
- **Actions.** A transition may carry `(do (set REG EXPR) ...)`, applied atomically after the edge is selected, and `(emit EXPR)`.
- **Computed conditions.** A gate literal may be a Boolean expression over registers and the current symbol (`(lt (reg pos) (reg len))`). Its tier is **Computed**: the kernel evaluates it; nothing is asked of a port. Declared Boolean, Maybe, and Mu literals work as in `machine-kernel-v1`.

## Expressions (closed, total)

Registers, the current symbol, constants, `eq`, ordering on one integer type, `and`, `or`, `not`, wrapping `add`, `sub`, `mul`, bitwise `and`, `or`, `xor`, `not`, constant `shl`, `shr`, `rotl`, `rotr` (amount below the width), `cast` between integer types, `(at REG i)` and `(len REG)` on sequences and arrays, `(push REG x)`, `(set-at REG i x)`. Every form is total except indexing and push: an index outside the array or length, or a push beyond capacity, is the closed typed refusal `IndexOutOfRange` or `CapacityExceeded`, which refuses the step with no state change (as every refusal does). No recursion, no loop, no call, no user function: iteration is the machine taking its own edges.

## Step law (one step)

Extends the Actor Profile attempt law and keeps its decision order:

1. Read at most one input symbol, if the machine is in a consuming state and the stream is not exhausted.
2. Scan the outgoing edges in authored order. For each, evaluate its computed guards (no port), then its declared literals and obligations through the existing questions.
3. The eligible set must be exactly one edge: this profile requires every state's rung to be `compelled` and proves, at Weave, that its computed guards are pairwise disjoint over the register ranges where they can both hold, or the machine is refused at admission. Zero or several eligible edges refuse the step (`NoEligibleTransition`, `CompelledCardinality`).
4. Apply the edge's `set` and `emit` actions atomically. A refusal anywhere leaves registers and output as they were.

The run ends when the machine reaches a terminal state (success) or refuses.

## Cost certificate

Sealed into the object by Weave, recomputed by every runner. All of it is closed form in the declared bounds:

- total register bytes and output capacity;
- steps per input symbol (an epsilon bound: the longest chain of non-consuming edges, proven acyclic at Weave, so no step count depends on data);
- total steps for a full input, equal to input capacity times that bound;
- the output the machine can emit per step.

Because memory is static and the step count is bounded, there is no runtime refusal outside the pre-known set (`IndexOutOfRange`, `CapacityExceeded`, `NoEligibleTransition`, `CompelledCardinality`, and the existing question refusals). Nothing depends on the host heap, `mmap`, or timing. The engraved image holds its registers in a fixed zero-fill region of the image itself, so a host that cannot provide it refuses at load, deterministically and by size known in advance.

## Versioning and what is untouched

`machine-kernel-v1` is frozen. This is a successor profile, `machine-data-v1`, with its own object kind and its own Oracle L14 entry, added only after review. The domain language is unchanged (the rolled-back D2a and D2b stay rolled back); every operation that D2a would have added lives here, inside a machine, where the need is named.

## Qualification (oracles that can fail)

For each ported component the oracle is an independent implementation, with injected faults that the oracle catches:

1. **SHA-256 as a machine** (first slice): compared with `shasum`, OCaml's `Finite_input_sha256`, and published vectors, on the empty string, every length across the 55, 56, 63, 64, 65 block boundaries, and random inputs. The smallest real component and the one every identity layer depends on.
2. **Canonical s-expression check and printer**: compared with `Sexplib0.to_string_hum` on every repo IR and fuzzed input (`self/sexp/hum_reference.py` is the specification).
3. **Weave** (machine-kernel admission, table build, object encode and inspect, plan and certificate): byte-equal to `Machine_kernel`.
4. **Engrave** (aarch64 encoder, Mach-O and signature, image program): byte-equal to the OCaml images, and execution-equal.
5. **Scry**: refusal-for-refusal equal to the OCaml Scry on the corpus.
6. **Bootstrap**: stage one (built by the OCaml toolchain) compiles the Rune source of the toolchain to stage two; stage two compiles it again; their outputs are byte identical to each other and to the OCaml outputs. Then OCaml leaves the build and remains an oracle.

## Admission gates (the growth rule)

| Gate | How this profile meets it |
| --- | --- |
| Named need | Self-compilation: the compiler's data work, owner decision 2026-11-30. |
| Total and bounded, certified | No heap, static memory, acyclic epsilon chains, sealed cost certificate. |
| Profile version | New `machine-data-v1`; no Implemented profile widened. |
| Oracle that can fail | Per-component differential oracles plus injected faults, as above. |

## Open points for review

1. **Surface syntax.** `(data ...)`, `(do (set ...))`, `(emit ...)`, `(input-stream ...)`, computed literals. Scry (OCaml, until ported) must accept them and lower them into the actor IR; the IR extension is part of the profile's TEST Rune.
2. **Proving guard disjointness.** A conservative arithmetic prover (interval and equality reasoning over registers) is enough for the first components; a guard it cannot prove disjoint is refused, never trusted.
3. **Whether a component runs one symbol per step or a window.** SHA-256 wants a 64 byte block; the first slice consumes bytes and keeps the block in a register.
4. **Pre-known question plan for a pure transducer.** It asks nothing; the plan still lists its registers, bounds, and emitted output capacity.
