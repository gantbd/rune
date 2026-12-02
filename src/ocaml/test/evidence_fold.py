"""Independent oracle for the evidence-phase fold of the lowering catalogue.

A fidelity phase is COMPUTED, never stamped (Engram grounding DAG): the meet, in the groundedness
order  quantum < designed < observable < derived < axiom,  over grounds-in edges. The phase belongs to one LOWERING of
an entry: its grounds are the entry's own (theorems and derivations, shared by every lowering) together with the
grounds written inside that lowering (the receipts, each of which qualifies one lowering and no other).
  (theorem ID)       axiom if ID is in the theorem registry, else quantum (an unregistered citation)
  (receipt ID)       observable if ID is in the receipts registry, else quantum (no measurement yet)
  (choice ID)        designed
  (derived-from E)   the phase of the SAME lowering of entry E, capped at derived (an entailment edge)
  no grounds         quantum
Admission: a lowering of an entry is admitted only at observable or above. The input is Scry's canonical IR of
the catalogue config, so this reads the same bytes every phase reads and shares no code with Weave."""
import re

ORDER = ['quantum', 'designed', 'observable', 'derived', 'axiom']
RANK = {p: i for i, p in enumerate(ORDER)}


def parse(text):
    toks = re.findall(r'"(?:[^"\\]|\\.)*"|\(|\)|[^\s()"]+', text)
    pos = 0
    def node():
        nonlocal pos
        t = toks[pos]; pos += 1
        if t == '(':
            out = []
            while toks[pos] != ')':
                out.append(node())
            pos += 1
            return out
        return t
    return node()


def head(x):
    return x[0] if isinstance(x, list) and x and isinstance(x[0], str) else None


def load(ir_text):
    """entries[name] = {'grounds': entry-level grounds, 'lowerings': {lowering: [its grounds]}, 'cost': int, 'kind': str}"""
    cfg = parse(ir_text)
    assert head(cfg) == 'config', 'not a config'
    theorems = set()
    entries = {}
    for c in cfg[2:]:
        h = head(c)
        if h == 'theorems':
            theorems |= {t[1] for t in c[1:] if head(t) == 'theorem'}
        elif h == 'receipts':
            raise AssertionError('receipts are grounds of a lowering and a registry elsewhere, never a list here')
        elif h == 'atom':
            grounds, lowerings, cost, kind = [], {}, None, None
            for f in c[2:]:
                if head(f) == 'grounds-in':
                    grounds = [(g[0], g[1]) for g in f[1:]]
                elif head(f) == 'lowering':
                    own = [x for x in f[2:] if head(x) == 'grounds-in']
                    lowerings[f[1]] = [(g[0], g[1]) for g in own[0][1:]] if own else []
                elif head(f) == 'cost':
                    cost = int(f[1])
                elif head(f) == 'kind':
                    kind = f[1]
            entries[c[1]] = {'grounds': grounds, 'lowerings': lowerings, 'cost': cost, 'kind': kind}
    return entries, theorems


def fold(entries, theorems, receipts, variant='reference'):
    """{(entry, lowering): phase}"""
    memo, active = {}, set()
    def phase(name, low):
        key = (name, low)
        if key in memo: return memo[key]
        assert key not in active, f'a derived-from cycle through {name}'
        active.add(key)
        ps = []
        for kind, ident in entries[name]['grounds'] + entries[name]['lowerings'].get(low, []):
            if kind == 'theorem':
                ps.append('axiom' if ident in theorems else 'quantum')
            elif kind == 'receipt':
                known = ident in receipts
                ps.append('observable' if (known or variant == 'unregistered-receipt-counts') else 'quantum')
            elif kind == 'choice':
                if variant != 'choice-ignored': ps.append('designed')
            elif kind == 'derived-from':
                if variant != 'derivation-ignored':
                    # the derivation is of the same lowering of the other entry; the variant reads the wrong one
                    p = phase(ident, low if variant != 'derivation-from-other-lowering' else ('vm' if low != 'vm' else 'aarch64'))
                    ps.append(p if RANK[p] <= RANK['derived'] else 'derived')
            else:
                raise AssertionError(f'unknown ground {kind}')
        if not ps:
            result = 'designed' if variant == 'empty-is-designed' else 'quantum'
        elif variant == 'max-not-meet':
            result = max(ps, key=RANK.get)
        else:
            result = min(ps, key=RANK.get)
        active.discard(key); memo[key] = result
        return result
    return {(n, low): phase(n, low) for n in entries for low in entries[n]['lowerings']}


def admitted(phases):
    return sorted(k for k, p in phases.items() if RANK[p] >= RANK['observable'])
