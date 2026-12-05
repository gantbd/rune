"""A model of the canonical layout of rune scribe (src/ocaml/frontdoor/scribe.ml), written as a bounded-lookahead pretty printer over the flat token
stream, so that what a streaming machine must hold is measured and not guessed. `layout(data)` is the whole of `rune scribe` for one source;
`stats` records, over what it was run on, the most code points and bytes the width decision buffers (at most the width plus one), the deepest nesting
of broken forms (the indentation is twice that), the longest run of leading atoms and the most bytes before the rank of a top-level child is known.
run_layout_model_v1_tests.sh compares it to `rune scribe` on every source of the repository."""
import sys
WIDTH = 96
def lex(data):
    toks, i, n = [], 0, len(data)
    while i < n:
        c = data[i]
        if c in ' \t\r\n': i += 1
        elif c in '()': toks.append(c); i += 1
        elif c == '"':
            j = i + 1
            while j < n and data[j] != '"': j += 2 if data[j] == '\\' else 1
            toks.append(data[i:j + 1]); i = j + 1
        else:
            j = i
            while j < n and data[j] not in ' \t\r\n()"': j += 1
            toks.append(data[i:j]); i = j
    return toks
def cp(s): return sum(1 for ch in s.encode() if ch & 0xC0 != 0x80)
RANK = {'rosetta':0,'permits':1,'ref':2,'condition':3,'initial':4,'exits':4,'component':4,'state':5,'machine':5,'edge':6,'relation':7,'gate':8,'signal':9}
stats = dict(look_cp=0, look_tok=0, look_bytes=0, depth=0, rank_bytes=0, leading_run=0, nlstr=0, queue=0)
def matching(toks, p):
    d = 0
    for q in range(p, len(toks)):
        if toks[q] == '(': d += 1
        elif toks[q] == ')':
            d -= 1
            if d == 0: return q
def prefix_bytes(t, k):
    """the bytes of the first k code points of t"""
    n = 0
    for b in t.encode():
        if b & 0xC0 != 0x80:
            if k == 0: break
            k -= 1
        n += 1
    return n
def window(toks, p, L):
    """scan the flat text of the form opening at p until it closes or exceeds L code points. The scan stops at the code point L+1, so what a streaming
    machine buffers is at most L+1 code points: (closed_end or None, code points buffered, tokens seen, bytes buffered)"""
    d, flat, prev, ntok, nb = 0, 0, None, 0, 0
    for q in range(p, len(toks)):
        t = toks[q]; ntok += 1
        sp = 1 if prev is not None and prev != '(' and t != ')' else 0
        room = L + 1 - flat
        if sp + cp(t) > room:                  # the overflow is inside this token: its remainder is never buffered
            take = room - sp
            return None, L + 1, ntok, nb + sp + prefix_bytes(t, max(take, 0))
        flat += sp + cp(t); nb += sp + len(t.encode())
        prev = t
        if t == '(': d += 1
        elif t == ')':
            d -= 1
            if d == 0: return q, flat, ntok, nb
    return None, flat, ntok, nb
def flat_of(toks, p, e):
    out = ''; prev = None
    for q in range(p, e + 1):
        t = toks[q]
        if prev is not None and prev != '(' and t != ')': out += ' '
        out += t; prev = t
    return out
def rank_of(toks, p):
    """the rank of the child form or token at p, and how many tokens past p are read to know it"""
    t = toks[p]
    if t != '(': return 20, 0
    h = toks[p + 1] if p + 1 < len(toks) else ''
    if h == 'for':
        # (for BINDINGS BODY1 ...): the rank of BODY1
        e = matching(toks, p + 2) if toks[p + 2] == '(' else p + 2
        b = e + 1
        return rank_of(toks, b)[0], (b + 1) - p
    if h == 'schema': return 1, 1
    if h == 'use': return 2 * RANK.get(toks[p + 2], 10), 2
    return 2 * RANK.get(h, 10), 1
def pretty(toks, p, indent, top=False):
    """returns (text, next position)"""
    t = toks[p]
    if t != '(': return t, p + 1
    e = matching(toks, p)
    stats['depth'] = max(stats['depth'], indent // 2)
    if e == p + 1: return '()', e + 1
    L = WIDTH - indent
    head = toks[p + 1] if toks[p + 1] != '(' else None
    has_form = _direct_form(toks, p, e)
    forced = head == 'rosetta' and has_form
    closed, flat_len, ntok, nb = window(toks, p, L)
    stats['look_cp'] = max(stats['look_cp'], flat_len); stats['look_tok'] = max(stats['look_tok'], ntok); stats['look_bytes'] = max(stats['look_bytes'], nb)
    flat = flat_of(toks, p, e)
    if '\n' in flat: stats['nlstr'] += 1
    if not forced and closed is not None and flat_len <= L: return flat, e + 1
    if not forced and closed is None and not has_form: return flat, e + 1
    # broken
    q = p + 1; atoms = []
    while q < e and toks[q] != '(': atoms.append(toks[q]); q += 1
    stats['leading_run'] = max(stats['leading_run'], len(atoms))
    if q >= e: return flat, e + 1
    out = '(' + ' '.join(atoms)
    kids = []
    while q < e:
        kids.append(q); q = matching(toks, q) + 1 if toks[q] == '(' else q + 1
    if top and head == 'machine':
        kids.sort(key=lambda k: rank_of(toks, k)[0])      # stable
        for k in kids: stats['rank_bytes'] = max(stats['rank_bytes'], sum(len(x.encode()) + 1 for x in toks[k:k + rank_of(toks, k)[1] + 1]))
    pad = ' ' * (indent + 2)
    for i, k in enumerate(kids):
        text, _ = pretty(toks, k, indent + 2)
        if i > 0 and '\n' in text: out += '\n'
        out += '\n' + pad + text
    return out + ')', e + 1
def _direct_form(toks, p, e):
    """does the form at p have a form among its direct children (the first token after the open is its head, whatever it is)"""
    q = p + 1
    while q < e:
        if toks[q] == '(': return True
        q += 1
    return False
def layout(data):
    toks = lex(data)
    text, _ = pretty(toks, 0, 0, top=True)
    return text + '\n'
