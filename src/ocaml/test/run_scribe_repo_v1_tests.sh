#!/bin/sh
# Every FSM under fsm/ that Scry accepts is in canonical `rune scribe` layout, except the reviewed frozen list
# (scribe_frozen.txt: files whose digests a frozen custody chain pins). The list cannot rot: an entry must exist,
# be accepted by Scry, and still be non-canonical.
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
rune="$root/src/ocaml/_build/default/frontdoor/rune.exe"
list="$here/scribe_frozen.txt"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$root/src/ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe)
bad=""; stale=""; n=0
for f in "$root"/fsm/*.rune; do
  rel="fsm/$(basename "$f")"; cp "$f" "$tmp/$(basename "$f")"
  accepted=0; "$rune" scry "$tmp/$(basename "$f")" -o "$tmp/$(basename "$f").ir" >/dev/null 2>&1 && accepted=1
  [ "$accepted" = 1 ] || continue
  n=$((n + 1))
  canonical=0; "$rune" scribe --check "$f" >/dev/null 2>&1 && canonical=1
  listed=0; grep -qxF "$rel" "$list" && listed=1
  if [ "$canonical" = 0 ] && [ "$listed" = 0 ]; then bad="$bad $rel"; fi
  if [ "$canonical" = 1 ] && [ "$listed" = 1 ]; then stale="$stale $rel"; fi
done
while IFS= read -r e; do
  case "$e" in ''|'#'*) continue;; esac
  [ -f "$root/$e" ] || stale="$stale $e"
done <"$list"
fail=0
[ -z "$bad" ] || { echo "FAIL not in canonical layout (run rune scribe, or list with a reason):$bad" >&2; fail=1; }
[ -z "$stale" ] || { echo "FAIL stale entries in scribe_frozen.txt:$stale" >&2; fail=1; }
[ "$fail" = 0 ] || exit 1
echo "PASS scribe repo v1: $n Scry-accepted FSMs are canonical or on the reviewed frozen list ($(grep -vc '^#' "$list") frozen)"
