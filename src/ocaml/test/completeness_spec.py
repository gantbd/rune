"""Reference definitions (written from the design, independent of every implementation) of the bounded lattices
and the finite-product structure that Rune relies on (req/machine-data-completeness-audit-v1.md). The checks in
completeness_check.py are exhaustive over small carriers, so a law that fails here fails for a stated reason."""
from itertools import product as cartesian

# ---- 1. the capability lattice (permits): subsets of the four verbs, plus the top "unbounded" -----------------
VERBS = ('read', 'write', 'create', 'destroy')
TOP = None                                    # (permits ...) absent: no constraint

def norm(a):
    """the denotation: TOP and the full verb set are the same element"""
    return frozenset(VERBS) if a is TOP else frozenset(a)

def p_meet(a, b):
    if a is TOP: return b
    if b is TOP: return a
    return frozenset(a) & frozenset(b)

def p_join(a, b):
    if a is TOP or b is TOP: return TOP
    return frozenset(a) | frozenset(b)

def p_elements():
    subsets = [frozenset(s) for n in range(len(VERBS) + 1) for s in __import__('itertools').combinations(VERBS, n)]
    return [TOP] + subsets

# ---- 2. the tier chain bool < maybe < mu (join) ---------------------------------------------------------------
TIERS = ('bool', 'maybe', 'mu')

def t_join(a, b):
    return TIERS[max(TIERS.index(a), TIERS.index(b))]

def t_meet(a, b):
    return TIERS[min(TIERS.index(a), TIERS.index(b))]

# ---- 3. the groundedness chain quantum < designed < observable < derived < axiom (meet) ------------------------
PHASES = ('quantum', 'designed', 'observable', 'derived', 'axiom')

def e_meet(a, b):
    return PHASES[min(PHASES.index(a), PHASES.index(b))]

def e_join(a, b):
    return PHASES[max(PHASES.index(a), PHASES.index(b))]

def e_fold(grounds):
    """the phase of an entry: the meet over its grounds; NO grounds is quantum (the dominance rule: an ungrounded
    support makes the whole quantum), which is deliberately NOT the empty meet (that would be the top)"""
    if not grounds: return 'quantum'
    out = 'axiom'
    for g in grounds: out = e_meet(out, g)
    return out

# ---- 4. cost: naturals saturating at the certificate bound; choice takes the maximum, sequence adds ------------
CAP = 12

def c_choice(a, b): return max(a, b)
def c_seq(a, b): return min(a + b, CAP)          # checked arithmetic: it saturates at the bound, never wraps

# ---- 5. guards over one scrutinee: finite unions of closed intervals over [0, 2^k), canonical sorted merged ---
def canon(intervals):
    out = []
    for lo, hi in sorted(intervals):
        if out and lo <= out[-1][1] + 1: out[-1] = (out[-1][0], max(out[-1][1], hi))
        else: out.append((lo, hi))
    return tuple(out)

def i_meet(a, b):
    out = []
    for (l1, h1) in a:
        for (l2, h2) in b:
            lo, hi = max(l1, l2), min(h1, h2)
            if lo <= hi: out.append((lo, hi))
    return canon(out)

def i_join(a, b): return canon(list(a) + list(b))

def i_not(a, top):
    out, nxt = [], 0
    for lo, hi in a:
        if lo > nxt: out.append((nxt, lo - 1))
        nxt = hi + 1
    if nxt <= top: out.append((nxt, top))
    return canon(out)

def i_elements(top):
    """every subset of [0, top], in canonical form"""
    pts = range(top + 1)
    seen = set()
    for mask in range(1 << (top + 1)):
        s = [p for p in pts if mask >> p & 1]
        seen.add(canon([(p, p) for p in s]))
    return sorted(seen)

# ---- 6. the packed product encoding (one canonical bit string; the finite product of nodes) --------------------
def bits_of(states):
    return max(0, (states - 1).bit_length())

def pack(types, values):
    """types: state counts in declared order; values: one index each. Returns the canonical byte string."""
    assert len(types) == len(values)
    bits = ''
    for count, v in zip(types, values):
        assert 0 <= v < count
        w = bits_of(count)
        bits += format(v, f'0{w}b') if w else ''
    pad = (-len(bits)) % 8
    bits += '0' * pad
    return bytes(int(bits[i:i + 8], 2) for i in range(0, len(bits), 8))

def unpack(types, data):
    """None when the encoding is not the canonical one: wrong length, an index at or above its count, a set padding bit"""
    total = sum(bits_of(c) for c in types)
    if len(data) != (total + 7) // 8: return None
    bits = ''.join(format(b, '08b') for b in data)
    if any(ch == '1' for ch in bits[total:]): return None
    out, pos = [], 0
    for count in types:
        w = bits_of(count)
        v = int(bits[pos:pos + w], 2) if w else 0
        if v >= count: return None
        out.append(v); pos += w
    return tuple(out)

def bitstring(types, values):
    bits = ''
    for count, v in zip(types, values):
        w = bits_of(count)
        bits += format(v, f'0{w}b') if w else ''
    return bits

def project(types, data, k):
    """component k read as a slice of the bit string"""
    bits = ''.join(format(b, '08b') for b in data)
    pos = sum(bits_of(c) for c in types[:k]); w = bits_of(types[k])
    return int(bits[pos:pos + w], 2) if w else 0
