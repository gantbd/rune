"""Independent oracle for the evidence-phase fold of the lowering catalogue.

A fidelity phase is COMPUTED, never stamped (Engram grounding DAG): the meet, in the groundedness
order  quantum < designed < observable < derived < axiom,  over an entry's grounds-in edges.
  (theorem ID)       axiom if ID is in the theorem registry, else quantum (an unregistered citation)
  (receipt ID)       observable if ID is in the receipts registry, else quantum (no measurement yet)
  (choice ID)        designed
  (derived-from E)   the phase of entry E, capped at derived (an entailment edge)
  no grounds         quantum
Admission: a lowering is admitted only at observable or above. The input is Scry's canonical IR of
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
    cfg = parse(ir_text)
    assert head(cfg) == 'config', 'not a config'
    theorems = {c[1] for c in cfg if head(c) == 'theorems' for _ in [0]} if False else set()
    entries, receipts = {}, set()
    for c in cfg[2:]:
        h = head(c)
        if h == 'theorems':
            theorems |= {t[1] for t in c[1:] if head(t) == 'theorem'}
        elif h == 'receipts':
            receipts |= {r[1] for r in c[1:] if head(r) == 'receipt'}
        elif h == 'atom':
            grounds = []
            lowerings = []
            for f in c[2:]:
                if head(f) == 'grounds-in':
                    grounds = [(g[0], g[1]) for g in f[1:]]
                elif head(f) == 'lowering':
                    lowerings.append(f[1])
            entries[c[1]] = {'grounds': grounds, 'lowerings': lowerings}
    return entries, theorems, receipts


def fold(entries, theorems, receipts, variant='reference'):
    memo, active = {}, set()
    def phase(name):
        if name in memo: return memo[name]
        assert name not in active, f'a derived-from cycle through {name}'
        active.add(name)
        grounds = entries[name]['grounds']
        ps = []
        for kind, ident in grounds:
            if kind == 'theorem':
                ps.append('axiom' if ident in theorems else 'quantum')
            elif kind == 'receipt':
                known = ident in receipts
                ps.append('observable' if (known or variant == 'unregistered-receipt-counts') else 'quantum')
            elif kind == 'choice':
                if variant != 'choice-ignored': ps.append('designed')
            elif kind == 'derived-from':
                if variant != 'derivation-ignored':
                    p = phase(ident)
                    ps.append(p if RANK[p] <= RANK['derived'] else 'derived')
            else:
                raise AssertionError(f'unknown ground {kind}')
        if not ps:
            result = 'designed' if variant == 'empty-is-designed' else 'quantum'
        elif variant == 'max-not-meet':
            result = max(ps, key=RANK.get)
        else:
            result = min(ps, key=RANK.get)
        active.discard(name); memo[name] = result
        return result
    return {n: phase(n) for n in entries}


def admitted(phases):
    return sorted(n for n, p in phases.items() if RANK[p] >= RANK['observable'])
