//! fmt — the canonical rune pretty-printer (ADR-0192 follow-on). Lisp/Scheme
//! idiom, width-based: a form that fits inline stays inline; one that doesn't
//! breaks — head on the first line, each remaining clause on its own line,
//! indented two. So a `(rosetta …)` always breaks one-clause-per-line, while a
//! short `(intent "…")` or `(from gated)` stays inline.
//!
//! This is the single canonical layout, shared by `smith fmt` and the LSP
//! formatting handler (smith_lsp `formatting`/`on-type-formatting`) — close to
//! the compiler, so the editor and the toolchain agree.
//!
//! Comments: forbidden in a rune (ADR-0201). A comment is **mu for smith** — its
//! prohibition is the *compiler's* error to raise (scry), not smith's to silently
//! erase. So fmt does **not** drop comments; `format_source` refuses comment-bearing
//! input with a located error and defers to scry. On a comment-free rune the
//! transform is semantic-preserving: `scry(fmt(x))` re-scrys to the same IR as
//! `scry(x)` (the BLUF section reorder is stable; scry resolves by name, not position).

use shared::Value;

const WIDTH: usize = 96;

/// BLUF / inverted-pyramid order for a machine's children (ADR-0192/0184):
/// rosetta (the headline) → permits/refs (the bounds) → initial (the entry) →
/// states (the space) → edges (the dynamics — the bottom line of what it does) →
/// gates (why an edge fires) → signals (what it emits) → anything else. A stable
/// sort by this key reorders only the *sections*; the within-section order
/// (states, edges) is preserved, so codegen is unaffected and scry — which
/// resolves by name, not position — re-scrys identically.
fn bluf_rank(child: &Value) -> u8 {
    let head = child
        .list_iter()
        .and_then(|mut it| it.next())
        .and_then(|h| h.as_symbol().or_else(|| h.as_name()));
    match head {
        Some("rosetta") => 0,
        Some("permits") => 1,
        Some("ref") => 2,
        Some("initial") => 3,
        Some("state") | Some("machine") => 4,
        Some("edge") => 5,
        Some("relation") => 6,
        Some("gate") => 7,
        Some("signal") => 8,
        _ => 9,
    }
}

/// Whether a string must be quoted to survive as an atom, matching scry's
/// (sexplib's) rule: quote iff empty, or it contains whitespace, a control or
/// non-ASCII char, or one of the structural/comment chars `()";`. A symbol-safe
/// token (`go`, `crash-only`, `reversibility-until-applied`) renders bare.
fn needs_quotes(s: &str) -> bool {
    s.is_empty()
        || s.chars().any(|c| {
            c.is_whitespace()
                || c.is_control()
                || !c.is_ascii()
                || matches!(c, '(' | ')' | '"' | ';')
        })
}

/// Render a single atom canonically. lexpr keeps the `"safety"` (String) vs
/// `safety` (Symbol) distinction, but scry collapses both to a bare atom when
/// it is symbol-safe — so to close the homoiconic loop (`put∘get = id` textually,
/// ADR-0150/0183) fmt must too: a symbol-safe string renders bare, anything
/// else falls to lexpr Display (which quotes + escapes correctly).
fn render_atom(v: &Value) -> String {
    match v.as_str() {
        Some(s) if !needs_quotes(s) => s.to_string(),
        _ => format!("{v}"),
    }
}

/// Canonical single-line rendering of a value (atoms via `render_atom`, lists
/// recursively), so the WIDTH/idempotence checks see scry-canonical text rather
/// than lexpr's quote-preserving Display.
fn render(v: &Value) -> String {
    match v.list_iter() {
        Some(iter) => {
            let inner: Vec<String> = iter.map(render).collect();
            format!("({})", inner.join(" "))
        }
        None => render_atom(v),
    }
}

/// Pretty-print one sexp value at the given indent. Atoms render canonically
/// (scry's rule: symbol-safe strings bare, the rest quoted); a list renders
/// inline if it fits in WIDTH, else breaks head-then-clauses.
fn pretty(v: &Value, indent: usize) -> String {
    let inline = render(v);
    if indent + inline.chars().count() <= WIDTH && !inline.contains('\n') {
        return inline;
    }
    // too wide — break, if it is a proper list with elements.
    match v.list_iter() {
        Some(iter) => {
            let items: Vec<&Value> = iter.collect();
            if items.is_empty() {
                return inline;
            }
            // Lisp idiom: keep the leading atoms (head + the name, e.g.
            // `(machine terminal`, `(state gated`) on the head line; break only
            // before the first list element, then one element per line.
            let mut head_line = String::from("(");
            let mut i = 0;
            while i < items.len() && items[i].list_iter().is_none() {
                if i > 0 {
                    head_line.push(' ');
                }
                head_line.push_str(&render_atom(items[i]));
                i += 1;
            }
            if i == items.len() {
                // all atoms — nothing to break onto its own line
                head_line.push(')');
                return head_line;
            }
            // a machine's children are reordered to the BLUF/inverted-pyramid
            // shape (stable, section-only — codegen-safe, ADR-0192/0184).
            let mut children: Vec<&Value> = items[i..].to_vec();
            let is_machine = items[0].as_symbol().or_else(|| items[0].as_name()) == Some("machine");
            if is_machine {
                children.sort_by_key(|c| bluf_rank(c));
            }
            let pad = " ".repeat(indent + 2);
            let mut out = head_line;
            let mut first = true;
            for it in &children {
                let rendered = pretty(it, indent + 2);
                // a blank line before each *larger* (multi-line) form, for air —
                // never before the first child.
                if !first && rendered.contains('\n') {
                    out.push('\n');
                }
                out.push('\n');
                out.push_str(&pad);
                out.push_str(&rendered);
                first = false;
            }
            out.push(')');
            out
        }
        None => inline, // atom or improper list — never breaks
    }
}

/// The first `;` outside a string literal, 1-based line:col — a comment.
/// Mirrors scry's check (ADR-0201). smith does not *interpret* this (that is the
/// compiler's rail); it only needs to know a comment is present so it can refuse.
fn find_comment(src: &str) -> Option<(usize, usize)> {
    let (mut line, mut col) = (1usize, 0usize);
    let (mut in_string, mut escaped) = (false, false);
    for c in src.chars() {
        if c == '\n' {
            line += 1;
            col = 0;
        } else {
            col += 1;
        }
        if in_string {
            if escaped {
                escaped = false;
            } else if c == '\\' {
                escaped = true;
            } else if c == '"' {
                in_string = false;
            }
        } else if c == '"' {
            in_string = true;
        } else if c == ';' {
            return Some((line, col));
        }
    }
    None
}

/// Format a .rune source canonically. A comment is **mu for smith** (ADR-0201):
/// comments are forbidden, but that is the *compiler's* error to raise (scry),
/// not smith's to silently erase. So fmt does not drop comments — it **refuses**
/// comment-bearing input and defers to the compiler. On a valid (comment-free)
/// rune it pretty-prints the form.
pub fn format_source(src: &str) -> Result<String, String> {
    if let Some((line, col)) = find_comment(src) {
        return Err(format!(
            "{line}:{col}: comments are forbidden in a rune (ADR-0201) — that is a compiler error (run scry); the rosetta is the sole carrier of context"
        ));
    }
    let value = shared::parse(src).map_err(|e| format!("parse failed: {e}"))?;
    let mut out = pretty(&value, 0);
    out.push('\n');
    Ok(out)
}
