#!/bin/sh
# MELTS first slice (req/melts-v1.md): `rune melts record` writes a bundle of rune.melts/1, profile boolean-single/1, for each branch of a machine
# woven to a machine-kernel-v1 object. The bundle is read by an independent reader (melts_reader.py), and by an external one when MELTS_EXTERNAL_READER names
# it (a script taking DIR and the trusted manifest digest); the kernel is run by the producer itself and agrees with the table; tampering is detected;
# a machine that is not a boolean table is refused; the object and the kernel's own answer are unchanged by recording; the identities are name paths.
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

suite() { # QUIET
  python3 - "$rune" "$here" "$tmp/w" "${MELTS_EXTERNAL_READER:-}" "$1" <<'PY'
import sys, os, subprocess, shutil, json, hashlib
rune, here, work, external, quiet = sys.argv[1:]
sys.path.insert(0, here)
import melts_reader as reader
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
R = '(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
def machine(name='admission', gates=('(ready)', '(not (ready))'), extra=''):
    return (f'(machine {name} {R} (initial waiting) (condition ready {R}) (state waiting {R}) (state admitted {R}) (state held {R}) {extra}'
            f'(gate eligible {R} (criteria {gates[0]})) (gate ineligible {R} (criteria {gates[1]})) '
            f'(edge (from waiting) (to admitted) (gate eligible) {R}) (edge (from waiting) (to held) (gate ineligible) {R}))\n')
n = [0]
def weave(source, name='admission'):
    n[0] += 1; d = os.path.join(work, f'm{n[0]}'); os.makedirs(d)
    p = os.path.join(d, name + '.machine.rune'); open(p, 'w').write(source)
    r = subprocess.run([rune, 'weave', '--profile', 'machine-kernel-v1', '--entry', name, p], capture_output=True)
    return p + '.obj' if r.returncode == 0 else None
def record(obj, answer, out, run='r1', ns='100,200,300,400,500,600', extra=()):
    return subprocess.run([rune, 'melts', 'record', obj, '--run', run, '--producer', 'host-1', '--generation', 'g1', '--answer', answer, '--out', out, '--ns', ns, *extra],
                          capture_output=True, text=True)
def pin(d): return hashlib.sha256(open(os.path.join(d, 'manifest.json'), 'rb').read()).hexdigest()
def read(d, name): return open(os.path.join(d, name), 'rb').read()
def check(d, label):
    got = reader.verify(d, pin(d))
    if got['verdict'] != 'verified' or got['verified_through'] != 6: note(f'{label}: the independent reader says {got}')
    if external:
        r = subprocess.run([sys.executable, '-B', external, d, pin(d)], capture_output=True, text=True)
        if r.returncode != 0: note(f'{label}: the external reader says {r.stdout.strip()}')
    return got

obj = weave(machine())
if obj is None: note('the boolean machine does not weave'); sys.exit(1)
before = read(os.path.dirname(obj), 'admission.machine.rune.obj')
outs = {}
for answer, state in (('true', 'admitted'), ('false', 'held')):
    d = os.path.join(work, 'bundle-' + answer)
    r = record(obj, answer, d, run='run-' + answer)
    if r.returncode != 0: note(f'{answer}: refused: {r.stderr.strip()[:200]}'); continue
    got = check(d, answer)
    outs[answer] = d
    if got.get('last_state') != f'machine:admission/state:{state}': note(f'{answer}: last state {got.get("last_state")}')
    if f'manifest-sha256 {pin(d)}' not in r.stdout: note(f'{answer}: the printed pin is not the digest of the manifest')
# the identities are name paths, not positions
machine_json = json.loads(read(outs['true'], 'machine.json'))
want = {'machine': 'machine:admission', 'initial': 'machine:admission/state:waiting', 'gate': 'machine:admission/gate:eligible',
        'yes': {'edge': 'machine:admission/edge:waiting>admitted', 'to': 'machine:admission/state:admitted', 'signal': 'machine:admission/signal:waiting__admitted'},
        'no': {'edge': 'machine:admission/edge:waiting>held', 'to': 'machine:admission/state:held', 'signal': 'machine:admission/signal:waiting__held'}}
if machine_json != want: note(f'the table is {machine_json}')
# an unrelated state added after the decision leaves every identity as it was
obj2 = weave(machine(extra=f'(state elsewhere {R}) (edge (from admitted) (to elsewhere) {R}) '), 'admission')
if obj2 is None: note('the larger machine does not weave')
else:
    r = record(obj2, 'true', os.path.join(work, 'bundle-larger'))
    if r.returncode != 0 or json.loads(read(os.path.join(work, 'bundle-larger'), 'machine.json')) != want: note('an unrelated state changed an identity')
# recording leaves the object and the kernel's own answer as they were, and the record names what the kernel says
after = read(os.path.dirname(obj), 'admission.machine.rune.obj')
if after != before: note('recording changed the object')
direct = subprocess.run([rune, 'invoke', 'machine-kernel-v1', obj, '--state', '0', '--answers', '0101'], capture_output=True, text=True).stdout.splitlines()
if 'edge=0' not in direct[1] or 'signal=waiting__admitted' not in direct[1]: note(f'the kernel itself says {direct}')
# the same call again reuses the bundle; a different bundle at the same place is a conflict, and nothing is overwritten
r = record(obj, 'true', outs['true'], run='run-true')
if r.returncode != 0: note('the same bundle again was refused')
r = record(obj, 'false', outs['true'], run='run-true')
if r.returncode == 0: note('a different bundle over the same place was accepted')
if reader.verify(outs['true'], pin(outs['true']))['verdict'] != 'verified': note('a refused overwrite damaged the bundle')
# refusals: nothing written
def refused(label, result, out):
    if result.returncode == 0: note(f'{label}: accepted')
    if os.path.exists(os.path.join(out, 'manifest.json')): note(f'{label}: a manifest was written')
for label, source, gates in (('both gates positive', machine(gates=('(ready)', '(ready)')), None),):
    o = weave(source)
    if o: refused(label, record(o, 'true', os.path.join(work, 'x-' + label.replace(' ', '-'))), os.path.join(work, 'x-' + label.replace(' ', '-')))
three = weave(machine(extra=f'(state spare {R}) (edge (from waiting) (to spare) (gate eligible) {R}) '))
if three: refused('three edges out of the initial state', record(three, 'true', os.path.join(work, 'x-three')), os.path.join(work, 'x-three'))
refused('an answer that is no boolean', record(obj, 'maybe', os.path.join(work, 'x-maybe')), os.path.join(work, 'x-maybe'))
refused('time going back', record(obj, 'true', os.path.join(work, 'x-time'), ns='100,200,150,400,500,600'), os.path.join(work, 'x-time'))
refused('a run name with a space', record(obj, 'true', os.path.join(work, 'x-space'), run='a b'), os.path.join(work, 'x-space'))
refused('a source, not an object', subprocess.run([rune, 'melts', 'record', 'x.machine.rune', '--run', 'r', '--producer', 'p', '--generation', 'g', '--answer', 'true', '--out', os.path.join(work, 'x-src')], capture_output=True, text=True), os.path.join(work, 'x-src'))
# tampering is found by the reader, each as the verdict it is
def tamper(label, fn, verdicts):
    d = os.path.join(work, 't-' + label.replace(' ', '-')); shutil.copytree(outs['true'], d)
    fn(d)
    got = reader.verify(d, pin(outs['true']))
    if got['verdict'] not in verdicts: note(f'{label}: the reader says {got["verdict"]} ({got.get("reason")}), wanted one of {verdicts}')
def write(d, name, data): open(os.path.join(d, name), 'wb').write(data)
tamper('truncated tail', lambda d: write(d, 'records.jsonl', b''.join(read(d, 'records.jsonl').splitlines(True)[:5])), ('incomplete', 'invalid'))
tamper('records reordered', lambda d: write(d, 'records.jsonl', b''.join(reversed(read(d, 'records.jsonl').splitlines(True)))), ('invalid',))
tamper('a record changed', lambda d: write(d, 'records.jsonl', read(d, 'records.jsonl').replace(b'"value":100', b'"value":101')), ('invalid',))
tamper('the machine replaced', lambda d: write(d, 'machine.json', read(d, 'machine.json').replace(b'waiting', b'waitinG')), ('invalid',))
tamper('the manifest replaced', lambda d: write(d, 'manifest.json', read(d, 'manifest.json').replace(b'run-true', b'run-trUe')), ('invalid',))
tamper('a file missing', lambda d: os.remove(os.path.join(d, 'records.jsonl')), ('incomplete',))
# a semantic fault with every digest recomputed: the answer is flipped and the manifest and the pin follow, so transport integrity passes and the decision does not
d = os.path.join(work, 't-semantic'); shutil.copytree(outs['true'], d)
rec = read(d, 'records.jsonl').replace(b'"answer":true', b'"answer":false'); write(d, 'records.jsonl', rec)
m = json.loads(read(d, 'manifest.json')); m['records_sha256'] = hashlib.sha256(rec).hexdigest()
write(d, 'manifest.json', (json.dumps(m, sort_keys=True, separators=(',', ':')) + '\n').encode())
got = reader.verify(d, pin(d))
if got['verdict'] != 'divergent': note(f'a flipped answer with every digest recomputed is {got["verdict"]}, not divergent')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/melts.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS both branches of a woven machine are recorded, read, tampered with and refused"; else fail "the MELTS bundles"; fi; fi
mutant "a false answer is given as true" "(if answer then '\\001' else '\\000')" "'\\001'"
mutant "the outcomes of the selected edge are not answered" '(1 + chosen.posts)' '(1 + 0 * chosen.posts)'
mutant "the metric is not the decision time" 'List.nth ns 1 - List.nth ns 0' 'List.nth ns 2 - List.nth ns 0'
mutant "the signal of a record is the state" '("symbol", Str (signal_id t branch.signal))' '("symbol", Str (state_id t branch.destination))'
mutant "the edge identity is a position" 'Printf.sprintf "%s/edge:%s>%s%s" (machine_id t) t.states.(e.source) t.states.(e.destination)' 'Printf.sprintf "%s/edge:%s>%s%s" (machine_id t) (string_of_int index) t.states.(e.destination)'
mutant "time may go back" 'if not (nondecreasing ns) then' 'if false && not (nondecreasing ns) then'
mutant "the manifest count is 5" '("count", Int 6)' '("count", Int 5)'
run_mutants
[ "$failures" = 0 ] && echo "PASS melts-v1" || { echo "FAIL melts-v1: $failures"; exit 1; }
