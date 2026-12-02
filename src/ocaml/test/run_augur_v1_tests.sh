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
mod="$ocaml/frontdoor/augur.ml"
tmp=$(mktemp -d)
cp "$mod" "$tmp/augur.ml.orig"
restore() { cp "$tmp/augur.ml.orig" "$mod"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }

PYTHONPATH="$here" python3 - "$rune" "$root" "$tmp/full" <<'PY'
import sys, os, glob, augur_client as a
rune, root, work = sys.argv[1:]; os.makedirs(work)
files = sorted(glob.glob(f'{root}/fsm/*.rune') + glob.glob(f'{root}/src/ocaml/test/fixtures/**/*.rune', recursive=True))
agree, refused = a.corpus_check(rune, root, work, files)
print(f'  corpus: {len(files)} documents: diagnostics equal rune scry for all, formatting equals rune scribe for {agree}, {refused} refused documents refuse formatting')
a.behaviour_check(rune, root, os.path.join(work, 'b'))
print('  behaviour: lifecycle, UTF-16 positions, closed method list, parse errors, stale and bounded documents, user paths untouched, scratch removed')
PY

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
mutant() { # name, old, new
  python3 - "$mod" "$2" "$3" <<'PY'
import sys
p, a, b = sys.argv[1:]; s = open(p).read(); assert a in s, 'anchor missing: ' + a; open(p, 'w').write(s.replace(a, b, 1))
PY
  if build; then
    if sample >/dev/null 2>&1; then restore; echo "FAIL mutant survived: $1" >&2; exit 1; fi
  fi
  restore; echo "  caught: $1"
}
mutant "diagnostics dropped"            'let diagnostics = scry_diagnostics ~scry_path uri text in' 'let diagnostics = [] in'
mutant "an edit is not applied (stale text served)" '| None, Some text when String.length text <= max_document ->
                      Hashtbl.replace state.documents uri text;' '| None, Some text when String.length text <= max_document ->
                      ignore text;'
mutant "formatting differs by one byte" '("newText", J.Str formatted)' '("newText", J.Str (formatted ^ "\n"))'
mutant "a user path is written"         'let diagnostics = scry_diagnostics ~scry_path uri text in' 'let diagnostics = scry_diagnostics ~scry_path uri text in (try Out_channel.with_open_bin (String.sub uri 7 (String.length uri - 7)) (fun o -> output_string o text) with _ -> ());'
mutant "an unknown method is answered"  '| _ -> respond_error id (-32601) ("method not found: " ^ meth))' '| _ -> respond id J.Null)'
mutant "columns left as bytes"          'utf16_length (String.sub l 0 byte_col)' 'byte_col'
mutant "scratch directory not removed"  '~finally:(fun () -> try Array.iter (fun x -> Sys.remove (Filename.concat dir x)) (Sys.readdir dir); Unix.rmdir dir with _ -> ())' '~finally:(fun () -> ())'
build
echo "PASS augur v1: diagnostics equal rune scry, formatting equals rune scribe, nothing else served, bounded, hermetic, 7 server mutants caught"
