#!/usr/bin/env python3
"""Generator of fsm/rune-container-frame-v1.machine.rune (design fsm/rune-engrave-container-frame-v1): the framing of the body of the container. It reads the
pieces the caller of the builder holds, in order, as one stream of bytes: the program (pb bytes), the const (cl bytes), as many filler bytes as the zero
fill between the const and the bind stream, and the bind stream (30 bytes); and it writes the tag stream the body machine reads: the 25 rows of the header,
the tag of every word of the program (the tag machine inside), the zero bytes that round the program to the const, one byte tag and the byte for every byte
of the const, one zero tag for every filler byte, the bind stream, and the zero bytes that round it to the signature. It counts each section down to zero
by add32 and decides on a range of zero, since the catalogue has no comparison of two variables. The instance carries the layout numbers co, bo, so, the
program bytes pb and the const bytes cl. `build(fault)` gives the machine with one injected fault for the mutation checks."""
import sys
Q = lambda s: '"' + s + '"'
def ros(what):
    return (f'(rosetta (intent {Q(what)}) (values exact-input exact-identity) (outcomes {Q(what)}) (who "the container frame machine") (what {Q(what)}) '
            f'(when "before the body of the container is written") (where "the machine-data-v1 product of the layout numbers and the bytes the builder holds") '
            f'(why "the body machine reads tags, and the sections of the file are counted") (how "one parallel edge over the pre-step values") (extent "one step") (examples {Q(what)}))')
