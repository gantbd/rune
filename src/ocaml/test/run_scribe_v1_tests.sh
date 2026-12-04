#!/bin/sh
# `rune scribe` (req/scribe-and-augur-v0.md): over every .rune in the repository, Scry's verdict is respected, tokens are
# preserved, a machine's sections are in disclosure order with the order inside each kind unchanged, the layout is
# idempotent, and Scry's IR is identical except for the embedded source's section order. Behaviour of the three forms
# is tested, the layout is pinned by golden hashes, and each injected fault in the printer is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
golden="$here/scribe_golden_v1.sha256"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }
failures=0
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

# a use is ranked by the kind it states: a state use written after an edge use is moved ahead of it, with no table of schemas
use_case() {
  PYTHONPATH="$here" python3 - "$tmp/use.machine.rune" <<'PY' || return 1
import sys, expand_fixtures as f
s = f.schemas(3)
i, j = s.index('  (use state chain-states'), s.index('  (use edge chain-edges')
a = s[i:j]; b = s[j:s.index('  (use edge enter')]
open(sys.argv[1], 'w').write(s[:i] + b + a + s[s.index('  (use edge enter'):])
PY
  rm -f "$tmp/use-out.machine.rune"
  "$rune" scribe -o "$tmp/use-out.machine.rune" "$tmp/use.machine.rune" 2>/dev/null || return 1
  python3 - "$tmp/use-out.machine.rune" <<'PY'
import sys
t = open(sys.argv[1]).read()
sys.exit(0 if 0 <= t.index('(use state chain-states') < t.index('(use edge chain-edges') else 1)
PY
}

if [ "${1:-}" != "--suite" ] && [ "${1:-}" != "--mutant" ]; then
# 1. the whole corpus
mkdir "$tmp/corpus"
PYTHONPATH="$here" python3 - "$rune" "$root" "$tmp/corpus" <<'PY' || failures=$((failures + 1))
import sys, glob, os, collections, scribe_check as c
rune, root, work = sys.argv[1:]
files = sorted(glob.glob(f'{root}/fsm/*.rune') + glob.glob(f'{root}/src/ocaml/test/fixtures/**/*.rune', recursive=True))
n = collections.Counter()
for i, f in enumerate(files):
    n[c.check_file(rune, f, work, i)] += 1
print(f'  corpus: {len(files)} files: {n["ok-reordered"]} reordered, {n["ok-kept"]} kept, {n["refused"]} refused by Scry and by scribe; tokens, order, idempotence and the IR law hold')
PY

# 2. behaviour
d="$tmp/b"; mkdir "$d"
python3 "$here/uglify.py" "$root/fsm/rune-engrave-target-layers-v1.machine.rune" "$d/a.machine.rune"
python3 "$here/uglify.py" "$root/fsm/rune-target-table-v1.config.rune" "$d/b.config.rune"
printf '(machine broken ; a comment\n)\n' >"$d/bad.machine.rune"
before=$(sha "$d/a.machine.rune")
"$rune" scribe --check "$d/a.machine.rune" >"$tmp/list" 2>/dev/null && fail "--check passed a non-canonical file"
grep -qF "$d/a.machine.rune" "$tmp/list" || fail "--check did not list the file"
[ "$(sha "$d/a.machine.rune")" = "$before" ] || fail "--check wrote"
"$rune" scribe "$d/a.machine.rune" 2>/dev/null || fail "in-place scribe"
[ "$(sha "$d/a.machine.rune")" != "$before" ] || fail "in-place scribe changed nothing"
"$rune" scribe --check "$d/a.machine.rune" >/dev/null 2>&1 || fail "--check after in-place"
a1=$(sha "$d/a.machine.rune"); "$rune" scribe "$d/a.machine.rune" 2>/dev/null; [ "$(sha "$d/a.machine.rune")" = "$a1" ] || fail "second in-place run changed the file"
# all or nothing: a good file and a refused file leave both untouched
python3 "$here/uglify.py" "$root/fsm/rune-engrave-target-layers-v1.machine.rune" "$d/c.machine.rune"; c0=$(sha "$d/c.machine.rune"); bad0=$(sha "$d/bad.machine.rune")
if "$rune" scribe "$d/c.machine.rune" "$d/bad.machine.rune" >/dev/null 2>"$tmp/err"; then fail "a refused file did not fail the run"; fi
[ "$(sha "$d/c.machine.rune")" = "$c0" ] && [ "$(sha "$d/bad.machine.rune")" = "$bad0" ] || fail "all-or-nothing: a file changed although another was refused"
grep -q 'bad.machine.rune' "$tmp/err" || fail "the refusal does not name the file"
# a directory means every .rune under it, sorted; the comment file refuses the whole run
rm "$d/bad.machine.rune"; python3 "$here/uglify.py" "$root/fsm/rune-engrave-target-layers-v1.machine.rune" "$d/c.machine.rune"
"$rune" scribe "$d" 2>/dev/null || fail "directory run"
"$rune" scribe --check "$d" >/dev/null 2>&1 || fail "directory not canonical after the run"
# -o never replaces a different file, and reuses an identical one
"$rune" scribe -o "$tmp/o1.machine.rune" "$root/fsm/rune-engrave-target-layers-v1.machine.rune" 2>/dev/null || fail "-o"
"$rune" scribe -o "$tmp/o1.machine.rune" "$root/fsm/rune-engrave-target-layers-v1.machine.rune" 2>/dev/null || fail "-o exact reuse"
printf 'x' >"$tmp/o2.machine.rune"
if "$rune" scribe -o "$tmp/o2.machine.rune" "$root/fsm/rune-engrave-target-layers-v1.machine.rune" >/dev/null 2>&1; then fail "-o replaced a different file"; fi
[ "$(cat "$tmp/o2.machine.rune")" = x ] || fail "-o overwrote a different file"
echo "  behaviour: --check lists and writes nothing, in-place is a fixed point, a refusal changes no file, directories, -o never replaces"

