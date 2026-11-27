# Smith Rust affine byte-builder core projection — formal/security review v5

Verdict: **DESIGN HOLD / ONE NARROW TYPE-CONSTRUCTOR GAP**.

## Exact subject and supersession

- reviewed design commit:
  `2c9095bdb993635830052a8693f5493a17c48186`;
- contract SHA-256:
  `f37241a48fad5b3c276b50775243b3c069a109bbd7005887d63ecd82fdc648a8`;
- FSM SHA-256:
  `75dbfdf0a71d3353fe42bba309e1418ca632adb8f932f1b72fdef801252c9ff6`;
- Scry IR SHA-256:
  `9a1130583f6adfd51b7f23fe88533e37dd9373a3b6f77112a66f4a1c036d47ee`;
- prior formal review:
  `9e9341e2aac4267607995be613d55dd94ae4e825` / SHA-256
  `9df8e4c6f215adb04291a73fc7aa972f3ee96539e22e00e0408c42be63549dd1`.

This review supersedes the prior DESIGN GO as a PASS. The prior review remains
counterevidence for the material closures it established, but it is not authority to
open TEST, implementation, or candidate work.

## Preserved closures

R1–R4 remain materially closed: typed overflow retains its authored unreachable
freeze; intentional `Lnext>N` remains semantic `BoundExceeded`; BBR/RTR/BBE and
restoration ownership are disjoint; and affine-invalid sources stop in Scry without
BBQ or Smith invocation. Shared-prefix ownership, exact counters, unsupported-form
hard refusal, restoration separation, and the no-weakening/nonclaim boundaries also
remain sound.

## Q7 — named types use the scalar-type constructor

The contract explicitly defines abbreviation `T` as the inherited RAST
`scalar-type` tag. The frozen Rust target assigns scalar-type tag `10` and named-type
tag `14`, each with a distinct schema. The projection then defines:

```text
CountersType=T(named BuilderCountersV1)
RefusalType=T(named BuilderRefusalV1)
```

Those equations attempt to encode named types with the scalar-type constructor.
Consequently the `BuilderOutcomeV1` fields and every constructor using these aliases
