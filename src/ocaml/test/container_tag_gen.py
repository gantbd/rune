#!/usr/bin/env python3
"""Generator of fsm/rune-container-tag-v1.machine.rune (design fsm/rune-engrave-container-tag-v1): the tags of the program for the body machine. It reads the
program as bytes, four to a little endian word, and writes for each word the tag the body machine needs: 1 for `adrp x16` (the GOT load), 2 for `adrp x7`
(the table), 3 for the add that follows `adrp x7`, and 8 and the four bytes for every other word. The driver of the cascade no longer finds the patched
words; a machine does, by the masks the builder patches. `build(fault)` gives the machine with one injected fault for the mutation checks."""
import sys
Q = lambda s: '"' + s + '"'
def ros(what):
    return (f'(rosetta (intent {Q(what)}) (values exact-input exact-identity) (outcomes {Q(what)}) (who "the container tag machine") (what {Q(what)}) '
            f'(when "before the body of the container is written") (where "the machine-data-v1 product of a word of the program and the tag before it") '
            f'(why "the body machine patches three kinds of word and copies the rest, and must be told which is which") '
            f'(how "one parallel edge over the pre-step values") (extent "one step") (examples {Q(what)}))')
def build(fault=None):
    m1 = 0x9f00001f if fault != 'mask-adrp' else 0x9f000000
    out = ['(machine container-tag-v1', '  ' + ros('tell the body machine which words of the program are patched'), '  (initial r0)', '  (input-symbol sym (bytes 1))',
           '  (input-stream (vector 4096 sym))', '  (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))']
    for c in ('b0', 'b1', 'b2', 'b3', 'pv'): out.append(f'  (component {c} (u 8))')
    for c in ('w', 'm'): out.append(f'  (component {c} (u 32))')
    for s in ('r0', 'r1', 'r2', 'r3', 'a', 'c1', 'd1', 'c2', 'd2', 'd3', 'd4', 'done', 'bad'): out.append(f'  (state {s} {ros("hold the " + s + " state")})')
    def edge(a, b, what, body): out.append(f'  (edge (from {a}) (to {b}) {ros(what)}{body})')
    for k in range(4):
        nx = f'r{k + 1}' if k < 3 else 'a'
        edge(f'r{k}', nx, f'byte {k} of a word', f' (on-symbol sym any) (next b{k} (symbol))')
        edge(f'r{k}', 'done' if k == 0 else 'bad', 'the end of the stream' if k == 0 else 'the end of the stream inside a word', ' (on-end)')
    edge('a', 'c1', 'the word, little endian', ' (next w (atom add32 (view b3 b2 b1 b0) 0))')
    edge('c1', 'd1', 'the bits of an adrp', f' (next m (atom and32 (old w) {m1}))')
    T = 0x90000000
    for lo, hi, to, body in ((0, T + 6, 'c2', ''), (T + 7, T + 7, 'r0', ' (output 2) (next pv 1)'), (T + 8, T + 15, 'c2', ''),
                             (T + 16, T + 16, 'r0', ' (output 1) (next pv 0)'), (T + 17, 4294967295, 'c2', '')):
        edge('d1', to, f'the bits of the word from {lo} to {hi}', f' (on-value m (range {lo} {hi}))' + body)
    edge('c2', 'd2', 'the bits of an add of the table', ' (next m (atom and32 (old w) 4290774015))')
    addw = 0x910000e7
    for lo, hi, to in ((0, addw - 1, 'd3'), (addw, addw, 'd4'), (addw + 1, 4294967295, 'd3')): pass
    edge('d2', 'd3', 'not an add', f' (on-value m (range 0 {addw - 1}))')
    edge('d2', 'd4', 'an add', f' (on-value m (range {addw} {addw}))')
    edge('d2', 'd3', 'not an add', f' (on-value m (range {addw + 1} 4294967295))')
    edge('d4', 'r0', 'the add that follows the adrp of the table', ' (on-value pv (range 1 1)) (output 3) (next pv 0)' if fault != 'no-prev' else ' (on-value pv (range 0 255)) (output 3) (next pv 0)')
    if fault != 'no-prev': edge('d4', 'd3', 'an add that does not follow it', ' (on-value pv (range 0 0)) (next pv 0)') ; edge('d4', 'd3', 'an add that does not follow it', ' (on-value pv (range 2 255))')
    edge('d3', 'r0', 'a word that is copied', ' (output 8 (old b0) (old b1) (old b2) (old b3)) (next pv 0)')
    return '\n'.join(out) + ')\n'
if __name__ == '__main__': sys.stdout.write(build())
