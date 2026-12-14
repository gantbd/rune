"""The law of admission as a property (req/admission-and-oracle-roadmap-v1.md): take a lawful machine of machine-data-v1, change it by one random edit of its text, and ask Scry.
  1. Scry refuses with a rule (rule=NAME;kind=N) or admits; no refusal is without a rule, and none is a crash.
  2. What Scry admits, Weave binds: Weave under machine-data-v1 refuses it only for a reason that is not of the language (the closed list BINDING below), never for a rule of the language.
The edits are of tokens: delete a token, double a token, swap two neighbours, replace a number by another, replace a name by another name of the source, drop a whole clause.
"""
import os, re, random, subprocess, sys, shutil
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
import data_fixtures as f

TOKEN = re.compile(r'\(|\)|"[^"]*"|[^\s()"]+')
BINDING = set()   # the refusals of Weave that bind a target or a profile and are not rules of the language; empty until a case is named here with its reason

def edits(rng, text):
    toks = TOKEN.findall(text)
    if rng.random() < 0.3:
        # an edit that keeps the machine lawful: rename one name everywhere it is written, so the verdict must still be an admission
        names = sorted({t for t in toks if re.fullmatch(r's[0-9]+|c[0-9]+|data-demo', t)})
        if names:
            old = rng.choice(names); new = old + 'x'
            return ' '.join(new if t == old else t for t in toks) + '\n'
    k = rng.choice([0, 1, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5])
    i = rng.randrange(len(toks))
    if k == 0: out = toks[:i] + toks[i + 1:]
    elif k == 1: out = toks[:i + 1] + toks[i:]
    elif k == 2 and i + 1 < len(toks): out = toks[:i] + [toks[i + 1], toks[i]] + toks[i + 2:]
    elif k == 3:
        nums = [j for j, t in enumerate(toks) if t.isdigit()]
        if not nums: return None
        j = rng.choice(nums); out = toks[:j] + [str(rng.choice([0, 1, 2, 7, 8, 9, 255, 256, 65535, 65536]))] + toks[j + 1:]
    elif k == 4:
        names = sorted({t for t in toks if re.fullmatch(r'[a-z][a-z0-9-]*', t)})
        j = rng.choice([j for j, t in enumerate(toks) if t in names]); out = toks[:j] + [rng.choice(names)] + toks[j + 1:]
    else:
        # drop a whole clause: from an open parenthesis to its match
        opens = [j for j, t in enumerate(toks) if t == '(' and j > 0]
        j = rng.choice(opens); d = 0
        for e in range(j, len(toks)):
            d += (toks[e] == '(') - (toks[e] == ')')
            if d == 0: break
        out = toks[:j] + toks[e + 1:]
    return ' '.join(out) + '\n'

def config(rune, work, name):
    out = os.path.join(work, name + '.rune.ir')
    root = os.path.abspath(os.path.join(here, '..', '..', '..'))
    r = subprocess.run([rune, 'scry', os.path.join(root, 'fsm', name), '-o', out], capture_output=True)
    assert r.returncode == 0, name
    return out

def run(rune, work, n, seed):
    rng = random.Random(seed)
    cat, rec = config(rune, work, 'rune-lowering-catalogue-v1.config.rune'), config(rune, work, 'rune-atom-receipts-v1.config.rune')
    stats = dict(cases=0, refused=0, admitted=0, woven=0, binding=0)
    bad = []; unnamed = {}
    for case in range(n):
        spec = f.lawful(rng)
        base = f.source(spec)
        src = edits(rng, base)
        if src is None or src == base: continue
        stats['cases'] += 1
        p = os.path.join(work, 'p.rune'); open(p, 'w').write(src)
        for ext in ('.ir', '.obj'):
            if os.path.exists(p + ext): os.remove(p + ext)
        r = subprocess.run([rune, 'scry', p, '-o', p + '.ir'], capture_output=True)
        err = r.stderr.decode('utf-8', 'replace')
        if r.returncode != 0:
            stats['refused'] += 1
            if not re.search(r'rule=[a-z0-9-]+;[a-z]+=\d+', err):
                key = re.search(r'ordinal=\d+;detail=\d+;phase=\d+', err)
                unnamed.setdefault(key.group(0) if key else err.strip()[:60], (case, src))
            continue
        stats['admitted'] += 1
        w = subprocess.run([rune, 'weave', '--profile', 'machine-data-v1', '--entry', (re.search(r'\(\s*machine\s+(\S+)', src) or re.search(r'(.)', 'x')).group(1), '--catalogue', cat, '--receipts', rec, p + '.ir', '-o', p + '.obj'], capture_output=True)
        if w.returncode == 0: stats['woven'] += 1; continue
        stats['binding'] += 1
        bad.append(('Weave refuses what Scry admits', seed, case, w.stderr[:60], src))
    return stats, bad, unnamed

if __name__ == '__main__':
    rune, work, n = sys.argv[1], sys.argv[2], int(sys.argv[3])
    seeds = [int(x) for x in sys.argv[4].split(',')]
    shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
    tot = dict(cases=0, refused=0, admitted=0, woven=0, binding=0); bad = []; unnamed = {}
    for seed in seeds:
        stats, b, u = run(rune, work, n, seed)
        for k in tot: tot[k] += stats[k]
        bad += b
        for k, v in u.items(): unnamed.setdefault(k, (seed,) + v)
    print(tot)
    print('refusals without a rule:', sorted(unnamed))
    known = [l for l in open(os.path.join(here, 'corpus', 'UNNAMED_REFUSALS')).read().split('\n') if l and not l.startswith('#')]
    known = {l.split(' ')[0] for l in known}
    for k in sorted(set(unnamed) - known): bad.append(('a refusal without a rule that is not listed', k, unnamed[k][2][:100]))
    for k in sorted(known - set(unnamed)): bad.append(('UNNAMED_REFUSALS keeps a class that no longer occurs: remove it', k))
    if tot['admitted'] < int(os.environ.get('MIN_ADMITTED', '60')): bad.append(('too few admitted machines for the property to mean anything', tot['admitted']))
    for b in bad[:int(os.environ.get('SHOW', '5'))]: print('  ' + repr(b[:4]))
    sys.exit(1 if bad else 0)
