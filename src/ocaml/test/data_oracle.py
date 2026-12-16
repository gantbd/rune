import re
"""An independent decision procedure for the data forms of a machine source (fsm/rune-scry-data-forms-v1, Level 3 step 2
of req/machine-data-surface-v1.md), written from the specification and not from scry.ml. It decides on Python integers, so
the range of a (u N) up to N = 64 is checked by a different route than Scry's decimal strings.

A spec is a dict: comps [(name, ty)] with ty ('u', N) or ('enum', [names]); states [names]; input None | W (the finite input
declares symbols of W bytes); edges [dict(frm, to, nexts [(comp, expr)], onvalue None | (comp, set_or_range), label None |
('lit', L, hex) | ('any',) | ('end',))] where expr is ('lit', s) | ('old', c) | ('atom', name, [operand]) | ('symbol',) and an
operand is ('lit', s) | ('old', c) | ('atom', ...) | ('symbol',) | ('other',), and a set is ('set', [values]) or ('range', lo, hi)
or ('junk',). A data machine is one with components; its states either read (every edge labelled) or compute (none is). The result is the set of violated laws (empty = lawful); a violation of the component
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
    if any(e.get('output2') for e in spec['edges']): return {'two-output'}
    for name, _ in comps:
        if name in spec['states']: out.add('name-clash')
    ty_of = lambda c: seen.get(c)
    for e in spec['edges']:
        written = []
        lab = e.get('label')
        W = spec.get('input')
        def symbol_use(target=None):
            if W is None: out.add('symbol-no-input'); return
            if lab is None or lab[0] == 'end': out.add('symbol-no-label'); return
            if W > 8: out.add('symbol-width'); return
            if target is not None and target != ('u', 8 * W): out.add('symbol-type')
        def operand(o):
            if o[0] == 'symbol': symbol_use()
            elif o[0] == 'lit':
                if not is_dec(o[1]): out.add('operand-literal')
            elif o[0] == 'old':
                if ty_of(o[1]) is None: out.add('undeclared')
            elif o[0] == 'view':
                if len(o[1]) != 4 or any(ty_of(v) is None for v in o[1]): out.add('undeclared')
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
            elif ex[0] == 'symbol': symbol_use(t)
            else: out.add('next-form')
        if lab is not None:
            if W is None: out.add('label-no-input')
            elif lab[0] == 'lit' and lab[1] > W: out.add('lit-width')
        if e.get('output') is not None:                      # (output BYTE ...): declared bytes, never a write
            if not e['output']: out.add('output-empty')
            for b in e['output']:
                if b[0] == 'lit':
                    if not (is_dec(b[1]) and int(b[1]) <= 255): out.add('output-byte')
                elif b[0] == 'old':
                    t = ty_of(b[1])
                    if t is None: out.add('undeclared')
                    elif t != ('u', 8): out.add('output-old-type')
                elif b[0] == 'symbol':
                    if W is None: out.add('symbol-no-input')
                    elif lab is None or lab[0] == 'end': out.add('symbol-no-label')
                    elif W > 8: out.add('symbol-width')
                    elif W != 1: out.add('output-symbol-width')
                elif b[0] == 'byte':
                    t = ty_of(b[2])
                    if t is None: out.add('undeclared')
                    elif not (t[0] == 'u' and 8 <= t[1] <= 64 and t[1] % 8 == 0): out.add('byte-type')
                    elif not (is_dec(str(b[1])) and int(b[1]) < t[1] // 8): out.add('byte-position')
                else: out.add('output-byte')
        ov = e['onvalue']
        if ov is not None and lab is not None: out.add('edge-two-scrut')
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
        has_v = any(e['onvalue'] is not None for e in outs); has_s = any(e.get('label') is not None for e in outs)
        has_n = any(e['onvalue'] is None and e.get('label') is None for e in outs)
        if has_v and has_n: out.add('mixed')
        elif has_v and has_s: out.add('scrut-mix')
        elif has_v and len(set(scr)) > 1: out.add('two-comps')
        if comps and has_s and has_n: out.add('label-mixed')
        sym = [e for e in outs if e.get('label') is not None and e['label'][0] in ('lit', 'any')]
        if any(e['label'][0] == 'any' for e in sym) and len(sym) > 1: out.add('any-overlap')
    return out

# the message fragment of each law in Scry's refusal, so the two sets can be compared
FRAGMENTS = {
    'name-clash': 'has the name of a state, gate or signal', 'undeclared': 'is not declared', 'written-twice': 'is written twice',
    'next-range': "' is outside the range of component '", 'keep': 'is an explicit keep', 'copy-type': 'needs components of identical type',
    'symbol-no-input': '(symbol) needs a finite input declaration', 'symbol-no-label': '(symbol) is read only on an edge labelled with a symbol',
    'symbol-width': 'a symbol of more than 8 bytes cannot be read as one value', 'symbol-type': ' (symbol)) needs a component of type (u ',

    'edge-two-scrut': 'are two scrutinees', 'scrut-mix': 'is scrutinised by both the input symbol and a component',
    'label-mixed': 'with and without an input label', 'any-overlap': 'beside another symbol edge', 'atom-nested': 'an atom is not nested', 'atom-noop': 'has no operand',
    'atom-name': 'an atom name is a plain identifier', 'operand-literal': 'an atom operand is an integer literal',
    'operand-form': 'an atom operand is a literal, (old COMPONENT)', 'next-form': 'the value of (next',
    'set-empty': 'takes at least one plain value', 'scrut-range': 'is outside the range of the component',
    'set-dup': 'repeats a value', 'range-range': ') is outside the range of component', 'range-order': 'lower bound above its upper bound',
    'range-enum': 'an enum has no order', 'scrut-form': 'the scrutinee is (on-value COMPONENT (set',
    'output-empty': 'takes at least one byte', 'output-byte': 'an output byte is an integer from 0 to 255', 'output-old-type': '(output (old ',
    'output-symbol-width': 'needs a symbol of exactly one byte',
    'byte-type': 'needs a component of a whole number of bytes', 'byte-position': 'selects a byte outside its component',
    'mixed': 'with and without (on-value', 'two-comps': 'scrutinise two components',
}

# the rule that Scry names for each law (the laws that no rule names yet are found by their fragment)
RULES = {'comp-dup': 'component-twice', 'comp-u': 'component-width', 'enum-empty': 'enum-empty', 'enum-int': 'enum-integer', 'enum-dup': 'enum-repeat',
    'name-clash': 'component-name-clash', 'undeclared': 'component-undeclared', 'written-twice': 'component-written-twice', 'next-range': 'literal-out-of-range',
    'keep': 'explicit-keep', 'copy-type': 'copy-type-mismatch', 'symbol-no-input': 'symbol-no-input', 'symbol-no-label': 'symbol-unlabelled', 'symbol-width': 'symbol-read-wide',
    'symbol-type': 'symbol-write-width', 'edge-two-scrut': 'scrutinee-twice', 'scrut-mix': 'state-mixed-scrutinee', 'label-mixed': 'state-mixed-label', 'any-overlap': 'any-beside-symbol',
    'atom-nested': 'operand-nested-atom', 'atom-noop': 'atom-no-operand', 'atom-name': 'atom-name-numeric', 'operand-literal': 'operand-word', 'operand-form': 'operand-shape',
    'next-form': 'write-value-shape', 'set-empty': 'set-shape', 'scrut-range': 'set-outside', 'set-dup': 'set-repeat', 'range-range': 'range-outside', 'range-order': 'range-order',
    'range-enum': 'enum-range', 'scrut-form': 'scrutinee-shape', 'output-empty': 'output-empty', 'output-byte': 'output-byte-shape', 'output-old-type': 'output-old-width',
    'output-symbol-width': 'output-symbol-width', 'byte-type': 'output-byte-component', 'byte-position': 'output-byte-outside', 'mixed': 'state-mixed-value', 'two-comps': 'state-two-components', 'two-output': 'edge-output-twice', 'two-onvalue': 'edge-on-value-twice', 'label-no-input': 'label-without-input', 'lit-width': 'literal-too-wide'}
LAW_OF = {r: k for k, r in RULES.items()}
LAW_OF['write-shape'] = 'next-form'; LAW_OF['scrutinee-shape'] = 'scrut-form'

def categories(stderr):
    """the laws a refusal message names; every line about the data forms must name one"""
    out, unknown = set(), []
    for line in stderr.splitlines():
        m = re.search(r'\[rule=([a-z-]+);', line)
        if m and m.group(1) == 'tiling-gap-open': continue   # a gap beside an edge whose label is refused is a consequence of that fault, not a law of its own
        if m:
            if m.group(1) in LAW_OF: out.add(LAW_OF[m.group(1)])
            else: unknown.append(line.strip()[:120])
            continue
        if not any(k in line for k in ('data forms of', 'component', 'on-value', 'finite input', 'finite-input', 'symbol', '(output')): continue
        hit = [k for k, f in FRAGMENTS.items() if f in line]
        # 'is outside the range of the component' also occurs inside the longer next/range fragments, so keep the longest
        hit = [k for k in hit if not any(k != j and FRAGMENTS[k] in FRAGMENTS[j] for j in hit)]
        if hit: out.update(hit)
        else: unknown.append(line.strip()[:120])
    return out, unknown
