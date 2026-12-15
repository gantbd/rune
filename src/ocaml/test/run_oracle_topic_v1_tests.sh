#!/bin/sh
# The Oracle topic machine-data (design: fsm/rune-oracle-topic-v1). The topic prints the closed teaching table from which Scry renders the text of its refusals, so an agent reads the same entry that a refusal showed it.
# Held here: the human view is exactly the header, the note on slots and one line for each entry of the table in the tree (read independently of the code); the rune view is the exact bytes of that source; the
# receipt names the sha256 of that source, the format and the measures of the view; every selector outside the closed set refuses with exit 2 and no output; core is held by run_oracle_core_v7_tests.sh.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || [ "${1:-}" = "--suite" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() {
  python3 - "$rune" "$root" "$1" <<'PY'
import sys, os, re, subprocess, hashlib
rune, root, quiet = sys.argv[1:]
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
def run(*a): return subprocess.run([rune, 'oracle', *a], capture_output=True, timeout=60)
tool = re.search(r'let tool_authority = "([0-9a-f]+)"', open(os.path.join(root, 'src/ocaml/frontdoor/oracle_core.ml')).read()).group(1)
TOPICS = ['machine-data', 'edges', 'structure', 'gates', 'records', 'composition', 'domain', 'reader', 'dialects']
def table_path(n): return os.path.join(root, 'src/ocaml/teaching', 'rune-refusal-teaching-machine-data-v1.grounding.rune' if n == 'machine-data' else f'rune-refusal-teaching-{n}-v1.grounding.rune')
for name in TOPICS:
    table = open(table_path(name), 'rb').read()
    digest = hashlib.sha256(table).hexdigest()
    entries = re.findall(r'\(entry (\S+) guidance "(.*)"\)', table.decode())
    human = '\n'.join([f'Rune Oracle Topic {name}-v1', 'Teaching table sha256: ' + digest, 'Tool authority: ' + tool,
        'A slot {1} to {3} is an integer fact of the refusal, written as a decimal numeral.', ''] + [f'{i}: {t}' for i, t in entries])
    for fmt, args, want in (('human', [name], human.encode()), ('rune', [name, '--format', 'rune'], table)):
        p = run(*args); q = run(*args)
        if p.returncode != 0: note(f'{name} {fmt}: exit {p.returncode}: {p.stderr[:120]!r}'); continue
        if p.stdout != want: note(f'{name} {fmt}: the view differs from the table in the tree')
        if (p.stdout, p.stderr) != (q.stdout, q.stderr): note(f'{name} {fmt}: two runs differ')
        f = p.stderr.decode().rstrip('\n').split('|')
        if len(f) != 10 or f[0] != 'rune-oracle-topic-receipt-v1' or f[1] != '1' or f[2] != digest or f[3] != tool or f[4] != name or f[5] != fmt or f[9] != 'success':
            note(f'{name} {fmt}: the receipt is {p.stderr!r}'); continue
        if int(f[6]) != len(want): note(f'{name} {fmt}: the receipt says {f[6]} bytes of view, the view has {len(want)}')
        if not (0 < int(f[7]) < int(f[8]) < 1 << 20): note(f'{name} {fmt}: the work and peak of the receipt are out of order: {f[7]} {f[8]}')
    if len(want) > 32768: note(f'{name}: a view of {len(want)} bytes is past the bound of a topic')
for args in ([ 'machine-data', 'machine-data'], ['machine-data', 'x'], ['machine-data', '--format'], ['machine-data', '--format', 'human'],
             ['machine-data', '--format', 'rune', 'x'], ['machine-data', 'core'], ['machine-data', 'component-count'], ['--format', 'machine-data'],
             ['reader', 'edges'], ['edges', 'reader'], ['nonesuch'], ['gates', 'x']):
    p = run(*args)
    if p.returncode != 2 or p.stdout: note(f'{args}: expected exit 2 and no output, got {p.returncode} and {len(p.stdout)} bytes')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/oracle_core.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS rune oracle machine-data prints the teaching table exactly, with a receipt, and refuses what is not its selector"; else fail "the Oracle topic"; fi; fi
mutant "the pin of a table is another digest" 'let topic_table_digest name = List.assoc name topic_pins' 'let topic_table_digest _name = List.assoc "reader" topic_pins'
mutant "the human view drops the last entry" '(List.assoc name Refusal_teaching.tables))' '(List.tl (List.rev (List.assoc name Refusal_teaching.tables))))'
mutant "the rune view is the human view" '    | `Rune -> source
  in' '    | `Rune -> topic_human_view name
  in'
mutant "the receipt names the wrong format" 'let format = match selected_format with `Human -> "human" | `Rune -> "rune" in' 'let format = match selected_format with `Human -> "rune" | `Rune -> "human" in'
mutant "a duplicate selector is admitted" '  | [ n ] when n = name -> `Human' '  | [ n ] | [ n; _ ] when n = name -> `Human'
mutant "a trailing argument is admitted" '  | [ n; "--format"; "rune" ] when n = name -> `Rune' '  | n :: "--format" :: "rune" :: _ when n = name -> `Rune'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS oracle-topic-v1"
