#!/bin/sh
# Weave's closed target list (req/weave-as-smith-v0.md): `rune weave --list-targets` equals
# fsm/rune-weave-targets-v1.config.rune; an unknown language refuses UnknownWeaveTarget and a designed one
# MissingTargetImplementation, each with exit 2 and nothing published; the implemented target (rust) emits text
# the language's own front end accepts, deterministically; each injected fault in the resolver is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
mod="$ocaml/frontdoor/weave_target.ml"
tmp=$(mktemp -d)
cp "$mod" "$tmp/weave_target.ml.orig"
restore() { cp "$tmp/weave_target.ml.orig" "$mod"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
cp "$root/fsm/rune-weave-targets-v1.config.rune" "$tmp/c.config.rune"
"$ocaml/_build/default/scry.exe" "$tmp/c.config.rune" >/dev/null 2>"$tmp/c.err" || { echo "FAIL Scry refused the target config: $(head -c 200 "$tmp/c.err")" >&2; exit 1; }

r='(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
printf '(machine door %s (initial closed) (state closed %s) (state open %s) (edge (from closed) (to open) %s) (edge (from open) (to closed) %s))\n' "$r" "$r" "$r" "$r" "$r" >"$tmp/door.machine.rune"

check() {
  bad=0; out="$tmp/run"; rm -rf "$out"; mkdir "$out"
  "$rune" weave --list-targets >"$out/list" || { echo "  FAIL --list-targets" >&2; bad=1; }
  python3 - "$out/list" "$root/fsm/rune-weave-targets-v1.config.rune" "$here" <<'PY' || bad=1
import sys; sys.path.insert(0, sys.argv[3])
from target_table_check import parse
rows = [l.split('\t') for l in open(sys.argv[1]).read().splitlines()]
tree = parse(open(sys.argv[2]).read())
tg = [y for y in tree[2:] if y[0] == 'targets'][0][1:]
want = []
for t in tg:
    d = {x[0]: x[1] for x in t[2:] if isinstance(x, list)}
    want.append([t[1], d['readiness'], d['oracle']])
assert want == sorted(want), 'config targets must ascend'
assert rows == want, f'list differs from the config:\n{rows}\n{want}'
assert [r[2] != 'none' for r in rows] == [r[1] == 'implemented' for r in rows], 'implemented iff a named oracle'
PY
  for pair in "go UnknownWeaveTarget" "swift UnknownWeaveTarget" "typescript MissingTargetImplementation" "markdown MissingTargetImplementation" "elixir MissingTargetImplementation"; do
    set -- $pair
    if "$rune" weave --target "$1" --out-dir "$out/o-$1" "$tmp/door.machine.rune" >/dev/null 2>"$out/err"; then echo "  FAIL $1 emitted" >&2; bad=1; fi
    grep -q "$2" "$out/err" || { echo "  FAIL $1 did not refuse with $2: $(head -c 100 "$out/err")" >&2; bad=1; }
    [ ! -e "$out/o-$1" ] || { echo "  FAIL $1 published" >&2; bad=1; }
  done
  "$rune" weave --target rust --out-dir "$out/rust" "$tmp/door.machine.rune" 2>/dev/null || { echo "  FAIL rust emit" >&2; bad=1; }
  "$rune" weave --target rust --out-dir "$out/rust2" "$tmp/door.machine.rune" 2>/dev/null || bad=1
  [ -d "$out/rust" ] && [ -d "$out/rust2" ] && diff -r "$out/rust" "$out/rust2" >/dev/null || { echo "  FAIL rust output is not deterministic" >&2; bad=1; }
  return $bad
}
check || { echo "FAIL weave targets" >&2; exit 1; }
# validity: the language's own front end accepts the emitted text
mod_file=$(ls "$tmp/run/rust"/*.rs | head -1)
rustc --edition 2021 --crate-type lib -D warnings --emit=metadata "$mod_file" -o "$tmp/run/valid.rmeta" 2>"$tmp/rustc.err" || { echo "FAIL rustc refused the emitted Rust: $(head -c 300 "$tmp/rustc.err")" >&2; exit 1; }
echo "  list equals the config; 2 unknown and 3 designed languages refuse typed and empty; rust emits deterministically and rustc accepts it"

mutant() { # name, old, new
  python3 - "$mod" "$2" "$3" <<'PY'
import sys
p, a, b = sys.argv[1:]; s = open(p).read(); assert a in s, 'anchor missing: ' + a; open(p, 'w').write(s.replace(a, b, 1))
PY
  if build; then
    if check >/dev/null 2>&1; then restore; echo "FAIL mutant survived: $1" >&2; exit 1; fi
  else restore; echo "FAIL mutant did not build: $1" >&2; exit 1
  fi
  restore; echo "  caught: $1"
}
mutant "typescript claims implemented"   '{ language = "typescript"; readiness = Designed' '{ language = "typescript"; readiness = Implemented'
mutant "rust marked designed"            '{ language = "rust"; readiness = Implemented' '{ language = "rust"; readiness = Designed'
mutant "unknown language treated as designed" '| None -> Error Unknown_target' '| None -> Error Missing_implementation'
mutant "list hides readiness"            '(match r.readiness with Implemented -> "implemented" | Designed -> "designed")' '"implemented"'
mutant "a language missing from the list" '    { language = "nl"; readiness = Designed; oracle = "none" };
' ''
mutant "oracle name dropped"             'oracle = "rustc"' 'oracle = "none"'
build
echo "PASS weave targets v1: closed list equals the config, typed empty refusals, rust valid under rustc, 6 resolver mutants caught"
