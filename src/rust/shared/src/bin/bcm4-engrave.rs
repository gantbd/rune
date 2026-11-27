use shared::byte_chunk_materialize_v4::engrave;
use std::io::Write;
use std::path::PathBuf;

fn main() {
    if let Err(error) = run() {
        eprintln!("bcm4-engrave: {error}");
        std::process::exit(1);
    }
}

fn run() -> Result<(), String> {
    let mut arguments = std::env::args_os();
    let _program = arguments.next();
    let request_path = arguments
        .next()
        .map(PathBuf::from)
        .ok_or_else(|| "usage: bcm4-engrave REQUEST [BINDING]".to_owned())?;
    let binding_path = arguments.next().map(PathBuf::from);
    if arguments.next().is_some() {
        return Err("usage: bcm4-engrave REQUEST [BINDING]".to_owned());
    }

    let request = std::fs::read(&request_path)
        .map_err(|error| format!("cannot read request {}: {error}", request_path.display()))?;
    let binding = binding_path
        .as_ref()
        .map(|path| {
            std::fs::read(path)
                .map_err(|error| format!("cannot read binding {}: {error}", path.display()))
        })
        .transpose()?;
    let result = engrave(&request, binding.as_deref());
    std::io::stdout()
        .lock()
        .write_all(&result.receipt)
        .map_err(|error| format!("cannot write RC4 receipt: {error}"))
}
