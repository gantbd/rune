"""An independent decision procedure for the data forms of a machine source (fsm/rune-scry-data-forms-v1, Level 3 step 2
of req/machine-data-surface-v1.md), written from the specification and not from scry.ml. It decides on Python integers, so
the range of a (u N) up to N = 64 is checked by a different route than Scry's decimal strings.

A spec is a dict: comps [(name, ty)] with ty ('u', N) or ('enum', [names]); states [names]; edges [dict(frm, to,
nexts [(comp, expr)], onvalue None | (comp, set_or_range))] where expr is ('lit', s) | ('old', c) | ('atom', name, [operand])
| ('symbol',) and an operand is ('lit', s) | ('old', c) | ('atom', ...) | ('other',), and a set is ('set', [values]) or
('range', lo, hi) or ('junk',). The result is the set of violated laws (empty = lawful); a violation of the component
declarations is a parse-level refusal that is reported alone, as Scry stops at the first."""

def is_dec(s):
    return s.isdigit() and (len(s) == 1 or s[0] != '0')

def in_range(ty, s):
    if ty[0] == 'u':
        return is_dec(s) and int(s) <= 2 ** ty[1] - 1
    return s in ty[1]

def violations(spec):
    comps = spec['comps']
    seen = {}
    for name, ty in comps:                                   # parse-level: the first bad declaration, alone
        if name in seen: return {'comp-dup'}
        if ty[0] == 'u' and not (isinstance(ty[1], int) and 0 <= ty[1] <= 64): return {'comp-u'}
        if ty[0] == 'enum':
            vs = ty[1]
            if not vs: return {'enum-empty'}
            if any(is_dec(v) for v in vs): return {'enum-int'}
            if len(set(vs)) != len(vs): return {'enum-dup'}
        seen[name] = ty
    out = set()
    if any(e.get('onvalue2') for e in spec['edges']): return {'two-onvalue'}
    for name, _ in comps:
        if name in spec['states']: out.add('name-clash')
    ty_of = lambda c: seen.get(c)
    for e in spec['edges']:
        written = []
        def operand(o):
            if o[0] == 'lit':
                if not is_dec(o[1]): out.add('operand-literal')
            elif o[0] == 'old':
                if ty_of(o[1]) is None: out.add('undeclared')
            elif o[0] == 'atom': out.add('atom-nested')
            else: out.add('operand-form')
        for c, ex in e['nexts']:
            if c in written: out.add('written-twice')
            written.append(c)
            t = ty_of(c)
            if t is None: out.add('undeclared'); continue
            if ex[0] == 'lit':
                if not in_range(t, ex[1]): out.add('next-range')
            elif ex[0] == 'old':
                if ex[1] == c: out.add('keep')
                elif ty_of(ex[1]) is None: out.add('undeclared')
                elif ty_of(ex[1]) != t: out.add('copy-type')
            elif ex[0] == 'atom':
                if is_dec(ex[1]): out.add('atom-name')
                if not ex[2]: out.add('atom-noop')
                for o in ex[2]: operand(o)
            elif ex[0] == 'symbol': out.add('symbol')
            else: out.add('next-form')
        ov = e['onvalue']
        if ov is not None:
            c, st = ov
            t = ty_of(c)
            if t is None: out.add('undeclared')
            elif st[0] == 'set':
                vs = st[1]
                if not vs: out.add('set-empty')
                elif any(not in_range(t, v) for v in vs): out.add('scrut-range')
                elif len(set(vs)) != len(vs): out.add('set-dup')
            elif st[0] == 'range':
                if t[0] == 'enum': out.add('range-enum')
                elif not (in_range(t, st[1]) and in_range(t, st[2])): out.add('range-range')
                elif int(st[1]) > int(st[2]): out.add('range-order')
            else: out.add('scrut-form')
    for s in spec['states']:                                 # one scrutinee per control state
        outs = [e for e in spec['edges'] if e['frm'] == s]
        scr = [e['onvalue'][0] if e['onvalue'] is not None else None for e in outs]
        if any(x is not None for x in scr):
            if any(x is None for x in scr): out.add('mixed')
            elif len(set(scr)) > 1: out.add('two-comps')
    return out

# the message fragment of each law in Scry's refusal, so the two sets can be compared
FRAGMENTS = {
    'comp-dup': 'is declared twice', 'comp-u': 'needs an integer N from 0 to 64', 'enum-empty': 'needs at least one name',
    'enum-int': 'may not be an integer', 'enum-dup': 'an enum repeats a value',
    'name-clash': 'has the name of a state, gate or signal', 'undeclared': 'is not declared', 'written-twice': 'is written twice',
    'next-range': "' is outside the range of component '", 'keep': 'is an explicit keep', 'copy-type': 'needs components of identical type',
    'symbol': '(symbol) is Deferred', 'atom-nested': 'an atom is not nested', 'atom-noop': 'has no operand',
    'atom-name': 'an atom name is a plain identifier', 'operand-literal': 'an atom operand is an integer literal',
    'operand-form': 'an atom operand is a literal or (old COMPONENT)', 'next-form': 'the value of (next',
    'set-empty': 'takes at least one plain value', 'scrut-range': 'is outside the range of the component',
    'set-dup': 'repeats a value', 'range-range': ') is outside the range of component', 'range-order': 'lower bound above its upper bound',
    'range-enum': 'an enum has no order', 'scrut-form': 'the scrutinee is (on-value COMPONENT (set',
    'mixed': 'with and without (on-value', 'two-comps': 'scrutinise two components', 'two-onvalue': 'more than one (on-value',
}

def categories(stderr):
    """the laws a refusal message names; every line about the data forms must name one"""
    out, unknown = set(), []
    for line in stderr.splitlines():
        if 'data forms of' not in line and 'component' not in line and 'on-value' not in line: continue
        hit = [k for k, f in FRAGMENTS.items() if f in line]
        # 'is outside the range of the component' also occurs inside the longer next/range fragments, so keep the longest
        hit = [k for k in hit if not any(k != j and FRAGMENTS[k] in FRAGMENTS[j] for j in hit)]
        if hit: out.update(hit)
        else: unknown.append(line.strip()[:120])
    return out, unknown
