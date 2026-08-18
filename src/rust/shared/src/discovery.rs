//! Resolution helpers for the CLI tools — `$PATH` binary lookup and
//! the current-directory file fallback.
//!
//! ADR-0041 forbids two things, and they stay forbidden: **project
//! layout baked in tool source** (`arch/arch.ley`, fixed subdirs) and
//! **tree-walking** (scanning *up* the directory tree for a well-known
//! file, the cargo/git idiom). ADR-0121 carves out the case 0041
//! over-rejected: a **current-directory-only** fallback to a
//! conventional file (what `make` does with `Makefile`). That encodes
//! no ancestor rule and no layout — only "is the file right here?",
//! and the caller controls `$CWD`. `$PATH` lookup is a third, separate
//! concern: how every CLI resolves its companion binaries.

use std::path::{Path, PathBuf};

/// Resolve a binary by name on `$PATH`. Returns the first directory
/// in `$PATH` whose `name` entry is a regular file. No execute-bit
/// check on Unix; that responsibility is left to the OS at exec
/// time.
pub fn find_on_path(name: &str) -> Option<PathBuf> {
    let path_env = std::env::var_os("PATH")?;
    for dir in std::env::split_paths(&path_env) {
        let candidate = dir.join(name);
        if candidate.is_file() {
            return Some(candidate);
        }
    }
    None
}

/// The make-style fallback (ADR-0121): is the conventional file `name`
/// in the **current directory**? `$CWD` only — never up the tree (the
/// tree-walk 0041 forbids). Returns the path when `./name` is a regular
/// file. The caller uses this only when its explicit flag is absent.
pub fn find_in_cwd(name: &str) -> Option<PathBuf> {
    let candidate = Path::new(name);
    candidate.is_file().then(|| candidate.to_path_buf())
}

/// Find the single file in the **current directory** with extension
/// `ext` (no dot). `$CWD` only (ADR-0121); never recurses, never walks
/// up. For inputs whose basename isn't fixed (ley's ledger is *some*
/// `.ley`, not a baked name):
/// - `Ok(Some(p))` — exactly one match (use it),
/// - `Ok(None)`    — no match (caller errors: nothing here),
/// - `Err(hits)`   — more than one (caller errors: name the path; no guessing).
pub fn find_single_by_ext(ext: &str) -> Result<Option<PathBuf>, Vec<PathBuf>> {
    let read = match std::fs::read_dir(".") {
        Ok(rd) => rd,
        Err(_) => return Ok(None),
    };
    let mut hits: Vec<PathBuf> = read
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| p.is_file() && p.extension().and_then(|s| s.to_str()) == Some(ext))
        .collect();
    hits.sort();
    match hits.len() {
        0 => Ok(None),
        1 => Ok(Some(hits.remove(0))),
        _ => Err(hits),
    }
}
