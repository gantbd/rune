"""Independent checks of `rune scribe`: tokens, disclosure order, section order preservation, and the IR law,
none of which use the code under test (they read files and call only rune scry and rune scribe as black boxes)."""
import re, subprocess, os, sys

TOKEN = re.compile(r'"(?:[^"\\]|\\.)*"|\(|\)|[^\s()";]+')
RANK = {'rosetta': 0, 'permits': 1, 'ref': 2, 'condition': 3, 'initial': 4, 'exits': 4, 'component': 4, 'state': 5, 'machine': 5,
        'edge': 6, 'relation': 7, 'gate': 8, 'signal': 9}

def tokens(text): return TOKEN.findall(text)

def tree(text):
    toks = tokens(text); pos = 0
    def rd():
        nonlocal pos
        t = toks[pos]; pos += 1
        if t == '(':
            out = []
            while toks[pos] != ')': out.append(rd())
            pos += 1; return out
        return t
    return rd()

def head(x): return x[0] if isinstance(x, list) and x and isinstance(x[0], str) else None
def rank(x):
    if head(x) == 'for' and len(x) > 2 and isinstance(x[2], list): return rank(x[2])   # a for takes the rank of what it generates
    if head(x) == 'use' and len(x) > 1 and isinstance(x[1], str): return RANK.get(x[1], 10)   # a use states its kind
    return RANK.get(head(x), 10)

def disclosure(src_text, out_text):
    """children of a top-level machine: output ranks never decrease; per head the order equals the source order."""
    a, b = tree(src_text), tree(out_text)
    if head(a) != 'machine':
        assert a == b, 'a non-machine form must keep its structure exactly'
        return 'kept'
    ra = [rank(c) for c in b[2:] if isinstance(c, list)]
    assert ra == sorted(ra), f'disclosure order violated: {ra}'
    for h in set(head(c) for c in a[2:] if isinstance(c, list)):
        assert [c for c in a[2:] if head(c) == h] == [c for c in b[2:] if head(c) == h], f'order inside the {h} sections changed'
    assert sorted(map(repr, a[2:])) == sorted(map(repr, b[2:])), 'a section was lost, added or altered'
    return 'reordered'

def scry(rune, path_in, path_out):
    r = subprocess.run([rune, 'scry', path_in, '-o', path_out], capture_output=True, text=True)
    return r.returncode == 0

def ir_law(old_ir, new_ir):
    a, b = tree(open(old_ir).read()), tree(open(new_ir).read())
    if head(a) != 'actor': assert a == b, 'IR of a non-machine changed'; return
    strip = lambda t: [c for c in t if head(c) != 'rune-source']
    assert strip(a) == strip(b), 'IR changed outside rune-source'
    sa = [c for c in a if head(c) == 'rune-source']; sb = [c for c in b if head(c) == 'rune-source']
    assert len(sa) == len(sb)
    if sa:
        ca, cb = sa[0][1][2:], sb[0][1][2:]
        assert sorted(map(repr, ca)) == sorted(map(repr, cb)), 'embedded source changed other than order'
        assert [rank(c) for c in cb] == sorted(rank(c) for c in cb), 'embedded source not in disclosure order'

def check_file(rune, path, work, idx):
    """returns 'refused' | 'ok-reordered' | 'ok-kept'; raises AssertionError on any broken law"""
    base = f'{idx}-{os.path.basename(path)}'
    src = os.path.join(work, 'src-' + base); out = os.path.join(work, 'out-' + base)
    open(src, 'wb').write(open(path, 'rb').read())
    accepted = scry(rune, src, src + '.ir')
    r = subprocess.run([rune, 'scribe', '-o', out, src], capture_output=True, text=True)
    if not accepted:
        assert r.returncode == 2 and not os.path.exists(out), f'{path}: Scry refuses it but scribe did not (rc {r.returncode})'
        return 'refused'
    assert r.returncode == 0, f'{path}: Scry accepts it but scribe refused: {r.stderr[:200]}'
    s, o = open(src).read(), open(out).read()
    assert sorted(tokens(s)) == sorted(tokens(o)), f'{path}: tokens changed'
    kind = disclosure(s, o)
    again = subprocess.run([rune, 'scribe', '--check', out], capture_output=True, text=True)
    assert again.returncode == 0 and again.stdout == '', f'{path}: not idempotent'
    assert scry(rune, out, out + '.ir'), f'{path}: scribed output refused by Scry'
    ir_law(src + '.ir', out + '.ir')
    return 'ok-' + kind
