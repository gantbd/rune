#!/bin/sh
# Engrave target resolution, Go style (GOOS/GOARCH): `rune engrave OBJECT` picks the native image from
# the host (os, arch) and the object's own profile; --os/--arch select another pair; --list-targets
# prints the closed list; a designed pair, an unknown pair and an unsupported profile refuse with a
# typed reason and publish nothing. The plain form must give the same bytes as the explicit --target form
# and the pinned golden hashes. The resolver's list must agree with the target table.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
mod="$ocaml/frontdoor/engrave_target.ml"
golden="$here/native_image_golden_v1.sha256"
if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then echo 'SKIP engrave targets: needs arm64 macOS'; exit 0; fi
tmp=$(mktemp -d)
cp "$mod" "$tmp/engrave_target.ml.orig"
restore() { cp "$tmp/engrave_target.ml.orig" "$mod"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
fail() { echo "  FAIL $1" >&2; return 1; }

r='(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
printf '(machine door %s (initial closed) (state closed %s) (state open %s) (edge (from closed) (to open) %s) (edge (from open) (to closed) %s))\n' "$r" "$r" "$r" "$r" "$r" >"$tmp/door.machine.rune"
"$rune" weave --profile machine-kernel-v1 --entry door "$tmp/door.machine.rune" 2>/dev/null || fail "weave door"
cp "$here/fixtures/domain/scalars.domain.rune" "$tmp/"
"$rune" weave --profile domain-native-v1 --entry Scalars "$tmp/scalars.domain.rune" 2>/dev/null || fail "weave scalars"
kobj="$tmp/door.machine.rune.obj"; dobj="$tmp/scalars.domain.rune.obj"
want_k=$(sed -n 's/^machine-kernel-v1 door //p' "$golden"); want_d=$(sed -n 's/^domain-native-v1 scalars //p' "$golden")
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

check() { # 1: the whole behaviour, as a function so mutants can re-run it; prints a line per failure
  bad=0; out="$tmp/run"; rm -rf "$out"; mkdir "$out"
  # the closed list agrees with the table
  "$rune" engrave --list-targets >"$out/list" || { fail "list-targets"; bad=1; }
  python3 - "$out/list" "$root/fsm/rune-target-table-v1.config.rune" "$here" <<'PY' || bad=1
import sys; sys.path.insert(0, sys.argv[3])
from target_table_check import parse
rows = [l.split('\t') for l in open(sys.argv[1]).read().splitlines()]
tree = parse(open(sys.argv[2]).read())
tg = [y for y in tree[2:] if y[0] == 'targets'][0][1:]
tab = {}
for t in tg:
    d = {x[0]: x[1:] for x in t[2:] if isinstance(x, list)}
    tab[t[1]] = (d['readiness'][0], set(d['profiles']))
assert len(rows) == len(tab), (rows, tab)
for pair, triple, ready, profiles in rows:
    assert triple in tab, f'{triple} is not in the target table'
    assert ready == tab[triple][0], f'{triple}: readiness {ready} differs from the table'
    assert set(profiles.split(',')) <= tab[triple][1], f'{triple}: resolver profiles outside the table'
os_, arch = {'aarch64-apple-darwin': ('darwin', 'arm64'), 'x86-64-apple-darwin': ('darwin', 'amd64'), 'x86-64-unknown-linux': ('linux', 'amd64'),
             'aarch64-unknown-linux': ('linux', 'arm64'), 'x86-64-pc-windows': ('windows', 'amd64')}[rows[0][1]]
PY
  # plain form, host form, and explicit form all equal the pinned golden hash
  "$rune" engrave "$kobj" -o "$out/k1" 2>/dev/null || { fail "plain engrave of a kernel object"; bad=1; }
  "$rune" engrave --os darwin --arch arm64 "$kobj" -o "$out/k2" 2>/dev/null || { fail "darwin/arm64 engrave"; bad=1; }
  "$rune" engrave --target aarch64-apple-darwin-machine-kernel-v1 "$kobj" -o "$out/k3" 2>/dev/null || { fail "explicit target"; bad=1; }
  [ -f "$out/k1" ] && [ "$(sha "$out/k1")" = "$want_k" ] || { fail "plain kernel image differs from the golden"; bad=1; }
  [ -f "$out/k2" ] && [ "$(sha "$out/k2")" = "$want_k" ] || { fail "darwin/arm64 kernel image differs from the golden"; bad=1; }
  [ -f "$out/k3" ] && cmp -s "$out/k1" "$out/k3" || { fail "plain form differs from the explicit --target form"; bad=1; }
  "$rune" engrave "$dobj" -o "$out/d1" 2>/dev/null || { fail "plain engrave of a domain object"; bad=1; }
  [ -f "$out/d1" ] && [ "$(sha "$out/d1")" = "$want_d" ] || { fail "plain domain image differs from the golden"; bad=1; }
  # refusals publish nothing and name a typed reason
  for pair in "linux amd64 MissingTargetImplementation" "linux arm64 MissingTargetImplementation" "windows amd64 MissingTargetImplementation" "plan9 mips UnknownEngraveTarget" "darwin riscv UnknownEngraveTarget"; do
    set -- $pair
    if "$rune" engrave --os "$1" --arch "$2" "$kobj" -o "$out/no-$1-$2" 2>"$out/err" ; then fail "$1/$2 engraved"; bad=1; fi
    grep -q "$3" "$out/err" || { fail "$1/$2 did not refuse with $3: $(head -c 120 "$out/err")"; bad=1; }
    [ ! -e "$out/no-$1-$2" ] || { fail "$1/$2 published a file"; bad=1; }
  done
  return $bad
}
check || { echo "FAIL engrave targets" >&2; exit 1; }
echo "  plain, host and explicit engraves equal the pinned golden hashes; 5 refusals typed and empty; list equals the table"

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
mutant "kernel and domain images swapped"  '[ ("domain-native-v1", "aarch64-apple-darwin-domain-native-v1");
          ("machine-kernel-v1", "aarch64-apple-darwin-machine-kernel-v1");' '[ ("domain-native-v1", "aarch64-apple-darwin-machine-kernel-v1");
          ("machine-kernel-v1", "aarch64-apple-darwin-domain-native-v1");'
mutant "host os not mapped to darwin"       'let host_os = function "macosx" -> "darwin" | other -> other' 'let host_os = function "macosx" -> "macosx" | other -> other'
mutant "linux row claims implemented"      'triple = "x86-64-unknown-linux"; readiness = Designed' 'triple = "x86-64-unknown-linux"; readiness = Implemented'
mutant "unknown pair resolved as darwin"    '  | None -> Error Unknown_target' '  | None -> Error Missing_implementation'
mutant "object profile offset"              'identifier (o + 2))' 'identifier (o + 3))'
mutant "list hides readiness"               '(match r.readiness with Implemented -> "implemented" | Designed -> "designed")' '"implemented"'
build
echo "PASS engrave targets v1: Go-style resolution by host or --os/--arch and object profile, closed list equals the table, 5 typed refusals, 6 resolver mutants caught"
