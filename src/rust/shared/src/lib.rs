//! Shared library across the smith / forge / ley CLI tools.
//!
//! Step 1 scope: thin sexp parsing facade over the `lexpr` crate. The
//! richer IR reader, error formatting (with span tracking), workspace
//! manifest reader, and shared error types arrive as later steps need
//! them.

use std::fs;
use std::io;
use std::path::Path;

pub mod case;
pub mod actor_profile;
pub mod byte_chunk_materialize_v4;
pub mod discovery;
pub mod ir;
pub mod native_evaluator_bootstrap;

pub use lexpr::Value;

/// Parse a single sexp expression from a string.
pub fn parse(input: &str) -> Result<Value, lexpr::parse::Error> {
    lexpr::from_str(input)
}

/// Parse a single sexp expression from a file path.
pub fn parse_file(path: impl AsRef<Path>) -> io::Result<Value> {
    let contents = fs::read_to_string(path)?;
    parse(&contents).map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))
}

/// Parse a sequence of top-level sexp expressions from a string.
pub fn parse_all(input: &str) -> Result<Vec<Value>, lexpr::parse::Error> {
    let mut parser = lexpr::Parser::from_str(input);
    parser.value_iter().collect()
}

/// Parse a sequence of top-level sexp expressions from a file path.
pub fn parse_file_all(path: impl AsRef<Path>) -> io::Result<Vec<Value>> {
    let contents = fs::read_to_string(path)?;
    parse_all(&contents).map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))
}

/// Pretty-print a sexp Value as a string. Round-trips through lexpr's
/// default Display impl; doesn't preserve original whitespace.
pub fn pretty(value: &Value) -> String {
    format!("{}", value)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_simple_form() {
        let v = parse("(hello world)").unwrap();
        let rendered = pretty(&v);
        assert!(rendered.contains("hello"));
        assert!(rendered.contains("world"));
    }

    #[test]
    fn parses_nested_form() {
        let v = parse("(actor (states closed open) (initial closed))").unwrap();
        let rendered = pretty(&v);
        assert!(rendered.contains("actor"));
        assert!(rendered.contains("states"));
    }
}
