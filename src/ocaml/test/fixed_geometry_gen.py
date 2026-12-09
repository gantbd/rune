#!/usr/bin/env python3
"""Generator of fsm/rune-fixed-geometry-v1.machine.rune (design fsm/rune-engrave-fixed-geometry-v1): the record of fourteen u64 that heads the constant of a
fixed-shape image (Native_data_image.geometry_bytes), computed from the numbers of the sealed plan by integer arithmetic with no atom beyond add32, and32,
not32 and shr32-03, and no comparison of two variables except as the sign of a difference. The machine reads no stream: its instance carries eight numbers
(components, bits of an instance, symbol width, stream bound, steps of a symbol, the most output along a chain, the emit flag) and it emits the record, each
field as eight little endian bytes, or halts in `over` when a number is above a maximum compiled into the program (the entry lattice, and the frame cap).
No loop: a product is a sum chosen by the bits of the multiplier, from the highest to the lowest, so the steps of the machine are a constant of the generator.
`build(fault)` gives the same machine with one injected fault for the mutation checks of run_fixed_geometry_v1_tests.sh. `model` is a transcription of the
arithmetic of engine_items in the fixed mode; it is held to the images that Engrave writes by the test."""
import sys

Q = lambda s: '"' + s + '"'
MAX_COMP, MAX_BITS, MAX_SW, MAX_STEPS, MAX_EPS, MAX_CHUNK = 1024, 32768, 8, 524287, 65535, 4096
MAX_EMIT, MAX_FRAME, MAX_OUTPUT = 1048576, 2097152, 32
INPUTS = ['ncomp', 'bits', 'sw', 'smax', 'steps', 'eps', 'emits']
FIELDS = ['frame', 'cap', 'voff', 'noff', 'roff', 'ooff', 'soff', 'fuel', 'chunk', 'sw', 'inst', 'emx', 'streams', 'emits']


def up16(v): return (v + 15) // 16 * 16


def model(ncomp, bits, sw, smax, steps, eps, emits):
    """the record, as the engine derives it, or None when the entry lattice or the frame cap refuses"""
    if ncomp > MAX_COMP or bits > MAX_BITS or sw > MAX_SW or steps > MAX_STEPS or eps > MAX_EPS or emits > 1: return None
    inst = (bits + 7) // 8
    streams = 1 if sw >= 1 else 0
    chunk = min(smax, MAX_CHUNK) if streams else 0
    cap = max(inst + 13, 7 + inst + chunk * sw + 1) if streams else inst + 13
    emx = (chunk + 2) * eps if streams else 0
    fuel = (chunk + 2) * steps + 1 if streams else 0
    if emx > MAX_EMIT: return None
    voff = up16(cap)
    noff = voff + up16(8 * ncomp)
    roff = noff + up16(8 * ncomp)
    reply = up16(max(inst + 38, 9 + inst + emx) if streams else inst + 38)
    ooff = roff + reply
    soff = ooff + up16(1 + MAX_OUTPUT)
    frame = up16(soff + 64 + 16)
    if frame > MAX_FRAME: return None
    return (frame, cap, voff, noff, roff, ooff, soff, fuel, chunk, sw, inst, emx, streams, emits)


def record(fields): return b''.join(v.to_bytes(8, 'little') for v in fields)


def ros(what):
    return (f'(rosetta (intent {Q(what)}) (values exact-input exact-identity) (outcomes {Q(what)}) (who "the geometry machine of the fixed-shape image") (what {Q(what)}) '
            f'(when "before the image of a stage is concatenated") (where "the machine-data-v1 product of the numbers of a plan and the record computed from them") '
            f'(why "every size of the frame follows from the numbers of the sealed plan") (how "one edge per step of the arithmetic") (extent "one step") (examples {Q(what)}))')


