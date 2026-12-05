#!/usr/bin/env python3
"""Generator of fsm/rune-flat-v1.machine.rune (the flat printer, design fsm/rune-flat-print-v1). The machine is the source of truth once it is
scribed; this file reproduces its text, and the test recomputes it and compares, so the two cannot drift. `build(fault)` returns the same machine
with one injected fault, for the mutation checks of run_flat_v1_tests.sh."""
import sys

WS = '(set 9 10 13 32)'
OTHER = [(0, 8), (11, 12), (14, 31), (33, 33), (35, 39), (42, 255)]       # every byte that is not whitespace, a parenthesis or a quote
STRING_OTHER = [(0, 33), (35, 91), (93, 255)]
OLD, SP, OPEN, CLOSE, QUOTE, BSL = '(old ch)', '32', '40', '41', '34', '92'

def q(s): return '"' + s + '"'

def ros(what, why):
    return (f'(rosetta (intent {q(what)}) (values exact-input) (outcomes {q(what)}) (who "the flat printer") (what {q(what)}) '
            f'(when "on the path") (where "boundary") (why {q(why)}) (how "closed construction") (extent "one value") (examples {q(what)}))')

def classes(fault):
    """per mode, the byte classes: (set, output, next mode)"""
    rng = lambda lo, hi: f'(range {lo} {hi})'
    other = [rng(lo, hi) for lo, hi in OTHER]
    sother = [rng(lo, hi) for lo, hi in STRING_OTHER]
    space_before = SP if fault != 'no-space-before-atom' else None
    def out(*xs): return [x for x in xs if x is not None]
    t = {
     'nospace': [(WS, [], 'nospace'), ('(set 40)', out(OPEN), 'nospace'), ('(set 41)', out(CLOSE), 'space'), ('(set 34)', out(QUOTE), 'string')]
                + [(r, out(OLD), 'atom') for r in other],
     'space':   [(WS, [], 'space'), ('(set 40)', out(SP, OPEN), 'nospace'), ('(set 41)', out(CLOSE), 'space'), ('(set 34)', out(SP, QUOTE), 'string')]
                + [(r, out(space_before, OLD), 'atom') for r in other],
     'atom':    [(WS, [], 'space'), ('(set 40)', out(SP, OPEN), 'nospace'), ('(set 41)', out(CLOSE), 'space'), ('(set 34)', out(SP, QUOTE), 'string')]
                + [(r, out(OLD), 'atom') for r in other],
     'string':  [('(set 34)', out(QUOTE), 'space'), ('(set 92)', out(BSL), 'escape')] + [(r, out(OLD), 'string') for r in sother],
    }
    if fault == 'escaped-quote-ends-string': t['string'][1] = ('(set 92)', out(BSL), 'string')
    if fault == 'open-owes-space': t['nospace'][1] = ('(set 40)', out(OPEN), 'space')
    if fault == 'string-whitespace-dropped': t['string'][2] = (sother[0], [], 'string')
    if fault == 'ws-without-tab': t['nospace'][0] = ('(set 10 13 32)', [], 'nospace'); t['space'][0] = ('(set 10 13 32)', [], 'space'); t['atom'][0] = ('(set 10 13 32)', [], 'space')
    if fault == 'atom-whitespace-no-space-owed': t['atom'][0] = (WS, [], 'nospace')
    if fault == 'close-not-owing': t['nospace'][2] = ('(set 41)', out(CLOSE), 'nospace')
    return t

def build(fault=None):
    modes = ['nospace', 'space', 'atom', 'string', 'escape']
    out = ['(machine flat-v1',
           '  ' + ros('print one Rune source on its flat layout, one byte at a time', 'the lexical core of the reader and the inline layout of Scribe'),
           '  (initial read)', '  (input-symbol word (bytes 1))', '  (input-stream (vector 4096 word))',
           '  (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))',
           '  (component ch (u 8))', '  (component m (enum nospace space atom string escape))']
    states = ['read', 'mode'] + ['class-' + m for m in modes] + ['done']
    for s in states: out.append(f'  (state {s} {ros("hold the " + s + " state of the flat printer", "one state of the flat printer")})')
    def edge(frm, to, what, body):
        out.append(f'  (edge (from {frm}) (to {to}) {ros(what, "one edge of the flat printer")}{body})')
    edge('read', 'mode', 'read one byte and keep it', ' (on-symbol word any) (next ch (symbol))')
    edge('read', 'done', 'end the stream with one newline', ' (on-end)' + ('' if fault == 'no-final-newline' else ' (output 10)'))
    for m in modes: edge('mode', 'class-' + m, f'dispatch on the mode {m}', f' (on-value m (set {m}))')
    t = classes(fault)
    for m in ['nospace', 'space', 'atom', 'string']:
        for i, (st, outs, nxt) in enumerate(t[m]):
            body = f' (on-value ch {st}) (next m {nxt})' + (f' (output {" ".join(outs)})' if outs else '')
            edge('class-' + m, 'read', f'a byte of class {i} in the mode {m}', body)
    edge('class-escape', 'read', 'copy the byte after a backslash', ' (next m string) (output (old ch))')
    return '\n'.join(out) + ')\n'

if __name__ == '__main__':
    sys.stdout.write(build(sys.argv[1] if len(sys.argv) > 1 else None))
