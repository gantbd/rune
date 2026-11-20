#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/../../../.." && pwd -P)
scratch=$(mktemp -d "/private/tmp/rune-smith-targets.XXXXXX")

cleanup() {
  rm -rf "$scratch"
}
trap cleanup EXIT HUP INT TERM

for tool in rustc erlc erl elixir gleam node; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "FAIL: required target toolchain is unavailable: $tool" >&2
    exit 1
  fi
done

scry="$root/bin/scry"
smith_manifest="$root/src/rust/smith/Cargo.toml"
smith="$root/src/rust/target/debug/smith"
machine="$root/fsm/task-agent-journey.machine.rune"

if [ ! -x "$scry" ]; then
  echo 'FAIL: build bin/scry before target qualification' >&2
  exit 1
fi

# Never qualify an ambient `bin/smith`: it may be a stale symlink target from a
# different source revision. Build the locked current checkout and invoke that
# exact artifact for every public-entry probe.
cargo build --manifest-path "$smith_manifest" --locked --offline

compile() {
  target=$1
  destination=$2
  "$smith" compile "$machine" --target "$target" --scry "$scry" >"$destination"
}

compile rust "$scratch/generated.rs"
cat >"$scratch/rust_probe.rs" <<'RUST'
include!("generated.rs");

fn main() {
    assert_eq!(
        TaskAgentJourneyState::Admitted.step(TaskAgentJourneyEvent::TaskAttemptObserved),
        Some(TaskAgentJourneyState::TaskAttemptReady)
    );
    assert_eq!(
        TaskAgentJourneyState::Admitted.step(TaskAgentJourneyEvent::RoomObserved),
        None
    );
}
RUST
rustc --edition 2021 "$scratch/rust_probe.rs" -o "$scratch/rust_probe"
"$scratch/rust_probe"

compile erlang "$scratch/task_agent_journey_fsm.erl"
erlc -o "$scratch" "$scratch/task_agent_journey_fsm.erl"
erl -noshell -pa "$scratch" -eval '
  {ok, task_attempt_ready} = task_agent_journey_fsm:transition(admitted, task_attempt_observed),
  undefined = task_agent_journey_fsm:transition(admitted, room_observed),
  halt().'

compile elixir "$scratch/task_agent_journey_fsm.ex"
elixir -r "$scratch/task_agent_journey_fsm.ex" -e '
  {:ok, :task_attempt_ready} = TaskAgentJourney.Fsm.step(:admitted, :task_attempt_observed)
  :error = TaskAgentJourney.Fsm.step(:admitted, :room_observed)'

compile typescript "$scratch/task_agent_journey.ts"
cat >"$scratch/typescript_probe.mjs" <<'JAVASCRIPT'
import { step } from "./task_agent_journey.ts";

if (step("admitted", "task-attempt-observed") !== "task-attempt-ready") {
  throw new Error("TypeScript generated transition did not advance");
}
if (step("admitted", "room-observed") !== null) {
  throw new Error("TypeScript generated transition did not refuse unknown pair");
}
JAVASCRIPT
node --experimental-strip-types "$scratch/typescript_probe.mjs"

mkdir -p "$scratch/gleam/src"
compile gleam "$scratch/gleam/src/task_agent_journey.gleam"
cat >"$scratch/gleam/gleam.toml" <<'TOML'
name = "smith_target_probe"
version = "1.0.0"
target = "erlang"
TOML
cat >"$scratch/gleam/src/probe.gleam" <<'GLEAM'
import task_agent_journey

pub fn main() {
  let assert Ok(task_agent_journey.TaskAgentJourneyStateTaskAttemptReady) =
    task_agent_journey.transition(
      task_agent_journey.TaskAgentJourneyStateAdmitted,
      task_agent_journey.TaskAgentJourneyEventTaskAttemptObserved,
    )
  let assert Error(Nil) =
    task_agent_journey.transition(
      task_agent_journey.TaskAgentJourneyStateAdmitted,
      task_agent_journey.TaskAgentJourneyEventRoomObserved,
    )
  Nil
}
GLEAM
(cd "$scratch/gleam" && gleam run -m probe >/dev/null)

# NIF output is Rust whose only external compile-time dependency is the
# rustler derive. The local proc-macro stub makes rustc validate and execute the
# generated state machine without pretending this is rustler/NIF integration.
compile nif "$scratch/generated_nif.rs"
cat >"$scratch/rustler_stub.rs" <<'RUSTLER'
extern crate proc_macro;
use proc_macro::TokenStream;

#[proc_macro_derive(NifUnitEnum)]
pub fn nif_unit_enum(_input: TokenStream) -> TokenStream {
    TokenStream::new()
}
RUSTLER
rustc --edition 2021 --crate-name rustler --crate-type proc-macro \
  "$scratch/rustler_stub.rs" -o "$scratch/librustler.dylib"
cat >"$scratch/nif_probe.rs" <<'RUST'
include!("generated_nif.rs");

fn main() {
    assert_eq!(
        transition(
            TaskAgentJourneyState::Admitted,
            TaskAgentJourneyEvent::TaskAttemptObserved,
        ),
        Some(TaskAgentJourneyState::TaskAttemptReady)
    );
    assert_eq!(
        transition(
            TaskAgentJourneyState::Admitted,
            TaskAgentJourneyEvent::RoomObserved,
        ),
        None
    );
}
RUST
rustc --edition 2021 "$scratch/nif_probe.rs" \
  --extern "rustler=$scratch/librustler.dylib" -o "$scratch/nif_probe"
"$scratch/nif_probe"

echo 'PASS: Smith public compile emitted target-accepted structural artifacts for Rust, Erlang, Elixir, TypeScript, Gleam and NIF-shaped Rust'