M32 = 4294967295
def build(fault=None):
    m1 = 0x9f00001f
    out = ['(machine container-frame-v1', '  ' + ros('frame the pieces of the container as the tags of the body machine'), '  (initial init)', '  (input-symbol sym (bytes 1))',
           '  (input-stream (vector 4096 sym))', '  (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))']
    for c in ('co', 'bo', 'so', 'pb', 'cl', 'x', 'y', 'y2', 'nx', 'ny', 'ny2', 'pd', 'nz', 'pd2', 'pr', 'cr', 'br', 'w', 'm'): out.append(f'  (component {c} (u 32))')
    for c in ('b0', 'b1', 'b2', 'b3', 'pv'): out.append(f'  (component {c} (u 8))')
    sts = ['init', 'j1', 'j2', 'j3', 'r0', 'r1', 'r2', 'r3', 'a', 'c1', 'd1', 'c2', 'd2', 'd3', 'd4', 'pc', 'pdz', 'pp', 'k0', 'kc', 'zf', 'zc', 'bf', 'bc', 'pq', 'done', 'bad']
    for s in sts: out.append(f'  (state {s} {ros("hold the " + s + " state")})')
    def edge(a, b, what, body): out.append(f'  (edge (from {a}) (to {b}) {ros(what)}{body})')
    A = lambda op, *a: '(atom ' + op + ' ' + ' '.join(str(x) for x in a) + ')'
    nx = lambda c, e: f' (next {c} {e})'
    O = lambda c: f'(old {c})'
    rows = lambda lo, hi: ' (output ' + ' '.join(f'0 {r}' for r in range(lo, hi)) + ')'
    edge('init', 'j1', 'the first sixteen rows of the header', rows(0, 16) + nx('x', A('add32', O('pb'), 784)) + nx('y', A('add32', O('co'), O('cl'))) + nx('y2', A('add32', O('bo'), 30))
         + nx('pr', A('add32', O('pb'), 0)) + nx('cr', A('add32', O('cl'), 0)) + nx('br', 30 if fault != 'bind-length' else 29))
    edge('j1', 'j2', 'the last nine rows of the header', rows(16, 25) + nx('nx', A('not32', O('x'))) + nx('ny', A('not32', O('y'))) + nx('ny2', A('not32', O('y2'))))
    edge('j2', 'j3', 'the zero bytes to the const, to the bind stream and to the signature, less one', nx('pd', A('add32', O('co'), O('nx'))) + nx('nz', A('add32', O('bo'), O('ny')))
         + nx('pd2', A('add32', O('so'), O('ny2'))))
    edge('j3', 'r0', 'and one', nx('pd', A('add32', O('pd'), 1)) + nx('nz', A('add32', O('nz'), 1)) + nx('pd2', A('add32', O('pd2'), 1 if fault != 'no-plus-one' else 0)))
    for k in range(4):
        to = f'r{k + 1}' if k < 3 else 'a'
        edge(f'r{k}', to, f'byte {k} of a word', f' (on-symbol sym any) (next b{k} (symbol))')
        edge(f'r{k}', 'bad', 'the end of the stream inside the program', ' (on-end)')
    edge('a', 'c1', 'the word, little endian', nx('w', A('add32', '(view b3 b2 b1 b0)', 0)))
    edge('c1', 'd1', 'the bits of an adrp', nx('m', A('and32', O('w'), m1)))
    T = 0x90000000
    for lo, hi, to, body in ((0, T + 6, 'c2', ''), (T + 7, T + 7, 'pc', ' (output 2)' + nx('pv', 1)), (T + 8, T + 15, 'c2', ''),
                             (T + 16, T + 16, 'pc', ' (output 1)' + nx('pv', 0)), (T + 17, M32, 'c2', '')):
        edge('d1', to, f'the bits of the word from {lo} to {hi}', f' (on-value m (range {lo} {hi}))' + body)
    edge('c2', 'd2', 'the bits of an add of the table', nx('m', A('and32', O('w'), 0xffc003ff)))
    addw = 0x910000e7
    edge('d2', 'd3', 'not an add', f' (on-value m (range 0 {addw - 1}))')
    edge('d2', 'd4', 'an add', f' (on-value m (range {addw} {addw}))')
    edge('d2', 'd3', 'not an add', f' (on-value m (range {addw + 1} {M32}))')
    edge('d4', 'pc', 'the add that follows the adrp of the table', ' (on-value pv (range 1 1)) (output 3)' + nx('pv', 0))
    edge('d4', 'd3', 'an add that does not follow it', ' (on-value pv (range 0 0))' + nx('pv', 0))
    edge('d4', 'd3', 'an add that does not follow it', ' (on-value pv (range 2 255))')
    edge('d3', 'pc', 'a word that is copied', ' (output 8 (old b0) (old b1) (old b2) (old b3))' + nx('pv', 0))
    edge('pc', 'pdz', 'four bytes of the program are done', nx('pr', A('add32', O('pr'), 4294967292)))
    edge('pdz', 'pp', 'the program is done', ' (on-value pr (range 0 0))')
    edge('pdz', 'r0', 'the program goes on', f' (on-value pr (range 1 {M32}))')
    for k in range(16): edge('pp', 'k0', f'{k} zero bytes round the program to the const', f' (on-value pd (range {k} {k}))' + (' (output ' + ' '.join(['5'] * k) + ')' if k else ''))
    edge('pp', 'bad', 'more than fifteen', f' (on-value pd (range 16 {M32}))')
    edge('k0', 'kc', 'a byte of the const: the tag and the byte', ' (on-symbol sym any) (output 9 (symbol))' + nx('cr', A('add32', O('cr'), M32 if fault != 'const-count' else 4294967294)))
    edge('k0', 'bad', 'the end of the stream inside the const', ' (on-end)')
    edge('kc', 'zf', 'the const is done', ' (on-value cr (range 0 0))')
    edge('kc', 'k0', 'the const goes on', f' (on-value cr (range 1 {M32}))')
    edge('zf', 'zc', 'a filler byte: a zero byte', ' (on-symbol sym any) (output 5)' + nx('nz', A('add32', O('nz'), M32)))
    edge('zf', 'bad', 'the end of the stream inside the zero fill', ' (on-end)')
    edge('zc', 'bf', 'the zero fill is done', ' (on-value nz (range 0 0))')
    edge('zc', 'zf', 'the zero fill goes on', f' (on-value nz (range 1 {M32}))')
    edge('bf', 'bc', 'a byte of the bind stream: the tag and the byte', ' (on-symbol sym any) (output 9 (symbol))' + nx('br', A('add32', O('br'), M32)))
    edge('bf', 'bad', 'the end of the stream inside the bind stream', ' (on-end)')
    edge('bc', 'pq', 'the bind stream is done', ' (on-value br (range 0 0))')
    edge('bc', 'bf', 'the bind stream goes on', f' (on-value br (range 1 {M32}))')
    for k in range(32): edge('pq', 'done', f'{k} zero bytes round the bind stream to the signature', f' (on-value pd2 (range {k} {k}))' + (' (output ' + ' '.join(['5'] * k) + ')' if k else ''))
    edge('pq', 'bad', 'more than thirty one', f' (on-value pd2 (range 32 {M32}))')
    return '\n'.join(out) + ')\n'
if __name__ == '__main__': sys.stdout.write(build())
