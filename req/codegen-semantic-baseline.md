# Code-generation semantic baseline

Status: **Rust self-hosting slice qualified; cross-target parity incomplete**.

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

| Executable target | Structural transition | Signal emitted, not input | Rung enforced | Runtime observation | Target verified before emission | Guard enforced | Invoke enforced | Effects enumerated | Precondition enforced | Postcondition enforced | Authority enforced | Executable provenance |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Rust | yes | yes | yes | yes | yes | no | yes | no | yes | yes | no | yes |
| Erlang | yes | no | no | no | no | no | no | no | no | no | no | no |
| Gleam | yes | no | no | no | no | yes | yes | yes | no | no | no | no |
| NIF | yes | no | no | no | no | no | no | no | no | no | no | no |
| Elixir | yes | no | no | no | no | no | no | no | no | no | no | no |
| TypeScript | yes | no | no | no | no | no | no | no | no | no | no | no |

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

The Rust row is qualified for the self-hosting slice represented by
`fsm/smith.machine.rune` plus the composed-child fixture at
`src/rust/smith/test/fixtures/invoked.machine.rune`: emitted-signal
directionality, compelled/choose rung causality, exact invoked-child settlement,
transition preconditions, destination postconditions and executable
source/IR/compiler lineage. The generated public API derives eligible edges,
returns the signal as output, refuses absent or false evidence, absorbs
`Refused` and `Unknown` child verdicts, and requires a host observer for one
bounded, content-free outcome whose failure cannot change the computed
transition result. Existing evaluators retain source compatibility through a
default `Unknown` invocation verdict; an invoked edge therefore cannot advance
until its runtime adapter explicitly settles the exact child as `Succeeded`.
Smith compiles the complete in-memory Rust candidate with `rustc` before
committing bytes. Guards, effects, authority, permits and world conditions
remain unsupported and make Rust compilation refuse. Other targets retain
their prior capabilities and refusals; none were reduced to Rust's shape.

`src/rust/smith/test/run_rust_semantic_parity.sh` rebuilds the exact compiler,
compiles the Rune-owned Smith machine and composed-child fixture through the
public CLI, verifies all lineage digests, compiles and executes the generated
Rust, and proves denied preconditions, failed postconditions, singleton
compulsion, real choice, child refusal/unknown absorption and raw IR refusal.
It also proves CLI RED/USE/golden-signal JSONL, runtime observation,
observer-failure isolation, target verification and pre-commit multi-output
staging. Recursive multi-level nesting, owner effect settlement, authority and
the full cross-target matrix remain acceptance work under the Pantheon Chronos
item `rune-compiler-supervisor-semantic-parity`.

Commit `5c1f9ec` executed the structural J1 machine through `smith compile`,
real Scry and the installed Rust, Erlang, Elixir, TypeScript and Gleam
toolchains; NIF-shaped Rust crossed `rustc` with a local no-op derive stub. That
historical characterization proved target syntax and exposed that an authored
precondition still advanced without evidence. After the human fail-closed
decision, public compiler behavior refused those artifacts until target
capability was earned. Rust now emits only when the actor's complete obligation
set is within its qualified slice. The refusal gate proves the other five
executable targets stop before bytes are written, raw typed-IR executable
`codegen` refuses without independently verifiable Scry/source provenance, a
mixed `build` semantic refusal leaves no partial material set, and presentation
projection remains available. Build renders and target-verifies the entire set
before staging every candidate beside its destination; a staging failure removes
all staged bytes before any destination commit. Cross-file crash atomicity and
rollback after a commit-time filesystem race remain explicit nonclaims.

The gate builds Smith from the current locked checkout and invokes that exact
artifact. Its first dogfood run deliberately refused the ambient `bin/smith`
result: that symlink targeted a stale experimental build which emitted a
transition-plan API absent from the current generator source. A passing test
against such an artifact would have qualified the wrong compiler. This is direct
evidence that source, IR, compiler artifact and executed target identity must be
bound rather than inferred from a familiar path.
