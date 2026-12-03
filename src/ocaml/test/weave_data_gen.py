"""Generated machines for the machine-data-v1 Weave tests: lawful ones, whose scrutinees tile exactly, and ones with one fault that
Scry accepts and Weave must refuse. A spec is the dict data_fixtures.source renders."""
import copy, random
from data_fixtures import source, lit, pick

NAMES = ['zulu', 'alpha', 'mike', 'bravo', 'yankee', 'delta']

def names(rng, n):
    # declared order differs from alphabetical order, so the order of writes in the IR (by name) is not the order of components
    return rng.sample(NAMES, n)

def small_comps(rng, W):
    comps = []
    ns = names(rng, rng.randint(1, 4))
    for n in ns:
        if rng.random() < .55: comps.append((n, ('u', rng.choice([0, 1, 2, 3, 4, 5]))))
        else: comps.append((n, ('enum', [f'v{j}' for j in range(rng.randint(1, 4))])))
    if W is not None: comps.append(('sym', ('u', 8 * W)))
    return comps

def big_comps(rng, W):
    ns = names(rng, rng.randint(1, 4))
    comps = [(n, ('u', rng.choice([8, 16, 32, 63, 64])) if rng.random() < .7 else ('enum', [f'v{j}' for j in range(rng.randint(1, 9))])) for n in ns]
    if W is not None: comps.append(('sym', ('u', 8 * W)))
    return comps

def count(ty): return 2 ** ty[1] if ty[0] == 'u' else len(ty[1])
def name(ty, v): return str(v) if ty[0] == 'u' else ty[1][v]

def partition(rng, ty, k):
    """assign the values of a component to k edges so that each edge has at least one value; small domains by sets, large by ranges"""
    n = count(ty)
    if n < k: return None
    if n <= 64:
        owner = list(range(k)) + [rng.randrange(k) for _ in range(n - k)]
        rng.shuffle(owner)
        return [('set', [name(ty, v) for v in range(n) if owner[v] == e]) for e in range(k)]
    cuts = set()
    while len(cuts) < k - 1: cuts.add(rng.randrange(1, n))
    cuts = sorted(cuts)
    bounds = [0] + cuts + [n]
    return [('range', str(bounds[e]), str(bounds[e + 1] - 1)) for e in range(k)]

def lawful(rng, small=True):
    W = rng.randint(0, 4) if rng.random() < .5 else None
    comps = small_comps(rng, W) if small else big_comps(rng, W)
    states = [f's{i}' for i in range(rng.randint(2, 4))]
    edges = []
    for i, s in enumerate(states):
        outs = [states[i + 1]] if i + 1 < len(states) else []
        reading = W is not None and rng.random() < .5
        # a back edge is a cycle, and a cycle must read a symbol: only a reading state may have one (fsm/rune-data-run-bound-v1)
        if i > 0 and reading and rng.random() < .3: outs.append(states[rng.randrange(i)])
        if not outs: continue
        labels = [None] * len(outs); onv = [None] * len(outs)
        if reading:
            labels = [('any',)] + [('end',)] * (len(outs) - 1)
        elif len(outs) > 1 or rng.random() < .5:
            cands = [(c, t) for c, t in comps if count(t) >= len(outs)]
            if cands:
                c, t = pick(rng, cands)
                parts = partition(rng, t, len(outs))
                onv = [(c, p) for p in parts]
            elif len(outs) > 1: outs = outs[:1]; labels = [None]; onv = [None]
        for k, to in enumerate(outs):
            nexts, used = [], set()
            for _ in range(rng.randint(0, 3)):
                c, ty = pick(rng, comps)
                if c in used: continue
                if c == 'sym' and not (labels[k] is not None and labels[k][0] != 'end'):
                    continue
                used.add(c)
                same = [d for d, t in comps if t == ty and d != c]
                r = rng.random()
                if labels[k] is not None and labels[k][0] != 'end' and ty == ('u', 8 * W) and r < .5: ex = ('symbol',)
                elif r < .6 or not same: ex = lit(rng, ty)
                else: ex = ('old', pick(rng, same))
                nexts.append((c, ex))
            edges.append(dict(frm=s, to=to, nexts=nexts, onvalue=onv[k], label=labels[k]))
    return dict(comps=comps, states=states, edges=edges, input=W)

