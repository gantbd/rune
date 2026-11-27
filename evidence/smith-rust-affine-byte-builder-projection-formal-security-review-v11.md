# Smith Rust affine byte-builder core projection — formal/security review v11

Verdict: **DESIGN GO / Q9 CLOSED**.

## Exact subject

- reviewed successor:
  `6844891b11f9ac5a927b4e97a333bf8714600b3a`;
- contract SHA-256:
  `7df97aad923f8408b575d945bbc453535aae47dbd69c4487fd6395023904e7b5`;
- FSM SHA-256:
  `8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8`;
- independently reproduced Scry IR SHA-256:
  `ae4d13d327b0915dfb54a69c17a721aa71ef809a509ea54a48e2d1aeb7671e6a`;
- controlling formal/security Q9 HOLD:
  `85c0f7961c71dac023dfaaeb93ddf7f2b5c362ff` / SHA-256
  `1709b0d06f8bf517a913b1b62a7604364f0623e2c05c5309d79a28be8de9211e`.

The successor is a direct child of the controlling HOLD. Contract/FSM hashes
reproduce, Scry reproduces the reported IR, and `git diff --check` is clean. No Smith
implementation or candidate was inspected.

## Q9 closure

Every checked-write index and returned prefix bound now has one exact immediately
preceding inherited `let` node of scalar type `u64`. Deterministic names are
`builder_index_<q>` or `builder_prefix_<q>`, where `q` is the zero-based access-use
ordinal in expanded statement order. Each local has one consuming UIndex and names
are pairwise distinct, keyword-safe, outside the reserved injected prefix, and
independent of source-controlled names.

The unchanged inherited conversion therefore renders a typed receiver such as:

```rust
let builder_index_0: u64 = 0;
usize::from_be_bytes(builder_index_0.to_be_bytes())
```

An independent neutral probe under the exact admitted rustc 1.95.0 toolchain compiles
this typed-local shape successfully. No literal suffix, cast, raw target text, helper,
renderer change, target primitive, unsafe code, or dynamic behavior is introduced.

The operation bodies freeze exact access ordinals and expanded statement order.
Access counts are finite and at most 13; each use adds exactly one let plus scalar-type
and literal children, for an exact RAST-node delta of `3*A` and maximum 39. RAST byte,
layout, Rust-source, and projection-work charges include the additions and remain
subject to the unchanged pre-emission maxima. Index values, comparisons, bounds,
writes, prefix lengths, counters, and semantic outcomes are unchanged.

## Non-regression and gate

Pre-BBA identity, SmokeV3, typed overflow, shared-prefix ownership, exact counters,
refusal/evidence channels, hard refusal, halting, DEV/admission separation,
restoration ownership, and all no-weakening/nonclaim laws remain intact.

The exact successor receives **DESIGN GO**. DEV expectation TEST GO, Smith
modification, implementation, candidate inspection, admission, release, push, and
production remain separately closed. This review authorizes no broader campaign or
scope.
