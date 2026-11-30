//! pies-term — the embedded terminal's PTY backend (ADR-0170).
//!
//! An Elixir *port* program: it spawns a command in a real PTY and bridges bytes
//! between that PTY and the BEAM over stdio, length-prefixed with a 4-byte
//! big-endian header (matching `Port.open(_, [:binary, {:packet, 4}])`).
//!
//! Frames FROM the BEAM (stdin) carry a 1-byte tag:
//!   0x00 <bytes…>              data — write to the PTY (keystrokes)
//!   0x01 <rows:u16><cols:u16>  resize the PTY (big-endian)
//! Frames TO the BEAM (stdout) are raw PTY output bytes (tagless).
//!
//! This is a raw eval surface (ADR-0169): it must only ever be launched by a
//! local, gated cockpit (localhost-bound, ADR-0170 §4).

use portable_pty::{native_pty_system, CommandBuilder, PtySize};
use std::io::{Read, Write};
use std::sync::{Arc, Mutex};
use std::thread;

fn read_frame<R: Read>(r: &mut R) -> Option<Vec<u8>> {
    let mut len = [0u8; 4];
    r.read_exact(&mut len).ok()?;
    let n = u32::from_be_bytes(len) as usize;
    let mut buf = vec![0u8; n];
    r.read_exact(&mut buf).ok()?;
    Some(buf)
}

fn write_frame<W: Write>(w: &mut W, bytes: &[u8]) -> std::io::Result<()> {
    w.write_all(&(bytes.len() as u32).to_be_bytes())?;
    w.write_all(bytes)?;
    w.flush()
}

fn main() {
    // argv: [cols rows program args…] — sensible defaults when absent.
    let args: Vec<String> = std::env::args().skip(1).collect();
    let cols: u16 = args.first().and_then(|s| s.parse().ok()).unwrap_or(80);
    let rows: u16 = args.get(1).and_then(|s| s.parse().ok()).unwrap_or(24);
    let program = args
        .get(2)
        .cloned()
        .unwrap_or_else(|| std::env::var("SHELL").unwrap_or_else(|_| "/bin/sh".into()));
    let prog_args: Vec<String> = if args.len() > 3 { args[3..].to_vec() } else { vec![] };

    let pty = native_pty_system();
    let pair = pty
        .openpty(PtySize { rows, cols, pixel_width: 0, pixel_height: 0 })
        .expect("openpty");

    let mut cmd = CommandBuilder::new(&program);
    for a in &prog_args {
        cmd.arg(a);
    }
    if let Ok(cwd) = std::env::current_dir() {
        cmd.cwd(cwd);
    }
    let mut child = pair.slave.spawn_command(cmd).expect("spawn");
    drop(pair.slave); // let the master see EOF when the child exits

    // PTY → BEAM (stdout), framed. Runs on its own thread.
    let mut reader = pair.master.try_clone_reader().expect("reader");
    let stdout = Arc::new(Mutex::new(std::io::stdout()));
    {
        let stdout = Arc::clone(&stdout);
        thread::spawn(move || {
            let mut buf = [0u8; 4096];
            loop {
                match reader.read(&mut buf) {
                    Ok(0) | Err(_) => break,
                    Ok(n) => {
                        let mut out = stdout.lock().unwrap();
                        if write_frame(&mut *out, &buf[..n]).is_err() {
                            break;
                        }
                    }
                }
            }
            std::process::exit(0); // PTY closed → child gone → done
        });
    }

    // BEAM (stdin) → PTY, framed + tagged. Blocks until stdin EOF.
    let mut writer = pair.master.take_writer().expect("writer");
    let mut stdin = std::io::stdin();
    while let Some(frame) = read_frame(&mut stdin) {
        match frame.split_first() {
            Some((&0x00, data)) => {
                let _ = writer.write_all(data);
                let _ = writer.flush();
            }
            Some((&0x01, rest)) if rest.len() == 4 => {
                let rows = u16::from_be_bytes([rest[0], rest[1]]);
                let cols = u16::from_be_bytes([rest[2], rest[3]]);
                let _ = pair.master.resize(PtySize {
                    rows,
                    cols,
                    pixel_width: 0,
                    pixel_height: 0,
                });
            }
            _ => {}
        }
    }

    let _ = child.kill();
    let _ = child.wait();
}
