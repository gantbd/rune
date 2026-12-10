#!/usr/bin/env python3
"""Generator of fsm/rune-table-stream-v1.machine.rune (design fsm/rune-engrave-table-stream-v1, layout in req/machine-compose-v1.md slice 4e).

Slice 4f, the header: the machine reads the 52 bytes of the header of a table stream, one symbol a state, checks the tag and every count against its cap, lays the
offsets of the table as sums of counts times the size of a record (no loop: a product by 8, 16, 24 or 32 is a few doublings), refuses a table above the bound of the
image, and writes the 104 bytes of the table header. It then waits in `hd` for the end of the stream (the later slices read the sections from there). The atoms are
add32, and32 and not32 only; a sum is `add32`, a difference is the complement plus one, a comparison is the sign of a difference or a range of a component.
Every reading state also takes the end, which is a refusal: a stream cut short is not a table.
`build(fault)` gives the same machine with one injected fault for the mutation checks of the suite."""
import sys

Q = lambda s: '"' + s + '"'
MAGIC = b'RUNETS01'
FIELDS = ['ncomp', 'nstate', 'nedge', 'niv', 'nwr', 'nout', 'nops', 'flags', 'sw', 'bits', 'nbytes']
CAPS = {'ncomp': 1024, 'nstate': 65535, 'nedge': 16384, 'niv': 32768, 'nwr': 32768, 'nout': 32768, 'nops': 32768, 'flags': 1, 'bits': 32768}
IMAGE_BOUND = 524288


def ros(what):
    return (f'(rosetta (intent {Q(what)}) (values exact-input exact-identity) (outcomes {Q(what)}) (who "the table serialiser of the fixed-shape image") (what {Q(what)}) '
            f'(when "after the inspector and before the geometry and the table are concatenated") (where "the machine-data-v1 stream of the records of a table and the bytes of the table") '
            f'(why "the layout of a table is a sum of counts times sizes, and the oracle is table_bytes") (how "one symbol a state, one edge a step of the arithmetic") (extent "one step") (examples {Q(what)}))')


FAULTS = ('tag', 'no-cap-iv', 'ops-without-atoms', 'edge-times', 'ops-offset', 'swhi', 'image-bound')


