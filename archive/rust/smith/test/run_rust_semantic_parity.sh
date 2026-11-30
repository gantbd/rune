#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/../../../.." && pwd -P)
scratch=$(mktemp -d "/private/tmp/rune-smith-rust-parity.XXXXXX")

cleanup() {
  rm -rf "$scratch"
}
trap cleanup EXIT HUP INT TERM

scry="$root/bin/scry"
smith_manifest="$root/src/rust/smith/Cargo.toml"
smith=${SMITH_BIN:-"$scratch/target/debug/smith"}
machine="$root/fsm/smith.machine.rune"
invoked_machine="$root/src/rust/smith/test/fixtures/invoked.machine.rune"

if [ ! -x "$scry" ]; then
  echo 'FAIL: build bin/scry before Rust semantic qualification' >&2
  exit 1
fi

if [ -z "${SMITH_BIN:-}" ]; then
  CARGO_TARGET_DIR="$scratch/target" cargo build \
    --manifest-path "$smith_manifest" --locked --offline
elif [ ! -x "$smith" ]; then
  echo "FAIL: explicit SMITH_BIN is not executable: $smith" >&2
  exit 1
fi

"$smith" compatibility "$machine" --target rust --scry "$scry" \
  >"$scratch/compatibility.json"
if ! grep -q '"status": "complete"' "$scratch/compatibility.json" ||
   ! grep -q '"unsupported": \[\]' "$scratch/compatibility.json"; then
  echo 'FAIL: Rust compatibility is not complete for the Smith machine' >&2
  cat "$scratch/compatibility.json" >&2
  exit 1
fi

cat "$machine" | "$smith" compatibility - --target rust --scry "$scry" \
  >"$scratch/compatibility-stdin.json"
if ! grep -q '"status": "complete"' "$scratch/compatibility-stdin.json" ||
   ! grep -q '"source": "-"' "$scratch/compatibility-stdin.json"; then
  echo 'FAIL: Smith stdin compatibility did not preserve complete decision evidence' >&2
  cat "$scratch/compatibility-stdin.json" >&2
  exit 1
fi

"$smith" compile "$machine" --target rust --scry "$scry" \
  >"$scratch/generated.rs"
cat "$machine" | "$smith" compile - --target rust --scry "$scry" \
  >"$scratch/generated-stdin.rs"
cmp "$scratch/generated.rs" "$scratch/generated-stdin.rs"
rustc --edition=2021 --crate-type=lib "$scratch/generated.rs" \
  -o "$scratch/libgenerated_smith.rlib"

source_digest=$(shasum -a 256 "$machine" | awk '{print $1}')
"$scry" "$machine" >"$scratch/smith.ir"
perl -0777 -pe 's/\\([0-9]{3})/chr($1)/ge' "$scratch/smith.ir" \
  >"$scratch/smith.decoded.ir"
ir_digest=$(shasum -a 256 "$scratch/smith.decoded.ir" | awk '{print $1}')
smith_digest=$(shasum -a 256 "$smith" | awk '{print $1}')

for binding in \
  "source_sha256: \"sha256:$source_digest\"" \
  "typed_ir_sha256: \"sha256:$ir_digest\"" \
  "smith_sha256: \"sha256:$smith_digest\""
do
  if ! grep -q "$binding" "$scratch/generated.rs"; then
    echo "FAIL: generated lineage missing $binding" >&2
    exit 1
  fi
done

if grep -q 'pub fn step(self, event:' "$scratch/generated.rs" ||
   ! grep -q 'pub fn advance' "$scratch/generated.rs"; then
  echo 'FAIL: generated Rust still accepts emitted signals as caller inputs' >&2
  exit 1
fi

if PATH=/nonexistent "$smith" compile "$machine" --target rust --scry "$scry" \
    >"$scratch/unverified.out" 2>"$scratch/unverified.err"; then
  echo 'FAIL: Rust candidate emitted without target verification' >&2
  exit 1
fi
if [ -s "$scratch/unverified.out" ] ||
   ! grep -q 'target verification refused before emission' "$scratch/unverified.err"; then
  echo 'FAIL: target-verification refusal was not zero-byte and actionable' >&2
  cat "$scratch/unverified.err" >&2
  exit 1
fi

cat >"$scratch/harness.rs" <<'RUST'
include!("generated.rs");

#[derive(Clone, Copy)]
enum Mode { DenyAll, SuccessOnly, AllowAll, FailPostcondition }

struct Evaluator { mode: Mode }
impl SmithEvaluator for Evaluator {
    fn evaluate(&mut self, obligation: &SmithObligation) -> bool {
        match obligation.kind {
            SmithObligationKind::Postcondition => !matches!(self.mode, Mode::FailPostcondition),
            SmithObligationKind::Precondition => match self.mode {
                Mode::DenyAll => false,
                Mode::SuccessOnly | Mode::FailPostcondition => obligation.signal != "Fail",
                Mode::AllowAll => true,
            },
        }
    }
}