def with_atoms(rng, spec):
    """add two u1 components and a u8 component and write some of them with catalogue atoms (the six single-result generators)"""
    sp = copy.deepcopy(spec)
    used = {c for c, _ in sp['comps']}
    if {'p1', 'p2', 'q8'} & used: return sp
    sp['comps'] = sp['comps'] + [('p1', ('u', 1)), ('p2', ('u', 1)), ('q8', ('u', 8))]
    bit = lambda: ('old', rng.choice(['p1', 'p2'])) if rng.random() < .7 else ('lit', str(rng.randrange(2)))
    byte = lambda: ('old', 'q8') if rng.random() < .6 else ('lit', str(rng.randrange(256)))
    for e in sp['edges']:
        if rng.random() < .35: continue
        taken = {c for c, _ in e['nexts']}
        for target in ('p1', 'p2'):
            if target in taken or rng.random() < .4: continue
            r = rng.random()
            sym = e.get('label') is not None and e['label'][0] in ('any', 'lit') and sp['input'] == 1
            if sym and r < .3: ex = ('atom', rng.choice(['eq8', 'lt8']), [('symbol',), byte()])
            elif r < .45: ex = ('atom', 'not1', [bit()])
            elif r < .65: ex = ('atom', rng.choice(['eq8', 'lt8']), [byte(), byte()])
            else: ex = ('atom', rng.choice(['and1', 'or1', 'xor1']), [bit(), bit()])
            e['nexts'].append((target, ex))
    return sp

WORD_ROTS = [2, 6, 7, 11, 13, 17, 18, 19, 22, 25]; WORD_SHIFTS = [3, 10]

def with_words(rng, spec):
    """add three u32 components and write some of them with the 32 bit word atoms of the catalogue (one entry per rotate and shift amount)"""
    sp = copy.deepcopy(spec)
    used = {c for c, _ in sp['comps']}
    if {'wa', 'wb', 'wc'} & used: return sp
    VB = ['vb0', 'vb1', 'vb2', 'vb3']
    if set(VB) & used: return sp
    sp['comps'] = sp['comps'] + [('wa', ('u', 32)), ('wb', ('u', 32)), ('wc', ('u', 32))] + [(v, ('u', 8)) for v in VB]
    word = lambda: ('view', list(VB)) if rng.random() < .25 else ('old', rng.choice(['wa', 'wb', 'wc'])) if rng.random() < .7 else ('lit', str(rng.choice([0, 1, 0xFFFF, 0x10000, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, rng.randrange(1 << 32)])))
    for e in sp['edges']:
        if rng.random() < .3: continue
        taken = {c for c, _ in e['nexts']}
        for v in VB:
            if rng.random() < .25: e['nexts'].append((v, ('lit', str(rng.randrange(256)))))
        taken = {c for c, _ in e['nexts']}
        for target in ('wa', 'wb', 'wc'):
            if target in taken or rng.random() < .35: continue
            r = rng.random()
            if r < .2: ex = ('atom', 'add32', [word(), word()])
            elif r < .4: ex = ('atom', rng.choice(['and32', 'xor32']), [word(), word()])
            elif r < .5: ex = ('atom', 'not32', [word()])
            elif r < .8: ex = ('atom', 'rotr32-%02d' % rng.choice(WORD_ROTS), [word()])
            else: ex = ('atom', 'shr32-%02d' % rng.choice(WORD_SHIFTS), [word()])
            e['nexts'].append((target, ex))
    return sp

