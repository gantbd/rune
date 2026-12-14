#!/bin/sh
# The Oracle topic authoring (design: fsm/rune-oracle-topic-v1): the chapter that teaches an agent to write a machine that Scry admits. Held here: the human view is exactly the header and one line for each
# entry of the table in the tree (read independently of the code); the rune view is the exact bytes of that source; the receipt names its sha256, the topic, the format and the measures of the view; every selector
# outside the closed set refuses with exit 2 and no output. The teaching is held to be true: every rule that an entry cites as [rule NAME] is an entry of the refusal table, the machine written in the topic is
# admitted by Scry, and each fault that the topic names makes Scry refuse with the rule that the topic cites.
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
  python3 - "$rune" "$root" "$1" "$tmp/w" <<'PY'
import sys, os, re, subprocess, hashlib, shutil
rune, root, quiet, work = sys.argv[1:]
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
def run(*a): return subprocess.run([rune, 'oracle', *a], capture_output=True, timeout=60)
table = open(os.path.join(root, 'src/ocaml/teaching/rune-oracle-authoring-v1.grounding.rune'), 'rb').read()
import glob
refusals = ''.join(open(f).read() for f in sorted(glob.glob(os.path.join(root, 'src/ocaml/teaching/rune-refusal-teaching-*.grounding.rune'))))
digest = hashlib.sha256(table).hexdigest()
entries = re.findall(r'\(entry (\S+) (?:guidance|hazard|question) "(.*)"\)', table.decode())
tool = re.search(r'let tool_authority = "([0-9a-f]+)"', open(os.path.join(root, 'src/ocaml/frontdoor/oracle_core.ml')).read()).group(1)
human = '\n'.join(['Rune Oracle Topic authoring-v1', 'Authoring table sha256: ' + digest, 'Tool authority: ' + tool,
    'A rule cited as [rule NAME] is an entry of one of the topics of the refusals.', ''] + [f'{i}: {t}' for i, t in entries])
for fmt, args, want in (('human', ['authoring'], human.encode()), ('rune', ['authoring', '--format', 'rune'], table)):
    p = run(*args); q = run(*args)
    if p.returncode != 0: note(f'{fmt}: exit {p.returncode}: {p.stderr[:120]!r}'); continue
    if p.stdout != want: note(f'{fmt}: the view differs from the table in the tree')
    if (p.stdout, p.stderr) != (q.stdout, q.stderr): note(f'{fmt}: two runs differ')
    f = p.stderr.decode().rstrip('\n').split('|')
    if len(f) != 10 or f[0] != 'rune-oracle-topic-receipt-v1' or f[1] != '1' or f[2] != digest or f[3] != tool or f[4] != 'authoring' or f[5] != fmt or f[9] != 'success':
        note(f'{fmt}: the receipt is {p.stderr!r}'); continue
    if int(f[6]) != len(want): note(f'{fmt}: the receipt says {f[6]} bytes of view, the view has {len(want)}')
for args in ([ 'authoring', 'authoring'], ['authoring', 'x'], ['authoring', '--format'], ['authoring', '--format', 'human'],
             ['authoring', '--format', 'rune', 'x'], ['authoring', 'core'], ['authoring', 'machine-data'], ['--format', 'authoring']):
    p = run(*args)
    if p.returncode != 2 or p.stdout: note(f'{args}: expected exit 2 and no output, got {p.returncode} and {len(p.stdout)} bytes')
# the rules that the entries cite are entries of the refusal table
known = set(re.findall(r'\(entry (\S+) guidance', refusals))
cited = set()
for i, t in entries: cited |= set(re.findall(r'\[rule ([a-z0-9-]+)\]', t))
for r in sorted(cited - known): note(f'the topic cites {r}, which the refusal table does not hold')
if len(cited) < 12: note(f'the topic cites only {len(cited)} rules')
# the machine of the topic is admitted, and each fault that the topic names is refused with the rule that the topic cites
text = dict(entries)['minimal']
m = re.search(r'once: (\(machine m .*\)) Every name', text)
if not m: note('the machine of the topic is not in its entry'); m = None
if m:
    src = m.group(1)
    def scry(s, tag):
        p = os.path.join(work, tag + '.rune'); open(p, 'w').write(s + '\n')
        r = subprocess.run([rune, 'scry', p, '-o', p + '.ir'], capture_output=True)
        return r.returncode, r.stderr.decode()
    code, err = scry(src, 'ok')
    if code != 0: note(f'Scry refuses the machine of the topic: {err[:160]!r}')
    ros = re.search(r'\(machine m (\(rosetta .*?\)\)) \(initial', src).group(1)
    probes = [('no initial state', src.replace('(initial a) ', ''), 'initial-missing'),
              ('an edge to a state that is not declared', src.replace('(edge (from a) (to b)', '(edge (from a) (to zz)', 1), 'edge-to-undeclared'),
              ('a state no edge reaches', src.replace('(state b ', '(state c ', 1).replace('(to b)', '(to c)', 1).replace('(from b)', '(from c)', 1) .replace('(state a ', '(state d ', 1).replace('(initial', '(initial', 1), None),
              ('a state with a thin rosetta', src.replace('(state b ' + ros, '(state b (rosetta (intent i))', 1), 'rosetta-incomplete'),
              ('two states of one name', src.replace('(state b ', '(state a ', 1), 'name-duplicate'),
              ('a component 65 bits wide', src.replace('(initial a) ', '(initial a) (component x (u 65)) ', 1), 'component-width')]
    for name, s, rule in probes:
        if rule is None: continue
        code, err = scry(s, 'probe')
        if code == 0: note(f'{name}: admitted, the topic teaches that it is refused'); continue
        if f'rule={rule};' not in err: note(f'{name}: not refused with {rule}: {err[:200]!r}')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/oracle_core.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS rune oracle authoring prints its table exactly, with a receipt, and what it teaches is true of Scry"; else fail "the authoring topic"; fi; fi
mutant "the pin of the table is another digest" 'then (Teaching_source.authoring_v1, authoring_table_digest)' 'then (Teaching_source.authoring_v1, "0b9aad3fd0d72b835fd5bfb75f6cf4859f846e3eebc91360c69a1c1f91f5dba")'
mutant "the human view drops the last entry" '@ List.map (fun (id, text) -> id ^ ": " ^ text) authoring_entries)' '@ List.map (fun (id, text) -> id ^ ": " ^ text) (List.tl (List.rev authoring_entries)))'
mutant "the receipt names the wrong topic" 'source_digest tool_authority name format view_length work_used peak_memory_used' 'source_digest tool_authority "machine-data" format view_length work_used peak_memory_used'
mutant "a duplicate selector is admitted" '  | [ n ] when n = name -> `Human' '  | [ n ] | [ n; _ ] when n = name -> `Human'
mutant "the rune view is the human view" '    | `Rune -> source
  in' '    | `Rune -> authoring_human_view ()
  in'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS oracle-authoring-v1"
