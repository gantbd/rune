use std::{env, fmt::Write as _, fs, path::Path};

fn main() {
    let mut arguments = env::args().skip(1);
    let states = arguments
        .next()
        .and_then(|value| value.parse::<usize>().ok())
        .filter(|value| (2..=32).contains(value))
        .expect("STATES must be between 2 and 32");
    let rune_path = arguments.next().expect("missing Rune output path");
    let rust_path = arguments.next().expect("missing Rust output path");
    assert!(arguments.next().is_none(), "unexpected argument");
    write_new(Path::new(&rune_path), &rune_fixture(states));
    write_new(Path::new(&rust_path), &rust_fixture(states));
}

fn write_new(path: &Path, content: &str) {
    assert!(
        !path.exists(),
        "refusing existing output {}",
        path.display()
    );
    fs::write(path, content).unwrap_or_else(|error| panic!("write {}: {error}", path.display()));
}

fn rune_fixture(states: usize) -> String {
    let mut out = String::new();
    writeln!(out, "(machine native-bench-{states}").unwrap();
    rosetta(
        &mut out,
        2,
        "measure bounded native transition dispatch",
        "benchmark owner",
        "a generated scaling fixture",
        "during native kernel benchmarking",
        "the Rune to Scry to Smith path",
        "dispatch scaling must be measured rather than inferred",
        "advance one compelled edge per nonterminal state",
        &format!("{states} states and {} edges", states - 1),
        "each exact state advances to its successor",
    );
    writeln!(out, "  (epistemic-tier bool)").unwrap();
    writeln!(out, "  (initial s0)").unwrap();
    for state in 0..states {
        writeln!(out, "  (state s{state}").unwrap();
        rosetta(
            &mut out,
            4,
            &format!("retain benchmark state s{state}"),
            "benchmark owner",
            &format!("state s{state}"),
            "while measuring dispatch",
            "the pure transition kernel",
            "each state identity must remain distinct",
            &format!("remain s{state} until exact evidence advances"),
            "one generated state",
            &format!("state s{state} is current"),
        );
        writeln!(out, "  )").unwrap();
    }
    for state in 0..states - 1 {
        writeln!(out, "  (edge").unwrap();
        writeln!(out, "    (from s{state})").unwrap();
        writeln!(out, "    (to s{})", state + 1).unwrap();
        writeln!(out, "    (emit advance)").unwrap();
        rosetta(
            &mut out,
            4,
            &format!("advance benchmark state s{state}"),
            "benchmark owner",
            &format!("edge from s{state} to s{}", state + 1),
            "when exact benchmark evidence is present",
            "the generated scaling fixture",
            "dispatch and evidence cost must remain observable",
            &format!("evaluate edge {state} evidence then advance"),
            "one compelled edge",
            &format!("edge {state} advances"),
        );
        writeln!(
            out,
            "    (precondition \"edge {state} evidence is current\"))"
        )
        .unwrap();
    }
    writeln!(out, "  (signal advance").unwrap();
    rosetta(
        &mut out,
        4,
        "announce benchmark advancement",
        "benchmark observer",
        "the shared authored output signal",
        "after any lawful benchmark advancement",
        "the kernel outcome",
        "the caller must not select the signal",
        "emit from the selected compelled edge",
        "once per successful step",
        "advance",
    );
    writeln!(out, "  ))").unwrap();
    out
}

#[allow(clippy::too_many_arguments)]
fn rosetta(
    out: &mut String,
    indent: usize,
    intent: &str,
    who: &str,
    what: &str,
    when: &str,
    where_: &str,
    why: &str,
    how: &str,
    extent: &str,
    examples: &str,
) {
    let pad = " ".repeat(indent);
    writeln!(out, "{pad}(rosetta").unwrap();
    writeln!(out, "{pad}  (intent \"{intent}\")").unwrap();
    writeln!(
        out,
        "{pad}  (values semantic-preservation bounded-measurement)"
    )
    .unwrap();
    writeln!(out, "{pad}  (outcomes \"{examples}\")").unwrap();
    writeln!(out, "{pad}  (who \"{who}\")").unwrap();
    writeln!(out, "{pad}  (what \"{what}\")").unwrap();
    writeln!(out, "{pad}  (when \"{when}\")").unwrap();
    writeln!(out, "{pad}  (where \"{where_}\")").unwrap();
    writeln!(out, "{pad}  (why \"{why}\")").unwrap();
    writeln!(out, "{pad}  (how \"{how}\")").unwrap();
    writeln!(out, "{pad}  (extent \"{extent}\")").unwrap();
    writeln!(out, "{pad}  (examples \"{examples}\"))").unwrap();
}

