include!(env!("RUNE_GENERATED_RUST"));

const INVALID_STATE: u64 = 0x8000_0000_0000_0001;
const PRECONDITION_DENIED: u64 = 0x8000_0000_0000_0002;
const NO_TRANSITION: u64 = 0x8000_0000_0000_0003;
const POSTCONDITION_DENIED: u64 = 0x8000_0000_0001_0004;

struct Evidence(u64);

impl NativeAotFixtureEvaluator for Evidence {
    fn evaluate(&mut self, obligation: &NativeAotFixtureObligation) -> bool {
        let bit = match obligation.kind {
            NativeAotFixtureObligationKind::Precondition => 0,
            NativeAotFixtureObligationKind::Postcondition => 1,
        };
        self.0 & (1 << bit) != 0
    }
}

struct Compelled;

impl NativeAotFixtureChooser for Compelled {
    fn choose(
        &mut self,
        _state: NativeAotFixtureState,
        _eligible: &[NativeAotFixtureCandidate],
    ) -> Option<usize> {
        None
    }
}

struct Ignore;

impl NativeAotFixtureObserver for Ignore {
    fn observe(&mut self, _observation: &NativeAotFixtureObservation) {}
}

fn main() {
    let mut arguments = std::env::args().skip(1);
    let state = arguments
        .next()
        .and_then(|value| value.parse::<u32>().ok())
        .unwrap_or(u32::MAX);
    let evidence = arguments
        .next()
        .and_then(|value| value.parse::<u64>().ok())
        .unwrap_or(u64::MAX);
    if arguments.next().is_some() {
        std::process::exit(64);
    }
    let state = match state {
        0 => NativeAotFixtureState::Ready,
        1 => NativeAotFixtureState::Done,
        _ => {
            println!("0x{INVALID_STATE:016x}");
            return;
        }
    };
    let outcome = match state.advance(&mut Evidence(evidence), &mut Compelled, &mut Ignore) {
        Ok(advanced) => match (advanced.state, advanced.signal) {
            (NativeAotFixtureState::Done, NativeAotFixtureSignal::Advanced) => 1,
            _ => INVALID_STATE,
        },
        Err(NativeAotFixtureRefusal::PreconditionDenied { .. }) => PRECONDITION_DENIED,
        Err(NativeAotFixtureRefusal::PostconditionDenied { .. }) => POSTCONDITION_DENIED,
        Err(NativeAotFixtureRefusal::NoEligibleTransition) => NO_TRANSITION,
        Err(_) => INVALID_STATE,
    };
    println!("0x{outcome:016x}");
}
