#!/bin/sh
# The Oracle topic observing (req/melts-v1.md): the chapter that teaches an agent to record one run of a machine. Held here: the human view is exactly the header and one line for each entry of the table in
# the tree; the rune view is the exact bytes of that source; the receipt names its sha256 and the measures of the view; every selector outside the closed set refuses. The teaching is held to be true: every
# command that an entry gives as an Example is run on a woven machine and does what the entry says (the bundle it writes is verified by an independent reader, a refused example gives the code it cites and writes
# no manifest), every code that an entry cites is a code that the command can print, and what the entries say of names and of time is read back from the bundle.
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
  python3 - "$rune" "$root" "$1" "$tmp/w" "$here" <<'PY'
import sys, os, re, subprocess, hashlib, shutil, json
rune, root, quiet, work, here = sys.argv[1:]
sys.path.insert(0, here)
import melts_reader as reader
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
def run(*a): return subprocess.run([rune, 'oracle', *a], capture_output=True, timeout=60)
table = open(os.path.join(root, 'src/ocaml/teaching/rune-oracle-observing-v1.grounding.rune'), 'rb').read()
digest = hashlib.sha256(table).hexdigest()
entries = re.findall(r'\(entry (\S+) (?:guidance|hazard|question) "(.*)"\)', table.decode())
tool = re.search(r'let tool_authority = "([0-9a-f]+)"', open(os.path.join(root, 'src/ocaml/frontdoor/oracle_core.ml')).read()).group(1)
human = '\n'.join(['Rune Oracle Topic observing-v1', 'Observing table sha256: ' + digest, 'Tool authority: ' + tool,
    'A refusal cited as [code NAME] is the code that the command prints; an example is a command that the test of this topic runs.', ''] + [f'{i}: {t}' for i, t in entries])
for fmt, args, want in (('human', ['observing'], human.encode()), ('rune', ['observing', '--format', 'rune'], table)):
    p = run(*args); q = run(*args)
    if p.returncode != 0: note(f'{fmt}: exit {p.returncode}: {p.stderr[:120]!r}'); continue
    if p.stdout != want: note(f'{fmt}: the view differs from the table in the tree')
    if (p.stdout, p.stderr) != (q.stdout, q.stderr): note(f'{fmt}: two runs differ')
    f = p.stderr.decode().rstrip('\n').split('|')
    if len(f) != 10 or f[0] != 'rune-oracle-topic-receipt-v1' or f[1] != '1' or f[2] != digest or f[3] != tool or f[4] != 'observing' or f[5] != fmt or f[9] != 'success':
        note(f'{fmt}: the receipt is {p.stderr!r}'); continue
    if int(f[6]) != len(want): note(f'{fmt}: the receipt says {f[6]} bytes of view, the view has {len(want)}')
for args in (['observing', 'observing'], ['observing', 'x'], ['observing', '--format'], ['observing', '--format', 'human'], ['observing', '--format', 'rune', 'x'], ['observing', 'core'], ['--format', 'observing']):
    p = run(*args)
    if p.returncode != 2 or p.stdout: note(f'{args}: expected exit 2 and no output, got {p.returncode} and {len(p.stdout)} bytes')
text = dict(entries)
# the codes that the entries cite are codes that the command can print
source = open(os.path.join(root, 'src/ocaml/frontdoor/melts.ml')).read()
printed = set(re.findall(r'error "melts" "([A-Za-z]+)"', source))
cited = set()
for i, t in entries: cited |= set(re.findall(r'\[code ([A-Za-z]+)\]', t))
for c in sorted(cited - printed): note(f'the topic cites {c}, which the command never prints')
if len(cited) < 4: note(f'the topic cites only {len(cited)} codes')
# the machine of the examples: woven from the fixture, which is the machine the shape entry describes
fixture = os.path.join(root, 'src/ocaml/test/fixtures/melts/fixture-admission.machine.rune')
d = os.path.join(work, 'm'); os.makedirs(d); shutil.copy(fixture, d)
src = os.path.join(d, 'fixture-admission.machine.rune')
w = subprocess.run([rune, 'weave', '--profile', 'machine-kernel-v1', '--entry', 'fixture-admission', src], capture_output=True)
if w.returncode != 0: note('the weave command of the topic does not weave the machine it describes'); sys.exit(1)
obj = src + '.obj'
if 'rune weave --profile machine-kernel-v1 --entry NAME FILE.machine.rune writes FILE.machine.rune.obj' not in text['weave-first']: note('the weave entry no longer gives the command')
if not os.path.exists(obj): note('the object is not where the entry says')
# every example runs
count = 0
for eid, t in entries:
    for m in re.finditer(r'Example(, refused)?: rune melts record (.*?)(?: \[code ([A-Za-z]+)\])?(?:\.\s|\.$|$)', t):
        refused, argline, code = m.group(1), m.group(2), m.group(3)
        count += 1
        out = os.path.join(work, f'ex-{eid}-{count}')
        argv = [a.replace('OBJECT', obj).replace('DIR', out) for a in argline.rstrip('.').split()]
        r = subprocess.run([rune, 'melts', 'record', *argv], capture_output=True, text=True)
        if refused:
            if r.returncode == 0: note(f'{eid}: the refused example was accepted'); continue
            if code and f': {code}: ' not in r.stderr: note(f'{eid}: the refusal is not {code}: {r.stderr.strip()[:160]}')
            if os.path.exists(os.path.join(out, 'manifest.json')): note(f'{eid}: a refused example wrote a manifest')
        else:
            if r.returncode != 0: note(f'{eid}: the example was refused: {r.stderr.strip()[:160]}'); continue
            pin = hashlib.sha256(open(os.path.join(out, 'manifest.json'), 'rb').read()).hexdigest()
            if f'manifest-sha256 {pin}' not in r.stdout: note(f'{eid}: the command does not print the pin of the manifest')
            got = reader.verify(out, pin)
            if got['verdict'] != 'verified' or got['verified_through'] != 6: note(f'{eid}: the bundle is {got}')
            records = [json.loads(l) for l in open(os.path.join(out, 'records.jsonl')).read().splitlines()]
            if [x['kind'] for x in records] != ['enter', 'decision', 'signal', 'log', 'metric', 'exit']: note(f'{eid}: the six records are not the six kinds of the bundle entry')
            ids = [records[1]['data'][k] for k in ('edge', 'from', 'gate', 'to')]
            if not (re.fullmatch(r'machine:[^/]+/edge:[^/>]+>[^/>#]+', ids[0]) and ids[1].startswith('machine:fixture-admission/state:') and ids[2].startswith('machine:fixture-admission/gate:')): note(f'{eid}: the names are not paths of names: {ids}')
            if records[4]['data']['value'] != records[1]['ns'] - records[0]['ns']: note(f'{eid}: the decision time is not the difference of the second and the first')
            if ('answer true' in argline or '--answer true' in argline) != (records[1]['data']['answer'] is True): note(f'{eid}: the answer of the record is not the answer given')
            want_edge = 'admitted' if records[1]['data']['answer'] else 'held'
            if not records[1]['data']['edge'].endswith('>' + want_edge): note(f'{eid}: true does not take the first edge and false the second')
