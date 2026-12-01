"""Independent checker of fsm/rune-target-table-v1.config.rune (no Scry, no Weave)."""
import re, sys

def parse(text):
    toks = re.findall(r'"(?:[^"\\]|\\.)*"|\(|\)|[^\s()"]+', text)
    pos = 0
    def rd():
        nonlocal pos
        t = toks[pos]; pos += 1
        if t == '(':
            out = []
            while toks[pos] != ')': out.append(rd())
            pos += 1
            return out
        return t
    return rd()

def sect(tree, name):
    for x in tree[2:]:
        if isinstance(x, list) and x and x[0] == name: return x[1:]
    raise AssertionError(f'missing section {name}')

def names(items, head):
    out = []
    for x in items:
        assert isinstance(x, list) and x[0] == head, f'expected ({head} ...)'
        out.append(x[1])
    return out

def field(t, key):
    for x in t[2:]:
        if isinstance(x, list) and x[0] == key: return x[1:]
    raise AssertionError(f'{t[1]}: missing {key}')

def check(text, receipts):
    tree = parse(text)
    isas = sect(tree, 'isas'); conts = sect(tree, 'containers'); abis = sect(tree, 'abis'); tg = sect(tree, 'targets')
    I, C, A, T = names(isas, 'isa'), names(conts, 'container'), names(abis, 'abi'), names(tg, 'target')
    for label, L in (('isas', I), ('containers', C), ('abis', A), ('targets', T)):
        assert L == sorted(L) and len(set(L)) == len(L), f'{label} must ascend strictly: {L}'
    seen = {}
    for t in tg:
        n = t[1]
        isa, cont, abi = field(t, 'isa')[0], field(t, 'container')[0], field(t, 'abi')[0]
        assert isa in I, f'{n}: unknown isa {isa}'
        assert cont in C, f'{n}: unknown container {cont}'
        assert abi in A, f'{n}: unknown abi {abi}'
        assert n.split('-')[0] + ('-' + n.split('-')[1] if n.startswith('x86-64') else '') in (isa, 'aarch64' if isa == 'a64' else isa), f'{n}: triple does not name isa {isa}'
        key = (isa, cont, abi)
        assert key not in seen, f'{n}: same isa/container/abi as {seen[key]}'
        seen[key] = n
        ready = field(t, 'readiness')[0]
        assert ready in ('implemented', 'designed'), f'{n}: readiness {ready}'
        grounds = [g for g in field(t, 'grounds-in')]
        rs = [g[1] for g in grounds if g[0] == 'receipt']
        assert all(r in receipts for r in rs), f'{n}: receipt not registered'
        if ready == 'implemented': assert rs, f'{n}: implemented needs a differential receipt'
        else: assert not rs, f'{n}: a designed target cannot cite a receipt'
        assert field(t, 'profiles'), f'{n}: needs a profile'
        if cont == 'mach-o': assert field(t, 'signing')[0] == 'ad-hoc-required', f'{n}: mach-o needs signing'
        if cont in ('elf', 'pe'): assert field(t, 'signing')[0] == 'none', f'{n}: {cont} is unsigned'
    first = [x for x in sect(tree, 'order') if x[0] == 'first'][0][1]
    byname = {t[1]: t for t in tg}
    assert first in byname, f'order.first {first} is not a target'
    assert field(byname[first], 'readiness')[0] == 'designed', 'order.first must still be designed'
    return T

if __name__ == '__main__':
    print(check(open(sys.argv[1]).read(), {'test-engrave-machine-kernel'}))
