"""The law of admission as a property, for compositions (req/admission-and-oracle-roadmap-v1.md, step 5a): take the cascade composition, change it by one random edit of its text, and ask Scry.
  1. Scry refuses with a rule (rule=NAME;kind=N) or admits; no refusal is without a rule, and none is a crash.
  2. What Scry admits, Weave under machine-compose-v1 binds, with the stage objects: Weave refuses it only for what the source alone cannot decide: the plans of the stages, or the machine that a stage object is
     (the objects are not part of the source); the independent reference (compose_ref.py) must refuse the first kind too, and its reason is listed; any other refusal, and any crash, is a gap of Scry.
The edits are those of admission_property.py (a token deleted, doubled, swapped, a number replaced, a name replaced, a clause dropped), and the names that are renamed everywhere keep the verdict.
"""
import os, re, random, subprocess, sys, shutil
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
from admission_property import TOKEN
import compose_ref as cr

root = os.path.abspath(os.path.join(here, '..', '..', '..'))
# the reasons of the reference for what Weave refuses and Scry admits today; the list may only shrink. The first two follow from the bounds that the source declares whenever every run it reads declares one
# (the cut of a product against the bound of its stream, a slice against the bound of its operand), so Scry can decide them, and the work is the evaluation of the bound of an expression in Scry; the third needs the plans of the stages.
KNOWN = {'a stream longer than cut * max': 'decidable from declared bounds', 'slice outside its bytes': 'decidable from declared bounds', 'an instance wider than the stage': 'needs the plans'}
STAGE_MACHINES = {'frame': 'container-frame-v1', 'body': 'container-body-v1', 'hash': 'sha256-stream-v1', 'sig': 'container-sig-v1'}
def sh(*a): return subprocess.run(list(a), capture_output=True)

def edits(rng, text):
    toks = TOKEN.findall(text)
    if rng.random() < 0.25:
        names = sorted({t for t in toks if re.fullmatch(r'tags|body0|body1|digest|hashes|sigout|fnum|bnum|snum|pump|identity', t)})
        old = rng.choice(names); new = old + 'x'
        return ' '.join(new if t == old else t for t in toks) + '\n', True
    k = rng.choice([0, 1, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5])
    i = rng.randrange(len(toks))
    if k == 0: out = toks[:i] + toks[i + 1:]
    elif k == 1: out = toks[:i + 1] + toks[i:]
    elif k == 2 and i + 1 < len(toks): out = toks[:i] + [toks[i + 1], toks[i]] + toks[i + 2:]
    elif k == 3:
        nums = [j for j, t in enumerate(toks) if t.isdigit()]
        j = rng.choice(nums); out = toks[:j] + [str(rng.choice([0, 1, 2, 7, 8, 9, 16, 255, 256, 65535, 65536]))] + toks[j + 1:]
    elif k == 4:
        names = sorted({t for t in toks if re.fullmatch(r'[a-z][a-z0-9-]*', t)})
        j = rng.choice([j for j, t in enumerate(toks) if t in names]); out = toks[:j] + [rng.choice(names)] + toks[j + 1:]
    else:
        opens = [j for j, t in enumerate(toks) if t == '(' and j > 0]
        j = rng.choice(opens); d = 0
        for e in range(j, len(toks)):
            d += (toks[e] == '(') - (toks[e] == ')')
            if d == 0: break
        out = toks[:j] + toks[e + 1:]
    return ' '.join(out) + '\n', False

def setup(rune, work):
    def config(name):
        out = os.path.join(work, name + '.rune.ir')
        assert sh(rune, 'scry', os.path.join(root, 'fsm', name), '-o', out).returncode == 0, name
        return out
    cat, rec = config('rune-lowering-catalogue-v1.config.rune'), config('rune-atom-receipts-v1.config.rune')
    def stage_obj(base, entry):
        d = os.path.join(work, 'st-' + entry); os.makedirs(d)
        s = os.path.join(d, base.replace('rune-', '') + '.machine.rune'); open(s, 'w').write(open(os.path.join(root, 'fsm', base + '.machine.rune')).read())
        ir, obj = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj')
        assert sh(rune, 'scry', s, '-o', ir).returncode == 0 and sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', entry, '--catalogue', cat, '--receipts', rec, '--lowering', 'aarch64', ir, '-o', obj).returncode == 0, base
        return obj
    return {'frame': stage_obj('rune-container-frame-v1', 'container-frame-v1'), 'body': stage_obj('rune-container-body-v1', 'container-body-v1'),
            'hash': stage_obj('rune-sha256-stream-v1', 'sha256-stream-v1'), 'sig': stage_obj('rune-container-sig-v1', 'container-sig-v1')}

