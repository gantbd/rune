//! Exact build-environment evidence for the native admission candidate.

use clap::{Args, Parser, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::json;
use sha2::{Digest, Sha256};
use std::{
    fs::{self, OpenOptions},
    io::Write,
    path::{Path, PathBuf},
    process::Command,
};

const FORMAT: &str = "rune.native-build-environment.v1";
const PROFILE: &str = "rune.native-reproducible-release.v1";

#[derive(Parser)]
#[command(name = "smith-native-build-environment-spike")]
struct Cli {
    #[command(subcommand)]
    command: EnvironmentCommand,
}

#[derive(Subcommand)]
enum EnvironmentCommand {
    Capture {
        #[command(flatten)]
        inputs: Inputs,
        #[arg(long)]
        output: PathBuf,
    },
    Verify {
        #[command(flatten)]
        inputs: Inputs,
        #[arg(long)]
        evidence: PathBuf,
    },
}

#[derive(Args)]
struct Inputs {
    #[arg(long)]
    git: PathBuf,
    #[arg(long)]
    repository: PathBuf,
    #[arg(long)]
    rustc: PathBuf,
    #[arg(long)]
    cargo: PathBuf,
    #[arg(long)]
    cc: PathBuf,
    #[arg(long)]
    scry: PathBuf,
    #[arg(long)]
    cargo_lock: PathBuf,
    #[arg(long)]
    source_commit: String,
}

#[derive(Clone, Deserialize, PartialEq, Serialize)]
struct EnvironmentPayload {
    format: String,
    version: u32,
    profile: String,
    source_commit: String,
    source_tree: String,
    target: String,
    git: VersionedTool,
    rustc: VersionedTool,
    cargo: VersionedTool,
    c_compiler: VersionedTool,
    scry_sha256: String,
    cargo_lock_sha256: String,
    locked: bool,
    offline: bool,
    stripped_release: bool,
    debug_info_disabled: bool,
    source_path_remapped: bool,
    target_path_remapped: bool,
    hermetic: bool,
    retained_dependencies: Vec<String>,
}

#[derive(Clone, Deserialize, PartialEq, Serialize)]
struct VersionedTool {
    sha256: String,
    version_output: String,
}

#[derive(Deserialize, Serialize)]
struct EnvironmentEvidence {
    payload: EnvironmentPayload,
    evidence_sha256: String,
}

fn main() {
    let result = match Cli::parse().command {
        EnvironmentCommand::Capture { inputs, output } => capture(&inputs, &output),
        EnvironmentCommand::Verify { inputs, evidence } => verify(&inputs, &evidence),
    };
    if let Err(error) = result {
        eprintln!("smith-native-build-environment-spike: refused: {error}");
        std::process::exit(2);
    }
}

fn capture(inputs: &Inputs, output: &Path) -> Result<(), String> {
    if output.exists() {
        return Err(format!(
            "evidence output already exists: {}",
            output.display()
        ));
    }
    let payload = observe(inputs)?;
    let evidence = envelope(payload)?;
    write_durable_new(output, &evidence)?;
    print_result("captured", &evidence);
    Ok(())
}

fn verify(inputs: &Inputs, evidence_path: &Path) -> Result<(), String> {
    let bytes = fs::read(evidence_path)
        .map_err(|error| format!("read evidence {}: {error}", evidence_path.display()))?;
    let evidence: EnvironmentEvidence = serde_json::from_slice(&bytes)
        .map_err(|error| format!("decode build-environment evidence: {error}"))?;
    verify_digest(&evidence)?;
    let observed = observe(inputs)?;
    if evidence.payload != observed {
        return Err("build environment differs from the recorded evidence".into());
    }
    print_result("verified", &evidence);
    Ok(())
}

fn observe(inputs: &Inputs) -> Result<EnvironmentPayload, String> {
    if !valid_commit(&inputs.source_commit) {
        return Err("source commit must be 40 or 64 lowercase hexadecimal characters".into());
    }
    let actual_commit = git_output(inputs, &["rev-parse", "HEAD"], "source commit")?;
    if actual_commit != inputs.source_commit {
        return Err(format!(
            "source commit does not match repository HEAD: expected {}, observed {actual_commit}",
            inputs.source_commit
        ));
    }
    let source_tree = git_output(inputs, &["rev-parse", "HEAD^{tree}"], "source tree")?;
    let worktree = git_output(
        inputs,
        &["status", "--porcelain=v1", "--untracked-files=all"],
        "worktree status",
    )?;
    if !worktree.is_empty() {
        return Err("repository has tracked or untracked changes outside the source commit".into());
    }
    let rustc_version = command_output(&inputs.rustc, &["-vV"], "rustc version")?;
    let target = rustc_version
        .lines()
        .find_map(|line| line.strip_prefix("host: "))
        .ok_or("rustc version output omitted host target")?
        .to_owned();
    Ok(EnvironmentPayload {
        format: FORMAT.into(),
        version: 1,
        profile: PROFILE.into(),
        source_commit: inputs.source_commit.clone(),
        source_tree,
        target,
        git: VersionedTool {
            sha256: sha256_file(&inputs.git)?,
            version_output: command_output(&inputs.git, &["--version"], "Git version")?,
        },
        rustc: VersionedTool {
            sha256: sha256_file(&inputs.rustc)?,
            version_output: rustc_version,
        },
        cargo: VersionedTool {
            sha256: sha256_file(&inputs.cargo)?,
            version_output: command_output(&inputs.cargo, &["-V"], "cargo version")?,
        },
        c_compiler: VersionedTool {
            sha256: sha256_file(&inputs.cc)?,
            version_output: command_output(&inputs.cc, &["--version"], "C compiler version")?,
        },
        scry_sha256: sha256_file(&inputs.scry)?,
        cargo_lock_sha256: sha256_file(&inputs.cargo_lock)?,
        locked: true,
        offline: true,
        stripped_release: true,
        debug_info_disabled: true,
        source_path_remapped: true,
        target_path_remapped: true,
        hermetic: false,
        retained_dependencies: vec![
            "installed Git executable and repository object database".into(),
            "installed Rust toolchain".into(),
            "local Cargo registry source cache".into(),
            "Apple C compiler, linker, SDK, ABI, and Mach-O loader".into(),
            "macOS kernel and arm64 CPU".into(),
        ],
    })
}

fn git_output(inputs: &Inputs, args: &[&str], label: &str) -> Result<String, String> {
    let repository = inputs
        .repository
        .to_str()
        .ok_or("repository path is not UTF-8")?;
    let mut command_args = vec!["-C", repository];
    command_args.extend_from_slice(args);
    command_output(&inputs.git, &command_args, label)
}

fn command_output(program: &Path, args: &[&str], label: &str) -> Result<String, String> {
    let output = Command::new(program)
        .args(args)
        .output()
        .map_err(|error| format!("run {label} {}: {error}", program.display()))?;
    if !output.status.success() {
        return Err(format!(
            "{label} command failed: {}",
            String::from_utf8_lossy(&output.stderr).trim()
        ));
    }
    String::from_utf8(output.stdout)
        .map(|value| value.trim().to_owned())
        .map_err(|_| format!("{label} output is not UTF-8"))
}

fn envelope(payload: EnvironmentPayload) -> Result<EnvironmentEvidence, String> {
    let evidence_sha256 = payload_digest(&payload)?;
    Ok(EnvironmentEvidence {
        payload,
        evidence_sha256,
    })
}

fn verify_digest(evidence: &EnvironmentEvidence) -> Result<(), String> {
    if evidence.payload.format != FORMAT
        || evidence.payload.version != 1
        || evidence.payload.profile != PROFILE
        || evidence.payload.hermetic
        || !evidence.payload.locked
        || !evidence.payload.offline
        || !evidence.payload.stripped_release
        || !evidence.payload.debug_info_disabled
        || !evidence.payload.source_path_remapped
        || !evidence.payload.target_path_remapped
        || evidence.payload.retained_dependencies.is_empty()
        || !valid_digest(&evidence.evidence_sha256)
    {
        return Err("build-environment evidence violates the closed profile".into());
    }
    if evidence.evidence_sha256 != payload_digest(&evidence.payload)? {
        return Err("build-environment evidence self-digest is invalid".into());
    }
    Ok(())
}

fn payload_digest(payload: &EnvironmentPayload) -> Result<String, String> {
    serde_json::to_vec(payload)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| format!("encode build-environment payload: {error}"))
}

