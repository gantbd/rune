#!/bin/sh
# `rune augur` (req/scribe-and-augur-v0.md): a scripted Language Server client over stdio. Diagnostics equal
# `rune scry`'s verdict for every .rune in the repository; formatting equals `rune scribe` byte for byte; nothing
# else is served; bounds and stale documents are refused; no user path is written and the private scratch is
# removed. Each injected fault in the server is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }

if [ "${1:-}" != "--suite" ] && [ "${1:-}" != "--mutant" ]; then
PYTHONPATH="$here" python3 - "$rune" "$root" "$tmp/full" <<'PY'
import sys, os, glob, augur_client as a
rune, root, work = sys.argv[1:]; os.makedirs(work)
files = sorted(glob.glob(f'{root}/fsm/*.rune') + glob.glob(f'{root}/src/ocaml/test/fixtures/**/*.rune', recursive=True))
agree, refused = a.corpus_check(rune, root, work, files)
print(f'  corpus: {len(files)} documents: diagnostics equal rune scry for all, formatting equals rune scribe for {agree}, {refused} refused documents refuse formatting')
a.behaviour_check(rune, root, os.path.join(work, 'b'))
print('  behaviour: lifecycle, UTF-16 positions, closed method list, parse errors, stale and bounded documents, user paths untouched, scratch removed')
PY

fi

sample() {
  PYTHONPATH="$here" python3 - "$rune" "$root" "$tmp/m" <<'PY'
import sys, os, shutil, augur_client as a
rune, root, work = sys.argv[1:]
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
files = [f'{root}/fsm/{n}' for n in ('rune-engrave-target-layers-v1.machine.rune', 'rune-target-table-v1.config.rune', 'domain-artifact.machine.rune')] + \
        [f'{root}/src/ocaml/test/fixtures/citation-grammar/reject-empty-rationale.grounding.rune']
a.corpus_check(rune, root, work, files)
a.behaviour_check(rune, root, os.path.join(work, 'b'))
PY
}
suite() { if sample >/dev/null 2>&1; then return 0; else return 1; fi; }   # a mutant is caught when the sample fails
. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/augur.ml; mutant_init "$@"
mutant "the editor shows only the first fault" '           | lines -> List.map one lines)' '           | lines -> List.map one (List.filteri (fun i _ -> i = 0) lines))'
mutant "diagnostics dropped"            'let diagnostics = scry_diagnostics ~scry_path uri text in' 'let diagnostics = ignore (scry_path, uri, text); [] in'
mutant "an edit is not applied (stale text served)" '| None, Some text when String.length text <= max_document ->
                      Hashtbl.replace state.documents uri text;' '| None, Some text when String.length text <= max_document ->
                      ignore text;'
mutant "formatting differs by one byte" '("newText", J.Str formatted)' '("newText", J.Str (formatted ^ "\n"))'
mutant "a user path is written"         'let diagnostics = scry_diagnostics ~scry_path uri text in' 'let diagnostics = scry_diagnostics ~scry_path uri text in (try Out_channel.with_open_bin (String.sub uri 7 (String.length uri - 7)) (fun o -> output_string o text) with _ -> ());'
mutant "an unknown method is answered"  '| _ -> respond_error id (-32601) ("method not found: " ^ meth))' '| _ -> respond id J.Null)'
mutant "columns left as bytes"          'utf16_length (String.sub l 0 byte_col)' 'byte_col'
mutant "scratch directory not removed"  '~finally:(fun () -> try Array.iter (fun x -> Sys.remove (Filename.concat dir x)) (Sys.readdir dir); Unix.rmdir dir with _ -> ())' '~finally:(fun () -> ())'
run_mutants
[ "$failures" = 0 ] || { echo "FAIL augur v1: $failures failure(s)" >&2; exit 1; }
echo "PASS augur v1: diagnostics equal rune scry, formatting equals rune scribe, nothing else served, bounded, hermetic, 8 server mutants caught"
