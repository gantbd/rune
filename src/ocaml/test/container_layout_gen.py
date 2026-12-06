#!/usr/bin/env python3
"""Generator of fsm/rune-container-layout-v1.machine.rune (design fsm/rune-engrave-container-layout-v1): the numbers of the signed Mach-O container,
computed from three lengths by integer arithmetic with no atom beyond add32 and and32 and no comparison of two variables. The machine reads no stream:
its instance carries the number of program words, the length of the const and the length of the identity, and it emits the ten numbers the body and the
signature write, each as four big endian bytes by the byte selection. The page count is a decision chain of ranges (a shift by 14 is not an atom).
`build(fault)` gives the same machine with one injected fault for the mutation checks of run_container_layout_v1_tests.sh."""
import sys
BIND = 30            # len(Macho_container.bind_stream)
TEXT, PAGE, MAXPAGES = 784, 16384, 32
Q = lambda s: '"' + s + '"'
def ros(what):
    return (f'(rosetta (intent {Q(what)}) (values exact-input exact-identity) (outcomes {Q(what)}) (who "the container layout machine") (what {Q(what)}) '
            f'(when "before the body of the container is written") (where "the machine-data-v1 product of three lengths and the numbers computed from them") '
            f'(why "every offset, size and count of the container follows from three lengths") (how "one parallel edge per step of the arithmetic") (extent "one step") (examples {Q(what)}))')
def build(fault=None):
    mask16 = 0xFFFFFFF0 if fault != 'mask-16' else 0xFFFFFFF8
    out = ['(machine container-layout-v1', '  ' + ros('compute the layout of the signed Mach-O container from three lengths'), '  (initial s0)']
    for c in ('nw', 'cl', 'il', 'pb', 'co', 'ts', 'bo', 'so', 'sl', 'ids', 'cd', 'bl', 'tot', 'x1', 'x2', 'm'): out.append(f'  (component {c} (u 32))')
    steps = [  # (what, nexts)
     ('four bytes to a word: the program is four times its words', ' (next pb (atom add32 (old nw) (old nw)))'),
     ('four times, second doubling', ' (next pb (atom add32 (old pb) (old pb)))'),
     ('the end of the program rounded up to 16 needs the program and fifteen more than the start of the text', f' (next x1 (atom add32 (old pb) {TEXT + 15}))'),
     ('the offset of the const is that end rounded down to 16', f' (next co (atom and32 (old x1) {mask16}))'),
     ('the end of the const', ' (next x2 (atom add32 (old co) (old cl)))'),
     ('the end of the const plus the page less one', f' (next x2 (atom add32 (old x2) {PAGE - 1}))'),
     ('the size of the text segment is that rounded down to a page', f' (next ts (atom and32 (old x2) {0xFFFFFFFF - PAGE + 1}))'),
     ('the bind stream is one page after the text segment', f' (next bo (atom add32 (old ts) {PAGE}))'),
     ('the signature follows the bind stream, rounded up to 32', f' (next x1 (atom add32 (old bo) {BIND + 31}))'),
     ('the offset of the signature is that rounded down to 32', f' (next so (atom and32 (old x1) {0xFFFFFFE0}))'),
    ]
    sts = [f's{i}' for i in range(len(steps) + 1)] + [f'pg{k}' for k in range(1, MAXPAGES + 1)] + ['pgd'] + [f'u{i}' for i in range(5)] + ['i0', 'i1', 'i2', 'i3', 'e1', 'e2', 'over', 'done']
    sts = [s for s in sts]
    # the state chain: s0..s10 (the steps), pg1..pg32, pgd, the doublings, the code directory, the two emitting edges
    for s in sts: out.append(f'  (state {s} {ros("hold the " + s + " state")})')
    def edge(a, b, what, body): out.append(f'  (edge (from {a}) (to {b}) {ros(what)}{body})')
    for i, (what, body) in enumerate(steps): edge(f's{i}', f's{i + 1}', what, body)
    edge(f's{len(steps)}', 'pg1', 'start the page count', '')
    for k in range(1, MAXPAGES + 1):
        lim = PAGE * k if fault != 'page-edge' else PAGE * k + 32
        edge(f'pg{k}', 'pgd', f'the signature offset fits in {k} pages: {k} slots', f' (on-value so (range 0 {lim})) (next sl {k})')
        edge(f'pg{k}', f'pg{k + 1}' if k < MAXPAGES else 'over', f'the signature offset needs more than {k} pages', f' (on-value so (range {lim + 1} 4294967295))')
    edge('pgd', 'u0', 'the slots times two', ' (next m (atom add32 (old sl) (old sl)))')
    for i in range(4): edge(f'u{i}', f'u{i + 1}', f'the slots times {2 ** (i + 2)}', ' (next m (atom add32 (old m) (old m)))')
    edge('u4', 'i0', 'the identity with its terminator', ' (next ids (atom add32 (old il) 1))')
    edge('i0', 'i1', 'the code directory: its fixed part and the identity', ' (next cd (atom add32 (old ids) 88))')
    edge('i1', 'i2', 'the code directory: and the slot hashes', ' (next cd (atom add32 (old cd) (old m)))' if fault != 'slot-hash' else ' (next cd (atom add32 (old cd) (old sl)))')
    edge('i2', 'i3', 'the blob: the superblob header and the code directory', ' (next bl (atom add32 (old cd) 20))')
    edge('i3', 'e1', 'the whole file: the signature offset and the blob', ' (next tot (atom add32 (old so) (old bl)))')
    nums = ['co', 'ts', 'bo', 'so', 'sl', 'cd', 'bl', 'tot']
    edge('e1', 'e2', 'write the offset of the const, the sizes and the offsets, each as four bytes', ' (output ' + ' '.join(f'(byte {k} {c})' for c in nums for k in range(4)) + ')')
    edge('e2', 'done', 'write the program size and the identity length with its terminator', ' (output ' + ' '.join(f'(byte {k} {c})' for c in ('pb', 'ids') for k in range(4)) + ')')
    return '\n'.join(out) + ')\n'
if __name__ == '__main__': sys.stdout.write(build())