def build(fault=None):
    comps = INPUTS + ['inst', 'streams', 'chunk', 'mc', 'p', 't', 'd', 'cap', 'capb', 'reqs', 'voff', 'noff', 'roff', 'ooff', 'soff', 'frame', 'fuel', 'emx', 'ra', 'rb', 'rr', 'r8']
    comps = [c for i, c in enumerate(comps) if c not in comps[:i]]
    comps = [c for c in comps if c != 'sw' or True]
    out = ['(machine fixed-geometry-v1', '  ' + ros('compute the record of geometry of a fixed-shape image from the numbers of a plan'), '  (initial s0)']
    for c in comps: out.append(f'  (component {c} (u 32))')
    states, edges = [], []
    counter = [0]

    def new(prefix='s'):
        counter[0] += 1
        n = f'{prefix}{counter[0]}'
        states.append(n)
        return n

    cur = ['s0']
    states.append('s0')

    def step(what, body):
        """one edge from the current state to a new one"""
        n = new()
        edges.append((cur[0], n, what, body))
        cur[0] = n

    def branch(what, comp, lo_hi_targets):
        """a decision on a component over ranges: each (lo, hi, label) gives a state; returns the states in order"""
        res = []
        for lo, hi, label in lo_hi_targets:
            n = new('b') if label is None else label
            if label is None: pass
            edges.append((cur[0], n, what, f' (on-value {comp} (range {lo} {hi}))'))
            res.append(n)
        return res

    def refuse_above(comp, limit, what):
        ok, bad = new(), 'over'
        edges.append((cur[0], ok, what + ': within the maximum', f' (on-value {comp} (range 0 {limit}))'))
        edges.append((cur[0], bad, what + ': above the maximum', f' (on-value {comp} (range {limit + 1} 4294967295))'))
        cur[0] = ok

    def sub(dst, a, b, what):
        """dst = a - b (mod 2^32), a is a component and b a component"""
        step(what + ': the complement of ' + b, f' (next d (atom not32 (old {b})))')
        step(what + ': plus one', ' (next d (atom add32 (old d) 1))')
        step(what + ': ' + a + ' less ' + b, f' (next {dst} (atom add32 (old {a}) (old d)))')

    def maxof(dst, a, b, what):
        """dst = max(a, b) for values below 2^31: the sign of the difference"""
        sub('t', a, b, what)
        ge, lt, join = new(), new(), new()
        edges.append((cur[0], ge, what + ': ' + a + ' is not below ' + b, ' (on-value t (range 0 2147483647))'))
        edges.append((cur[0], lt, what + ': ' + a + ' is below ' + b, ' (on-value t (range 2147483648 4294967295))'))
        edges.append((ge, join, what + ': take ' + a, f' (next {dst} (atom add32 (old {a}) 0))'))
        edges.append((lt, join, what + ': take ' + b, f' (next {dst} (atom add32 (old {b}) 0))'))
        cur[0] = join

    def times(dst, x, y, nbits, what):
        """dst = x * y for y below 2^nbits: Horner over the bits of y, from the highest, the sum chosen by the bit"""
        step(what + ': start the product', f' (next {dst} (atom and32 (old {dst}) 0))')
        for k in range(nbits - 1, -1, -1):
            step(what + f': double, bit {k}', f' (next {dst} (atom add32 (old {dst}) (old {dst})))')
            step(what + f': select bit {k} of {y}', f' (next t (atom and32 (old {y}) {1 << k}))')
            skip, add, join = new(), new(), new()
            edges.append((cur[0], skip, what + f': bit {k} is clear', ' (on-value t (range 0 0))'))
            edges.append((cur[0], add, what + f': bit {k} is set', ' (on-value t (range 1 4294967295))'))
            edges.append((skip, join, what + f': keep the sum, bit {k}', ''))
            edges.append((add, join, what + f': add {x}, bit {k}', f' (next {dst} (atom add32 (old {dst}) (old {x})))'))
            cur[0] = join

    # entry: every number below its maximum
    for comp, limit in (('ncomp', MAX_COMP), ('bits', MAX_BITS), ('sw', MAX_SW), ('steps', MAX_STEPS if fault != 'steps-max' else MAX_STEPS * 2), ('eps', MAX_EPS), ('emits', 1)):
        refuse_above(comp, limit, f'the {comp} of the plan')
    step('the bits of an instance and seven', ' (next t (atom add32 (old bits) 7))')
    step('the bytes of an instance', ' (next inst (atom shr32-03 (old t)))' if fault != 'inst-floor' else ' (next inst (atom shr32-03 (old bits)))')
    # streams and chunk
    s_no, s_yes, j1 = new(), new(), new()
    edges.append((cur[0], s_no, 'a table that reads no symbol does not stream', ' (on-value sw (range 0 0))'))
    edges.append((cur[0], s_yes, 'a table that reads a symbol streams', ' (on-value sw (range 1 4294967295))'))
    edges.append((s_no, j1, 'no stream: the chunk is zero', ' (next streams 0)'))
    edges.append((s_yes, j1, 'a stream', ' (next streams 1)'))
    cur[0] = j1
    # chunk: min(smax, 4096) when streaming
    cn, cy, j2 = new(), new(), new()
    edges.append((cur[0], cn, 'no stream: no chunk', ' (on-value streams (range 0 0))'))
    edges.append((cur[0], cy, 'a stream: the chunk', ' (on-value streams (range 1 4294967295))'))
    edges.append((cn, j2, 'the chunk is zero', ' (next chunk 0)'))
    lo, hi = new(), new()
    edges.append((cy, lo, 'the stream bound is within the chunk law', f' (on-value smax (range 0 {MAX_CHUNK}))'))
    edges.append((cy, hi, 'the stream bound is above the chunk law', f' (on-value smax (range {MAX_CHUNK + 1} 4294967295))'))
    edges.append((lo, j2, 'the chunk is the stream bound', ' (next chunk (atom add32 (old smax) 0))'))
    edges.append((hi, j2, 'the chunk is the chunk law', f' (next chunk {MAX_CHUNK if fault != "chunk-law" else MAX_CHUNK - 1})'))
    cur[0] = j2
    step('the chunk and two', ' (next mc (atom add32 (old chunk) 2))')
    step('the instance bytes and thirteen: the request of a walk', ' (next cap (atom add32 (old inst) 13))')
    # request capacity of a stream, and the most emitted
    sn, sy, j4 = new(), new(), new()
    edges.append((cur[0], sn, 'no stream: the request is a walk', ' (on-value streams (range 0 0))'))
    edges.append((cur[0], sy, 'a stream: the request holds the symbols', ' (on-value streams (range 1 4294967295))'))
    cur[0] = sy
    times('p', 'chunk', 'sw', 4, 'the chunk times the symbol width')
    step('the instance and the symbols', ' (next capb (atom add32 (old inst) (old p)))')
    step('the capacity of a stream request: seven, the instance, the symbols and one', ' (next capb (atom add32 (old capb) 8))')
    maxof('cap', 'cap', 'capb', 'the request capacity')
    times('emx', 'eps', 'mc', 13, 'the most emitted: the output of a symbol times the chunk and two')
    refuse_above('emx', MAX_EMIT, 'the most emitted by one request')
    times('fuel', 'steps', 'mc', 13, 'the fuel: the steps of a symbol times the chunk and two')
    step('the fuel and one', ' (next fuel (atom add32 (old fuel) 1))')
    edges.append((cur[0], j4, 'the stream numbers are held', ''))
    edges.append((sn, j4, 'no stream: no fuel, no emitted', ' (next fuel 0)'))
    cur[0] = j4
    # the frame
    step('the request and fifteen', ' (next t (atom add32 (old cap) 15))')
    step('the request rounded up to sixteen', ' (next reqs (atom and32 (old t) 4294967280))' if fault != 'round-req' else ' (next reqs (atom and32 (old t) 4294967288))')
    step('the offset of the values', ' (next voff (atom add32 (old reqs) 0))')
    step('the components and the components', ' (next r8 (atom add32 (old ncomp) (old ncomp)))')
    step('four components', ' (next r8 (atom add32 (old r8) (old r8)))')
    step('eight components', ' (next r8 (atom add32 (old r8) (old r8)))')
    step('eight bytes a component and fifteen', ' (next r8 (atom add32 (old r8) 15))')
    step('the values rounded up to sixteen', ' (next r8 (atom and32 (old r8) 4294967280))')
    step('the offset of the next values', ' (next noff (atom add32 (old voff) (old r8)))')
    step('the offset of the reply', ' (next roff (atom add32 (old noff) (old r8)))' if fault != 'reply-off' else ' (next roff (atom add32 (old noff) (old voff)))')
    step('the reply of a walk: the instance and thirty eight', ' (next ra (atom add32 (old inst) 38))')
    rn, ry, j5 = new(), new(), new()
    edges.append((cur[0], rn, 'no stream: the reply is the walk reply', ' (on-value streams (range 0 0))'))
    edges.append((cur[0], ry, 'a stream: the reply may be the stream reply', ' (on-value streams (range 1 4294967295))'))
    edges.append((rn, j5, 'the reply size is the walk reply', ' (next rr (atom add32 (old ra) 0))'))
    cur[0] = ry
    step('the instance and the most emitted', ' (next rb (atom add32 (old inst) (old emx)))')
    step('the stream reply: nine, the instance and the most emitted', ' (next rb (atom add32 (old rb) 9))')
    maxof('rr', 'ra', 'rb', 'the reply size')
    edges.append((cur[0], j5, 'the reply size is held', ''))
    cur[0] = j5
    step('the reply and fifteen', ' (next t (atom add32 (old rr) 15))')
    step('the reply rounded up to sixteen', ' (next t (atom and32 (old t) 4294967280))')
    step('the offset of the output buffer', ' (next ooff (atom add32 (old roff) (old t)))')
    step('the offset of the slots: the output buffer, a count and thirty two bytes, rounded', ' (next soff (atom add32 (old ooff) 48))')
    step('the frame: the slots, sixty four bytes of slots and sixteen', ' (next frame (atom add32 (old soff) 80))')
    refuse_above('frame', MAX_FRAME, 'the frame')
    # the record
    def field(c):
        return ' '.join([f'(byte {k} {c})' for k in (3, 2, 1, 0)] + ['0'] * 4)
    groups = [FIELDS[0:4], FIELDS[4:8], FIELDS[8:12], FIELDS[12:14]]
    names = ['frame, request capacity, offsets of the values and of the next values', 'offsets of the reply, of the output and of the slots, and the fuel',
             'the chunk, the symbol width, the instance bytes and the most emitted', 'the stream flag and the emit flag']
    for gi, (g, nm) in enumerate(zip(groups, names)):
        n = new() if gi < len(groups) - 1 else 'done'
        if n == 'done': states.append('done')
        body = ' (output ' + ' '.join(field(c) for c in g) + ')'
        edges.append((cur[0], n, 'write ' + nm + ', each as eight little endian bytes', body))
        cur[0] = n
    states.append('over')
    for s in states: out.append(f'  (state {s} {ros("hold the " + s + " state")})')
    for a, b, what, body in edges: out.append(f'  (edge (from {a}) (to {b}) {ros(what)}{body})')
    return '\n'.join(out) + ')\n'


if __name__ == '__main__': sys.stdout.write(build())
