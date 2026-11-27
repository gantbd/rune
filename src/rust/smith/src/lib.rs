//! Reusable, side-effect-free Smith capabilities.
//!
//! Projection lifecycle and command dispatch remain in the binary. Pure
//! canonical formatting is shared so authoring tools and editor adapters do
//! not clone Rune layout and atom-escaping rules.

pub mod fmt;
pub mod native_aot;
pub mod domain;