def build(fault=None):
    comps = ['b0', 'b1', 'b2', 'b3'] + FIELDS + ['t', 'u', 'd', 'swhi', 'o_state', 'o_edge', 'o_iv', 'o_wr', 'o_wend', 'o_ops', 'o_outs', 'olen', 'total']
    out = ['(machine table-stream-v1', '  ' + ros('write the table header of the fixed shape from the header of a table stream'), '  (initial r0)',
           '  (input-symbol word (bytes 1))', '  (input-stream (vector 4096 word))', '  (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))']
    for c in comps: out.append(f'  (component {c} ({"u 8" if c in ("b0", "b1", "b2", "b3") else "u 32"}))')
    states, edges = [], []
    def state(n):
        if n not in states: states.append(n)
        return n
    def edge(a, b, what, body=''): state(a); state(b); edges.append((a, b, what, body))
    n = [0]
    def new(p='s'):
        n[0] += 1; return state(f'{p}{n[0]}')
    def refuse_above(a, comp, limit, what):
        ok = new(); edge(a, ok, what + ': within the cap', f' (on-value {comp} (range 0 {limit}))'); edge(a, 'over', what + ': above the cap', f' (on-value {comp} (range {limit + 1} 4294967295))'); return ok
    cur = [None]
    def step(what, body):
        t = new(); edge(cur[0], t, what, body); cur[0] = t
    def mul(dst, src, k, what):
        """dst = src * k, k one of 8, 16, 24, 32, by doublings"""
        step(what + ': twice', f' (next t (atom add32 (old {src}) (old {src})))')
        step(what + ': four times', ' (next t (atom add32 (old t) (old t)))')
        step(what + ': eight times', ' (next t (atom add32 (old t) (old t)))')
        if k == 8: step(what, f' (next {dst} (atom add32 (old t) 0))'); return
        step(what + ': sixteen times', ' (next u (atom add32 (old t) (old t)))')
        if k == 16: step(what, f' (next {dst} (atom add32 (old u) 0))'); return
        if k == 24: step(what + ': sixteen and eight times', f' (next {dst} (atom add32 (old u) (old t)))'); return
        step(what + ': thirty two times', f' (next {dst} (atom add32 (old u) (old u)))')
    # the header: eight bytes of tag, eleven u32
    pos = 0
    for i, byte in enumerate(MAGIC):
        a, c = f'r{pos}', f'r{pos + 1}'
        chk = f'c{pos}'
        edge(a, chk, f'read tag byte {i}', ' (on-symbol word any) (next b0 (symbol))')
        edge(a, 'over', f'the stream ends in the tag', ' (on-end)')
        lo = byte if fault != 'tag' else byte + 1
        edge(chk, c, f'tag byte {i} is {byte}', f' (on-value b0 (range {lo} {lo}))')
        if lo > 0: edge(chk, 'over', f'tag byte {i} is below {byte}', f' (on-value b0 (range 0 {lo - 1}))')
        edge(chk, 'over', f'tag byte {i} is above {byte}', f' (on-value b0 (range {lo + 1} 255))')
        pos += 1
    for fi, f in enumerate(FIELDS):
        for k in range(4):
            a = f'r{pos}'; nxt = f'r{pos + 1}' if k < 3 else f'm{fi}'
            edge(a, nxt, f'read byte {k} of {f}', f' (on-symbol word any) (next b{k} (symbol))')
            edge(a, 'over', f'the stream ends in {f}', ' (on-end)')
            pos += 1
        # the field of the four bytes, little endian: the view lists the most significant first
        v = f'm{fi}'; w = f'v{fi}'
        edge(v, w, f'{f} is the four bytes', f' (next {f} (atom add32 (view b3 b2 b1 b0) 0))')
        nxt = f'r{pos}'
        if f in CAPS:
            lim = CAPS[f] if not (fault == 'no-cap-iv' and f == 'niv') else 4294967294
            edge(w, nxt, f'{f} is within its cap', f' (on-value {f} (range 0 {lim}))'); edge(w, 'over', f'{f} is above its cap', f' (on-value {f} (range {lim + 1} 4294967295))')
        elif f == 'sw':
            edge(w, nxt, 'the symbol width is at most eight', ' (on-value sw (range 0 8))'); edge(w, nxt, 'the symbol width is none', ' (on-value sw (range 4294967295 4294967295))')
            edge(w, 'over', 'the symbol width is above eight and not none', ' (on-value sw (range 9 4294967294))')
        else:
            edge(w, nxt, f'{f} has no cap of its own', '')
    assert pos == 52
    # the end of the header: the offsets
    cur[0] = 'r52'
    state('r52')
    # the stream may not end here: the header is read, the offsets follow without a symbol
    # (r52 is the computing state: it is entered by the last field and has no symbol to read)
    # operands without atoms
    nf = new()
    edge('r52', nf, 'the flag of atoms', ' (on-value flags (range 0 0))')
    af = new(); edge('r52', af, 'the object declares atoms', ' (on-value flags (range 1 4294967295))')
    z = new()
    edge(nf, z, 'no atoms and no operands', ' (on-value nops (range 0 0))')
    if fault == 'ops-without-atoms': edge(nf, z, 'no atoms and operands (fault)', ' (on-value nops (range 1 4294967295))')
    else: edge(nf, 'over', 'no atoms but operands', ' (on-value nops (range 1 4294967295))')
    j = new(); edge(z, j, 'the flag is consistent', ''); edge(af, j, 'the flag is consistent', '')
    cur[0] = j
    step('the components times thirty two', ' (next t (atom add32 (old ncomp) (old ncomp)))')
    step('four', ' (next t (atom add32 (old t) (old t)))'); step('eight', ' (next t (atom add32 (old t) (old t)))')
    step('sixteen', ' (next t (atom add32 (old t) (old t)))'); step('thirty two', ' (next t (atom add32 (old t) (old t)))')
    step('the offset of the states: the header and the components', ' (next o_state (atom add32 (old t) 104))')
    mul('d', 'nstate', 8, 'the states'); step('the offset of the edges', ' (next o_edge (atom add32 (old o_state) (old d)))')
    mul('d', 'nedge', 32 if fault != 'edge-times' else 16, 'the edges'); step('the offset of the intervals', ' (next o_iv (atom add32 (old o_edge) (old d)))')
    mul('d', 'niv', 16, 'the intervals'); step('the offset of the writes', ' (next o_wr (atom add32 (old o_iv) (old d)))')
    mul('d', 'nwr', 16, 'the writes'); step('the end of the writes', ' (next o_wend (atom add32 (old o_wr) (old d)))')
    # the section of output: a descriptor per edge and a record per byte, when the table emits
    nout0, nout1, j2 = new(), new(), new()
    edge(cur[0], nout0, 'the table does not emit', ' (on-value nout (range 0 0))'); edge(cur[0], nout1, 'the table emits', ' (on-value nout (range 1 4294967295))')
    edge(nout0, j2, 'no section of output', ' (next olen 0) (next o_outs 0)')
    cur[0] = nout1
    mul('d', 'nedge', 16, 'the descriptors of output'); step('the output records and the descriptors: the descriptors', ' (next olen (atom add32 (old d) 0))')
    mul('d', 'nout', 16, 'the records of output'); step('the section of output', ' (next olen (atom add32 (old olen) (old d)))')
    step('the offset of the outputs is the end of the writes', ' (next o_outs (atom add32 (old o_wend) 0))')
    edge(cur[0], j2, 'the section of output is laid', ''); cur[0] = j2
    # the operands: after the output when the object declares atoms
    a0, a1, j3 = new(), new(), new()
    edge(cur[0], a0, 'no atoms: no operand offset', ' (on-value flags (range 0 0))'); edge(cur[0], a1, 'atoms: the operands follow the output', ' (on-value flags (range 1 4294967295))')
    edge(a0, j3, 'the operand offset is zero', ' (next o_ops 0)')
    edge(a1, j3, 'the operands follow the writes and the output', ' (next o_ops (atom add32 (old o_wend) (old olen)))' if fault != 'ops-offset' else ' (next o_ops (atom add32 (old o_wend) 0))')
    cur[0] = j3
    mul('d', 'nops', 24, 'the operands'); step('the end of the table: the operands', ' (next total (atom add32 (old o_wend) (old olen)))')
    step('the length of the table', ' (next total (atom add32 (old total) (old d)))')
    ok = refuse_above(cur[0], 'total', IMAGE_BOUND if fault != 'image-bound' else IMAGE_BOUND + 8, 'the table')
    cur[0] = ok
    # the symbol width of the table: none is all ones
    s0, s1, j4 = new(), new(), new()
    edge(cur[0], s0, 'a symbol width', ' (on-value sw (range 0 4294967294))'); edge(cur[0], s1, 'no symbol width', ' (on-value sw (range 4294967295 4294967295))')
    edge(s0, j4, 'the high word of the symbol width is zero', ' (next swhi 0)'); edge(s1, j4, 'the high word of no symbol width is all ones', ' (next swhi 4294967295)' if fault != 'swhi' else ' (next swhi 0)')
    def field(c): return ' '.join([f'(byte {k} {c})' for k in (3, 2, 1, 0)] + ['0'] * 4)
    lit = lambda v: ' '.join(str(b) for b in v.to_bytes(8, 'little'))
    g = [
        ('the counts of components, states and edges, and the symbol width', [field('ncomp'), field('nstate'), field('nedge'), ' '.join([f'(byte {k} sw)' for k in (3, 2, 1, 0)] + [f'(byte {k} swhi)' for k in (3, 2, 1, 0)])]),
        ('the bits and the bytes of an instance, the offset of the components, the offset of the states', [field('bits'), field('nbytes'), lit(104), field('o_state')]),
        ('the offsets of the edges, the intervals, the writes and the operands', [field('o_edge'), field('o_iv'), field('o_wr'), field('o_ops')]),
        ('the offset of the outputs', [field('o_outs')]),
    ]
    cur[0] = j4
    for gi, (nm, fs) in enumerate(g):
        t = new() if gi < len(g) - 1 else 'hd'
        edge(cur[0], t, 'write ' + nm + ', each as eight little endian bytes', ' (output ' + ' '.join(fs) + ')'); cur[0] = t
    edge('hd', 'done', 'the stream ends after the header', ' (on-end)')
    edge('hd', 'over', 'a symbol after the header (a later slice reads the sections here)', ' (on-symbol word any)')
    for s in states: out.append(f'  (state {s} {ros("hold the " + s + " state")})')
    for a, b, what, body in edges: out.append(f'  (edge (from {a}) (to {b}) {ros(what)}{body})')
    return '\n'.join(out) + ')\n'


if __name__ == '__main__': sys.stdout.write(build())
