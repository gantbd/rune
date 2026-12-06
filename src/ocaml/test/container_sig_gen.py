#!/usr/bin/env python3
"""Generator of fsm/rune-container-sig-v1.machine.rune (design fsm/rune-engrave-container-sig-v1): the signature of the Mach-O container, after the
body. The instance carries the numbers of the layout (the blob length, the directory length, the identity length with its terminator, the slots, the
signature offset, the text size). Tags: 0 and a row index (0 to 3) write the 108 bytes of the superblob and of the fixed part of the code directory,
every number big endian; 7 a run of bytes copied as they are (the identity with its terminator, then the hash of every page, 32 bytes each).
`build(fault)` gives the machine with one injected fault for the mutation checks of run_container_cascade_v1_tests.sh."""
import sys
Q = lambda s: '"' + s + '"'
def ros(what):
    return (f'(rosetta (intent {Q(what)}) (values exact-input exact-identity) (outcomes {Q(what)}) (who "the container signature machine") (what {Q(what)}) '
            f'(when "after the digests of the pages") (where "the machine-data-v1 product of the layout numbers and a stream of tags and bytes") '
            f'(why "the ad hoc signature is a superblob, a code directory, the identity and a hash for each page") '
            f'(how "one parallel edge over the pre-step values") (extent "one step") (examples {Q(what)}))')
def template(fault):
    b = bytearray(108); var = {}
    def be(o, v, n=4): b[o:o + n] = v.to_bytes(n, 'big')
    be(0, 0xfade0cc0); be(8, 1); be(16, 20)
    cd = 20
    be(cd, 0xfade0c02); be(cd + 8, 0x00020400); be(cd + 12, 2); be(cd + 20, 88); b[cd + 36] = 32; b[cd + 37] = 2; b[cd + 39] = 14 if fault != 'hash-type' else 13
    be(cd + 80, 1, 8)
    fields = [(4, 'bl', 4), (cd + 4, 'cd', 4), (cd + 16, 'ai', 4), (cd + 28, 'sl', 4), (cd + 32, 'so', 4), (cd + 56 + 4, 'so', 4), (cd + 72 + 4, 'ts', 4)]
    if fault == 'slots-limit': fields = [(o, 'ts' if (o, c) == (cd + 32, 'so') else c, n) for o, c, n in fields]
    for o, c, n in fields:
        var[o] = c
    return bytes(b), var
def build(fault=None):
    tpl, var = template(fault)
    out = ['(machine container-sig-v1', '  ' + ros('write the signature of the container up to the identity'), '  (initial init)', '  (input-symbol sym (bytes 1))',
           '  (input-stream (vector 4096 sym))', '  (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))']
    for c in ('bl', 'cd', 'ids', 'sl', 'so', 'ts', 'ai'): out.append(f'  (component {c} (u 32))')
    out += ['  (component tg (u 8))', '  (component rw (u 8))']
    for s in ('init', 'i1', 't', 'dt', 'hr', 'hd', 'cb', 'done', 'bad'): out.append(f'  (state {s} {ros("hold the " + s + " state")})')
    def edge(a, b, what, body): out.append(f'  (edge (from {a}) (to {b}) {ros(what)}{body})')
    edge('init', 'i1', 'the identity length and the fixed part of the directory', ' (next ai (atom add32 (old ids) 88))')
    edge('i1', 't', 'ready for tags', '')
    edge('t', 'dt', 'a tag', ' (on-symbol sym any) (next tg (symbol))')
    edge('t', 'done', 'the end of the stream', ' (on-end)')
    for lo, hi, to in ((0, 0, 'hr'), (1, 6, 'bad'), (7, 7, 'cb'), (8, 255, 'bad')): edge('dt', to, f'the tag {lo} to {hi}', f' (on-value tg (range {lo} {hi}))')
    edge('hr', 'hd', 'the row of the signature', ' (on-symbol sym any) (next rw (symbol))')
    edge('hr', 'done', 'the end of the stream where a row was asked', ' (on-end)')
    def row(r):
        items = []
        for o in range(32 * r, min(108, 32 * r + 32)):
            hit = [(f, c) for f, c in var.items() if f <= o < f + 4]
            if hit: f, c = hit[0]; items.append(f'(byte {o - f} {c})')
            else: items.append(str(tpl[o]))
        return ' '.join(items)
    for r in range(4): edge('hd', 't', f'row {r} of the signature', f' (on-value rw (range {r} {r})) (output {row(r)})')
    edge('hd', 'bad', 'a row beyond the signature', ' (on-value rw (range 4 255))')
    edge('cb', 'cb', 'a byte, as it is', ' (on-symbol sym any) (output (symbol))')
    edge('cb', 'done', 'the end of the stream', ' (on-end)')
    return '\n'.join(out) + ')\n'
if __name__ == '__main__': sys.stdout.write(build())