fn rust_fixture(states: usize) -> String {
    let mut arms = String::new();
    for state in 0..states - 1 {
        writeln!(
            arms,
            "        {state} => edge({state}, {}, evidence),",
            state + 1
        )
        .unwrap();
    }
    format!(
        r#"use std::time::Instant;
const REFUSAL_TAG: u64 = 1 << 63;
const INVALID_STATE: u64 = REFUSAL_TAG | 1;
const PRECONDITION_DENIED: u64 = REFUSAL_TAG | 2;
const NO_TRANSITION: u64 = REFUSAL_TAG | 3;
const POSTCONDITION_DENIED: u64 = REFUSAL_TAG | 4;
const STATES: u32 = {states};

#[inline(always)]
fn edge(source: u32, destination: u32, evidence: u64) -> u64 {{
    let pre = (source * 2) as u8;
    let post = pre + 1;
    if evidence & (1_u64 << pre) == 0 {{
        return PRECONDITION_DENIED | (u64::from(pre) << 16);
    }}
    if evidence & (1_u64 << post) == 0 {{
        return POSTCONDITION_DENIED | (u64::from(post) << 16);
    }}
    u64::from(destination)
}}

#[inline(never)]
fn step(state: u32, evidence: u64) -> u64 {{
    match state {{
{arms}        value if value == STATES - 1 => NO_TRANSITION,
        _ => INVALID_STATE,
    }}
}}

fn next(seed: &mut u64) -> u64 {{
    *seed ^= *seed << 13;
    *seed ^= *seed >> 7;
    *seed ^= *seed << 17;
    *seed
}}

#[derive(Clone, Copy)]
enum Scenario {{ First, Last, PreRefusal, PostRefusal, Terminal, Invalid, Random }}

fn parse_scenario(value: &str) -> Scenario {{
    match value {{
        "first" => Scenario::First,
        "last" => Scenario::Last,
        "pre-refusal" => Scenario::PreRefusal,
        "post-refusal" => Scenario::PostRefusal,
        "terminal" => Scenario::Terminal,
        "invalid" => Scenario::Invalid,
        "random" => Scenario::Random,
        _ => panic!("unknown scenario {{value}}"),
    }}
}}

fn main() {{
    let mut args = std::env::args().skip(1);
    let scenario = parse_scenario(&args.next().expect("SCENARIO"));
    let iterations = args.next().and_then(|v| v.parse::<u64>().ok()).expect("ITERATIONS");
    let mut seed = 0x9e3779b97f4a7c15_u64;
    let mut checksum = 0_u64;
    let started = Instant::now();
    for iteration in 0..iterations {{
        let (state, evidence) = inputs(&scenario, iteration, &mut seed);
        checksum = checksum.rotate_left(7) ^ step(std::hint::black_box(state), std::hint::black_box(evidence));
    }}
    let nanos = started.elapsed().as_nanos();
    println!("{{{{\"checksum\":\"{{checksum:016x}}\",\"elapsed_nanos\":{{nanos}},\"iterations\":{{iterations}}}}}}")
}}

fn inputs(scenario: &Scenario, _iteration: u64, seed: &mut u64) -> (u32, u64) {{
    let last = STATES - 2;
    match scenario {{
        Scenario::First => (0, u64::MAX),
        Scenario::Last => (last, u64::MAX),
        Scenario::PreRefusal => (last, u64::MAX & !(1_u64 << (last * 2))),
        Scenario::PostRefusal => (last, u64::MAX & !(1_u64 << (last * 2 + 1))),
        Scenario::Terminal => (STATES - 1, u64::MAX),
        Scenario::Invalid => (STATES, u64::MAX),
        Scenario::Random => ((next(seed) % u64::from(STATES + 1)) as u32, next(seed)),
    }}
}}
"#
    )
}
