"""Exhaustive law checks over the reference definitions. Each function returns a list of violated laws (empty = sound)."""
import itertools, completeness_spec as s

def lattice_laws(elements, meet, join, top, bottom, eq=lambda a, b: a == b, boolean=None, distributive=False):
    bad = []
    E = elements
    for a in E:
        if not eq(meet(a, a), a): bad.append('meet idempotent')
        if not eq(join(a, a), a): bad.append('join idempotent')
        if not eq(meet(a, top), a): bad.append('top is the meet identity')
        if not eq(join(a, bottom), a): bad.append('bottom is the join identity')
        if not eq(join(a, top), top): bad.append('top absorbs join')
        if not eq(meet(a, bottom), bottom): bad.append('bottom absorbs meet')
    for a, b in itertools.product(E, E):
        if not eq(meet(a, b), meet(b, a)): bad.append('meet commutative')
        if not eq(join(a, b), join(b, a)): bad.append('join commutative')
        if not eq(meet(a, join(a, b)), a): bad.append('absorption meet over join')
        if not eq(join(a, meet(a, b)), a): bad.append('absorption join over meet')
        if not any(eq(meet(a, b), x) for x in E): bad.append('meet is closed')
        if not any(eq(join(a, b), x) for x in E): bad.append('join is closed')
    for a, b, c in itertools.product(E, E, E):
        if not eq(meet(a, meet(b, c)), meet(meet(a, b), c)): bad.append('meet associative')
        if not eq(join(a, join(b, c)), join(join(a, b), c)): bad.append('join associative')
        if distributive and not eq(meet(a, join(b, c)), join(meet(a, b), meet(a, c))): bad.append('meet distributes over join')
    if boolean:
        for a in E:
            n = boolean(a)
            if not eq(join(a, n), top): bad.append('a or not a is the top')
            if not eq(meet(a, n), bottom): bad.append('a and not a is the bottom')
    return sorted(set(bad))

def permits_laws():
    E = s.p_elements()
    return lattice_laws(E, s.p_meet, s.p_join, s.TOP, frozenset(), eq=lambda a, b: s.norm(a) == s.norm(b),
                        distributive=True, boolean=lambda a: frozenset(s.VERBS) - s.norm(a))

def tier_laws():
    return lattice_laws(list(s.TIERS), s.t_meet, s.t_join, 'mu', 'bool', distributive=True)

def evidence_laws():
    bad = lattice_laws(list(s.PHASES), s.e_meet, s.e_join, 'axiom', 'quantum', distributive=True)
    # the fold: monotone in its grounds, order independent, and ungrounded is the bottom
    if s.e_fold([]) != 'quantum': bad.append('ungrounded is quantum')
    for g in itertools.product(s.PHASES, repeat=3):
        if any(s.e_fold(list(p)) != s.e_fold(list(g)) for p in itertools.permutations(g)): bad.append('fold order independent')
        for h in s.PHASES:
            if s.PHASES.index(s.e_fold(list(g) + [h])) > s.PHASES.index(s.e_fold(list(g))): bad.append('adding a ground never raises the phase')
    return sorted(set(bad))

def cost_laws():
    bad = []
    C = list(range(s.CAP + 1))
    bad += lattice_laws(C, min, s.c_choice, s.CAP, 0)
    for a in C:
        if s.c_seq(a, 0) != a or s.c_seq(0, a) != a: bad.append('sequence has unit 0')
        if s.c_seq(a, s.CAP) != s.CAP: bad.append('the cap absorbs a sequence')
    for a, b, c in itertools.product(C, C, C):
        if s.c_seq(a, s.c_seq(b, c)) != s.c_seq(s.c_seq(a, b), c): bad.append('sequence associative')
        if s.c_seq(a, s.c_choice(b, c)) != s.c_choice(s.c_seq(a, b), s.c_seq(a, c)): bad.append('sequence distributes over choice')
    for a, b in itertools.product(C, C):
        if s.c_seq(a, b) != s.c_seq(b, a): bad.append('sequence commutative')
        if s.c_seq(a, b) < max(a, b): bad.append('sequence never shrinks')
    return sorted(set(bad))

