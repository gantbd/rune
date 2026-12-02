"""Sources and generated specs for the data-forms tests (the oracle is data_oracle.py)."""
import random
from expand_fixtures import rosetta

def render_expr(ex):
    if ex[0] == 'lit': return ex[1]
    if ex[0] == 'old': return f'(old {ex[1]})'
    if ex[0] == 'symbol': return '(symbol)'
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
    for c, ty in spec['comps']: out.append(f'  (component {c} {render_ty(ty)})')
    for s in spec['states']: out.append(f'  (state {s} {rosetta(chr(34) + "state " + s + chr(34))})')
    for i, e in enumerate(spec['edges']):
        body = ''
        if e['onvalue'] is not None: body += f' (on-value {e["onvalue"][0]} {render_set(e["onvalue"][1])})'
        if e.get('onvalue2') is not None: body += f' (on-value {e["onvalue2"][0]} {render_set(e["onvalue2"][1])})'
        for c, ex in e['nexts']: body += f' (next {c} {render_expr(ex)})'
        out.append(f'  (edge (from {e["frm"]}) (to {e["to"]}) {rosetta(chr(34) + "edge " + str(i) + chr(34))}{body})')
    return '\n'.join(out) + ')\n'

def lit(rng, ty):
    if ty[0] == 'u': return ('lit', str(rng.choice([0, 1, rng.randrange(2 ** ty[1]), 2 ** ty[1] - 1])))
    return ('lit', rng.choice(ty[1]))

def lawful(rng):
    """a random lawful spec: components of random types, a chain of states, edges with writes and one scrutinee per state"""
    comps = []
    for i in range(rng.randint(1, 4)):
        comps.append((f'c{i}', ('u', rng.choice([0, 1, 3, 8, 16, 32, 63, 64])) if rng.random() < .6 else ('enum', [f'v{j}' for j in range(rng.randint(1, 4))])))
    states = [f's{i}' for i in range(rng.randint(2, 4))]
    edges = []
    for i, s in enumerate(states):
        outs = [states[i + 1]] if i + 1 < len(states) else []
        if i > 0 and rng.random() < .3: outs.append(states[rng.randrange(i)])   # a back edge is fine in a root machine
        scrut = rng.choice(comps) if len(outs) > 1 or rng.random() < .4 else None
        for to in outs:
            nexts, used = [], set()
            for _ in range(rng.randint(0, 3)):
                c, ty = rng.choice(comps)
                if c in used: continue
                used.add(c)
                kind = rng.random()
                same = [d for d, t in comps if t == ty and d != c]
                if kind < .5: ex = lit(rng, ty)
                elif kind < .7 and same: ex = ('old', rng.choice(same))
                else:
                    ex = ('atom', 'add16c', [('old', rng.choice(comps)[0]), ('lit', str(rng.randrange(100)))])
                nexts.append((c, ex))
            ov = None
            if scrut is not None:
                c, ty = scrut
                if ty[0] == 'enum': ov = (c, ('set', rng.sample(ty[1], rng.randint(1, len(ty[1])))))
                else:
                    top = 2 ** ty[1] - 1; a = rng.randint(0, top); b = rng.randint(a, top)
                    ov = (c, ('range', str(a), str(b)) if rng.random() < .5 else ('set', [str(a)]))
            edges.append(dict(frm=s, to=to, nexts=nexts, onvalue=ov))
    return dict(comps=comps, states=states, edges=edges)

def pick(rng, xs): return xs[rng.randrange(len(xs))]

def with_fault(rng, spec):
    """one random fault on a copy of a lawful spec; returns (spec, name)"""
    import copy
    sp = copy.deepcopy(spec)
    comps, edges = sp['comps'], sp['edges']
    fault = rng.choice(['comp-dup', 'comp-u', 'enum-empty', 'enum-int', 'enum-dup', 'name-clash', 'undeclared-next', 'undeclared-old',
                        'written-twice', 'next-range', 'keep', 'copy-type', 'symbol', 'atom-nested', 'atom-noop', 'atom-name',
                        'operand-literal', 'operand-form', 'next-form', 'set-empty', 'scrut-range', 'set-dup', 'range-range',
                        'range-order', 'range-enum', 'scrut-form', 'mixed', 'two-comps', 'two-onvalue'])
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
    elif fault == 'two-onvalue':
        e['onvalue2'] = (c, ('set', [lit(rng, ty)[1]]))
        if e['onvalue'] is None: e['onvalue'] = (c, ('set', [lit(rng, ty)[1]]))
    return sp, fault