if count < 4: note(f'the topic gives only {count} examples')
# what the entries say beyond their examples: a second edge between two states, the shape, the conflict and a refusal that writes nothing
if 'a second edge between the same two states ends in #2' not in text['names'].replace(', ', ' ').replace('A second edge between the same two states ends in #2', 'a second edge between the same two states ends in #2'): note('the names entry no longer says #2')
R = '(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
def weave(name, text_):
    d2 = os.path.join(work, name); os.makedirs(d2); p = os.path.join(d2, name + '.machine.rune'); open(p, 'w').write(text_)
    r = subprocess.run([rune, 'weave', '--profile', 'machine-kernel-v1', '--entry', name, p], capture_output=True)
    return p + '.obj' if r.returncode == 0 else None
three = weave('three', f'(machine three {R} (initial waiting) (condition ready {R}) (state waiting {R}) (state admitted {R}) (state held {R}) (state spare {R}) (gate eligible {R} (criteria (ready))) (gate ineligible {R} (criteria (not (ready)))) (edge (from waiting) (to admitted) (gate eligible) {R}) (edge (from waiting) (to held) (gate ineligible) {R}) (edge (from waiting) (to spare) (gate eligible) {R}))\n')
if three:
    out = os.path.join(work, 'x-three')
    r = subprocess.run([rune, 'melts', 'record', three, '--run', 'r', '--producer', 'p', '--generation', 'g', '--answer', 'true', '--out', out], capture_output=True, text=True)
    if r.returncode == 0 or ': UnsupportedProfile: ' not in r.stderr or os.path.exists(os.path.join(out, 'manifest.json')): note(f'a machine of the wrong shape is not refused with UnsupportedProfile: {r.stderr.strip()[:120]}')
first = os.path.join(work, 'ex-record-1')
if os.path.isdir(first):
    r = subprocess.run([rune, 'melts', 'record', obj, '--run', 'r1', '--producer', 'host-1', '--generation', 'g1', '--answer', 'false', '--out', first, '--ns', '100,200,300,400,500,600'], capture_output=True, text=True)
    if r.returncode == 0 or ': OutputConflict: ' not in r.stderr: note('a different bundle at the same place is not refused with OutputConflict')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/oracle_core.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS rune oracle observing prints its table exactly, with a receipt, and every example of it runs and does what it says"; else fail "the observing topic"; fi; fi
mutant "the human view of a chapter drops its last entry" '     @ List.map (fun (id, text) -> id ^ ": " ^ text) entries)' '     @ List.map (fun (id, text) -> id ^ ": " ^ text) (List.tl (List.rev entries)))'
mutant "a chapter prints the view of another chapter" '    | Some (_, source, digest, _, _, _) -> (source, digest)' '    | Some (_, _, digest, _, _, _) -> (Teaching_source.authoring_v1, digest)'
mutant "the answer that is no boolean is refused with another code" 'error "melts" "InvocationMalformed" "answer-is-true-or-false"' 'error "melts" "PhaseRefused" "answer-is-true-or-false"' 1 src/ocaml/frontdoor/melts.ml
mutant "time going back is refused with another code" 'error "melts" "InvocationMalformed" "ns-never-goes-back"' 'error "melts" "PhaseRefused" "ns-never-goes-back"' 1 src/ocaml/frontdoor/melts.ml
mutant "a different bundle over the same place is not a conflict" '(fun (name, content) -> publish_or_reuse "melts" ~maximum:max_file (Filename.concat out name) content)' '(fun (name, content) -> try publish_or_reuse "melts" ~maximum:max_file (Filename.concat out name) content with Stop _ -> ())' 1 src/ocaml/frontdoor/melts.ml
mutant "a false answer takes the first edge" "(if answer then '\\001' else '\\000')" "'\\001'" 1 src/ocaml/frontdoor/melts.ml
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS oracle-observing-v1"
