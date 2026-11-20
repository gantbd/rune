# Code-generation semantic baseline

Status: **characterized; parity not qualified**.

This is the first executable baseline required by
[`codegen-semantic-preservation.md`](codegen-semantic-preservation.md). It
records current Smith behavior without treating missing semantics as acceptable.
The characterization test is
`src/rust/smith/src/semantic_baseline.rs`.
The current public-entry refusal gate is
`src/rust/smith/test/run_executable_target_refusal.sh`.
The read-only `smith compatibility` command projects the same current support
boundary as versioned JSON without emitting an artifact. Compile, typed-IR
codegen and build consume that same analyzer to determine success or refusal.
The human decision packet is
[`codegen-semantic-compatibility-decision.md`](codegen-semantic-compatibility-decision.md).

| Executable target | Structural transition | Guard enforced | Invoke enforced | Effects enumerated | Precondition enforced | Postcondition enforced | Authority enforced | Executable provenance |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Rust | yes | no | no | no | no | no | no | no |
| Erlang | yes | no | no | no | no | no | no | no |
| Gleam | yes | yes | yes | yes | no | no | no | no |
| NIF | yes | no | no | no | no | no | no | no |
| Elixir | yes | no | no | no | no | no | no | no |
| TypeScript | yes | no | no | no | no | no | no | no |

“Effects enumerated” means the generated artifact publishes the authored effect
names for an edge. It does not mean an owning adapter performed or settled an
effect. Likewise, Gleam publishes an authority gate table, but its public
transition function does not enforce that table; the matrix therefore records
authority enforcement as `no`.

The test renders one edge carrying a guard, invoked child machine, typed effect,
precondition, destination postcondition and authority gate through all six
executable generators. It fails if a renderer silently loses a capability that
is currently present, including Gleam's stronger behavior. It also fails when a
missing capability is implemented, forcing an intentional matrix update and
review rather than allowing the baseline to drift.

This baseline is not semantic qualification. It does not yet execute the
obligation-bearing fixture through each target runtime, prove obligation
refusal when evidence is absent, bind source/IR identity, test nested refusal
absorption, or mutation-test every obligation. Those remain the acceptance
boundary of the governing preservation requirement and the Pantheon Chronos
work `rune-compiler-supervisor-semantic-parity`.

Commit `5c1f9ec` executed the structural J1 machine through `smith compile`,
real Scry and the installed Rust, Erlang, Elixir, TypeScript and Gleam
toolchains; NIF-shaped Rust crossed `rustc` with a local no-op derive stub. That
historical characterization proved target syntax and exposed that an authored
precondition still advanced without evidence. After the human fail-closed
decision, current public compiler behavior no longer emits those artifacts.
The refusal gate proves all six executable targets stop before bytes are
written, typed-IR `codegen` uses the same law, a mixed `build` leaves no partial
material set, and presentation projection remains available.

The gate builds Smith from the current locked checkout and invokes that exact
artifact. Its first dogfood run deliberately refused the ambient `bin/smith`
result: that symlink targeted a stale experimental build which emitted a
transition-plan API absent from the current generator source. A passing test
against such an artifact would have qualified the wrong compiler. This is direct
evidence that source, IR, compiler artifact and executed target identity must be
bound rather than inferred from a familiar path.
