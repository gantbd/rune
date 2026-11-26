use std::io::Write;

include!(concat!(env!("CARGO_MANIFEST_DIR"), "/generated.rs"));

fn main() {
    let path = std::env::args().nth(1).expect("RAET path");
    let bytes = std::fs::read(path).expect("read RAET");
    let transcript = shared::actor_profile::decode_transcript(&bytes).expect("decode RAET");
    let result = actor_profile_v1::run(NativeAotFixtureState::INITIAL, transcript)
        .expect("qualified Actor Profile execution");
    std::io::stdout().write_all(&result).expect("write RAER");
}
