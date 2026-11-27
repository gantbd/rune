# Smith Rust affine byte-builder projection bootstrap audit v1

Status: **ANDON; no admitted bootstrap path can forge the implementation; no
code or candidate was produced**.

## Subject and method

This focused read-only audit binds final projection design
`6844891b11f9ac5a927b4e97a333bf8714600b3a`, its DESIGN GOs
`b8a2c2ccb2257f338eb53a08fc1a0538fcee30ba` and
`0aecb04ebea6d5f177b0be82d639d2783c724f1f`, bounded DEV expectation
`ec3ea380ba4c254990724d015302a41e8eb65e6b`, DEV TEST GO
`389954d2b61696fbc1551237abe2e8f84f39f3ba`, and SmokeV3/charter
`55dc96ea10f4f0021ba375fb4fd05065c51f9354`.

Only Smith's repository, its history, and directly referenced bootstrap
authorities were inspected. No Pies or Engram archaeology, implementation edit,
candidate, baseline update, production campaign, release, or push occurred.

The final design Rune reproduced SHA-256
`8721bf273c111bb530586002c47e3953024ba822092ccfe67f002511aff4ffc8`.
Scry binary SHA-256
`4a1addc76ec55d933974f9b886f3367d590e7ce8d0575489e6fe5abdf8bfe264`
reproduced IR SHA-256
`ae4d13d327b0915dfb54a69c17a721aa71ef809a509ea54a48e2d1aeb7671e6a`.
A clean build from `389954d2` produced Smith SHA-256
`ab49309d1537b3317efc3c35e2755ec07b97dc2e90c4c81f93b0f19361304f72`.
Its public Rust projection emitted SHA-256
`af22f3a0405c5a3623da76f198f852ca95b27acecb94a9d0dac1f9578ebcb4ba`
and 91,258 bytes, but only a supervisory FSM API. `BuilderCountersV1`,
`BuilderRefusalV1`, `BuilderOutcomeV1`, and `invoke_builder_v1` were absent;
BBQ1, BBA1, and RAST1 occurred only in inert narrative or precondition strings.

## Bootstrap inventory

