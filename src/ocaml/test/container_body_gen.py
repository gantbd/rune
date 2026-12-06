#!/usr/bin/env python3
"""Generator of fsm/rune-container-body-v1.machine.rune (design fsm/rune-engrave-container-body-v1): the bytes of the signed Mach-O container that
come before the signature, written by a stream machine. The instance carries the numbers of the layout (the layout machine's output), the length of
the const and the first sixteen bytes of the digest (the UUID). The symbols are tags and bytes; a request may also start in the state cw or cb to go on with a run, since the reply names the state it rests in:
  state t   one tag per symbol: 0 a row of the header (next symbol: the row, 0 to 24), 1 the GOT adrp word, 2 the table adrp word, 3 the table add
            word, 4 thirty two zero bytes, 5 one zero byte, 6 a run of program words, 7 a run of bytes, 8 one program word (four bytes), 9 one byte ( any other tag is refused in the state bad)
  state cw  a run of program words as they are (every byte is copied and counted into the position of the next word)
  state cb  a run of bytes as they are (the const, the bind stream)
The adrp words are the one thing a copy cannot give: their page relative immediate depends on the page of the word, which is the page of its position
(784 plus four per word), so the machine counts the position and shifts it by twelve with four shr32-03. There is no shift left: the immediate shifted
into place is the doubling of add32, and the pair of the low bits is the doubling five times of a two bit number.
`build(fault)` gives the same machine with one injected fault for the mutation checks of run_container_body_v1_tests.sh."""
import sys
BASE_HI = 1
Q = lambda s: '"' + s + '"'
def ros(what):
    return (f'(rosetta (intent {Q(what)}) (values exact-input exact-identity) (outcomes {Q(what)}) (who "the container body machine") (what {Q(what)}) '
            f'(when "after the layout and before the signature") (where "the machine-data-v1 product of the layout numbers and a stream of tags and bytes") '
            f'(why "the Mach-O header, the program with the patched words, the const and the bind stream are bytes the signature covers") '
            f'(how "one parallel edge over the pre-step values") (extent "one step") (examples {Q(what)}))')
INPUTS = ['co', 'ts', 'bo', 'so', 'bl', 'tot', 'pb', 'cl', 'u0', 'u1', 'u2', 'u3']
WORK = ['pos', 'lk', 'tsp', 'cop', 'nb', 'lo', 'aw', 'pp', 'nd', 'd', 'l', 'h', 'w', 'z']

def template(fault=None):
    """the 784 bytes of the header, transliterated from Macho_container.build, and the fields that are not constants: offset -> (component, high word)"""
    b = bytearray(784); var = {}
    def u32(o, v): b[o:o + 4] = (v & 0xffffffff).to_bytes(4, 'little')
    def u64(o, v): b[o:o + 8] = v.to_bytes(8, 'little')
    def name(o, s): b[o:o + len(s)] = s.encode()
    def seg(o, nm, vmaddr, vmsize, fileoff, filesize, prot, nsects, flags, cmdsize):
        u32(o, 0x19); u32(o + 4, cmdsize); name(o + 8, nm); u64(o + 24, vmaddr); u64(o + 32, vmsize); u64(o + 40, fileoff); u64(o + 48, filesize)
        u32(o + 56, prot); u32(o + 60, prot); u32(o + 64, nsects); u32(o + 68, flags)
    def sect(o, sn, sg, addr, size, fileoff, align, flags):
        name(o, sn); name(o + 16, sg); u64(o + 32, addr); u64(o + 40, size); u32(o + 48, fileoff); u32(o + 52, align); u32(o + 64, flags)
    base = 1 << 32
    u32(0, 0xfeedfacf); u32(4, 0x0100000c); u32(12, 2); u32(16, 11); u32(20, 752); u32(24, 0x00200085)
    seg(32, '__PAGEZERO', 0, 1 << 32, 0, 0, 0, 0, 0, 72)
    seg(104, '__TEXT', base, 0, 0, 0, 5, 2, 0, 232)
    sect(176, '__text', '__TEXT', base + 784, 0, 784, 2, 0x80000400)
    sect(256, '__const', '__TEXT', base, 0, 0, 4, 0)
    seg(336, '__DATA_CONST', base, 0x4000, 0, 0x4000, 3, 1, 0x10, 152)
    sect(408, '__got', '__DATA_CONST', base, 24, 0, 3, 0)
    seg(488, '__LINKEDIT', base, 0x4000, 0, 0, 1, 0, 0, 72)
    u32(560, 0x80000022); u32(564, 48); u32(580, 30)
    u32(608, 0x0e); u32(612, 32); u32(616, 12); name(620, '/usr/lib/dyld')
    u32(640, 0x0c); u32(644, 56); u32(648, 24); u32(652, 2); u32(656, 0x054f0000); u32(660, 0x00010000); name(664, '/usr/lib/libSystem.B.dylib')
    u32(696, 0x1b); u32(700, 24); u32(720, 0x32); u32(724, 24); u32(728, 1); u32(732, 0x001a0000); u32(736, 0x001b0000)
    u32(744, 0x80000028); u32(748, 24); u64(752, 784); u32(768, 0x1d); u32(772, 16)
    # the fields the layout decides: the low four bytes come from a component, and the high four are the constant 0 or the base
    fields = [(136, 'ts', 0), (152, 'ts', 0), (216, 'pb', 0), (288, 'co', BASE_HI), (296, 'cl', 0), (304, 'co', None), (360, 'ts', BASE_HI),
              (376, 'ts', 0), (440, 'ts', BASE_HI), (456, 'ts', None), (512, 'bo', BASE_HI), (528, 'bo', 0), (536, 'lk', 0), (576, 'bo', None),
              (776, 'so', None), (780, 'bl', None)]
    if fault == 'text-size': fields = [(o, 'tot' if (o, c) == (136, 'ts') else c, h) for o, c, h in fields]
    if fault == 'base-high': fields = [(o, c, 0 if h == BASE_HI and o == 288 else h) for o, c, h in fields]
    for o, c, hi in fields:
        var[o] = c
        if hi is not None: b[o + 4:o + 8] = hi.to_bytes(4, 'little')
    return bytes(b), var

