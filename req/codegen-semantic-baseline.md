# Code-generation semantic baseline

Status: **characterized; parity not qualified**.

This is the first executable baseline required by
[`codegen-semantic-preservation.md`](codegen-semantic-preservation.md). It
records current Smith behavior without treating missing semantics as acceptable.
The characterization test is
`src/rust/smith/src/semantic_baseline.rs`.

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
generated artifacts through each target compiler/runtime, prove refusal when
evidence is absent, bind source/IR identity, test nested refusal absorption, or
mutation-test every obligation. Those remain the acceptance boundary of the
governing preservation requirement and the Pantheon Chronos work
`rune-compiler-supervisor-semantic-parity`.