#[derive(Default)]
struct Chooser { calls: usize }
impl SmithChooser for Chooser {
    fn choose(&mut self, _state: SmithState, eligible: &[SmithCandidate]) -> Option<usize> {
        self.calls += 1;
        eligible.iter().position(|candidate| candidate.signal != SmithSignal::Fail)
    }
}

#[derive(Default)]
struct Observer {
    calls: usize,
    outcomes: Vec<SmithObservationOutcome>,
}
impl SmithObserver for Observer {
    fn observe(&mut self, observation: &SmithObservation) {
        self.calls += 1;
        self.outcomes.push(observation.outcome);
        assert_eq!(observation.lineage, &SMITH_LINEAGE);
    }
}

struct PanickingObserver;
impl SmithObserver for PanickingObserver {
    fn observe(&mut self, _observation: &SmithObservation) {
        panic!("an observation sink cannot control advancement");
    }
}

fn main() {
    let mut chooser = Chooser::default();
    let mut observer = Observer::default();
    let denied = SmithState::INITIAL.advance(
        &mut Evaluator { mode: Mode::DenyAll }, &mut chooser, &mut observer);
    assert!(matches!(denied, Err(SmithRefusal::PreconditionDenied { .. })));
    assert_eq!(chooser.calls, 0);

    let compelled = SmithState::INITIAL.advance(
        &mut Evaluator { mode: Mode::SuccessOnly }, &mut chooser, &mut observer).unwrap();
    assert_eq!(compelled.state, SmithState::Dispatched);
    assert_eq!(compelled.signal, SmithSignal::Dispatch);
    assert_eq!(chooser.calls, 0);

    let chosen = SmithState::INITIAL.advance(
        &mut Evaluator { mode: Mode::AllowAll }, &mut chooser, &mut observer).unwrap();
    assert_eq!(chosen.state, SmithState::Dispatched);
    assert_eq!(chosen.signal, SmithSignal::Dispatch);
    assert_eq!(chooser.calls, 1);

    let postcondition = SmithState::INITIAL.advance(
        &mut Evaluator { mode: Mode::FailPostcondition }, &mut chooser, &mut observer);
    assert!(matches!(postcondition, Err(SmithRefusal::PostconditionDenied { .. })));
    assert_eq!(observer.calls, 4);
    assert_eq!(observer.outcomes, vec![
        SmithObservationOutcome::PreconditionDenied,
        SmithObservationOutcome::Advanced,
        SmithObservationOutcome::Advanced,
        SmithObservationOutcome::PostconditionDenied,
    ]);

    let original_hook = std::panic::take_hook();
    std::panic::set_hook(Box::new(|_| {}));
    let still_advanced = SmithState::INITIAL.advance(
        &mut Evaluator { mode: Mode::SuccessOnly },
        &mut chooser,
        &mut PanickingObserver,
    );
    std::panic::set_hook(original_hook);
    let still_advanced = still_advanced.unwrap();
    assert_eq!(still_advanced.state, SmithState::Dispatched);
}
RUST

rustc --edition=2021 "$scratch/harness.rs" -o "$scratch/harness"
"$scratch/harness"

# Exercise the complete source Rune -> Scry typed IR -> public Smith compile ->
# rustc -> runtime path for holofractal child settlement.  The generated
# evaluator's default is Unknown, so an adapter must explicitly return the
# exact child's Succeeded verdict before the parent may advance.
"$smith" compatibility "$invoked_machine" --target rust --scry "$scry" \
  >"$scratch/invoked-compatibility.json"
if ! grep -q '"status": "complete"' "$scratch/invoked-compatibility.json" ||
   ! grep -q '"invoked-machine-evaluation"' "$scratch/invoked-compatibility.json"; then
  echo 'FAIL: Rust invocation compatibility is not complete through the public path' >&2
  cat "$scratch/invoked-compatibility.json" >&2
  exit 1
fi
perl -0777 -pe \
  's/\(invoke packet-publication\)/(invoke packet-publication) (invoke other-child)/' \
  "$invoked_machine" >"$scratch/duplicate-invoke.machine.rune"
if "$scry" "$scratch/duplicate-invoke.machine.rune" \
    >"$scratch/duplicate-invoke.out" 2>"$scratch/duplicate-invoke.err"; then
  echo 'FAIL: Scry accepted two child identities on one invoked edge' >&2
  exit 1
fi
if ! grep -q 'child settlement identity must be singular' "$scratch/duplicate-invoke.err"; then
  echo 'FAIL: duplicate child identity refusal was not actionable' >&2
  cat "$scratch/duplicate-invoke.err" >&2
  exit 1
