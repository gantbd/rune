# Smith Rust affine byte-builder core projection — formal/security review v4

Verdict: **DESIGN GO / TEST AND IMPLEMENTATION REMAIN CLOSED**.

## Exact subject

- reviewed design commit:
  `2c9095bdb993635830052a8693f5493a17c48186`;
- contract SHA-256:
  `f37241a48fad5b3c276b50775243b3c069a109bbd7005887d63ecd82fdc648a8`;
- FSM SHA-256:
  `75dbfdf0a71d3353fe42bba309e1418ca632adb8f932f1b72fdef801252c9ff6`;
- independently reproduced Scry IR SHA-256:
  `9a1130583f6adfd51b7f23fe88533e37dd9373a3b6f77112a66f4a1c036d47ee`;
- controlling formal/security counterevidence:
  `cdf45e4db003daab2d55cf27968d9a4c70370c66` / SHA-256
  `fc381b396e16e9538a4d4e7b9057367c6e3c673ed0d43c92a7a5db6986eb015c`.

The contract and FSM hashes reproduce from the immutable subject. Scry accepts the
FSM and reproduces the reported IR identity. `git diff --check` is clean.

No Rune, Scry, Smith, Rust, TEST, candidate, generated artifact, restoration row,
or expectation was authored, modified, or inspected as candidate material.

## R1 — typed overflow source: closed

`AppendOverflow` now retains the authored outer `builder-freeze`, so the selected
bound-only entry remains statically typed as `(bounded-bytes N)`. Its canonical BBA
sequence is `[00,04,03]`: the append overflow is the terminal runtime event and the
freeze is present but unreachable. Static typing is no longer waived based on a
future refusal.

## R2 — semantic overflow versus projection bound: closed

The successor separates successful write-safety proofs from the intentional
capacity-refusal row. Successful push/append prove `Lnext<=N`; tag 04 instead proves
checked `Lnext>N`, constructs only the four in-bounds Empty prefix writes, performs
no payload/final-prefix/freeze action, charges no payload-byte work, and returns the
exact inherited semantic `BoundExceeded` observation and Hb counters. It is not
reclassified as `StaticProjectionBound` and introduces no hidden capacity.

## R3 — refusal and restoration ownership: closed

BBR1 now has one closed deterministic pre-target registry:

- authority details separately identify Rust target, recomputed FabricId, successful
  proof identity, and derived subject mismatches;
- entry absence, multiplicity, role, and direct-result failures have exact
  node/observed/limit dispositions;
- request, unsupported-form, protected-tag, dynamic-resource, and static-bound rows
  have exact legal detail ranges, phases, sentinels, numeric fields, and first-failure
  order; and
- illegal tuples fail decode.

There is no BBR affine or restoration atom. Inherited RTR1 remains the sole
post-RAST target refusal. BBE1 exclusively owns external store/process/capture,
cleanup, restoration-custody, and self-check loss. Missing restoration authority or
execution is BBE1/HOLD and never deterministic Rune or Smith semantics.

## R4 — Scry/Smith separation: closed

Only proof kind 00 plus an exact successful Scry proof can form BBQ1. Stale or
duplicate ownership, unconsumed ownership, use after move, and double freeze retain
their inherited Scry refusal, construct no BBQ/BBA, and invoke Smith zero times. No
negative sentinel or successful proof is invented, and Smith exposes no reachable
`AffineUseInvalid` row. Scry-valid but projection-unsupported forms retain their
closed structural BBR1 path and emit zero target bytes.

## Full non-regression and security disposition

The independently reviewed core remains total and nonweakening:

- exact structural `&'s mut [u8;4+N]` backing eliminates a dynamic-length failure;
- successful freeze returns only the exact shared prefix `&'s backing[..4+L]`;
  Rust borrowing prevents mutation while the returned alias lives, exposes neither
  the mutable backing nor unused tail, and resumes caller ownership only after the
  shared borrow ends;
- no unsafe code, allocation, copy, second buffer, hidden mutation, callback,
  template, raw Rust, inferred helper, ambient authority, panic path, or reclamation
  is admitted;
- exact RAST roots, types, lifetimes, constructors, statements, operation bodies,
  counters, saturation, zero semantic trace, manifest identity, checked bounds, and
  decreasing halting measure remain fixed;