def interval_laws(top=4):
    E = s.i_elements(top)
    bad = lattice_laws(E, s.i_meet, s.i_join, s.canon([(0, top)]), (), distributive=True, boolean=lambda a: s.i_not(a, top))
    for a in E:
        if s.canon(list(a)) != a: bad.append('elements are canonical')
        if s.i_not(s.i_not(a, top), top) != a: bad.append('double complement')
    for a, b in itertools.product(E, E):
        if s.i_not(s.i_join(a, b), top) != s.i_meet(s.i_not(a, top), s.i_not(b, top)): bad.append('de morgan')
    return sorted(set(bad))

def packed_laws():
    bad = []
    shapes = [(2,), (3,), (2, 2), (4, 3), (2, 5, 2), (1, 2), (8, 2, 3), (2,) * 9, (3, 1, 7), ()]
    for types in shapes:
        seen = {}
        for values in itertools.product(*[range(c) for c in types]):
            data = s.pack(types, values)
            if s.unpack(types, data) != tuple(values): bad.append('unpack inverts pack')
            if data in seen: bad.append('pack is injective')
            seen[data] = values
            for k in range(len(types)):
                if s.project(types, data, k) != values[k]: bad.append('a projection is a slice')
        total = sum(s.bits_of(c) for c in types)
        for data_int in range(min(1 << ((total + 7) // 8 * 8), 4096)):
            data = data_int.to_bytes((total + 7) // 8, 'big') if total else b''
            u = s.unpack(types, data)
            if u is not None and s.pack(types, u) != data: bad.append('one encoding per tuple (no non canonical accepted)')
        if s.unpack(types, s.pack(types, tuple(0 for _ in types)) + b'\x00') is not None: bad.append('wrong length refused')
        if types and total % 8 and s.unpack(types, bytes([s.pack(types, tuple(0 for _ in types))[-1] | 1])) is not None: bad.append('a set padding bit refused')
    # the width of a component is exactly ceil(log2 of its state count), and 0 for a single state
    import math
    for c in range(1, 300):
        if s.bits_of(c) != (0 if c == 1 else math.ceil(math.log2(c))): bad.append('the width is ceil(log2 states)')
    # the encoding of a product is the concatenation: a monoid homomorphism with the empty product as unit
    for ta, tb in itertools.product([(), (2,), (3, 2), (5,)], repeat=2):
        for va in itertools.product(*[range(c) for c in ta]):
            for vb in itertools.product(*[range(c) for c in tb]):
                if s.bitstring(ta + tb, va + vb) != s.bitstring(ta, va) + s.bitstring(tb, vb): bad.append('the encoding concatenates')
    for ta, tb, tc in itertools.product([(), (2,), (3,)], repeat=3):
        if s.bitstring(ta + tb + tc, (0,) * len(ta + tb + tc)) != s.bitstring(ta, (0,) * len(ta)) + s.bitstring(tb + tc, (0,) * len(tb + tc)): bad.append('product is associative')
    # an index at or above its state count is never packable and never unpackable
    if s.unpack((3,), bytes([0b11000000])) is not None: bad.append('index at the count refused')
    return sorted(set(bad))

ALL = [('permits lattice', permits_laws), ('tier chain', tier_laws), ('evidence chain and fold', evidence_laws),
       ('cost (saturating) monoid and lattice', cost_laws), ('interval Boolean algebra', interval_laws), ('packed product', packed_laws)]

if __name__ == '__main__':
    import sys
    worst = 0
    for name, f in ALL:
        v = f()
        print(f'  {name}: {"sound" if not v else "VIOLATED " + ", ".join(v)}')
        worst += bool(v)
    sys.exit(1 if worst else 0)