def with_fault(rng, spec):
    """one fault that Scry accepts and Weave must refuse; returns (spec, name) or (spec, None) when it does not apply"""
    sp = copy.deepcopy(spec); edges = sp['edges']; comps = sp['comps']
    fault = rng.choice(['gap', 'overlap', 'two-edges-no-scrutinee', 'reading-literal-only', 'two-end-edges', 'wide-symbol', 'atom-write', 'literal-width', 'reading-end-only', 'atom-unknown', 'atom-width', 'atom-arity', 'atom-literal', 'atom-target', 'atom-unknown', 'compute-cycle', 'compute-cycle', 'view-duplicate', 'view-wide', 'view-narrow'])
    scr = [e for e in edges if e['onvalue'] is not None]
    if fault == 'gap':
        if not scr: return spec, None
        e = pick(rng, scr); c, st = e['onvalue']
        if st[0] == 'set' and len(st[1]) >= 2: e['onvalue'] = (c, ('set', st[1][:-1]))
        elif st[0] == 'range' and int(st[2]) > int(st[1]): e['onvalue'] = (c, ('range', st[1], str(int(st[2]) - 1)))
        else: return spec, None
    elif fault == 'overlap':
        if len(scr) < 2: return spec, None
        a, b = pick(rng, scr), pick(rng, scr)
        if a is b or a['frm'] != b['frm'] or a['onvalue'][0] != b['onvalue'][0]: return spec, None
        c, sa = a['onvalue']; _, sb = b['onvalue']
        if sa[0] == 'set' and sb[0] == 'set': b['onvalue'] = (c, ('set', sb[1] + [sa[1][0]]))
        elif sa[0] == 'range' and sb[0] == 'range': b['onvalue'] = (c, ('range', sa[1], sb[2]))
        else: return spec, None
    elif fault == 'two-edges-no-scrutinee':
        plain = [e for e in edges if e['onvalue'] is None and e.get('label') is None]
        if not plain: return spec, None
        e = pick(rng, plain); edges.append(dict(frm=e['frm'], to=e['to'], nexts=[], onvalue=None, label=None))
    elif fault == 'reading-literal-only':
        lab = [e for e in edges if e.get('label') is not None and e['label'][0] == 'any']
        if sp['input'] is None or sp['input'] < 1 or not lab: return spec, None
        e = pick(rng, lab); e['label'] = ('lit', sp['input'], '00' * sp['input'])
    elif fault == 'two-end-edges':
        ends = [e for e in edges if e.get('label') is not None and e['label'][0] == 'end']
        if not ends: return spec, None
        e = pick(rng, ends); edges.append(dict(frm=e['frm'], to=e['to'], nexts=[], onvalue=None, label=('end',)))
    elif fault == 'wide-symbol':
        if sp['input'] is None: return spec, None
        for e in edges: e['nexts'] = [n for n in e['nexts'] if n[1][0] != 'symbol']
        sp['comps'] = [x for x in comps if x[0] != 'sym']
        for e in edges: e['nexts'] = [n for n in e['nexts'] if n[0] != 'sym']
        sp['input'] = 9
        for e in edges:
            if e.get('label') is not None and e['label'][0] == 'lit': e['label'] = ('lit', 9, '00' * 9)
    elif fault == 'atom-write':
        e = pick(rng, edges); c, ty = pick(rng, comps)
        e['nexts'] = [n for n in e['nexts'] if n[0] != c] + [(c, ('atom', 'add16c', [('old', pick(rng, comps)[0]), ('lit', '1')]))]
    elif fault in ('atom-unknown', 'atom-width', 'atom-arity', 'atom-literal', 'atom-target'):
        e = pick(rng, edges); taken = {c for c, _ in e['nexts']}
        free = [c for c, _ in comps if c not in taken and c != 'sym']
        if not free: return spec, None
        t = pick(rng, free); names_ = [c for c, _ in comps if c != 'sym']
        e['nexts'] = [n for n in e['nexts'] if n[0] != t]
        if fault == 'atom-unknown': ex = ('atom', 'nosuch', [('lit', '1')])
        elif fault == 'atom-width': ex = ('atom', 'xor1', [('old', pick(rng, names_)), ('lit', '1')])
        elif fault == 'atom-arity': ex = ('atom', 'not1', [('lit', '1'), ('lit', '0')])
        elif fault == 'atom-literal': ex = ('atom', 'and1', [('lit', '2'), ('lit', '1')])
        else: ex = ('atom', 'eq8', [('lit', '1'), ('lit', '2')])
        e['nexts'].append((t, ex))
    elif fault in ('view-duplicate', 'view-wide', 'view-narrow'):
        uses = [o for e in edges for _, ex in e['nexts'] if ex[0] == 'atom' for o in ex[2] if o[0] == 'view']
        if not uses: return spec, None
        o = pick(rng, uses)
        if fault == 'view-duplicate': o[1][3] = o[1][0]
        elif fault == 'view-wide': o[1][rng.randrange(4)] = 'wa'
        else: o[1].pop()
    elif fault == 'compute-cycle':
        plain = [e for e in edges if e['onvalue'] is None and e.get('label') is None]
        if not plain: return spec, None
        e = pick(rng, plain); e['to'] = e['frm']
    elif fault == 'literal-width':
        lab = [e for e in edges if e.get('label') is not None and e['label'][0] in ('any',)]
        if sp['input'] is None or sp['input'] < 2 or not lab: return spec, None
        e = pick(rng, lab); e['label'] = ('lit', sp['input'] - 1, '00' * (sp['input'] - 1))
    elif fault == 'reading-end-only':
        ends = [e for e in edges if e.get('label') is not None and e['label'][0] == 'end']
        anys = [e for e in edges if e.get('label') is not None and e['label'][0] in ('any', 'lit')]
        if not ends or not anys: return spec, None
        e = pick(rng, anys); sp['edges'] = [x for x in edges if x is not e]
    return sp, fault
