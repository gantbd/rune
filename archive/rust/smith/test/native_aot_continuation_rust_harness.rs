include!(env!("RUNE_GENERATED_RUST"));

const REFUSAL_TAG: u64 = 1 << 63;
const INVALID_STATE: u64 = REFUSAL_TAG | 1;
const PRECONDITION_DENIED: u64 = REFUSAL_TAG | 2;
const NO_TRANSITION: u64 = REFUSAL_TAG | 3;
const POSTCONDITION_DENIED: u64 = REFUSAL_TAG | 4;

struct Evidence {
    mask: u64,
    denied: Option<(NativeAotContinuationObligationKind, u8)>,
}

impl NativeAotContinuationEvaluator for Evidence {
    fn evaluate(&mut self, obligation: &NativeAotContinuationObligation) -> bool {
        let bit = match obligation.expression {
            "draft evidence is current" => 0,
            "review evidence is current" => 1,
            "review approval is current" => 2,
            "publication is complete" => 3,
            _ => return false,
        };
        let accepted = self.mask & (1 << bit) != 0;
        if !accepted {
            self.denied = Some((obligation.kind, bit));
        }
        accepted
    }
}

struct Compelled;

impl NativeAotContinuationChooser for Compelled {
    fn choose(
        &mut self,
        _state: NativeAotContinuationState,
        _eligible: &[NativeAotContinuationCandidate],
    ) -> Option<usize> {
        None
    }
}

struct Ignore;

impl NativeAotContinuationObserver for Ignore {
    fn observe(&mut self, _observation: &NativeAotContinuationObservation) {}
}

fn refusal(kind: u64, bit: u8) -> u64 {
    kind | (u64::from(bit) << 16)
}

fn step(state: u32, evidence_mask: u64) -> u64 {
    let state = match state {
        0 => NativeAotContinuationState::Ready,
        1 => NativeAotContinuationState::Review,
        2 => NativeAotContinuationState::Done,
        _ => return INVALID_STATE,
    };
    let mut evidence = Evidence {
        mask: evidence_mask,
        denied: None,
    };
    match state.advance(&mut evidence, &mut Compelled, &mut Ignore) {
        Ok(advanced) => match (advanced.state, advanced.signal) {
            (NativeAotContinuationState::Review, NativeAotContinuationSignal::Submitted) => {
                1 | (1 << 16)
            }
            (NativeAotContinuationState::Done, NativeAotContinuationSignal::Approved) => 2,
            _ => INVALID_STATE,
        },
        Err(NativeAotContinuationRefusal::PreconditionDenied { .. }) => evidence
            .denied
            .map(|(_, bit)| refusal(PRECONDITION_DENIED, bit))
            .unwrap_or(INVALID_STATE),
        Err(NativeAotContinuationRefusal::PostconditionDenied { .. }) => evidence
            .denied
            .map(|(_, bit)| refusal(POSTCONDITION_DENIED, bit))
            .unwrap_or(INVALID_STATE),
        Err(NativeAotContinuationRefusal::NoEligibleTransition) => NO_TRANSITION,
        Err(_) => INVALID_STATE,
    }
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
    let iterations = arguments
        .next()
        .map(|value| value.parse::<u64>().ok())
        .unwrap_or(Some(1))
        .unwrap_or(0);
    if iterations == 0 || arguments.next().is_some() {
        std::process::exit(64);
    }
    let mut outcome = 0;
    for _ in 0..iterations {
        outcome = std::hint::black_box(step(
            std::hint::black_box(state),
            std::hint::black_box(evidence),
        ));
    }
    println!("0x{outcome:016x}");
}
