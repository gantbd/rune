"""An independent expander for the Level 0 finite generator (req/machine-data-surface-v1.md).
Written without reference to rune_expand.ml: it reads the specification. Used only as a test oracle."""
import re, sys

def tokenize(text):
    out, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c in ' \t\r\n': i += 1
        elif c in '()': out.append(c); i += 1
        elif c == '"':
            j = i + 1; buf = []
            while text[j] != '"':
                if text[j] == '\\': j += 1
                buf.append(text[j]); j += 1
            out.append(('s', ''.join(buf))); i = j + 1
        else:
            j = i
            while j < n and text[j] not in ' \t\r\n()"': j += 1
            out.append(('a', text[i:j])); i = j
    return out

def parse(text):
    toks = tokenize(text); pos = 0
    def form():
        nonlocal pos
        t = toks[pos]; pos += 1
        if t == '(':
            items = []
            while toks[pos] != ')': items.append(form())
            pos += 1
            return items
        return t
    f = form(); assert pos == len(toks); return f

def atom(x): return x[1] if isinstance(x, tuple) else None

def render(f):
    if isinstance(f, list): return '(' + ' '.join(render(x) for x in f) + ')'
    kind, v = f
    if kind == 's' or v == '' or re.search(r'[\s()"]', v): return '"' + v.replace('\\', '\\\\').replace('"', '\\"') + '"'
    return v

class Refused(Exception): pass
BOUND, DEPTH, USE_DEPTH, ITERS = 4095, 3, 4, 16384

def num(s):
    if not re.fullmatch(r'[0-9]{1,5}', s): raise Refused('literal')
    return int(s)

def isform(f, name): return isinstance(f, list) and f and atom(f[0]) == name
def isfor(f): return isform(f, 'for')
def isuse(f): return isform(f, 'use')
def isschema(f): return isform(f, 'schema')

class State:
    def __init__(self): self.defs = {}; self.forms = 0; self.iters = 0

def dom(it, env):
    """a range or set form, looking through a range or set parameter"""
    if isinstance(it, tuple) and it[1].startswith('$') and len(it[1]) > 1:
        v = env.get(it[1])
        if not (isinstance(v, list)): raise Refused('not a domain')
        return v
    return it

def domain_rows(it, env):
    it = dom(it, env)
    if not isinstance(it, list) or not it: raise Refused('domain')
    h = atom(it[0])
    if h == 'range' and len(it) == 3:
        lo, hi = num(atom(it[1])), num(atom(it[2]))
        if lo > hi or hi - lo + 1 > BOUND: raise Refused('range')
        return [(str(k),) for k in range(lo, hi + 1)]
    if h == 'set':
        if len(it) - 1 > BOUND: raise Refused('set')
        if any(isinstance(x, list) or atom(x).startswith('$') for x in it[1:]): raise Refused('set element')
        return [(atom(x),) for x in it[1:]]
    if h == 'zip' and len(it) == 3:
        for side in (it[1], it[2]):
            d = dom(side, env)
            if not (isinstance(d, list) and d and atom(d[0]) in ('range', 'set')): raise Refused('zip operand')
        a, b = domain_rows(it[1], env), domain_rows(it[2], env)
        if len(a) != len(b): raise Refused('zip sizes')
        return [x + y for x, y in zip(a, b)]
    raise Refused('domain')

def kind_of(f, st):
    if isuse(f):
        d = st.defs.get(atom(f[1]) if len(f) > 1 else None)
        return d['kind'] if d else ''
    if isinstance(f, list) and f and atom(f[0]): return atom(f[0])
    return ''

def kinds(f, st):
    if isfor(f): return [k for y in f[3:] for k in kinds(y, st)]
    return [kind_of(f, st)]

def ev(f, env, st, depth, ud):
    if isinstance(f, tuple):
        v = f[1]
        if v.startswith('$') and len(v) > 1:
            if v not in env: raise Refused('unbound')
            x = env[v]
            if isinstance(x, list): raise Refused('domain used as a value')
            return ('a', x)
        return f
    h = atom(f[0]) if f else None
    if h in ('add', 'sub') and len(f) == 3:
        x = ev(f[1], env, st, depth, ud)
        if isinstance(x, list): raise Refused('arith')
        r = num(x[1]) + num(atom(f[2])) if h == 'add' else num(x[1]) - num(atom(f[2]))
        if r < 0 or r > BOUND: raise Refused('arith range')
        return ('a', str(r))
    if h in ('name', 'text'):
        if len(f) < 2: raise Refused('empty builder')
        parts = [ev(p, env, st, depth, ud) for p in f[1:]]
        if any(isinstance(p, list) for p in parts): raise Refused('builder part')
        s = [p[1] for p in parts]
        if h == 'name' and any(x == '' or re.search(r'[\s()"]', x) for x in s): raise Refused('name part')
        return ('a', ''.join(s))
    return items(f, env, st, depth, ud, True, False)