fi
"$smith" compile "$invoked_machine" --target rust --scry "$scry" \
  >"$scratch/invoked-generated.rs"
cat >"$scratch/invoked-harness.rs" <<'RUST'
include!("invoked-generated.rs");

#[derive(Clone, Copy)]
struct Evaluator { verdict: InvokedParentInvocationVerdict }
impl InvokedParentEvaluator for Evaluator {
    fn evaluate(&mut self, _: &InvokedParentObligation) -> bool { true }
    fn settle_invocation(
        &mut self,
        invocation: &InvokedParentInvocation,
    ) -> InvokedParentInvocationVerdict {
        assert_eq!(invocation.child, "packet-publication");
        self.verdict
    }
}
struct Chooser;
impl InvokedParentChooser for Chooser {
    fn choose(
        &mut self,
        _: InvokedParentState,
        _: &[InvokedParentCandidate],
    ) -> Option<usize> { None }
}
struct Observer;
impl InvokedParentObserver for Observer {
    fn observe(&mut self, _: &InvokedParentObservation) {}
}

fn advance(
    verdict: InvokedParentInvocationVerdict,
) -> Result<InvokedParentAdvanced, InvokedParentRefusal> {
    InvokedParentState::INITIAL.advance(
        &mut Evaluator { verdict },
        &mut Chooser,
        &mut Observer,
    )
}

fn main() {
    assert!(matches!(
        advance(InvokedParentInvocationVerdict::Unknown),
        Err(InvokedParentRefusal::InvokedMachineUnknown { .. })
    ));
    assert!(matches!(
        advance(InvokedParentInvocationVerdict::Refused),
        Err(InvokedParentRefusal::InvokedMachineRefused { .. })
    ));
    let advanced = advance(InvokedParentInvocationVerdict::Succeeded).unwrap();
    assert_eq!(advanced.state, InvokedParentState::Done);
    assert_eq!(advanced.signal, InvokedParentSignal::Completed);
}
RUST
rustc --edition=2021 "$scratch/invoked-harness.rs" -o "$scratch/invoked-harness"
"$scratch/invoked-harness"

observations="$scratch/smith-observations.jsonl"
SMITH_OBSERVATIONS="$observations" SMITH_OPERATION_ID=smith-parity-success \
  "$smith" compile "$machine" --target rust --scry "$scry" \
  >"$scratch/observed-generated.rs"
if SMITH_OBSERVATIONS="$observations" SMITH_OPERATION_ID=smith-parity-refusal \
  "$smith" codegen rust "$scratch/smith.ir" \
  >"$scratch/observed-refusal.out" 2>"$scratch/observed-refusal.err"; then
  echo 'FAIL: observed raw executable codegen bypassed provenance refusal' >&2
  exit 1
fi
if [ "$(wc -l <"$observations" | tr -d ' ')" -ne 2 ] ||
   ! grep -q '"operation_id":"smith-parity-success"' "$observations" ||
   ! grep -q '"outcome":"success"' "$observations" ||
   ! grep -q '"category":"provenance-refused"' "$observations" ||
   ! grep -q '"source_sha256":"sha256:' "$observations" ||
   ! grep -q '"candidate_buffer_bytes":' "$observations" ||
   ! grep -q '"golden_signals":' "$observations"; then
  echo 'FAIL: Smith did not emit one bounded RED/USE/golden-signal record per command' >&2
  cat "$observations" >&2
  exit 1
fi
SMITH_OBSERVATIONS="$scratch" SMITH_OPERATION_ID=smith-broken-sink \
  "$smith" compile "$machine" --target rust --scry "$scry" \
  >"$scratch/broken-sink-generated.rs"
if ! cmp -s "$scratch/generated.rs" "$scratch/broken-sink-generated.rs"; then
  echo 'FAIL: observation sink failure changed compiler output' >&2
  exit 1
fi
if grep -Fq "$machine" "$observations" ||
   grep -Fq 'every source and nested obligation' "$observations"; then
  echo 'FAIL: Smith command observations disclosed a path or obligation prose' >&2
  cat "$observations" >&2
  exit 1
fi

if "$smith" codegen rust "$scratch/smith.ir" \
    >"$scratch/raw.out" 2>"$scratch/raw.err"; then
  echo 'FAIL: raw executable codegen bypassed Scry/source provenance' >&2
  exit 1
fi
if [ -s "$scratch/raw.out" ] ||
   ! grep -q 'no independently verifiable Scry/source provenance' "$scratch/raw.err"; then
  echo 'FAIL: raw executable codegen refusal was not zero-byte and actionable' >&2
  exit 1
fi

echo 'PASS: Rust preserves Smith machine causality, invoked-child refusal, preconditions, postconditions, rungs and exact source/IR/compiler lineage; raw executable IR refuses'
