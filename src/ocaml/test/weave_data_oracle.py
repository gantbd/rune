"""An independent reference for the machine-data-v1 Weave (req/machine-data-surface-v1.md, fsm/rune-weave-machine-data-v1,
fsm/rune-product-step-v1), written from the specification and not from machine_data.ml. A spec is the one data_fixtures.py builds
(comps, states, edges, input W, label, onvalue, nexts) and must have been accepted by Scry. It computes the plan Weave must
print (layout, tiling as canonical interval lists, certificate), whether Weave must refuse, and the denotation: the step of
every instance (state, tuple, input), by brute force over the whole product when it is small."""
import itertools, hashlib
import atom_receipts as ar, evidence_fold as ef

# the catalogue the Weave resolves against, read here by the independent readers (atom_receipts, evidence_fold)
ATOMS = {}      # name -> dict(ins=[widths], out=width, cost, receipt, entry)
BINDING = None  # (catalogue sha, receipts sha, builtins digest)
SEMANTICS = {'and1': lambda a, b: a & b, 'or1': lambda a, b: a | b, 'xor1': lambda a, b: a ^ b, 'not1': lambda a: a ^ 1,
             'eq8': lambda a, b: int(a == b), 'lt8': lambda a, b: int(a < b),
             # the 32 bit words, from their meaning in integers (never the built-ins' bit operations)
             'and32': lambda a, b: sum(((a >> k) % 2) * ((b >> k) % 2) << k for k in range(32)),
             'xor32': lambda a, b: sum((((a >> k) + (b >> k)) % 2) << k for k in range(32)),
             'not32': lambda a: 4294967295 - a, 'add32': lambda a, b: (a + b) % 4294967296}