def build(fault=None):
    tpl, var = template(fault)
    out = ['(machine container-body-v1', '  ' + ros('write the Mach-O header, program and const of the container, up to the signature'), '  (initial init)',
           '  (input-symbol sym (bytes 1))', '  (input-stream (vector 4096 sym))', '  (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))']
    for c in INPUTS + WORK: out.append(f'  (component {c} (u 32))')
    out += ['  (component tg (u 8))', '  (component rw (u 8))']
    states = ['init'] + [f'i{k}' for k in range(1, 13)] + ['t', 'dt', 'hr', 'hd', 'cw', 'cb', 'w0', 'w1', 'w2', 'w3', 'cy', 'done', 'bad']
    chains = {}
    def chain(tag, tgt, rd):
        pre = f'g{tag}_'
        ns = [f'{pre}{k}' for k in range(1, 16)]
        chains[tag] = (ns, tgt, rd)
        return ns
    for tag, tgt, rd in ((1, 'tsp', 16), (2, 'cop', 7)): states += chain(tag, tgt, rd)
    states += ['ta'] + ['z32', 'z1']
    for s in states: out.append(f'  (state {s} {ros("hold the " + s + " state")})')
    def edge(a, b, what, body): out.append(f'  (edge (from {a}) (to {b}) {ros(what)}{body})')
    A = lambda op, *args: '(atom ' + op + ' ' + ' '.join(str(a) for a in args) + ')'
    O = lambda c: f'(old {c})'
    def nxt(c, e): return f' (next {c} {e})'
    # the start: the position of the first word, the page of the text and of the const, the size of the linkedit, the low bits of the const offset
    steps = [
        nxt('pos', 784) + nxt('tsp', A('shr32-03', O('ts'))) + nxt('cop', A('shr32-03', O('co'))) + nxt('nb', A('not32', O('bo'))) + nxt('lo', A('and32', O('co'), 4095)),
        nxt('tsp', A('shr32-03', O('tsp'))) + nxt('cop', A('shr32-03', O('cop'))) + nxt('lk', A('add32', O('tot'), O('nb'))) + nxt('lo', A('add32', O('lo'), O('lo'))),
        nxt('tsp', A('shr32-03', O('tsp'))) + nxt('cop', A('shr32-03', O('cop'))) + nxt('lk', A('add32', O('lk'), 1)) + nxt('lo', A('add32', O('lo'), O('lo'))),
        nxt('tsp', A('shr32-03', O('tsp'))) + nxt('cop', A('shr32-03', O('cop'))) + nxt('lo', A('add32', O('lo'), O('lo'))),
    ] + [nxt('lo', A('add32', O('lo'), O('lo')))] * 7 + [nxt('aw', A('add32', O('lo'), 0x910000e7 if fault != 'add-opcode' else 0x910000e6))]
    names = ['init'] + [f'i{k}' for k in range(1, 13)]
    for k, body in enumerate(steps):
        edge(names[k], names[k + 1], 'the page of the text, of the const, the size of the linkedit and the add word of the const', body)
    last = names[len(steps)]
    edge(last, 't', 'ready for tags', '')
    edge('t', 'dt', 'a tag', ' (on-symbol sym any)' + nxt('tg', '(symbol)'))
    edge('t', 'done', 'the end of the stream', ' (on-end)')
    ranges = [(0, 0, 'hr'), (1, 1, 'g1_1'), (2, 2, 'g2_1'), (3, 3, 'ta'), (4, 4, 'z32'), (5, 5, 'z1'), (6, 6, 'cw'), (7, 7, 'cb'), (8, 8, 'w0'), (9, 9, 'cy'), (10, 255, 'bad')]
    for lo_, hi_, to in ranges:
        edge('dt', to, f'the tag {lo_} to {hi_}', f' (on-value tg (range {lo_} {hi_}))')
    edge('hr', 'hd', 'the row of the header', ' (on-symbol sym any)' + nxt('rw', '(symbol)'))
    edge('hr', 'done', 'the end of the stream where a row was asked', ' (on-end)')
    def row_bytes(r):
        items = []
        for o in range(32 * r, min(784, 32 * r + 32)):
            if 704 <= o < 720:
                j = o - 704; items.append(f'(byte {j % 4} u{j // 4})')
                continue
            hit = [(f, c) for f, c in var.items() if f <= o < f + 4]
            if hit:
                f, c = hit[0]; items.append(f'(byte {3 - (o - f)} {c})')
            else: items.append(str(tpl[o]))
        return ' '.join(items)
    for r in range(25):
        edge('hd', 't', f'row {r} of the header', f' (on-value rw (range {r} {r})) (output {row_bytes(r)})')
    edge('hd', 'bad', 'a row beyond the header', ' (on-value rw (range 25 255))')
    # an adrp word: the delta of pages, in the bits of the immediate
    for tag in (1, 2):
        ns, tgt, rd = chains[tag]
        s = lambda k: f'g{tag}_{k}'
        steps2 = [
            nxt('pp', A('shr32-03', O('pos'))),
            nxt('pp', A('shr32-03', O('pp'))),
            nxt('pp', A('shr32-03', O('pp'))),
            nxt('pp', A('shr32-03', O('pp'))),
            nxt('nb', A('not32', O('pp'))),
            nxt('d', A('add32', O(tgt), O('nb'))),
            nxt('d', A('add32', O('d'), 1)),
            nxt('l', A('and32', O('d'), 3)) + nxt('h', A('and32', O('d'), 0xfffffffc)),
            nxt('w', A('add32', O('h'), O('h'))) + nxt('z', A('add32', O('l'), O('l'))),
            nxt('w', A('add32', O('w'), O('w'))) + nxt('z', A('add32', O('z'), O('z'))),
            nxt('w', A('add32', O('w'), O('w'))) + nxt('z', A('add32', O('z'), O('z'))),
            nxt('w', A('add32', O('w'), rd)) + nxt('z', A('add32', O('z'), O('z'))),
            nxt('z', A('add32', O('z'), O('z'))),
            nxt('z', A('add32', O('z'), 0x90)),
        ]
        for k, body in enumerate(steps2):
            edge(s(k + 1) if k else s(1), s(k + 2), f'the adrp word {tag}: step {k + 1}', body)
        edge(s(len(steps2) + 1), 't', f'the adrp word {tag}: write it',
             ' (output (byte 3 w) (byte 2 w) (byte 1 w) (byte 3 z))' + nxt('pos', A('add32', O('pos'), 4)))
    edge('ta', 't', 'the add word of the const', ' (output (byte 3 aw) (byte 2 aw) (byte 1 aw) (byte 0 aw))' + nxt('pos', A('add32', O('pos'), 4)))
    edge('z32', 't', 'thirty two zero bytes', ' (output ' + ' '.join(['0'] * 32) + ')')
    edge('z1', 't', 'one zero byte', ' (output 0)')
    edge('cw', 'cw', 'a byte of the program, as it is', ' (on-symbol sym any) (output (symbol))' + nxt('pos', A('add32', O('pos'), 1)))
    edge('cw', 'done', 'the end of the stream', ' (on-end)')
    for k in range(4):
        nx = f'w{k + 1}' if k < 3 else 't'
        edge(f'w{k}', nx, f'byte {k} of a program word, as it is', ' (on-symbol sym any) (output (symbol))' + (nxt('pos', A('add32', O('pos'), 4)) if k == 3 else ''))
        edge(f'w{k}', 'bad', f'the end of the stream inside a program word', ' (on-end)')
    edge('cy', 't', 'one byte, as it is', ' (on-symbol sym any) (output (symbol))')
    edge('cy', 'bad', 'the end of the stream where a byte was asked', ' (on-end)')
    edge('cb', 'cb', 'a byte, as it is', ' (on-symbol sym any) (output (symbol))')
    edge('cb', 'done', 'the end of the stream', ' (on-end)')
    return '\n'.join(out) + ')\n'

if __name__ == '__main__': sys.stdout.write(build())
