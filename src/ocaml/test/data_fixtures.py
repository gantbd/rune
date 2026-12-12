"""Sources and generated specs for the data-forms tests (the oracle is data_oracle.py)."""
import random
from expand_fixtures import rosetta

def render_expr(ex):
    if ex[0] == 'lit': return ex[1]
    if ex[0] == 'old': return f'(old {ex[1]})'
    if ex[0] == 'symbol': return '(symbol)'
    if ex[0] == 'byte': return f'(byte {ex[1]} {ex[2]})'
    if ex[0] == 'view': return '(view ' + ' '.join(ex[1]) + ')'
    if ex[0] == 'atom': return '(atom ' + ex[1] + ''.join(' ' + render_expr(o) for o in ex[2]) + ')'
    return '(frob 1)'                                         # ('other',)

def render_set(st):
    if st[0] == 'set': return '(set' + ''.join(' ' + v for v in st[1]) + ')'
    if st[0] == 'range': return f'(range {st[1]} {st[2]})'
    return '(junk 1)'

def render_ty(ty):
    return f'(u {ty[1]})' if ty[0] == 'u' else '(enum' + ''.join(' ' + v for v in ty[1]) + ')'

def source(spec, name='data-demo'):
    out = [f'(machine {name}', f'  {rosetta(chr(34) + "hold generated data" + chr(34))}', f'  (initial {spec["states"][0]})']
    if spec.get('input') is not None:
        W = spec['input']
        out += [f'  (input-symbol word (bytes {W}))', '  (input-stream (vector 8 word))', f'  (input-cost (on-symbol {1 + W}) (on-end 1) (transition 1) (emit 1))']
    for c, ty in spec['comps']: out.append(f'  (component {c} {render_ty(ty)})')
    for s in spec['states']: out.append(f'  (state {s} {rosetta(chr(34) + "state " + s + chr(34))})')
    for i, e in enumerate(spec['edges']):
        body = ''
        lab = e.get('label')
        if lab is not None:
            body += {'any': ' (on-symbol word any)', 'end': ' (on-end)'}.get(lab[0]) or f' (on-symbol word {lab[1]}:{lab[2]})'
        if e['onvalue'] is not None: body += f' (on-value {e["onvalue"][0]} {render_set(e["onvalue"][1])})'
        if e.get('onvalue2') is not None: body += f' (on-value {e["onvalue2"][0]} {render_set(e["onvalue2"][1])})'
        for c, ex in e['nexts']: body += f' (next {c} {render_expr(ex)})'
        if e.get('output') is not None: body += ' (output' + ''.join(' ' + render_expr(b) for b in e['output']) + ')'
        if e.get('output2'): body += ' (output 1)'
        out.append(f'  (edge (from {e["frm"]}) (to {e["to"]}) {rosetta(chr(34) + "edge " + str(i) + chr(34))}{body})')
    return '\n'.join(out) + ')\n'

def lit(rng, ty):
    if ty[0] == 'u': return ('lit', str(rng.choice([0, 1, rng.randrange(2 ** ty[1]), 2 ** ty[1] - 1])))
    return ('lit', rng.choice(ty[1]))

def partition(rng, ty, k):
    """the cases of k edges that tile the whole range of a component of type ty: lists of (kind, values) in order, or None when the type has fewer than k values"""
    if ty[0] == 'enum':
        names = list(ty[1])
        if len(names) < k: return None
        rng.shuffle(names)
        cuts = sorted(rng.sample(range(1, len(names)), k - 1)) if k > 1 else []
        parts = [names[a:b] for a, b in zip([0] + cuts, cuts + [len(names)])]
        return [('set', p) for p in parts]
    top = 2 ** ty[1] - 1
    if top + 1 < k: return None
    cuts = set()
    while len(cuts) < k - 1: cuts.add(rng.choice([1, top, rng.randrange(1, top + 1)]) if top >= 1 else 1)
    cuts = sorted(cuts)
    bounds = [0] + cuts + [top + 1]
    out = []
    for a, b in zip(bounds, bounds[1:]):
        out.append(('range', str(a), str(b - 1)) if rng.random() < .6 or b - a > 1 else ('set', [str(a)]))
    return out

