#!/usr/bin/env python3
"""An independent reader and printer for the refusal report (req/admission-and-oracle-roadmap-v1.md).

For every case of the refusal corpus: the report that `rune scry --format rune` prints (a) is byte-identical to what Scry itself prints,
(b) is read here by a reader of its own and says exactly what the .expect file says (rules, subjects, facts, causes, order),
(c) names the sha256 of the very bytes of the source, (d) is printed again here, byte for byte, from what was read, and (e) is admitted by Scry as a
report. A source Scry admits has a report with no fault. Exit 0 when all hold; the caller passes the corpus filter in CORPUS_FILTER.
"""
import hashlib, os, re, subprocess, sys, tempfile

rune, scry, corpus = sys.argv[1:4]
filt = os.environ.get('CORPUS_FILTER', '')
bad = 0
quick = os.environ.get('QUICK') == '1'

def note(m):
    global bad
    bad += 1
    print('  FAIL ' + m, file=sys.stderr)
    if quick:
        sys.exit(1)

def read(text):
    """The reader: a report is (refusal-report NAME (rosetta ...) (source-sha256 H) (fault ...)...)."""
    toks = re.findall(r'\(|\)|"(?:[^"\\]|\\.)*"|[^\s()"]+', text)
    pos = 0
    def parse():
        nonlocal pos
        t = toks[pos]; pos += 1
        if t == '(':
            out = []
            while toks[pos] != ')':
                out.append(parse())
            pos += 1
            return out
        return t
    tree = parse()
    assert pos == len(toks), 'trailing tokens'
    return tree

def faults_of(tree):
    out = []
    digest = None
    for clause in tree[2:]:
        if clause[0] == 'source-sha256':
            digest = clause[1]
        elif clause[0] == 'fault':
            d = {c[0]: c[1:] for c in clause[1:]}
            out.append((d['rule'][0], d['subject'][0], d['subject'][1], d['facts'], d['at'], d.get('after', [])))
    return digest, out

ROSETTA = ('(rosetta (intent "report the faults of one source") (values exact-input) (outcomes "every fault of the source, each with its rule") (who "scry") '
           '(what "one report") (when "after the source is checked") (where "the source") (why "an agent reads the faults as Rune") (how "closed fault records") '
           '(extent "one source") (examples "report"))')

def atom(a):
    return a if re.fullmatch(r'[A-Za-z0-9_.:/-]+', a) else '"' + a.replace('\\', '\\\\').replace('"', '\\"') + '"'

def print_report(digest, faults):
    lines = ['(refusal-report report', '  ' + ROSETTA, f'  (source-sha256 {digest})']
    for rule, kind, ix, facts, at, after in faults:
        s = f'  (fault (rule {rule}) (subject {kind} {ix}) (facts' + ''.join(' ' + atom(f) for f in facts) + f') (at {at[0]} {at[1]})'
        if after:
            s += ' (after ' + ' '.join(after) + ')'
        lines.append(s + ')')
    return '\n'.join(lines) + ')\n'

def sortkey(f):
    return (0 if not f[5] else 1, int(f[4][0]), int(f[4][1]), f[0])

names = sorted(f[:-7] for f in os.listdir(corpus) if f.endswith('.expect') and filt in f)
checked = 0
with tempfile.TemporaryDirectory() as tmp:
    for name in names:
        src = os.path.join(corpus, name + '.rune')
        raw = open(src, 'rb').read()
        a = subprocess.run([rune, 'scry', '--format', 'rune', src], capture_output=True)
        b = subprocess.run([scry, '--format', 'rune', src], capture_output=True)
        if a.stdout != b.stdout or a.returncode != b.returncode:
            note(f'{name}: the front door and Scry print different reports'); continue
        plain = subprocess.run([scry, src], capture_output=True)
        if a.returncode == 0 or a.returncode != plain.returncode:
            note(f'{name}: exit {a.returncode}, the plain refusal exits {plain.returncode}'); continue
        text = a.stdout.decode()
        try:
            digest, faults = faults_of(read(text))
        except Exception as e:
            note(f'{name}: the report does not read ({e})'); continue
        want = []
        for line in open(os.path.join(corpus, name + '.expect')).read().splitlines():
            m = re.fullmatch(r'rule=(\S+) subject=(\S+?)=(\d+) facts=(\S*)(?: after=(\S+))?', line)
            want.append((m.group(1), m.group(2), m.group(3), [x for x in m.group(4).split(',') if x], m.group(5).split(',') if m.group(5) else []))
        got = [(r, k, ix, f, a_) for r, k, ix, f, at, a_ in faults]
        if got != want:
            note(f'{name}: the report says {got}, the corpus says {want}'); continue
        if digest != hashlib.sha256(raw).hexdigest():
            note(f'{name}: the digest is not the digest of the source'); continue
        if print_report(digest, faults) != text:
            note(f'{name}: the report is not the printing of what it says'); continue
        if faults[1:] and [sortkey(f) for f in faults[1:]] != sorted(sortkey(f) for f in faults[1:]):
            note(f'{name}: the faults after the first are out of order'); continue
        path = os.path.join(tmp, name + '.refusal-report.rune')
        open(path, 'w').write(text)
        r = subprocess.run([rune, 'scry', path, '-o', os.path.join(tmp, name + '.rune.ir')], capture_output=True, text=True)
        if r.returncode != 0:
            note(f'{name}: Scry refuses its own report: {r.stderr.strip()[:160]}'); continue
        checked += 1
    # a source Scry admits has a report with no fault, and exit 0
    good = os.path.join(os.path.dirname(corpus), '..', 'fixtures', 'semantic-effects', 'valid.machine.rune')
    r = subprocess.run([rune, 'scry', '--format', 'rune', good], capture_output=True, text=True)
    try:
        digest, faults = faults_of(read(r.stdout))
        if r.returncode != 0 or faults or print_report(digest, faults) != r.stdout:
            note('an admitted source has no empty report')
    except Exception as e:
        note(f'an admitted source has no readable report ({e})')
print(f'  {checked} reports read, printed again and admitted' if not bad else '')
sys.exit(1 if bad else 0)
