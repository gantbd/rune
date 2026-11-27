# Smith restoration supervisor qualification — execution v1

Verdict: **HOLD / NO RECEIPT / NO RERUN**.

## Frozen authority

- packet commit: `657086b0381f72112831e4c6e04365c85463b927`;
- packet SHA-256: `de1b15fe3c81ec9737b3693cbd928388853ac73f7e8ee9358948d05e2f9b4612`;
- FSM SHA-256: `b0d59a2760bffeda6d29937277c35f1c9d41d5a8ad2435ca57e19b4fb82c428d`;
- acquisition-program SHA-256:
  `b2d859b721b3b6964e48b84b20991f0e9e13e6812a114b4087e9e005b9dbc597`;
- acquisition-protocol SHA-256:
  `f69208d169c091621b8a9c2950ab2170408a42ce0bcebc3421d303ce833b4cfd`;
- structural-receipt SHA-256:
  `90e4581d9e1cec89bdc61aab7b5ee8aebc15e2cb1ec0fd99ce09e131d448afd7`;
- independent pre-execution HOLD:
  `5d0f5fddd1cecd4dbfa2a529dd44441258db0845` / SHA-256
  `b6b685e9254b40e1357877181b89599746036a6773156da1ca6a71d7f8fcd325`.

All frozen hashes were recomputed in a detached worktree at the exact packet commit
before execution and matched. The worktree was clean.

## Sole authorized execution

Exactly once, from the detached exact worktree:

```text
ruby src/ocaml/test/fixtures/smith-affine-runtime-rust-target-v1-independent/acquire_restoration_snapshots.rb --self-check-supervisor
```

Observed:

- exit status: `1`;
- elapsed wall time reported by the command harness: `0.05314975` seconds;
- stdout: empty;
- no JSON qualification receipt was produced;
- stderr:

```text
src/ocaml/test/fixtures/smith-affine-runtime-rust-target-v1-independent/acquire_restoration_snapshots.rb:103:in `process_event_monitor': kqueue process registration failed (RuntimeError)
	from src/ocaml/test/fixtures/smith-affine-runtime-rust-target-v1-independent/acquire_restoration_snapshots.rb:342:in `capture_bounded'
	from src/ocaml/test/fixtures/smith-affine-runtime-rust-target-v1-independent/acquire_restoration_snapshots.rb:417:in `supervisor_qualification'
	from src/ocaml/test/fixtures/smith-affine-runtime-rust-target-v1-independent/acquire_restoration_snapshots.rb:1357:in `<main>'
```

The operational result confirms the independent review's SQ3 blocker: the frozen
Darwin registration path is not operational on the bound host. It also confirms the
cleanup-boundary concern: `process_event_monitor` is invoked before `capture_bounded`
enters its `begin`/`ensure`, so this registration failure is outside the claimed
exception-safe cleanup region.

A read-only post-failure process query for the acquisition program, supervisor
fixtures, and supervisor leaf returned no matching process. This observation does
not repair the missing cleanup guarantee and does not authorize a rerun.

No Smith binary, Cargo command, acquisition, build, restoration row, snapshot,
restoration identity, expectation, candidate, implementation, admission, release,
or production action ran. The exact command must not be rerun under this authority.
A new frozen successor and fresh independent authorization are required.
