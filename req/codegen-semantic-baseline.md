# Code-generation semantic baseline

Status: **characterized; parity not qualified**.

This is the first executable baseline required by
[`codegen-semantic-preservation.md`](codegen-semantic-preservation.md). It
records current Smith behavior without treating missing semantics as acceptable.
The characterization test is
`src/rust/smith/src/semantic_baseline.rs`.
The complementary public-entry target gate is
`src/rust/smith/test/run_executable_target_compile.sh`.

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

The public-entry gate does execute the structural J1 machine through
`smith compile` and the real `scry` binary, then compiles and runs its generated
Rust, Erlang, Elixir, TypeScript and Gleam artifacts with their installed target
toolchains. NIF-shaped Rust is compiled and run by `rustc` using a local no-op
derive stub; this proves the generated Rust surface is accepted but explicitly
does not qualify rustler or the BEAM NIF boundary. Each probe proves one authored
transition advances and one invalid state/event pair refuses. This closes target
syntax and structural execution only; it does not upgrade any `no` in the
semantic matrix above.

The gate builds Smith from the current locked checkout and invokes that exact
artifact. Its first dogfood run deliberately refused the ambient `bin/smith`
result: that symlink targeted a stale experimental build which emitted a
transition-plan API absent from the current generator source. A passing test
against such an artifact would have qualified the wrong compiler. This is direct
evidence that source, IR, compiler artifact and executed target identity must be
bound rather than inferred from a familiar path.