fn print_result(status: &str, evidence: &EnvironmentEvidence) {
    println!(
        "{}",
        serde_json::to_string_pretty(&json!({
            "status": status,
            "format": FORMAT,
            "profile": PROFILE,
            "source_commit": evidence.payload.source_commit,
            "target": evidence.payload.target,
            "evidence_sha256": evidence.evidence_sha256,
            "hermetic": evidence.payload.hermetic,
            "retained_dependency_count": evidence.payload.retained_dependencies.len(),
            "boundary": "exact same-host build-environment evidence; retained dependencies mean this is reproducible but not hermetic"
        }))
        .unwrap()
    );
}

fn valid_commit(value: &str) -> bool {
    matches!(value.len(), 40 | 64)
        && value
            .as_bytes()
            .iter()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(byte))
}

fn valid_digest(value: &str) -> bool {
    value.len() == 71
        && value.starts_with("sha256:")
        && value.as_bytes()[7..]
            .iter()
            .all(|byte| byte.is_ascii_hexdigit() && !byte.is_ascii_uppercase())
}

fn sha256_file(path: &Path) -> Result<String, String> {
    fs::read(path)
        .map(|bytes| sha256(&bytes))
        .map_err(|error| format!("read {}: {error}", path.display()))
}

fn sha256(bytes: &[u8]) -> String {
    format!("sha256:{:x}", Sha256::digest(bytes))
}

fn write_durable_new(path: &Path, value: &EnvironmentEvidence) -> Result<(), String> {
    let parent = path
        .parent()
        .ok_or("evidence output has no parent directory")?;
    let name = path
        .file_name()
        .and_then(|name| name.to_str())
        .ok_or("evidence output name is invalid")?;
    let temporary = parent.join(format!(".{name}.{}.tmp", std::process::id()));
    let result = (|| {
        let mut file = OpenOptions::new()
            .create_new(true)
            .write(true)
            .open(&temporary)
            .map_err(|error| format!("create temporary evidence: {error}"))?;
        let mut bytes = serde_json::to_vec_pretty(value).map_err(|error| error.to_string())?;
        bytes.push(b'\n');
        file.write_all(&bytes)
            .map_err(|error| format!("write temporary evidence: {error}"))?;
        file.sync_all()
            .map_err(|error| format!("sync temporary evidence: {error}"))?;
        fs::hard_link(&temporary, path)
            .map_err(|error| format!("publish evidence without overwrite: {error}"))?;
        fs::File::open(parent)
            .and_then(|directory| directory.sync_all())
            .map_err(|error| format!("sync evidence directory: {error}"))?;
        Ok(())
    })();
    let _ = fs::remove_file(&temporary);
    result
}
