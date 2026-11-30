const REFUSAL_TAG: u64 = 1 << 63;
const INVALID_STATE: u64 = REFUSAL_TAG | 1;
const PRECONDITION_DENIED: u64 = REFUSAL_TAG | 2;
const NO_TRANSITION: u64 = REFUSAL_TAG | 3;
const POSTCONDITION_DENIED: u64 = REFUSAL_TAG | 4;

fn refusal(kind: u64, bit: u8) -> u64 {
    kind | (u64::from(bit) << 16)
}

fn step(state: u32, evidence: u64) -> u64 {
    let (precondition, postcondition, outcome) = match state {
        0 => (0, 1, 1 | (1 << 16)),
        1 => (2, 3, 2),
        2 => return NO_TRANSITION,
        _ => return INVALID_STATE,
    };
    if evidence & (1 << precondition) == 0 {
        return refusal(PRECONDITION_DENIED, precondition);
    }
    if evidence & (1 << postcondition) == 0 {
        return refusal(POSTCONDITION_DENIED, postcondition);
    }
    outcome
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
