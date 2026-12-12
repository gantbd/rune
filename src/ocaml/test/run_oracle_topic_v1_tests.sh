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
table = open(os.path.join(root, 'src/ocaml/teaching/rune-refusal-teaching-machine-data-v1.grounding.rune'), 'rb').read()
digest = hashlib.sha256(table).hexdigest()
entries = re.findall(r'\(entry (\S+) guidance "(.*)"\)', table.decode())
tool = re.search(r'let tool_authority = "([0-9a-f]+)"', open(os.path.join(root, 'src/ocaml/frontdoor/oracle_core.ml')).read()).group(1)
human = '\n'.join(['Rune Oracle Topic machine-data-v1', 'Teaching table sha256: ' + digest, 'Tool authority: ' + tool,
    'A slot {1} to {3} is an integer fact of the refusal, written as a decimal numeral.', ''] + [f'{i}: {t}' for i, t in entries])
for fmt, args, want in (('human', ['machine-data'], human.encode()), ('rune', ['machine-data', '--format', 'rune'], table)):
    p = run(*args); q = run(*args)
    if p.returncode != 0: note(f'{fmt}: exit {p.returncode}: {p.stderr[:120]!r}'); continue
    if p.stdout != want: note(f'{fmt}: the view differs from the table in the tree')
    if (p.stdout, p.stderr) != (q.stdout, q.stderr): note(f'{fmt}: two runs differ')
    f = p.stderr.decode().rstrip('\n').split('|')
    if len(f) != 10 or f[0] != 'rune-oracle-topic-receipt-v1' or f[1] != '1' or f[2] != digest or f[3] != tool or f[4] != 'machine-data' or f[5] != fmt or f[9] != 'success':
        note(f'{fmt}: the receipt is {p.stderr!r}'); continue
    if int(f[6]) != len(want): note(f'{fmt}: the receipt says {f[6]} bytes of view, the view has {len(want)}')
    if not (0 < int(f[7]) < int(f[8]) < 1 << 20): note(f'{fmt}: the work and peak of the receipt are out of order: {f[7]} {f[8]}')
for args in ([ 'machine-data', 'machine-data'], ['machine-data', 'x'], ['machine-data', '--format'], ['machine-data', '--format', 'human'],
             ['machine-data', '--format', 'rune', 'x'], ['machine-data', 'core'], ['machine-data', 'component-count'], ['--format', 'machine-data']):
    p = run(*args)
    if p.returncode != 2 or p.stdout: note(f'{args}: expected exit 2 and no output, got {p.returncode} and {len(p.stdout)} bytes')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/oracle_core.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS rune oracle machine-data prints the teaching table exactly, with a receipt, and refuses what is not its selector"; else fail "the Oracle topic"; fi; fi
mutant "the pin of the table is another digest" '"3c8a3db4201df35bee6a338df940391234f8ec8e53ad08febfc4e3ff1f0b5af3"' '"0c8a3db4201df35bee6a338df940391234ff846e3eebc91360c69a1c1f91f5dba"'
mutant "the human view drops the last entry" '@ List.map (fun (rule, text) -> rule ^ ": " ^ text) Refusal_teaching.entries)' '@ List.map (fun (rule, text) -> rule ^ ": " ^ text) (List.tl (List.rev Refusal_teaching.entries)))'
mutant "the rune view is the human view" 'let view = match selected_format with `Human -> topic_human_view () | `Rune -> source in' 'let view = topic_human_view () in'
mutant "the receipt names the wrong format" 'let format = match selected_format with `Human -> "human" | `Rune -> "rune" in' 'let format = match selected_format with `Human -> "rune" | `Rune -> "human" in'
mutant "a duplicate selector is admitted" '  | [ "machine-data" ] -> `Human' '  | [ "machine-data" ] | [ "machine-data"; "machine-data" ] -> `Human'
mutant "a trailing argument is admitted" '  | [ "machine-data"; "--format"; "rune" ] -> `Rune' '  | "machine-data" :: "--format" :: "rune" :: _ -> `Rune'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS oracle-topic-v1"
