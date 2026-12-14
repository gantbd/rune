#!/bin/sh
# The refusal corpus (src/ocaml/test/corpus/refusals): one faulty source for each case, with beside it the rule, the subject and the integer facts that Scry must answer. One pass over the files, with no
# generator and no mutant, so it runs in seconds. The coverage law holds with it: every rule of the teaching table has a case in the corpus or stands in UNCOVERED, which lists what is still held only by
# another suite, with the reason, and may only shrink: a rule that has a case may not stay in it, and a name that is not a rule may not stand in it. The text of each refusal is the entry of the table,
# rendered here from the table itself and independently of the code that renders it.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
[ "${1:-}" = "--suite" ] || (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null) || { echo "FAIL build" >&2; exit 1; }
python3 - "$rune" "$here/corpus/refusals" "$ocaml/teaching" "$tmp" <<'PY'
import sys, os, re, subprocess, glob
rune, corpus, teaching, work = sys.argv[1:]
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
entries = {}
for table in sorted(glob.glob(os.path.join(teaching, 'rune-refusal-teaching-*.grounding.rune'))): entries.update(re.findall(r'\(entry (\S+) guidance "(.*)"\)', open(table).read()))
def teach(rule, facts):
    t = entries[rule]
    for i, v in enumerate(facts, 1): t = t.replace('{%d}' % i, v)
    return t
covered = {}
cases = sorted(glob.glob(os.path.join(corpus, '*.rune')))
for path in cases:
    name = os.path.basename(path)[:-5]
    exp = open(path[:-5] + '.expect').read().strip()
    m = re.fullmatch(r'rule=(\S+) subject=(\S+) facts=(\S*)', exp)
    if not m: note(f'{name}: the expectation is {exp!r}'); continue
    rule, subject, facts = m.group(1), m.group(2), [x for x in m.group(3).split(',') if x]
    if rule not in entries: note(f'{name}: the rule {rule} is not an entry of the table'); continue
    covered.setdefault(rule, []).append(name)
    r = subprocess.run([rune, 'scry', path, '-o', os.path.join(work, name + '.rune.ir')], capture_output=True)
    lines = r.stderr.decode('utf-8', 'replace').strip().split('\n')
    head = lines[0]
    g = re.fullmatch(r'rune scry refused: ordinal=\d+;detail=\d+;phase=\d+;rule=([a-z0-9-]+);([a-z]+=\d+);line=\d+;col=\d+', head)
    if r.returncode == 0: note(f'{name}: admitted'); continue
    if not g: note(f'{name}: the refusal is {head!r}'); continue
    if (g.group(1), g.group(2)) != (rule, subject): note(f'{name}: names {g.group(1)};{g.group(2)}, expected {rule};{subject}'); continue
    if '\n'.join(lines[1:]) != teach(rule, facts): note(f'{name}: the text is {chr(10).join(lines[1:])!r}')
# the coverage law
uncovered = {}
for line in open(os.path.join(corpus, 'UNCOVERED')).read().split('\n'):
    if line.strip() and not line.startswith('#'):
        rule, _, why = line.partition(' ')
        uncovered[rule] = why.strip()
for rule in sorted(entries):
    if rule not in covered and rule not in uncovered: note(f'the rule {rule} has no case in the corpus and is not in UNCOVERED')
for rule in sorted(uncovered):
    if rule not in entries: note(f'UNCOVERED names {rule}, which is not a rule of the table')
    elif rule in covered: note(f'UNCOVERED keeps {rule}, which has a case: remove it from the list')
    elif not uncovered[rule]: note(f'UNCOVERED keeps {rule} with no reason')
print(f'    {len(cases)} cases, {len(covered)} of {len(entries)} rules covered, {len(uncovered)} held by another suite or unreached')
sys.exit(1 if bad else 0)
PY
echo "PASS refusal-corpus-v1"