| Route | Exact authority and files | Trust and preservation evidence | Effort / advantages | Disqualifier and critical-path fit |
| --- | --- | --- | --- | --- |
| Current Rust FSM projection | `389954d2`; `src/rust/smith/src/codegen_rust.rs` SHA-256 `c8c99ab513730a282e53c47187dc02fd7b859f374824720f735dee1e77cf5805`; `fsm/smith.machine.rune` SHA-256 `45928c7d3013be9fe76afa55cec748e599138fae3ab9561ae97eb15fb9492c15` | Qualified for Actor state, signal, pre/postcondition, rung, one-level invocation, lineage, target verification, and noncontrolling observation. Trusts the handwritten Rust renderer and rustc. | Low effort; public path; exact Scry and Smith identities. | It projects the design lifecycle, not Smith's parser, BBQ/BBA/RAST construction, codecs, renderer, or promotion logic. Compatibility `complete` is only Actor-profile completeness. **Not viable; immediate critical-path ANDON.** |
| `workspace.smith` order book | `389954d2`; `src/rust/smith/src/main.rs` SHA-256 `18e39b6b81cc997c701f10f5b6e45174d2f9fcfe01cf2fe57dd5a218d6105a0e` | Validates a complete output set, then stages existing material renderers. It adds no target semantics. | Low effort; atomic preparation and destination checks. | Orchestration cannot create a missing material/renderer. Adding one is the forbidden handwritten implementation. **Not viable.** |
| Closed `domain-rust` projection | Introduced by `2c8d649ede86be4fbe7a9e231120505b2af2e973`; at `389954d2`, `src/rust/smith/src/domain.rs` SHA-256 `62decdc15cc127a1bd9c342b75277102ba2887954e81969b90e57c8b8b4492f3`, contract SHA-256 `14c8f2fb8d07af8d1969fa4680df41b679336a76ff698e3a59178d9dd42617c7` | Closed generic data/pure-function algebra, complete codecs, exact lineage, no raw target text or effect implementation. Trusts its handwritten Rust parser/renderer. | Medium-to-high if widened; useful exact data and codec precedent. | Admitted v1 lacks byte-stream hashing, BBQ/BBA/RAST AST construction, dynamic statement generation, filesystem/toolchain promotion, and shared-prefix lifetime/array semantics. Widening it would be a new compiler capability. The only visible bounded-collection extension is dirty/unadmitted and uses a different allocation model from the target's no-hidden-allocation law. **Not viable for this tranche.** |
| Rune Author generated controller | `2ae2badacc17452bb961447c331e8d074f5e9612`; `fsm/rune-authoring.machine.rune` SHA-256 `55133d7d2a57bbabcad145174bed4582a43ca391e7cc68f48df9dcf37a5fd15a`; generated controller SHA-256 `0a0ca2315addccc58a1e9196359ec5280065b19d2debe2ec2240083189ed2d4f`; host main SHA-256 `8c4680605c8eabe625f31e4a8a9b3b08852054ef08cdb7bfbaf37d1001374f3c` | Demonstrates source-to-Scry-to-Smith controller generation and exact lineage. The actual request parsing, source construction, process execution, and packet assembly remain handwritten host Rust. | Low effort for lifecycle control; strong provenance example. | It proves that generated FSM control does not synthesize the implementation body. Reusing its host pattern would reintroduce the forbidden handwritten adapter. **Not viable.** |
| Finite-input RFTB primitive | Design `6b08b081f3bcbe9ebf1999bac9d2ce5f4d3ea7a4`; candidate history through `1bbde840eaa15b5bf4abeac2b3de58a66f0008b1`; machine SHA-256 `049c987d22272271c7f149257a41a75cc007a82cdd71ef78e78a51d9583ecd27`; OCaml candidate SHA-256 `ca8ffcee606cc8dfa9b0b03072af02e737084aa13a9c0dd38bd069e917d09557` | Closed, bounded, complete-input table codec with decode/re-encode and artifact identity. Trusts a handwritten OCaml implementation and a hard-coded three-subject allowlist. It is not in `389954d2` ancestry. | High adaptation effort; best table-driven and bounded-fold precedent. | Emits RFTB for three finite-input machines only. It has no Rust target AST, builder grammar, shared borrow, toolchain promotion, or open subject admission. Porting it would author a new compiler implementation and enter the explicitly excluded finite-input/CompilerRune path. **Not viable.** |
| Actor execution / qualified runner | Commit `77a393af986da728c740f464d44191fd19aa9345`; Actor profile Rune SHA-256 `cd9b00c1e7df5d83e9324df4c1e46d31f3d9c467f351b72f367b372673e75327`; contract SHA-256 `3d1dfb47ed5f3f4f294457b6bd9884bb1cf3d69d5745b060d2347159193b3d66`; Invoke SHA-256 `31464d6ee0708751256de2ec8e71ca898bb7461c545dbab5fed26bed180b413d` | Exact transcript replay and Invoke/Engrave result parity for Actor transitions. Trusts handwritten OCaml Invoke, shared codecs, and generated controller wrappers. The commit is outside `389954d2` ancestry. | High adaptation effort; strongest admitted interpreter precedent. | It executes Actor transitions; it does not interpret domain/compiler functions or emit a Smith extension. The profile explicitly refuses domain artifacts and richer semantics. **Not viable.** |
| Native AOT experiment | `9bdbb1079e884e3c74dc5576d0e0540d500e8051`; `native_aot.rs` SHA-256 `070b8358aff1a5371f17666c1f0e9017711d1c6718e7a26fae124fd80afd7d07`; contract SHA-256 `31afd73c9a7f2a4ef08efab250cc7260051019995e46383f1af22cdf8752e59a` | Differentially checks a bounded Actor transition kernel against reference and Rust paths. Trusts a handwritten Rust arm64/Mach-O emitter and external linker/loader. | High effort; bounded native emitter precedent. | Explicit experiment, not an admitted Smith target; wrong codomain and semantic slice; handwritten Rust emitter; native/backend work is excluded. **Not viable.** |
| Canonical self-hosting topology / C0 | Design commit `b5cb7b348e88089e054301698b7723b472f0c3ca`, annotated tag `self-hosting-topology-v1-admitted-v1`; design Rune SHA-256 `8fd26ee0985e71ab0a37fd982a899414f3f6cc61fce18f7c6d878fb34bd6b571`; TEST Rune SHA-256 `b02a7ad341c5bf880e796d9cdc7c87603d61083eed4ab0e41d241434fe0d316f` | Defines audited host seed C0, C1/C2/C3 fixed point, independent D0/DDC, held-out corpus, evaluator/oracle parity, and target support law. | Very high; only design that honestly addresses bootstrap trust and self-regeneration. | The tag says design only; implementation remains separately gated. It authorizes no compiler/evaluator/backend bytes, and CompilerRune/C0/DDC are excluded from the present DEV scope. **Future re-entry precedent, not a viable current hook.** |
| Earlier Smith implementation history | Initial commit `0ec93aaaa9f2650a661dbef15ba9593c2de3e657`; Smith existed as handwritten Rust from repository inception. `fsm/smith.machine.rune` and the generated-controller pattern first arrive at `2ae2bada`. | No earlier canonical implementation Rune, generated Smith body, admitted seed artifact, or versioned bootstrap fixed point was found. | None. | History contains lifecycle/design Runes around a Rust implementation, not Smith-as-Rune implementation bytes. **No reusable seed exists.** |

## Decision

There is no viable admitted route. The existing mechanisms can supervise,
orchestrate, interpret an Actor, emit a finite table, or project a closed domain
slice, but none can express and forge the exact BBQ1 -> BBA1 -> RAST1 Smith
extension. Combining them would add an unreviewed interpreter, renderer, adapter,
or backend and would therefore violate the no-handwritten-substitute and
no-weakening laws.

MELT/RED/USE audit observations are content-free: repository-history queries
completed without mutation; one Scry reproduction, one clean Smith build, one
compatibility assessment, and one public projection were observed; the sole
semantic outcome is one ANDON; candidate count, promoted files, implementation
writes, and target capability symbols are all zero. Wall-clock duration was not
retained as semantic evidence.

The only honest re-entry is the separately authorized one-time seed decision in
`req/smith-rust-affine-byte-builder-projection-bootstrap-decision-v1.md`.
