//! Content-free Smith command observations.
//!
//! The sink is deliberately optional and best-effort: telemetry must never
//! decide whether compilation succeeds. A host selects a JSONL destination
//! with `SMITH_OBSERVATIONS`; Smith never places that path in an observation.

use serde_json::json;
use std::{
    fs::OpenOptions,
    io::Write,
    path::PathBuf,
    sync::{Mutex, OnceLock},
    time::{Instant, SystemTime, UNIX_EPOCH},
};

const SCHEMA_VERSION: u32 = 1;

#[derive(Debug)]
struct CommandObservation {
    operation_id: String,
    command: &'static str,
    target: &'static str,
    stage: &'static str,
    category: &'static str,
    started: Instant,
    candidate_bytes: u64,
    candidate_count: u64,
    output_count: u64,
    resource_errors: u64,
    saturation_events: u64,
    lineage: Option<(String, String, String)>,
    sink: Option<PathBuf>,
    finished: bool,
}

static CURRENT: OnceLock<Mutex<CommandObservation>> = OnceLock::new();

pub fn begin(command: &'static str, target: &'static str) {
    let elapsed = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default();
    let supplied = std::env::var("SMITH_OPERATION_ID")
        .ok()
        .filter(|value| valid_operation_id(value));
    let operation_id = supplied
        .unwrap_or_else(|| format!("smith-{}-{:x}", std::process::id(), elapsed.as_nanos()));
    let sink = std::env::var_os("SMITH_OBSERVATIONS").map(PathBuf::from);
    let _ = CURRENT.set(Mutex::new(CommandObservation {
        operation_id,
        command,
        target,
        stage: "dispatched",
        category: "none",
        started: Instant::now(),
        candidate_bytes: 0,
        candidate_count: 0,
        output_count: 0,
        resource_errors: 0,
        saturation_events: 0,
        lineage: None,
        sink,
        finished: false,
    }));
}

pub fn stage(stage: &'static str) {
    update(|observation| observation.stage = stage);
}

pub fn category(category: &'static str) {
    update(|observation| observation.category = category);
}

pub fn candidate(bytes: usize) {
    update(|observation| {
        observation.candidate_count = observation.candidate_count.saturating_add(1);
        observation.candidate_bytes = observation
            .candidate_bytes
            .saturating_add(u64::try_from(bytes).unwrap_or(u64::MAX));
    });
}

pub fn output_committed() {
    update(|observation| observation.output_count = observation.output_count.saturating_add(1));
}

pub fn resource_error() {
    update(|observation| {
        observation.resource_errors = observation.resource_errors.saturating_add(1)
    });
}

#[allow(dead_code)]
pub fn saturated() {
    update(|observation| {
        observation.saturation_events = observation.saturation_events.saturating_add(1)
    });
}

pub fn lineage(source: &str, typed_ir: &str, smith: &str) {
    update(|observation| {
        observation.lineage = Some((source.to_owned(), typed_ir.to_owned(), smith.to_owned()))
    });
}

pub fn finish(exit_code: i32) {
    let Some(current) = CURRENT.get() else {
        return;
    };
    let Ok(mut observation) = current.lock() else {
        return;
    };
    if observation.finished {
        return;
    }
    observation.finished = true;
    let Some(sink) = observation.sink.as_ref() else {
        return;
    };
    let duration_micros =
        u64::try_from(observation.started.elapsed().as_micros()).unwrap_or(u64::MAX);
    let outcome = if exit_code == 0 { "success" } else { "refused" };
    let record = json!({
        "schema_version": SCHEMA_VERSION,
        "tool": "smith",
        "operation_id": observation.operation_id,
        "command": observation.command,
        "target": observation.target,
        "stage": observation.stage,
        "category": if exit_code == 0 { "none" } else { observation.category },
        "outcome": outcome,
        "exit_code": exit_code,
        "duration_micros": duration_micros,
        "lineage": observation.lineage.as_ref().map(|(source, typed_ir, smith)| json!({
            "source_sha256": source,
            "typed_ir_sha256": typed_ir,
            "smith_sha256": smith
        })),
        "red": {
            "requests": 1,
            "errors": u8::from(exit_code != 0),
            "duration_micros": duration_micros
        },
        "use": {
            "candidate_buffer_bytes": observation.candidate_bytes,
            "candidate_count": observation.candidate_count,
            "output_count": observation.output_count,
            "resource_errors": observation.resource_errors,
            "saturation_events": observation.saturation_events
        },
        "golden_signals": {
            "traffic": 1,
            "errors": u8::from(exit_code != 0),
            "latency_micros": duration_micros,
            "saturation_events": observation.saturation_events
        }
    });
    let Ok(mut file) = OpenOptions::new().create(true).append(true).open(sink) else {
        return;
    };
    if serde_json::to_writer(&mut file, &record).is_ok() {
        let _ = file.write_all(b"\n");
    }
}

fn update(f: impl FnOnce(&mut CommandObservation)) {
    let Some(current) = CURRENT.get() else {
        return;
    };
    if let Ok(mut observation) = current.lock() {
        if !observation.finished {
            f(&mut observation);
        }
    }
}

fn valid_operation_id(value: &str) -> bool {
    !value.is_empty()
        && value.len() <= 128
        && value
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'.' | b'_' | b':' | b'-'))
}

#[cfg(test)]
mod tests {
    use super::valid_operation_id;

    #[test]
    fn operation_identity_is_bounded_and_content_free() {
        assert!(valid_operation_id("smith-test:1"));
        assert!(!valid_operation_id("source/path.rune"));
        assert!(!valid_operation_id("contains a space"));
        assert!(!valid_operation_id(&"x".repeat(129)));
    }
}