def lawful(rng):
    """a random lawful spec, lawful for Scry as a whole (fsm/rune-scry-data-admission-v1): components of random types, a chain of states, edges with writes,
    and for every state either one edge, or edges whose cases tile the whole range of one component; a reading state has one (on-symbol any) edge and at most
    one end edge, and only a reading state may lead back, so no chain of edges that read no symbol is a cycle"""
    comps = []
    for i in range(rng.randint(1, 4)):
        comps.append((f'c{i}', ('u', rng.choice([0, 1, 3, 8, 16, 32, 63, 64])) if rng.random() < .6 else ('enum', [f'v{j}' for j in range(rng.randint(1, 4))])))
    W = rng.randint(0, 8) if rng.random() < .5 else None
    if W is not None: comps.append(('sym', ('u', 8 * W)))
    states = [f's{i}' for i in range(rng.randint(2, 4))]
    edges = []
    for i, s in enumerate(states):
        forward = [states[i + 1]] if i + 1 < len(states) else []
        reading = W is not None and bool(forward) and rng.random() < .5
        outs = list(forward)
        if i + 2 < len(states) and rng.random() < .3 and not reading: outs.append(states[rng.randrange(i + 1, len(states))])
        scrut, parts = None, None
        if not reading and len(outs) > 1:
            cands = [c for c in comps if partition(rng, c[1], len(outs)) is not None]
            if not cands: outs = outs[:1]
            else:
                scrut = rng.choice(cands); parts = partition(rng, scrut[1], len(outs))
        elif not reading and outs and rng.random() < .4:
            scrut = rng.choice(comps); parts = partition(rng, scrut[1], 1)
        for k, to in enumerate(outs):
            nexts, used = [], set()
            for _ in range(rng.randint(0, 3)):
                c, ty = rng.choice(comps)
                if c in used: continue
                used.add(c)
                kind = rng.random()
                same = [d for d, t in comps if t == ty and d != c]
                if reading and ty == ('u', 8 * W) and kind < .5: ex = ('symbol',)
                elif kind < .5: ex = lit(rng, ty)
                elif kind < .7 and same: ex = ('old', rng.choice(same))
                elif ty == ('u', 32):
                    # an atom of the closed catalogue, used as its signature says (Scry reads the catalogue: add32 is u32 u32 to u32)
                    ops = [('old', c), ('lit', str(rng.randrange(100)))]
                    if reading and W == 4 and rng.random() < .5: ops[0] = ('symbol',)
                    ex = ('atom', 'add32', ops)
                elif ty == ('u', 1): ex = ('atom', 'not1', [('old', c)])
                else: ex = lit(rng, ty)
                nexts.append((c, ex))
            ov = None
            if scrut is not None: ov = (scrut[0], parts[k])
            edges.append(dict(frm=s, to=to, nexts=nexts, onvalue=ov, label=('any',) if reading else None))
        if reading and rng.random() < .4:
            edges.append(dict(frm=s, to=states[-1] if i + 1 < len(states) and rng.random() < .5 else states[rng.randrange(i + 1)], nexts=[], onvalue=None, label=('end',)))
    return dict(comps=comps, states=states, edges=edges, input=W)

def pick(rng, xs): return xs[rng.randrange(len(xs))]

def with_output(rng, spec):
    """declare bytes on some edges: a literal, the old value of a u8 component, or the one byte symbol; an output writes nothing"""
    import copy
    sp = copy.deepcopy(spec)
    if 'ob' not in {c for c, _ in sp['comps']}: sp['comps'] = sp['comps'] + [('ob', ('u', 8))]
    for e in sp['edges']:
        if rng.random() < .4: continue
        lab = e.get('label')
        bs = []
        for _ in range(rng.randint(1, 4)):
            r = rng.random()
            if r < .45: bs.append(('lit', str(rng.choice([0, 10, 255, rng.randrange(256)]))))
            elif r < .8: bs.append(('old', 'ob'))
            elif sp.get('input') == 1 and lab is not None and lab[0] in ('lit', 'any'): bs.append(('symbol',))
            else: bs.append(('lit', '65'))
        e['output'] = bs
        if rng.random() < .5 and not any(c == 'ob' for c, _ in e['nexts']): e['nexts'] = e['nexts'] + [('ob', ('lit', str(rng.randrange(256))))]
    return sp

