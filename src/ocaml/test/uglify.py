#!/usr/bin/env python3
"""Make a canonical machine non-canonical without changing its meaning: one line, and its section kinds in reverse
disclosure order (the order inside each kind is kept). `rune scribe` of the result must give the canonical text back."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from scribe_check import tree, rank

def show(x): return '(' + ' '.join(show(c) for c in x) + ')' if isinstance(x, list) else x

def uglify(text):
    t = tree(text)
    if t[0] != 'machine': return ' '.join(text.split()) + '\n'
    head, kids = t[:2], t[2:]
    ranks = sorted({rank(k) for k in kids}, reverse=True)
    out = [k for r in ranks for k in kids if rank(k) == r]
    return show(head + out) + '\n'

if __name__ == '__main__':
    open(sys.argv[2], 'w').write(uglify(open(sys.argv[1]).read()))
