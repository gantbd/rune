# DirectC0BuilderDevV1 source and custody request v1

Status: **source-authorship freeze and proposed DEV execution request for
independent review; execution, generated Rust, TEST access, candidate status,
and promotion remain unauthorized**.

## Authority and sponsor boundary

This request is subordinate to Direct-C0 pre-run v2 commit
`40b69dff02a0e97c84c457441f6e366e6bef6843` (request SHA-256
`b91063badbd2f4c62a8c36fc6f7f065a2b75244429d4064e7b3028dacef38d91`,
FSM SHA-256
`ffa4943e32052fe1a678aaac4ef391a47fcb48fe5290a60f43d310d42ad3077d`)
and its DESIGN GOs:

- `4099d89b84f141e29767456f5b00d21363cc607d`, review SHA-256
  `68e1cd8c75085a5ef6ddf326898d8ec88e9c04097d15cb8ba6e97e767438bbde`;
- `6ddfd1e6d5db564c39c9bcf4cd3316c23515e3fd`, review SHA-256
  `591ed4d13d4b2b5ebd63ccf822b07143fa39dbcd8db8dd6dfed09bd161a11bf6`.

The sponsor accepts Ruby/macOS/supervisor/kernel/filesystem/CPU/hardware and
Ruby-oracle common-mode risk for this disposable quarantined DEV experiment
only. That acceptance does not assert hermeticity or authorize containment
work, admission, release, production, or reuse.

## Frozen source subjects

| Role | Repository path | Bytes | SHA-256 |
| --- | --- | ---: | --- |
| generator | `dev/direct-c0-builder-dev-v1/DirectC0BuilderDevV1.rb` | 21978 | `0d4f967ae63ab099a4c0e13df8869cb06d83dcfd3e7a8bcc7737eae69dad6bc7` |
| independent comparator | `dev/direct-c0-builder-dev-v1/DirectC0PayloadComparatorV1.rb` | 7925 | `280e6c558647019444f35ba409217b8aeb05af239b846e925108faf18e2f6276` |

Both are ASCII-compatible Ruby sources for `/usr/bin/ruby` SHA-256
`4d57327e7abe67e1c3f84a0869f4239b3324a3d7ea20a70077450e688282fe4f`.
The comparator's only additional named observation tool is `/usr/bin/xattr`,
SHA-256
`1279b4c7ef907043b4a92e13be830f3de157de72585ef28675f7daedd38932aa`.
No gem, bundle, network dependency, TEST file, golden, oracle, expected
manifest, prior output, or candidate is a source dependency.

The generator contains a pure Ruby SHA-256 implementation, validates the eight
exact `DC0I1` rows, consumes custody's `DC0G1`, transforms only the exact clean
baseline `main.rs`, and constructs only the four v2 payload files. Its embedded
candidate module is a review subject, not generated Rust in this commit. The
comparator has a separately authored SHA-256 implementation and implements the
fixed-tree, `DC0P1`, complete-byte, lineage, and `DC0C1` comparison boundary.

Neither source has been invoked, parsed by Ruby, used to materialize output, or
tested against TEST authority under this request. Independent source review is
therefore mandatory before any execution GO.

## Exact noncircular identity

The canonical `DC0G1` for the frozen generator is 72 bytes with exact hex:

```text
4443304731000100000000000055da0d4f967ae63ab099a4c0e13df8869cb06d83dcfd3e7a8bcc7737eae69dad6bc7001744697265637443304275696c64657244657656312e7262
```

Its SHA-256 is
`dc361b1b785d1f8beaf1a65fd3225554adb7025ac4c2e0dbd1cd0cde50538430`.
Custody must derive these bytes independently from the frozen source, compare
both complete bytes and digest, seal one read-only copy, and verify it
immediately before A and B. The generator does not compute or embed this hash.

Any source, size, `DC0G1`, runtime, xattr tool, authority, or baseline mismatch
is pre-execution HOLD. It consumes no attempt and does not authorize repair or
replacement.

## Proposed custody commands

Only after independent source/comparator review, a separate sponsor residual-
risk receipt, and a separate execution GO may custody stage the exact v2 input
tree and invoke:

```text
/usr/bin/ruby --disable-gems -- generator/DirectC0BuilderDevV1.rb input custody/DC0G1 run-a
/usr/bin/ruby --disable-gems -- generator/DirectC0BuilderDevV1.rb input custody/DC0G1 run-b
/usr/bin/ruby --disable-gems -- comparator/DirectC0PayloadComparatorV1.rb --compare run-a run-b --custody input/DC0I1 custody/DC0G1 custody/DC0C1
```

The pre-run v2 cwd, environment, file modes, static bounds, attempt state
machine, TEST absence, quarantine, and zero-promotion laws apply without
change. A is single-use; B becomes reachable only after sealed A success; the
comparator becomes reachable only after sealed B success. The comparator is
not a third generator attempt. `TestMutantExecutionsAuthorized=0` remains.

The comparator receipt path is create-only. Comparator nonzero exit, missing
receipt, malformed `DC0C1`, unequal payload, detected xattr/tool failure, or
any observable policy crossing is HOLD and promotes zero files. The accepted
external TCB means this is not a claim that every host crossing is observable.
Comparator metadata checking has a separate exact budget of sixteen
`/usr/bin/xattr -l PATH` child invocations: one for each of the fixed eight paths
in A and B. These are not generator children or A/B attempts. Any other child,
count, argv, status, or output is HOLD.

## Independent review questions

Review must answer, without running the sources or consulting TEST bytes:

1. Does the generator read only the exact inputs and deterministically create
   only the v2 four-file tree within every static bound?
2. Does its embedded Smith extension implement the complete frozen projection
   domain, refusal order, BBA/RAST/Layout bytes, counters, semantic overflow,
   and zero-output unsupported channels without a fixture table or raw patch?
3. Are source-to-main transformation markers unique and bound to the clean
   baseline?
4. Is Ruby SHA-256 correct in both independently authored sources?
5. Does the comparator exactly implement the eight-path inventory, metadata,
   `DC0P1`, complete byte, lineage, and `DC0C1` laws?
6. Does either source expose TEST data, ambient discovery, retry, repair,
   fallback, additional process creation, or promotion?

Any unresolved item is HOLD. Review may request source correction, but corrected
bytes require a new source identity, `DC0G1`, request successor, and fresh
independent review before attempts exist.

## Nonclaims

This request authorizes no Ruby execution, syntax/build test, generated Rust,
candidate, A/B slot consumption, comparison, TEST/mutant access, source repair,
compiler/containment expansion, repository overlay, promotion, implementation
Rune, Smith self-projection, self-hosting, fixed point, DDC, restoration,
admission, release, production, or push. Its only completed claim is that two
exact source subjects and their proposed custody boundary are frozen for
independent review.