def with_bytes(rng, spec):
    """select bytes of whole-byte components on some edges, (byte K C) from the most significant, appended to the bytes the edge already declares;
    some edges also write the component they select, so the selection must read the old value"""
    import copy
    sp = copy.deepcopy(spec)
    widths = {'ow': 16, 'od': 32, 'oq': 64, 'ob': 8}
    have = {c for c, _ in sp['comps']}
    for c, n in widths.items():
        if c not in have: sp['comps'] = sp['comps'] + [(c, ('u', n))]
    for e in sp['edges']:
        if rng.random() < .45: continue
        bs = list(e.get('output') or [])
        for _ in range(rng.randint(1, 8)):
            c = rng.choice(['ow', 'od', 'oq', 'ob'])
            bs.append(('byte', rng.randrange(widths[c] // 8), c))
        e['output'] = bs[:32]
        if rng.random() < .5:
            c = rng.choice(['ow', 'od', 'oq'])
            if not any(x == c for x, _ in e['nexts']): e['nexts'] = e['nexts'] + [(c, ('lit', str(rng.randrange(2 ** min(widths[c], 62)))))]
    return sp

def with_byte_fault(rng, spec):
    """one fault of a byte selection on a lawful spec; returns (spec, name)"""
    import copy
    sp = copy.deepcopy(spec)
    e = pick(rng, sp['edges'])
    fault = rng.choice(['byte-type-width', 'byte-type-enum', 'byte-position-high', 'byte-position-form', 'byte-undeclared'])
    have = {c for c, _ in sp['comps']}
    if fault == 'byte-type-width':
        if 'ow12' not in have: sp['comps'] = sp['comps'] + [('ow12', ('u', 12))]
        e['output'] = [('byte', 0, 'ow12')]
    elif fault == 'byte-type-enum':
        if 'oe' not in have: sp['comps'] = sp['comps'] + [('oe', ('enum', ['a', 'b']))]
        e['output'] = [('byte', 0, 'oe')]
    elif fault == 'byte-position-high':
        if 'od' not in have: sp['comps'] = sp['comps'] + [('od', ('u', 32))]
        e['output'] = [('byte', rng.choice([4, 5, 9]), 'od')]
    elif fault == 'byte-position-form':
        if 'od' not in have: sp['comps'] = sp['comps'] + [('od', ('u', 32))]
        e['output'] = [('byte', 'x', 'od')]
    elif fault == 'byte-undeclared':
        e['output'] = [('byte', 0, 'nowhere')]
    return sp, fault

def with_output_fault(rng, spec):
    """one fault of the output clause on a lawful spec that already has components; returns (spec, name)"""
    import copy
    sp = copy.deepcopy(spec)
    e = pick(rng, sp['edges'])
    fault = rng.choice(['output-empty', 'output-byte', 'output-byte-form', 'output-old-type', 'output-undeclared', 'output-symbol-width', 'output-symbol-none', 'two-output'])
    if fault == 'output-empty': e['output'] = []
    elif fault == 'output-byte': e['output'] = [('lit', rng.choice(['256', '1000', 'abc']))]
    elif fault == 'output-byte-form': e['output'] = [('other',)]
    elif fault == 'output-old-type':
        if 'ow' not in {c for c, _ in sp['comps']}: sp['comps'] = sp['comps'] + [('ow', ('u', 16))]
        e['output'] = [('old', 'ow')]
    elif fault == 'output-undeclared': e['output'] = [('old', 'nowhere')]
    elif fault == 'output-symbol-width':
        lab = [x for x in sp['edges'] if x.get('label') is not None and x['label'][0] in ('lit', 'any')]
        if sp.get('input') is None or sp['input'] == 1 or sp['input'] > 8 or not lab: return spec, None
        pick(rng, lab)['output'] = [('symbol',)]
    elif fault == 'output-symbol-none':
        e['output'] = [('symbol',)]
        if sp.get('input') is None: pass
    elif fault == 'two-output':
        e['output'] = [('lit', '1')]; e['output2'] = True
    return sp, fault

def with_fault(rng, spec):
    """one random fault on a copy of a lawful spec; returns (spec, name)"""
    import copy
    sp = copy.deepcopy(spec)
    comps, edges = sp['comps'], sp['edges']
    fault = rng.choice(['comp-dup', 'comp-u', 'enum-empty', 'enum-int', 'enum-dup', 'name-clash', 'undeclared-next', 'undeclared-old',
                        'written-twice', 'next-range', 'keep', 'copy-type', 'symbol', 'atom-nested', 'atom-noop', 'atom-name',
                        'operand-literal', 'operand-form', 'next-form', 'set-empty', 'scrut-range', 'set-dup', 'range-range',
                        'range-order', 'range-enum', 'scrut-form', 'mixed', 'two-comps', 'two-onvalue',
                        'label-no-input', 'symbol-no-input', 'symbol-no-label', 'symbol-width', 'symbol-type', 'edge-two-scrut',
                        'scrut-mix', 'label-mixed', 'any-overlap', 'lit-width'])
    e = pick(rng, edges)
    c, ty = pick(rng, comps)
    def add_next(ex, comp=None):
        e['nexts'] = [n for n in e['nexts'] if n[0] != (comp or c)] + [((comp or c), ex)]
    if fault == 'comp-dup': comps.append(pick(rng, comps))
    elif fault == 'comp-u': comps.append(('bad', ('u', rng.choice([65, 100]))))
    elif fault == 'enum-empty': comps.append(('bad', ('enum', [])))
    elif fault == 'enum-int': comps.append(('bad', ('enum', ['a', '7'])))
    elif fault == 'enum-dup': comps.append(('bad', ('enum', ['a', 'a'])))
    elif fault == 'name-clash': comps.append((sp['states'][0], ('u', 1)))
    elif fault == 'undeclared-next': e['nexts'].append(('nowhere', ('lit', '1')))
    elif fault == 'undeclared-old': add_next(('old', 'nowhere'))
    elif fault == 'written-twice': e['nexts'] += [(c, lit(rng, ty)), (c, lit(rng, ty))]; e['nexts'] = [n for n in e['nexts'] if n[0] != c] + [(c, lit(rng, ty)), (c, lit(rng, ty))]
    elif fault == 'next-range':
        add_next(('lit', str(2 ** ty[1])) if ty[0] == 'u' else ('lit', 'zzz'))
    elif fault == 'keep': add_next(('old', c))
    elif fault == 'copy-type':
        other = [d for d, t in comps if t != ty]
        if not other: return spec, None
        add_next(('old', pick(rng, other)))
    elif fault == 'symbol': add_next(('symbol',))
    elif fault == 'atom-nested': add_next(('atom', 'x', [('atom', 'y', [('lit', '1')])]))
    elif fault == 'atom-noop': add_next(('atom', 'x', []))
    elif fault == 'atom-name': add_next(('atom', '5', [('lit', '1')]))
    elif fault == 'operand-literal': add_next(('atom', 'x', [('lit', 'abc')]))
    elif fault == 'operand-form': add_next(('atom', 'x', [('other',)]))
    elif fault == 'next-form': add_next(('other',))
    elif fault in ('set-empty', 'scrut-range', 'set-dup', 'range-range', 'range-order', 'range-enum', 'scrut-form'):
        if fault == 'range-enum':
            en = [x for x in comps if x[1][0] == 'enum']
            if not en: return spec, None
            c2 = pick(rng, en)[0]; e['onvalue'] = (c2, ('range', '0', '1'))
        elif fault == 'set-empty': e['onvalue'] = (c, ('set', []))
        elif fault == 'scrut-range': e['onvalue'] = (c, ('set', [str(2 ** ty[1]) if ty[0] == 'u' else 'zzz']))
        elif fault == 'set-dup':
            v = lit(rng, ty)[1]; e['onvalue'] = (c, ('set', [v, v]))
        elif fault == 'range-range':
            if ty[0] != 'u': return spec, None
            e['onvalue'] = (c, ('range', '0', str(2 ** ty[1])))
        elif fault == 'range-order':
            if ty[0] != 'u' or ty[1] == 0: return spec, None
            e['onvalue'] = (c, ('range', '1', '0'))
        else: e['onvalue'] = (c, ('junk',))
    elif fault == 'mixed':
        outs = [x for x in edges if x['frm'] == e['frm']]
        if len(outs) < 2 or e['onvalue'] is None: return spec, None
        e['onvalue'] = None
    elif fault == 'two-comps':
        outs = [x for x in edges if x['frm'] == e['frm'] and x['onvalue'] is not None]
        if len(outs) < 2: return spec, None
        names = [d for d, _ in comps]
        other = [d for d in names if d != outs[0]['onvalue'][0]]
        if not other: return spec, None
        t2 = dict(comps)[other[0]]
        outs[1]['onvalue'] = (other[0], ('set', [lit(rng, t2)[1]]))
    elif fault == 'label-no-input':
        if sp['input'] is not None: sp['input'] = None
        else: e['label'] = ('any',)
    elif fault == 'symbol-no-input':
        sp['input'] = None
        add_next(('symbol',))
    elif fault == 'symbol-no-label':
        if sp['input'] is None: return spec, None
        unl = [x for x in edges if x.get('label') is None or x['label'][0] == 'end']
        if not unl: return spec, None
        e = pick(rng, unl); e['nexts'] = [n for n in e['nexts'] if n[0] != 'sym'] + [('sym', ('symbol',))]
    elif fault == 'symbol-width':
        lab = [x for x in edges if x.get('label') is not None and x['label'][0] in ('lit', 'any')]
        if sp['input'] is None or not lab: return spec, None
        e = pick(rng, lab); e['nexts'] = [n for n in e['nexts'] if n[0] != 'sym'] + [('sym', ('symbol',))]; sp['input'] = 9
        for x in edges:
            if x.get('label') is not None and x['label'][0] == 'lit': x['label'] = ('lit', 1, 'aa')
    elif fault == 'symbol-type':
        lab = [x for x in edges if x.get('label') is not None and x['label'][0] in ('lit', 'any')]
        if sp['input'] is None or not lab: return spec, None
        other = [d for d, t in comps if t != ('u', 8 * sp['input'])]
        if not other: return spec, None
        e = pick(rng, lab); c2 = pick(rng, other); e['nexts'] = [n for n in e['nexts'] if n[0] != c2] + [(c2, ('symbol',))]
    elif fault == 'edge-two-scrut':
        lab = [x for x in edges if x.get('label') is not None]
        if not lab: return spec, None
        e = pick(rng, lab); e['onvalue'] = (c, ('set', [lit(rng, ty)[1]]))
    elif fault == 'scrut-mix':
        lab = [x for x in edges if x.get('label') is not None and x['label'][0] in ('lit', 'any')]
        if not lab: return spec, None
        e = pick(rng, lab); other = [x for x in edges if x['frm'] == e['frm'] and x is not e and x.get('label') is None]
        e2 = dict(frm=e['frm'], to=e['to'], nexts=[], onvalue=(c, ('set', [lit(rng, ty)[1]])), label=None); edges.append(e2)
    elif fault == 'label-mixed':
        lab = [x for x in edges if x.get('label') is not None]
        if not lab: return spec, None
        e = pick(rng, lab); edges.append(dict(frm=e['frm'], to=e['to'], nexts=[], onvalue=None, label=None))
    elif fault == 'any-overlap':
        lab = [x for x in edges if x.get('label') is not None and x['label'][0] in ('lit', 'any')]
        if sp['input'] is None or not lab: return spec, None
        e = pick(rng, lab); edges.append(dict(frm=e['frm'], to=e['to'], nexts=[], onvalue=None, label=('any',)))
    elif fault == 'lit-width':
        lit_e = [x for x in edges if x.get('label') is not None and x['label'][0] in ('lit', 'any')]
        if not lit_e or sp['input'] is None: return spec, None
        e = pick(rng, lit_e); e['label'] = ('lit', sp['input'] + 1, 'ab' * (sp['input'] + 1))
    elif fault == 'two-onvalue':
        e['onvalue2'] = (c, ('set', [lit(rng, ty)[1]]))
        if e['onvalue'] is None: e['onvalue'] = (c, ('set', [lit(rng, ty)[1]]))
    return sp, fault
