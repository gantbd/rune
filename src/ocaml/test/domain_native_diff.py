#!/usr/bin/env python3
"""Differential qualification of domain-native-v1.

usage: domain_native_diff.py RUNE FIXTURE.domain.rune ENTRY WORKDIR

The same typed IR is run through two independent backends: the native executable compiled
by Rune and the Rust projection compiled by rustc. Every function is called on a
boundary-covering vector set and the canonical result words must be equal. Types, vectors,
Rust literals and canonical words are all derived from the typed IR itself.
"""
import itertools, os, re, shutil, struct, subprocess, sys

rune, fixture, entry, work = sys.argv[1:5]
os.makedirs(work, exist_ok=True)
stem = os.path.basename(fixture)[: -len('.domain.rune')]
shutil.copy(fixture, f'{work}/{stem}.domain.rune')
src = f'{work}/{stem}.domain.rune'


def run(*args, **kw):
    return subprocess.run(list(args), capture_output=True, **kw)


assert run(rune, 'weave', '--profile', 'domain-native-v1', '--entry', entry, src).returncode == 0, 'native weave'
r = run(rune, 'engrave', '--target', 'aarch64-apple-darwin-domain-native-v1', f'{src}.obj', '-o', f'{work}/native')
assert r.returncode == 0, ('engrave', r.stderr[:200])
assert run(rune, 'weave', '--target', 'rust', '--out-dir', f'{work}/rs', f'{src}.ir').returncode == 0, 'rust projection'


# ---- a tiny s-expression reader for the typed IR ----
def parse(text):
    pos = 0

    def node():
        nonlocal pos
        while text[pos] in ' \n\t':
            pos += 1
        if text[pos] == '(':
            pos += 1
            items = []
            while True:
                while text[pos] in ' \n\t':
                    pos += 1
                if text[pos] == ')':
                    pos += 1
                    return items
                items.append(node())
        if text[pos] == '"':
            end = pos + 1
            while text[end] != '"':
                end += 2 if text[end] == '\\' else 1
            value = text[pos:end + 1]
            pos = end + 1
            return value
        end = pos
        while text[end] not in ' \n\t()':
            end += 1
        value = text[pos:end]
        pos = end
        return value

    return node()


ir = parse(open(f'{src}.ir').read())


def section(name):
    return next((x[1:] for x in ir if isinstance(x, list) and x and x[0] == name), [])


newtypes, records, enums, funcs = {}, {}, {}, []
for decl in section('types'):
    if decl[0] == 'newtype':
        newtypes[decl[1]] = decl[2]
    elif decl[0] == 'record':
        records[decl[1]] = [(f[1], f[2]) for f in decl[2:]]
    elif decl[0] == 'enum':
        enums[decl[1]] = [(v[1], v[2] if len(v) > 2 else None) for v in decl[2:]]
for f in section('functions'):
    args = [(a[1], a[2]) for a in f[2][1:]]
    funcs.append((f[1], args, f[3][1]))

M = 2**64 - 1
POOL = [0, 1, 2, 7, 2**63, M - 1, M]
INTS = {'u8': 8, 'u16': 16, 'u32': 32, 'u64': 64}


def is_int(t):
    return isinstance(t, str) and t in INTS


def int_pool(bits):
    top = 2**bits - 1
    half = 2**(bits - 1)
    return sorted({0, 1, 2, 3, 7, half - 1, half, half + 1, top - 1, top, 0x5A & top, 0xA5 & top, 0x1234567 & top})


def ty_words(t):
    if is_int(t) or t == 'bool':
        return 1
    if isinstance(t, str):
        if t in newtypes:
            return 1
        if t in records:
            return sum(ty_words(ft) for _, ft in records[t])
        return 1 + max([ty_words(p) if p else 0 for _, p in enums[t]])
    if t[0] == 'bounded-seq':
        return 1 + int(t[2]) * ty_words(t[1])
    if t[0] == 'option':
        return 1 + ty_words(t[1])
    if t[0] == 'result':
        return 1 + max(ty_words(t[1]), ty_words(t[2]))
    if t[0] == 'pair':
        return ty_words(t[1]) + ty_words(t[2])
    raise AssertionError(t)


