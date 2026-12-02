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
BOUND, DEPTH = 4095, 3

def num(s):
    if not re.fullmatch(r'[0-9]{1,5}', s): raise Refused('literal')
    return int(s)

def domain(it):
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
        a, b = domain(it[1]), domain(it[2])
        if atom(it[1][0]) not in ('range', 'set') or atom(it[2][0]) not in ('range', 'set'): raise Refused('zip operand')
        if len(a) != len(b): raise Refused('zip sizes')
        return [x + y for x, y in zip(a, b)]
    raise Refused('domain')

COUNTED = {'state', 'edge', 'gate', 'signal'}
def isfor(f): return isinstance(f, list) and f and atom(f[0]) == 'for'

def weight(f, depth=0):
    if isfor(f):
        if depth + 1 > DEPTH: raise Refused('depth')
        return len(domain(f[2])) * sum(weight(x, depth + 1) for x in f[3:])
    if isinstance(f, list):
        head = atom(f[0]) if f else None
        return (1 if head in COUNTED else 0) + sum(weight(x, depth) for x in f[1:] if isinstance(x, list)) + (sum(weight(x, depth) for x in f[:1] if isinstance(x, list)))
    return 0

def total(f):
    if isfor(f): return weight(f)
    if isinstance(f, list): return sum(total(x) for x in f)
    return 0

def ev(f, env, depth):
    if isinstance(f, tuple):
        v = f[1]
        if v.startswith('$') and len(v) > 1:
            if v not in env: raise Refused('unbound')
            return ('a', env[v])
        return f
    h = atom(f[0]) if f else None
    if h in ('add', 'sub') and len(f) == 3:
        x = ev(f[1], env, depth)
        if isinstance(x, list): raise Refused('arith')
        r = num(x[1]) + num(atom(f[2])) if h == 'add' else num(x[1]) - num(atom(f[2]))
        if r < 0 or r > BOUND: raise Refused('arith range')
        return ('a', str(r))
    if h in ('name', 'text'):
        if len(f) < 2: raise Refused('empty builder')
        parts = [ev(p, env, depth) for p in f[1:]]
        if any(isinstance(p, list) for p in parts): raise Refused('builder part')
        s = [p[1] for p in parts]
        if h == 'name' and any(x == '' or re.search(r'[\s()"]', x) for x in s): raise Refused('name part')
        return ('a', ''.join(s))
    return items(f, env, depth, True)

def items(fs, env, depth, inside):
    out = []
    for x in fs:
        if isfor(x): out.extend(expand_for(x, env, depth))
        elif inside: out.append(ev(x, env, depth))
        elif isinstance(x, list): out.append(items(x, env, depth, False))
        else: out.append(x)
    return out

def expand_for(f, env, depth):
    if depth + 1 > DEPTH: raise Refused('depth')
    pat = f[1]
    names = [atom(pat)] if isinstance(pat, tuple) else [atom(p) for p in pat]
    for k, v in enumerate(names):
        if not v.startswith('$') or len(v) < 2: raise Refused('var')
        if v in env or v in names[:k]: raise Refused('shadow')
    def heads(x):
        if isfor(x): return [h for y in x[3:] for h in heads(y)]
        return [atom(x[0]) if isinstance(x, list) and x and atom(x[0]) else '']
    if len({h for y in f[3:] for h in heads(y)}) != 1: raise Refused('mixed kinds')
    rows = domain(f[2])
    if any(len(r) != len(names) for r in rows): raise Refused('arity')
    out = []
    for r in rows:
        e = dict(env); e.update(zip(names, r))
        out.extend(items(f[3:], e, depth + 1, True))
    return out

def expand(text):
    f = parse(text)
    if isfor(f): raise Refused('top')
    if total(f) > BOUND: raise Refused('bound')
    return render(items(f, {}, 0, False))

if __name__ == '__main__':
    try: sys.stdout.write(expand(sys.stdin.read()) + '\n')
    except Refused as e: sys.stderr.write(f'refused: {e}\n'); sys.exit(3)
