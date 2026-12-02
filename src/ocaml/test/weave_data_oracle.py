"""An independent reference for the machine-data-v1 Weave (req/machine-data-surface-v1.md, fsm/rune-weave-machine-data-v1,
fsm/rune-product-step-v1), written from the specification and not from machine_data.ml. A spec is the one data_fixtures.py builds
(comps, states, edges, input W, label, onvalue, nexts) and must have been accepted by Scry. It computes the plan Weave must
print (layout, tiling as canonical interval lists, certificate), whether Weave must refuse, and the denotation: the step of
every instance (state, tuple, input), by brute force over the whole product when it is small."""
import itertools

def bits(ty):
    if ty[0] == 'u': return ty[1]
    k = len(ty[1])
    return 0 if k <= 1 else (k - 1).bit_length()

def top(ty): return 2 ** ty[1] - 1 if ty[0] == 'u' else len(ty[1]) - 1

def value(ty, text):
    return int(text) if ty[0] == 'u' else ty[1].index(text)

def edge_intervals(spec, e):
    """the case an edge holds as a canonical interval list; None when the edge is an end edge"""
    comps = dict(spec['comps']); W = spec.get('input')
    lab = e.get('label')
    if lab is not None:
        if lab[0] == 'end': return None
        if lab[0] == 'any': return [(0, 256 ** W - 1)]
        return [(int(lab[2], 16) if lab[2] else 0,) * 2]
    if e['onvalue'] is None: return []
    c, st = e['onvalue']; ty = comps[c]
    if st[0] == 'set': raw = sorted((value(ty, v), value(ty, v)) for v in st[1])
    else: raw = [(int(st[1]), int(st[2]))]
    out = []
    for lo, hi in raw:
        if out and out[-1][1] + 1 >= lo: out[-1] = (out[-1][0], max(out[-1][1], hi))
        else: out.append((lo, hi))
    return out

def scrutinee(spec, s):
    outs = [e for e in spec['edges'] if e['frm'] == s]
    if any(e.get('label') is not None for e in outs): return ('symbol',)
    for e in outs:
        if e['onvalue'] is not None: return ('component', e['onvalue'][0])
    return ('none',)

def refusal(spec):
    """None when Weave must admit, else a short reason"""
    comps = dict(spec['comps']); W = spec.get('input')
    if W is not None and W > 8: return 'symbol wider than 8 bytes'
    if sum(bits(t) for _, t in spec['comps']) > 1_048_576: return 'width'
    for e in spec['edges']:
        for c, ex in e['nexts']:
            if ex[0] == 'atom': return 'atom'
        lab = e.get('label')
        if lab is not None and lab[0] == 'lit' and lab[1] != W: return 'literal width'
    for s in spec['states']:
        outs = [e for e in spec['edges'] if e['frm'] == s]
        sc = scrutinee(spec, s)
        if sc == ('none',):
            if len(outs) > 1: return 'no scrutinee with several edges'
            continue
        if sc[0] == 'component': top_v = top(comps[sc[1]]); ivs = [(i, edge_intervals(spec, e)) for i, e in enumerate(outs)]
        else:
            top_v = 256 ** W - 1 if W else 0
            if sum(1 for e in outs if e.get('label') is not None and e['label'][0] == 'end') > 1: return 'two end edges'
            ivs = [(i, edge_intervals(spec, e)) for i, e in enumerate(outs) if not (e.get('label') is not None and e['label'][0] == 'end')]
            if not ivs: return 'reading state without a symbol edge'
        flat = sorted(iv for _, l in ivs for iv in l)
        expect = 0
        for lo, hi in flat:
            if lo != expect: return 'gap' if lo > expect else 'overlap'
            expect = hi + 1
        if expect != top_v + 1: return 'gap'
    return None