def samples(t, k=0):
    """A small, boundary-covering sample of values of type t. k rotates the choice."""
    if is_int(t):
        pool = int_pool(INTS[t])
        return [pool[(k * 3 + i * 5) % len(pool)] for i in range(4)] + [0, 2**INTS[t] - 1]
    if t == 'bool':
        return [0, 1]
    if isinstance(t, str):
        if t in newtypes:
            return samples('u64', k)[:4]
        if t in records:
            fs = records[t]
            n = 4
            def pick(ft, i, j):
                options = samples(ft, k + i + j)
                return options[(i + j) % len(options)]
            return [tuple(pick(ft, i, j) for j, (_, ft) in enumerate(fs)) for i in range(n)]
        out = []
        for idx, (_, p) in enumerate(enums[t]):
            if p is None:
                out.append((idx, None))
            else:
                for v in samples(p, k + idx)[:2]:
                    out.append((idx, v))
        return out
    if t[0] == 'bounded-seq':
        n = int(t[2])
        pool = samples(t[1], k)
        out = []
        for length in sorted({0, 1, 2, max(n // 2, 1), n}):
            out.append(('seq', tuple(pool[(k + i) % len(pool)] for i in range(length))))
        return out
    if t[0] == 'option':
        return [None] + [('some', v) for v in samples(t[1], k)[:2]]
    if t[0] == 'result':
        return [('ok', v) for v in samples(t[1], k)[:2]] + [('err', v) for v in samples(t[2], k)[:2]]
    if t[0] == 'pair':
        return [(a, b) for a in samples(t[1], k)[:3] for b in samples(t[2], k + 1)[:2]]
    raise AssertionError(t)


def flatten(t, v):
    if is_int(t) or t == 'bool':
        return [v]
    if isinstance(t, str):
        if t in newtypes:
            return [v]
        if t in records:
            return [w for (_, ft), x in zip(records[t], v) for w in flatten(ft, x)]
        idx, payload = v
        p = enums[t][idx][1]
        words = [idx] + (flatten(p, payload) if p else [])
        return words + [0] * (ty_words(t) - len(words))
    if t[0] == 'bounded-seq':
        items = [w for x in v[1] for w in flatten(t[1], x)]
        return [len(v[1])] + items + [0] * (int(t[2]) * ty_words(t[1]) - len(items))
    if t[0] == 'option':
        words = [0] if v is None else [1] + flatten(t[1], v[1])
        return words + [0] * (ty_words(t) - len(words))
    if t[0] == 'result':
        tag = 0 if v[0] == 'ok' else 1
        words = [tag] + flatten(t[1] if tag == 0 else t[2], v[1])
        return words + [0] * (ty_words(t) - len(words))
    if t[0] == 'pair':
        return flatten(t[1], v[0]) + flatten(t[2], v[1])
    raise AssertionError(t)


def rust_ty(t):
    if is_int(t):
        return t
    if t == 'bool':
        return 'bool'
    if isinstance(t, str):
        return t
    if t[0] == 'bounded-seq':
        return f'BoundedSeq<{rust_ty(t[1])}, {t[2]}>'
    if t[0] == 'option':
        return f'Option<{rust_ty(t[1])}>'
    if t[0] == 'result':
        return f'Result<{rust_ty(t[1])}, {rust_ty(t[2])}>'
    return f'({rust_ty(t[1])}, {rust_ty(t[2])})'


def lit(t, v):
    if is_int(t):
        return f'{v}{t}'
    if t == 'bool':
        return 'true' if v else 'false'
    if isinstance(t, str):
        if t in newtypes:
            return f'{t}({v}u64)'
        if t in records:
            return f'{t} {{ ' + ', '.join(f'{n}: {lit(ft, x)}' for (n, ft), x in zip(records[t], v)) + ' }'
        idx, payload = v
        name, p = enums[t][idx]
        return f'{t}::{name}' + (f'({lit(p, payload)})' if p else '')
    if t[0] == 'bounded-seq':
        return f'mk::<{rust_ty(t[1])}, {t[2]}>(&[' + ', '.join(lit(t[1], x) for x in v[1]) + '])'
    if t[0] == 'option':
        return 'None' if v is None else f'Some({lit(t[1], v[1])})'
    if t[0] == 'result':
        return f'Ok({lit(t[1], v[1])})' if v[0] == 'ok' else f'Err({lit(t[2], v[1])})'
    return f'({lit(t[1], v[0])}, {lit(t[2], v[1])})'


counter = itertools.count()


def push_words(expr, t, indent):
    """Rust statements pushing the canonical words of `expr` (an owned value) to `out`."""
    pad = ' ' * indent
    if is_int(t):
        return f'{pad}out.push({expr} as u64);\n'
    if t == 'bool':
        return f'{pad}out.push({expr} as u64);\n'
    if isinstance(t, str):
        if t in newtypes:
            return f'{pad}out.push({expr}.0);\n'
        if t in records:
            return ''.join(push_words(f'{expr}.{n}', ft, indent) for n, ft in records[t])
        total = ty_words(t)
        arms = []
        for idx, (name, p) in enumerate(enums[t]):
            v = f'v{next(counter)}'
            head = f'{t}::{name}' + (f'({v})' if p else '')
            body = f'out.push({idx}u64); let start = out.len();'
            if p:
                body += '\n' + push_words(v, p, indent + 8)
            body += f'{pad}        let used = out.len() - start + 1; for _ in used..{total} {{ out.push(0); }}'
            arms.append(f'{pad}    {head} => {{ {body} }}\n')
        return f'{pad}match {expr} {{\n' + ''.join(arms) + f'{pad}}}\n'
    total = ty_words(t)
    if t[0] == 'bounded-seq':
        v = f'v{next(counter)}'
        return (f'{pad}{{ let {v} = {expr}; out.push({v}.len() as u64); let mut count = 0usize;\n'
                f'{pad}  for x in {v}.iter() {{ out.push(*x as u64); count += 1; }}\n'
                f'{pad}  for _ in count..{int(t[2])} {{ out.push(0); }} }}\n')
    if t[0] == 'option':
        v = f'v{next(counter)}'
        return (f'{pad}match {expr} {{\n{pad}    None => {{ for _ in 0..{total} {{ out.push(0); }} }}\n'
                f'{pad}    Some({v}) => {{ out.push(1u64); let start = out.len();\n'
                + push_words(v, t[1], indent + 8)
                + f'{pad}        let used = out.len() - start + 1; for _ in used..{total} {{ out.push(0); }} }}\n{pad}}}\n')
    if t[0] == 'result':
        a, b = f'v{next(counter)}', f'v{next(counter)}'
        return (f'{pad}match {expr} {{\n{pad}    Ok({a}) => {{ out.push(0u64); let start = out.len();\n'
                + push_words(a, t[1], indent + 8)
                + f'{pad}        let used = out.len() - start + 1; for _ in used..{total} {{ out.push(0); }} }}\n'
                f'{pad}    Err({b}) => {{ out.push(1u64); let start = out.len();\n'
                + push_words(b, t[2], indent + 8)
                + f'{pad}        let used = out.len() - start + 1; for _ in used..{total} {{ out.push(0); }} }}\n{pad}}}\n')
    pv = f'p{next(counter)}'
    return (f'{pad}{{ let {pv} = {expr};\n' + push_words(f'{pv}.0', t[1], indent + 2)
            + push_words(f'{pv}.1', t[2], indent + 2) + f'{pad}}}\n')


# ---- vectors ----
cases = []
for fi, (name, args, ret) in enumerate(funcs):
    pools = [samples(t, i) for i, (_, t) in enumerate(args)]
    combos = list(itertools.product(*pools)) if pools else [()]
    if len(combos) > 160:
        step = len(combos) / 160
        combos = [combos[int(i * step)] for i in range(160)] + [combos[-1]]
    for v in combos:
        cases.append((fi, v))

module = stem
rust = [f'#[path = "rs/{module}.rs"]', 'mod generated;', f'use generated::{module}::*;',
        'fn mk<T: Clone, const N: usize>(items: &[T]) -> BoundedSeq<T, N> {',
        '    let mut s = BoundedSeq::<T, N>::default();',
        '    for x in items { s = s.pushed(x.clone()).unwrap(); }',
        '    s',
        '}',
        'fn main() {',
        '    let mut out: Vec<u64> = Vec::new();']
for n, (fi, v) in enumerate(cases):
    name, args, ret = funcs[fi]
    call = f'{name}({", ".join(lit(t, x) for (_, t), x in zip(args, v))})'
    rust.append('    out.clear();')
    rust.append(f'    {{ let r: {rust_ty(ret)} = {call};')
    rust.append(push_words('r', ret, 8).rstrip('\n'))
    rust.append(f'    }} println!("{n} {{}}", out.iter().map(|w| w.to_string()).collect::<Vec<_>>().join(" "));')
rust.append('}')
open(f'{work}/diff.rs', 'w').write('\n'.join(rust) + '\n')
build = run('rustc', '--edition', '2021', '-A', 'warnings', '-o', f'{work}/diff', f'{work}/diff.rs')
assert build.returncode == 0, build.stderr.decode()[:2000]
expected = {}
for line in run(f'{work}/diff').stdout.decode().split('\n'):
    if line:
        parts = line.split()
        expected[int(parts[0])] = [int(x) for x in parts[1:]]

exe = f'{work}/native'
for n, (fi, v) in enumerate(cases):
    name, args, ret = funcs[fi]
    words = [w for (_, t), x in zip(args, v) for w in flatten(t, x)]
    req = struct.pack('>H', fi) + b''.join(struct.pack('>Q', w) for w in words)
    r = subprocess.run([exe], input=req, capture_output=True)
    assert r.returncode == 0, (name, v, r.returncode, r.stderr)
    got = list(struct.unpack(f'>{len(r.stdout) // 8}Q', r.stdout))
    assert got == expected[n], (name, v, got, expected[n])
    assert len(got) == ty_words(ret), (name, got)


# ---- malformed requests exit 64 with no output ----
def refuse(req, why):
    r = subprocess.run([exe], input=req, capture_output=True)
    assert r.returncode == 64 and r.stdout == b'', (why, req[:20], r.returncode, r.stdout[:16])


refuse(b'', 'empty')
refuse(b'\x00', 'short')
refuse(struct.pack('>H', len(funcs)) + b'\x00' * 8, 'index out of range')
bad = 0


def is_sum(t):
    return (isinstance(t, str) and t in enums) or (isinstance(t, list) and t[0] in ('option', 'result'))


for fi, (name, args, ret) in enumerate(funcs):
    first = [samples(t)[0] for _, t in args]
    good = [flatten(t, v) for (_, t), v in zip(args, first)]
    flat = [w for ws in good for w in ws]
    base = struct.pack('>H', fi)

    def request(words):
        return base + b''.join(struct.pack('>Q', w) for w in words)

    refuse(request(flat) + b'\x00', f'{name} long')
    if flat:
        refuse(request(flat[:-1]) + b'\x00', f'{name} short')
    pos = 0
    for (_, t), ws, v in zip(args, good, first):
        if t == 'bool':
            w = list(flat); w[pos] = 2
            refuse(request(w), f'{name} bool 2'); bad += 1
        if is_int(t) and INTS[t] < 64:
            # a narrow integer argument must be canonical: one past its maximum is refused
            w = list(flat); w[pos] = 2 ** INTS[t]
            refuse(request(w), f'{name} {t} out of range'); bad += 1
        if isinstance(t, list) and t[0] == 'bounded-seq':
            n = int(t[2])
            w = list(flat); w[pos] = n + 1
            refuse(request(w), f'{name} length over capacity'); bad += 1
            w = list(flat); w[pos] = 0; w[pos + n] = 1
            refuse(request(w), f'{name} nonzero padding'); bad += 1
            if t[1] in INTS and INTS[t[1]] < 64:
                w = list(flat); w[pos] = 1; w[pos + 1] = 2 ** INTS[t[1]]
                refuse(request(w), f'{name} item out of range'); bad += 1
            if t[1] == 'bool':
                w = list(flat); w[pos] = 1; w[pos + 1] = 2
                refuse(request(w), f'{name} bool item 2'); bad += 1
        if is_sum(t):
            w = list(flat); w[pos] = 9
            refuse(request(w), f'{name} tag out of range'); bad += 1
            # a payload-less first variant must have all of its spare words zero
            if len(ws) > 1 and all(x == 0 for x in ws[1:]):
                w = list(flat); w[pos + 1] = 5
                refuse(request(w), f'{name} nonzero padding'); bad += 1
        pos += len(ws)

print(f'  {stem}: {len(cases)} calls over {len(funcs)} functions equal compiled Rust; {bad} corrupt requests refused')