use_case || fail "a state use is not ahead of an edge use, or a source of uses was refused"
# 3. golden layout
: >"$tmp/now"
for f in fsm/rune-engrave-target-layers-v1.machine.rune fsm/rune-target-table-v1.config.rune fsm/rune-oracle-core-v7.grounding.rune; do
  name=$(basename "$f"); python3 "$here/uglify.py" "$root/$f" "$tmp/g-$name"; "$rune" scribe -o "$tmp/g-out-$name" "$tmp/g-$name" 2>/dev/null || fail "golden scribe $name"
  cmp -s "$tmp/g-out-$name" "$root/$f" || fail "scribe of the scrambled $name is not the canonical file in the repository"
  echo "$name $(sha "$tmp/g-out-$name")" >>"$tmp/now"
done
if [ "${GOLDEN_WRITE:-0}" = 1 ]; then cp "$tmp/now" "$golden"; echo "wrote $golden"; exit 0; fi
cmp -s "$tmp/now" "$golden" || fail "layout differs from the pinned golden hashes"

[ "$failures" = 0 ] || { echo "FAIL scribe: $failures failure(s)" >&2; exit 1; }

fi

# 4. mutants of the printer, each caught by the corpus sample, the behaviour checks or the golden layout
sample() {
  PYTHONPATH="$here" python3 - "$rune" "$root" "$tmp/m" <<'PY'
import sys, os, shutil, scribe_check as c
rune, root, work = sys.argv[1:]
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
for i, f in enumerate(['fsm/rune-engrave-target-layers-v1.machine.rune', 'fsm/rune-scry-phase-v1.machine.rune', 'fsm/rune-target-table-v1.config.rune', 'fsm/rune-oracle-core-v7.grounding.rune', 'fsm/domain-artifact.machine.rune']):
    c.check_file(rune, f'{root}/{f}', work, i)
PY
  now=$tmp/mnow; : >"$now"
  for f in fsm/rune-engrave-target-layers-v1.machine.rune fsm/rune-target-table-v1.config.rune fsm/rune-oracle-core-v7.grounding.rune; do
    n=$(basename "$f"); python3 "$here/uglify.py" "$root/$f" "$tmp/m-$n"; "$rune" scribe -o "$tmp/m-out-$n" "$tmp/m-$n" 2>/dev/null || return 1; rm -f "$tmp/m-$n"
    echo "$n $(sha "$tmp/m-out-$n")" >>"$now"; rm -f "$tmp/m-out-$n"
  done
  cmp -s "$now" "$golden" || return 1
  use_case
}
suite() { if sample >/dev/null 2>&1; then return 0; else return 1; fi; }   # a mutant is caught when the sample fails
. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/scribe.ml; mutant_init "$@"
mutant "sections not in disclosure order (edge before state)" '| "state" | "machine" -> 5
  | "edge" -> 6' '| "state" | "machine" -> 6
  | "edge" -> 5'
mutant "forms sorted inside a section"   'List.stable_sort (fun a b -> compare (rank a) (rank b)) children' 'List.stable_sort (fun a b -> compare (rank a, a) (rank b, b)) children'
mutant "a use is ranked as an unknown form" '| Form (Token "use" :: Token kind :: _) -> 2 * rank_of_head kind' '| Form (Token "use" :: Token _kind :: _) -> 20'
mutant "a string token loses its quotes" 'string_end false
          in
          string_end false' 'string_end false
          in
          (match string_end false with Ok (Token t) -> Ok (Token (String.sub t 1 (String.length t - 2))) | other -> other)'
mutant "a section is dropped"            'List.iteri
            (fun i child ->' 'List.iteri
            (fun i child -> if i = 2 then () else'
mutant "layout width changed"            'let width = 96' 'let width = 60'
mutant "blank line before the first child" 'if i > 0 && String.contains text' 'if i >= 0 && String.contains text'
run_mutants
[ "$failures" = 0 ] || { echo "FAIL scribe: $failures failure(s)" >&2; exit 1; }
echo "PASS scribe v1: corpus laws hold, behaviour as designed, layout pinned, 7 printer mutants caught"