def plan(spec):
    """the plan text Weave prints, built independently (the format is the observable contract)"""
    comps = spec['comps']; W = spec.get('input')
    offs, off = [], 0
    for _, t in comps: offs.append(off); off += bits(t)
    cost = max([len(e['nexts']) for e in spec['edges']] + [0])
    lines = ['machine-data-v1 data-demo',
             f'certificate width_bits={off} components={len(comps)} states={len(spec["states"])} edges={len(spec["edges"])} '
             f'cost_bound={cost} question_bound={1 if W is not None else 0} stream_max={8 if W is not None else 0}']
    for i, (n, t) in enumerate(comps):
        tt = f'u{t[1]}' if t[0] == 'u' else 'enum:' + ','.join(t[1])
        lines.append(f'component {i} {n} {tt} offset={offs[i]} bits={bits(t)}')
    if W is not None: lines.append(f'input symbol bytes={W}')
    for i, s in enumerate(spec['states']):
        sc = scrutinee(spec, s)
        scs = 'none' if sc == ('none',) else 'symbol' if sc == ('symbol',) else 'component:' + sc[1]
        lines.append(f'state {i} {s}{" initial" if i == 0 else ""} scrutinee={scs}')
    idx = {n: i for i, (n, _) in enumerate(comps)}
    for i, e in enumerate(spec['edges']):
        iv = edge_intervals(spec, e)
        kind = 'end' if iv is None else 'case'
        ivs = ','.join(f'{lo}-{hi}' for lo, hi in (iv or []))
        ws = []
        for c, ex in sorted(e['nexts'], key=lambda n: idx[n[0]]):
            ty = dict(comps)[c]
            if ex[0] == 'lit': ws.append(f'{c}=lit:{value(ty, ex[1])}')
            elif ex[0] == 'old': ws.append(f'{c}=copy:{ex[1]}')
            else: ws.append(f'{c}=symbol')
        lines.append(f'edge {i} {e["frm"]}->{e["to"]} {kind} intervals={ivs} writes={",".join(ws)}')
    return '\n'.join(lines) + '\n'

def pack(spec, tuple_):
    """the canonical packed instance: each component in its bit width, MSB first, first component first, zero padded"""
    s = ''.join(format(v, f'0{bits(t)}b') if bits(t) else '' for (_, t), v in zip(spec['comps'], tuple_))
    s += '0' * (-len(s) % 8)
    return bytes(int(s[i:i + 8], 2) for i in range(0, len(s), 8)).hex() or '-'

def states_of(ty): return 2 ** ty[1] if ty[0] == 'u' else len(ty[1])

def denotation_size(spec):
    n = 1
    for _, t in spec['comps']: n *= states_of(t)
    return n

def step(spec, s, tuple_, inp):
    """the step of one instance, from the definition: select the compelled edge, evaluate the writes on the pre-step tuple"""
    comps = spec['comps']; idx = {n: i for i, (n, _) in enumerate(comps)}
    name = spec['states'][s]
    outs = [(i, e) for i, e in enumerate(spec['edges']) if e['frm'] == name]
    if not outs: return 'no-edge'
    sc = scrutinee(spec, name)
    pick = None
    if sc == ('none',): pick = outs[0]
    elif sc[0] == 'component':
        v = tuple_[idx[sc[1]]]
        for i, e in outs:
            if any(lo <= v <= hi for lo, hi in edge_intervals(spec, e)): pick = (i, e)
    else:
        if inp is None: return 'missing-symbol'
        for i, e in outs:
            iv = edge_intervals(spec, e)
            if inp == 'end':
                if iv is None: pick = (i, e)
            elif iv is not None and any(lo <= inp <= hi for lo, hi in iv): pick = (i, e)
        if pick is None: return 'no-edge'
    i, e = pick
    nxt = list(tuple_)
    for c, ex in e['nexts']:
        ty = dict(comps)[c]
        nxt[idx[c]] = value(ty, ex[1]) if ex[0] == 'lit' else tuple_[idx[ex[1]]] if ex[0] == 'old' else inp
    return f'advanced edge={i} dest={spec["states"].index(e["to"])} tuple={pack(spec, nxt)}'