def run(rune, work, n, seed, objs):
    plans = {l: cr.Stage(rune, o).plan for l, o in objs.items()}
    rng = random.Random(seed)
    base = open(os.path.join(here, 'fixtures', 'compose', 'container-cascade-v1.composition.rune')).read()
    stats = dict(cases=0, refused=0, admitted=0, woven=0, plans=0); bad = []; unnamed = {}; plan_rules = {}
    for case in range(n):
        src, keeps = edits(rng, base)
        if src == base: continue
        stats['cases'] += 1
        d = os.path.join(work, 'p'); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
        p = os.path.join(d, 'c.composition.rune'); open(p, 'w').write(src)
        r = sh(rune, 'scry', p, '-o', p + '.ir')
        err = r.stderr.decode('utf-8', 'replace')
        if r.returncode != 0:
            stats['refused'] += 1
            if keeps: bad.append(('a rename that keeps the meaning is refused', seed, case, err[:80]))
            if not re.search(r'rule=[a-z0-9-]+;[a-z]+=\d+', err): unnamed.setdefault(err.strip()[:80], (case, src))
            continue
        stats['admitted'] += 1
        m = re.search(r'\(\s*composition\s+(\S+)', src)
        if not m: bad.append(('Scry admits a source that is no composition', seed, case, src[:80])); continue
        name = m.group(1)
        args = [rune, 'weave', '--profile', 'machine-compose-v1', '--entry', name]
        for l, o in objs.items(): args += ['--stage', f'{l}={o}']
        w = sh(*args, p + '.ir', '-o', p + '.obj')
        werr = w.stderr.decode('utf-8', 'replace')
        if w.returncode == 0: stats['woven'] += 1; continue
        if 'Fatal error' in werr or 'xception' in werr: bad.append(('Weave stopped on an exception', seed, case, werr[:80], src)); continue
        stats['plans'] += 1
        # the refusal of Weave is a 407-byte receipt on stderr: 8 magic, 2 version, nine digests, four 8-byte counters, one result byte, then the ordinal (u16)
        rc = w.stderr
        key = 'ordinal=%d' % int.from_bytes(rc[331:333], 'big') if len(rc) == 407 and rc[:8] == b'RUNEWR01' else 'no receipt: ' + werr[:60]
        # a stage that names another machine than the object supplied for its label is a fact of the binding (the objects are not in the source), not a rule of the language
        declared = dict(re.findall(r'\(\s*stage\s+(\S+)\s+(\S+)\s*\)', src))
        if any(declared.get(l) != m for l, m in STAGE_MACHINES.items()) or set(declared) - set(STAGE_MACHINES):
            plan_rules.setdefault('BINDING: a stage names a machine other than its object', (seed, case, src)); continue
        # the reference, which derives the verdict independently from the same plans, must refuse too, and its reason names the class
        try: cr.Composition(src).certificate(plans); why = None
        except cr.Refusal as e: why = re.sub(r'\d+', 'N', str(e))
        if why is None: bad.append(('Weave refuses what the reference admits', seed, case, key, src)); continue
        plan_rules.setdefault(why, (seed, case, src))
    return stats, bad, unnamed, plan_rules

if __name__ == '__main__':
    rune, work, n = sys.argv[1], sys.argv[2], int(sys.argv[3])
    seeds = [int(x) for x in sys.argv[4].split(',')]
    shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
    objs = setup(rune, work)
    tot = dict(cases=0, refused=0, admitted=0, woven=0, plans=0); bad = []; unnamed = {}; rules = {}
    for seed in seeds:
        stats, b, u, pr = run(rune, work, n, seed, objs)
        for k in tot: tot[k] += stats[k]
        bad += b
        for k, v in u.items(): unnamed.setdefault(k, (seed,) + v)
        for k, v in pr.items(): rules.setdefault(k, v)
    print(tot)
    print('refusals without a rule:', sorted(unnamed))
    print('Weave refusals of an admitted composition:'); [print('  ' + k) for k in sorted(rules)]
    for k in sorted(unnamed): bad.append(('a refusal of Scry without a rule', k))
    for k in sorted(set(rules) - set(KNOWN) - {'BINDING: a stage names a machine other than its object'}): bad.append(('a refusal of Weave that is not on the list of known classes', k, rules[k][2][:100]))
    if tot['admitted'] < int(os.environ.get('MIN_ADMITTED', '20')): bad.append(('too few admitted compositions for the property to mean anything', tot['admitted']))
    for b in bad[:5]: print('  ' + repr(b[:4]))
    sys.exit(1 if bad else 0)
