# Smith Rust affine byte-builder core projection — formal/security review v10

Verdict: **DESIGN HOLD / POSITIVE RUST ROWS ARE NOT TYPEABLE**.

## Exact subject and supersession

- projection subject:
  `c91f3b064c355c6935f0698c1afc2baa69bace94`;
- contract SHA-256:
  `28e3970ab300cd201d518db6587250d11fbd889cfff97c9e262730d9757cc4ff`;
- formal/security GO superseded as a PASS:
  `9e87c2b6899587bf26e26faf4c665718d54b527c` / SHA-256
  `2895282a1dc8b0050fd62c1dcc67dc9c5f96268bab4b6de6bd98738f34810bce`.

No Smith implementation or candidate was inspected. A neutral six-line Rust probe was
compiled under the exact admitted Rust toolchain only to test the frozen renderer law.

## Q9 — unsuffixed literal cannot feed inherited U64-to-index

The projection defines every write and returned prefix index as
`UIndex(Lit(i))` or `UIndex(Lit(P))`. The inherited target renders U64-to-index as:

```text
usize::from_be_bytes(VALUE.to_be_bytes())
```

The inherited decimal literal renderer emits the unsuffixed atom. Therefore a frozen
index such as zero renders as:

```rust
usize::from_be_bytes(0.to_be_bytes())
```

Under the exact admitted `rustc 1.95.0 (59807616e 2026-04-14)` this fails with
`E0689: can't call method to_be_bytes on ambiguous numeric type {integer}`. The
compiler suggests a concrete suffix, but the projection may not add raw syntax or
change the inherited renderer. Every positive body uses at least one such UIndex, so
no positive Rust golden or executable can be derived from the current authority.

## Narrow successor obligation

The permitted correction is design-only and target-law preserving: declare
deterministically named local values with exact inherited scalar type `u64`, initialize
them from the canonical decimal literals, and feed the resulting typed `Local` nodes to
the unchanged inherited UIndex. Local names, declaration order, reuse, node order, and
all operation-specific bodies must be exact. No suffix syntax, renderer change, new
target primitive, helper, cast, unsafe code, or dynamic behavior is permitted.

The successor must reproduce compilation under the admitted toolchain and preserve
all pre-BBA, SmokeV3, semantic, ownership, counter, refusal, restoration, bound, and
nonclaim laws.

DESIGN GO, DEV expectation GO, Smith modification, implementation, candidate,
admission, release, push, and production remain closed. This HOLD demands no expanded
or production campaign.
