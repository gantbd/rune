use sha2::{Digest, Sha256};
use shared::actor_profile;
use std::fs::File;
use std::io::Read;
use std::io::Write;
use std::path::PathBuf;

include!(env!("ACTOR_GENERATED_RS"));

fn main() {
    let mut arguments = std::env::args_os();
    let _program = arguments.next();
    let transcript_path = match (arguments.next(), arguments.next()) {
        (Some(path), None) => PathBuf::from(path),
        _ => {
            eprintln!("usage: rune-actor-profile-v1-qualified-runner TRANSCRIPT.raet");
            std::process::exit(64);
        }
    };
    let metadata = match std::fs::metadata(&transcript_path) {
        Ok(metadata) if metadata.is_file() => metadata,
        Ok(_) => {
            eprintln!("qualified runner: transcript must be a regular file");
            std::process::exit(1);
        }
        Err(error) => {
            eprintln!("qualified runner: cannot stat transcript: {error}");
            std::process::exit(1);
        }
    };
    let over_bound = metadata.len()
        > u64::try_from(actor_profile::MAX_PROFILE_BYTES).expect("profile bound fits u64");
    let result = if over_bound {
        let mut file = match File::open(&transcript_path) {
            Ok(file) => file,
            Err(error) => {
                eprintln!("qualified runner: cannot open transcript: {error}");
                std::process::exit(1);
            }
        };
        let label = b"actor-transcript-v1";
        let mut hasher = Sha256::new();
        hasher.update((label.len() as u64).to_be_bytes());
        hasher.update(label);
        hasher.update(metadata.len().to_be_bytes());
        let mut copied = 0u64;
        let mut chunk = [0u8; 64 * 1024];
        loop {
            let count = match file.read(&mut chunk) {
                Ok(0) => break,
                Ok(count) => count,
                Err(error) => {
                    eprintln!("qualified runner: cannot hash transcript: {error}");
                    std::process::exit(1);
                }
            };
            hasher.update(&chunk[..count]);
            copied = match copied.checked_add(u64::try_from(count).expect("chunk fits u64")) {
                Some(copied) => copied,
                None => {
                    eprintln!("qualified runner: transcript length overflow");
                    std::process::exit(1);
                }
            };
        }
        if copied != metadata.len() {
            eprintln!("qualified runner: transcript changed while hashing");
            std::process::exit(1);
        }
        actor_profile_v1::encode_transcript_fault(
            NativeAotFixtureState::INITIAL,
            hasher.finalize().into(),
            actor_profile::TranscriptFault::unavailable(
                actor_profile::TranscriptFaultTag::BoundExceeded,
            ),
        )
    } else {
        let mut bytes = Vec::new();
        let limit =
            u64::try_from(actor_profile::MAX_PROFILE_BYTES).expect("profile bound fits u64") + 1;
        let read =
            File::open(&transcript_path).and_then(|file| file.take(limit).read_to_end(&mut bytes));
        if let Err(error) = read {
            eprintln!("qualified runner: cannot read transcript: {error}");
            std::process::exit(1);
        }
        if bytes.len() > actor_profile::MAX_PROFILE_BYTES {
            eprintln!("qualified runner: transcript changed across bound check");
            std::process::exit(1);
        }
        actor_profile_v1::run_bytes(NativeAotFixtureState::INITIAL, &bytes)
    };
    let result = match result {
        Ok(result) => result,
        Err(error) => {
            eprintln!("qualified runner: request binding refused: {error:?}");
            std::process::exit(3);
        }
    };
    let mut stdout = std::io::stdout().lock();
    if stdout
        .write_all(&result)
        .and_then(|()| stdout.flush())
        .is_err()
    {
        std::process::exit(4);
    }
}