def items(fs, env, st, depth, ud, inside, count):
    out = []
    for x in fs:
        if isfor(x): out.extend(expand_for(x, env, st, depth, ud))
        elif isuse(x): out.extend(expand_use(x, env, st, depth, ud))
        elif isschema(x):
            if inside: raise Refused('schema inside')
            define(x, st)
        elif inside:
            if count:
                if st.forms + 1 > BOUND: raise Refused('forms bound')
                st.forms += 1
            out.append(ev(x, env, st, depth, ud))
        elif isinstance(x, list): out.append(items(x, env, st, depth, ud, False, False))
        else: out.append(x)
    return out

def expand_for(f, env, st, depth, ud):
    if depth + 1 > DEPTH: raise Refused('depth')
    pat = f[1]
    names = [atom(pat)] if isinstance(pat, tuple) else [atom(p) for p in pat]
    for k, v in enumerate(names):
        if not v.startswith('$') or len(v) < 2: raise Refused('var')
        if v in env or v in names[:k]: raise Refused('shadow')
    if len(set(k for y in f[3:] for k in kinds(y, st))) != 1: raise Refused('mixed kinds')
    rows = domain_rows(f[2], env)
    if any(len(r) != len(names) for r in rows): raise Refused('arity')
    if st.iters + len(rows) > ITERS: raise Refused('iterations')
    st.iters += len(rows)
    out = []
    for r in rows:
        e = dict(env); e.update(zip(names, [x for x in r]))
        out.extend(items(f[3:], e, st, depth + 1, ud, True, True))
    return out

def define(f, st):
    if len(f) < 4 or not isinstance(f[1], tuple) or not isinstance(f[2], tuple) or not isinstance(f[3], list): raise Refused('malformed schema')
    name, kind = f[1][1], f[2][1]
    if name.startswith('$') or name == '' or name in st.defs: raise Refused('schema name')
    params = [atom(p) for p in f[3]]
    if any(p is None or not p.startswith('$') or len(p) < 2 for p in params) or len(set(params)) != len(params): raise Refused('params')
    body = f[4:]
    def used(x):
        if isuse(x) and len(x) > 1 and isinstance(x[1], tuple) and x[1][1] not in st.defs: raise Refused('later schema')
        if isinstance(x, list):
            for y in x: used(y)
    for b in body: used(b)
    ks = [k for b in body for k in kinds(b, st)]
    if set(ks) != {kind}: raise Refused('schema kind')
    st.defs[name] = dict(kind=kind, params=params, body=body)

def expand_use(f, env, st, depth, ud):
    if ud + 1 > USE_DEPTH: raise Refused('use depth')
    if len(f) < 2 or not isinstance(f[1], tuple): raise Refused('malformed use')
    d = st.defs.get(f[1][1])
    if d is None: raise Refused('no such schema')
    args = f[2:]
    if len(args) != len(d['params']): raise Refused('arity')
    bound = {}
    for p, a in zip(d['params'], args):
        if isinstance(a, tuple) and a[1].startswith('$') and len(a[1]) > 1:
            if a[1] not in env: raise Refused('unbound')
            bound[p] = env[a[1]]
        elif isinstance(a, list) and a and atom(a[0]) in ('range', 'set'):
            domain_rows(a, env); bound[p] = a
        elif isinstance(a, list) and a and atom(a[0]) == 'zip': raise Refused('zip arg')
        else:
            v = ev(a, env, st, depth, ud)
            if isinstance(v, list): raise Refused('arg')
            bound[p] = v[1]
    return items(d['body'], bound, st, 0, ud + 1, True, True)

def expand(text):
    f = parse(text)
    if isfor(f) or isuse(f) or isschema(f): raise Refused('top')
    return render(items(f, {}, State(), 0, 0, False, False))

if __name__ == '__main__':
    try: sys.stdout.write(expand(sys.stdin.read()) + '\n')
    except Refused as e: sys.stderr.write(f'refused: {e}\n'); sys.exit(3)