for _k in (2, 6, 7, 11, 13, 17, 18, 19, 22, 25): SEMANTICS[f'rotr32-{_k:02d}'] = (lambda k: lambda a: a // 2 ** k + (a % 2 ** k) * 2 ** (32 - k))(_k)
for _k in (3, 10): SEMANTICS[f'shr32-{_k:02d}'] = (lambda k: lambda a: a // 2 ** k)(_k)

def configure(cat_ir, rec_ir):
    """the atoms a vm weave may use: a generator with one result and a valid receipt, at least observable"""
    global BINDING
    entries, theorems = ef.load(cat_ir)
    valid, _ = ar.valid(rec_ir, cat_ir)
    phases = ef.fold(entries, theorems, valid)
    cfg = ef.parse(cat_ir)
    ATOMS.clear()
    for c in cfg[2:]:
        if ef.head(c) != 'atom' or (c[1], 'vm') not in phases or ef.RANK[phases[(c[1], 'vm')]] < ef.RANK['observable']: continue
        ty = [x for x in c[2:] if ef.head(x) == 'type'][0]
        ins = [int(t[1:]) for t in [x for x in ty[1:] if ef.head(x) == 'in'][0][1:]]
        outs = [int(t[1:]) for t in [x for x in ty[1:] if ef.head(x) == 'out'][0][1:]]
        if len(outs) != 1 or c[1] not in SEMANTICS: continue
        rid = [g[1] for low in c[2:] if ef.head(low) == 'lowering' and low[1] == 'vm'
               for gi in low[2:] if ef.head(gi) == 'grounds-in' for g in gi[1:] if g[0] == 'receipt'][0]
        ATOMS[c[1]] = dict(ins=ins, out=outs[0], cost=int([x for x in c[2:] if ef.head(x) == 'cost'][0][1]), receipt=rid,
                           entry=ar.entry_digest(cat_ir, c[1]))
    BINDING = (hashlib.sha256(cat_ir.encode()).hexdigest(), hashlib.sha256(rec_ir.encode()).hexdigest(), ar.builtin_digest())

def used_atoms(spec):
    return sorted({ex[1] for e in spec['edges'] for _, ex in e['nexts'] if ex[0] == 'atom'})

def atom_ok(spec, target_ty, ex, label):
    """whether one atom use is lawful: a catalogue generator of one result, of the right operand count and widths"""
    a = ATOMS.get(ex[1])
    if a is None or len(ex[2]) != len(a['ins']) or target_ty != ('u', a['out']): return False
    comps = dict(spec['comps']); W = spec.get('input')
    for o, w in zip(ex[2], a['ins']):
        if o[0] == 'lit':
            if not o[1].isdigit() or int(o[1]) >= 2 ** w: return False
        elif o[0] == 'old':
            if comps.get(o[1]) != ('u', w): return False
        elif o[0] == 'view':
            if w != 32 or len(o[1]) != 4 or len(set(o[1])) != 4 or any(comps.get(v) != ('u', 8) for v in o[1]): return False
        elif o[0] == 'symbol':
            if W is None or 8 * W != w or label is None or label[0] == 'end': return False
        else: return False
    return True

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

def compute_graph(spec):
    """state -> successors over the edges that read no symbol (a state reads when any edge of it has a label)"""
    g = {s: [] for s in spec['states']}
    for e in spec['edges']:
        if scrutinee(spec, e['frm']) != ('symbol',): g[e['frm']].append(e['to'])
    return g

def chains(spec):
    """None when the compute graph has a cycle, else {state: the longest path in edges that starts there} (a depth first search with memo, independent of Weave's order)"""
    g = compute_graph(spec); memo = {}; on_path = set()
    def go(s):
        if s in memo: return memo[s]
        if s in on_path: raise RecursionError
        on_path.add(s)
        best = max([1 + go(t) for t in g[s]] + [0])
        on_path.discard(s); memo[s] = best
        return best
    try: return {s: go(s) for s in spec['states']}
    except RecursionError: return None

def longest_chain(spec):
    c = chains(spec)
    return None if c is None else max(c.values())

def emit_per_symbol(spec):
    """the most output bytes between two symbols, independent of Weave: the most output along any path of compute edges, and a reading edge's output
    with the path that follows it; 0 when there is a compute cycle"""
    g = {s: [] for s in spec['states']}
    for e in spec['edges']:
        if scrutinee(spec, e['frm']) != ('symbol',): g[e['frm']].append(e)
    memo, on_path = {}, set()
    def go(s):
        if s in memo: return memo[s]
        if s in on_path: raise RecursionError
        on_path.add(s)
        best = max([len(e.get('output') or []) + go(e['to']) for e in g[s]] + [0])
        on_path.discard(s); memo[s] = best
        return best
    try: path = {s: go(s) for s in spec['states']}
    except RecursionError: return 0
    best = max(path.values())
    for e in spec['edges']:
        if scrutinee(spec, e['frm']) == ('symbol',): best = max(best, len(e.get('output') or []) + path[e['to']])
    return best

def run_bounds(spec):
    """(steps_per_symbol, run_bound) as the design fsm/rune-data-run-bound-v1 states them; None when there is a compute cycle"""
    L = longest_chain(spec)
    if L is None: return None
    if spec.get('input') is None: return (L, L)
    return (L + 1, (8 + 1) * (L + 1) + L)

def refusal(spec):
    """None when Weave must admit, else a short reason"""
    comps = dict(spec['comps']); W = spec.get('input')
    if W is not None and W > 8: return 'symbol wider than 8 bytes'
    if sum(bits(t) for _, t in spec['comps']) > 1_048_576: return 'width'
    for e in spec['edges']:
        for c, ex in e['nexts']:
            if ex[0] == 'atom' and not atom_ok(spec, comps[c], ex, e.get('label')): return 'atom'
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
    if any(len(e.get('output') or []) > 32 for e in spec['edges']): return 'output bound'
    if longest_chain(spec) is None: return 'compute cycle'
    return None

def plan(spec):
    """the plan text Weave prints, built independently (the format is the observable contract)"""
    comps = spec['comps']; W = spec.get('input')
    offs, off = [], 0
    for _, t in comps: offs.append(off); off += bits(t)
    names_used = used_atoms(spec)
    cost = max([sum(1 + (ATOMS[ex[1]]['cost'] if ex[0] == 'atom' else 0) for _, ex in e['nexts']) for e in spec['edges']] + [0])
    lines = ['machine-data-v1 data-demo',
             f'certificate width_bits={off} components={len(comps)} states={len(spec["states"])} edges={len(spec["edges"])} '
             f'cost_bound={cost} question_bound={1 if W is not None else 0} stream_max={8 if W is not None else 0} '
             f'steps_per_symbol={run_bounds(spec)[0]} run_bound={run_bounds(spec)[1]} emit_bound={max([len(e.get("output") or []) for e in spec["edges"]] + [0])} emit_per_symbol={emit_per_symbol(spec)}']
    for i, (n, t) in enumerate(comps):
        tt = f'u{t[1]}' if t[0] == 'u' else 'enum:' + ','.join(t[1])
        lines.append(f'component {i} {n} {tt} offset={offs[i]} bits={bits(t)}')
    if W is not None: lines.append(f'input symbol bytes={W}')
    for i, n in enumerate(names_used):
        a = ATOMS[n]
        lines.append(f'atom {i} {n} entry={a["entry"]} receipt={a["receipt"]} lowering=vm cost={a["cost"]} in={",".join(map(str, a["ins"]))} out={a["out"]}')
    if names_used: lines.append('binding catalogue=%s receipts=%s builtins=%s' % BINDING)
    for i, s in enumerate(spec['states']):
        sc = scrutinee(spec, s)
        scs = 'none' if sc == ('none',) else 'symbol' if sc == ('symbol',) else 'component:' + sc[1]
        lines.append(f'state {i} {s}{" initial" if i == 0 else ""} scrutinee={scs} chain={chains(spec)[s]}')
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
            elif ex[0] == 'atom':
                ops = ';'.join('lit:' + o[1] if o[0] == 'lit' else 'copy:' + o[1] if o[0] == 'old' else 'view:' + ','.join(o[1]) if o[0] == 'view' else 'symbol' for o in ex[2])
                ws.append(f'{c}=atom:{ex[1]}({ops})')
            else: ws.append(f'{c}=symbol')
        ob = ','.join('lit:' + b[1] if b[0] == 'lit' else 'copy:' + b[1] if b[0] == 'old' else f'byte:{b[1]}:{b[2]}' if b[0] == 'byte' else 'symbol' for b in (e.get('output') or []))
        lines.append(f'edge {i} {e["frm"]}->{e["to"]} {kind} intervals={ivs} writes={",".join(ws)}' + (f' output={ob}' if ob else ''))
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
        if ex[0] == 'atom':
            args = [int(o[1]) if o[0] == 'lit' else tuple_[idx[o[1]]] if o[0] == 'old' else int.from_bytes(bytes(tuple_[idx[v]] for v in o[1]), 'big') if o[0] == 'view' else inp for o in ex[2]]
            nxt[idx[c]] = SEMANTICS[ex[1]](*args)
        else:
            nxt[idx[c]] = value(ty, ex[1]) if ex[0] == 'lit' else tuple_[idx[ex[1]]] if ex[0] == 'old' else inp
    def outbyte(b):
        if b[0] == 'lit': return int(b[1])
        if b[0] == 'old': return tuple_[idx[b[1]]]
        if b[0] == 'byte': return (tuple_[idx[b[2]]] >> (8 * (bits(comps[idx[b[2]]][1]) // 8 - 1 - int(b[1])))) & 255   # from the pre-step tuple, big endian
        return inp
    out = bytes(outbyte(b) for b in (e.get('output') or [])).hex()
    return f'advanced edge={i} dest={spec["states"].index(e["to"])} tuple={pack(spec, nxt)}' + (f' output={out}' if out else '')
