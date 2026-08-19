# MCP Wrapper — Requirements (retired)

**This document is retired.** Its subject — the rune MCP server —
was prototyped directly in this repo (`src/elixir/`) but has since
moved to its own standalone project: **`dendrite/`**. See
`dendrite/req/REQUIREMENTS.md` for the current, actively-maintained
requirements, and `dendrite/req/REQUIREMENTS.md`'s own "Migration
record" section for exactly what moved, what was renamed, and what was
discarded.

Kept here as a one-paragraph pointer rather than deleted outright or
left in place unedited — a stale multi-hundred-line requirements doc
describing a component that no longer lives in this repo is exactly the
kind of drift `rune/README.md`'s own "Rune vs. its consumers" section
exists to prevent, and a bare pointer is cheaper to keep honest than a
full copy that can silently diverge from the real one.

The full prior content of this document, including its own adversarial
review history and the design reasoning behind every settled decision
(query vocabulary, concurrency model, tool surface, transport, trust
boundary, crash handling), is preserved in this repository's git history
at this file's path, not reproduced again here.
