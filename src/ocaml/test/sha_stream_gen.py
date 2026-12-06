#!/usr/bin/env python3
"""Generator of fsm/rune-sha256-stream-v1.machine.rune (SHA-256 over a byte stream, design fsm/rune-sha256-stream-design-v1). The compression is
the unrolled block of fsm/rune-sha256-block-v1.machine.rune, spliced as it stands; the new part is the framing: sixty four reading states that
keep one byte each, the padding on the end of the stream, the chaining words kept apart from the working variables, and the digest written by the
byte selection. The machine is the source of truth once it is scribed; the test recomputes this text and compares. `build(fault)` returns the same
machine with one injected fault for the mutation checks of run_sha256_stream_v1_tests.sh."""
import sys, os

IV = [1779033703, 3144134277, 1013904242, 2773480762, 1359893119, 2600822924, 528734635, 1541459225]
Q = lambda s: '"' + s + '"'

def split(text):
    """the top-level children of the one form in text, as source strings"""
    i, depth, start, out, n = 0, 0, None, [], len(text)
    inner = 0
    while i < n:
        c = text[i]
        if c == '"':
            i += 1
            while text[i] != '"': i += 2 if text[i] == '\\' else 1
        elif c == '(':
            depth += 1
            if depth == 2: start = i
        elif c == ')':
            if depth == 2: out.append(text[start:i + 1])
            depth -= 1
        i += 1
    return out

def ros(what):
    return (f'(rosetta (intent {Q(what)}) (values exact-input exact-identity) (outcomes {Q(what)}) (who "the SHA-256 stream machine") (what {Q(what)}) '
            f'(when "on the path from the first byte to the digest") (where "the machine-data-v1 product of the block, sixty four bytes and the chaining words") '
            f'(why "the digest of a stream, which the Engrave container hashes twice") (how "one parallel edge over the pre-step values") (extent "one step") '
            f'(examples "abc hashes to ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))')

def build(block_text, fault=None):
    kids = split(block_text)
    keep = []
    for k in kids:
        if k.startswith('(rosetta') or k.startswith('(initial') or k.startswith('(state done'): continue
        if k.startswith('(edge') and '(from fin)' in k: continue
        keep.append(k)
    out = ['(machine sha256-stream-v1', '  ' + ros('hash a stream of bytes with SHA-256 and emit the digest'), '  (initial init)',
           '  (input-symbol word (bytes 1))', '  (input-stream (vector 4096 word))', '  (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))']
    out += [f'  (for ((i (range 0 63))) (component (name bb (val i)) (u 8)))', '  (for ((i (range 0 7))) (component (name hh (val i)) (u 32)))',
            '  (component cnt (u 32))', '  (component ln (u 32))', '  (component md (enum more last extra tail))']
    out += keep
    def state(s): out.append(f'  (state {s} {ros("hold the " + s + " state")})')
    def edge(frm, to, what, body): out.append(f'  (edge (from {frm}) (to {to}) {ros(what)}{body})')
    for s in ['init', 'la', 'lb', 'lc', 'pk', 'tp', 'nx', 'rx', 'bad', 'done'] + [f'rd{k}' for k in range(64)]: state(s)
    iv = IV if fault != 'iv-word' else [IV[0] + 1] + IV[1:]
    edge('init', 'rd0', 'set the chaining words to the initial hash', ''.join(f' (next hh{i} {iv[i]})' for i in range(8)))
    for k in range(64):
        nxt = f'rd{k + 1}' if k < 63 else 'pk'
        edge(f'rd{k}', nxt, f'keep byte {k} of the block and count it', f' (on-symbol word any) (next bb{k} (symbol)) (next cnt (atom add32 (old cnt) 1))')
        pad = '' if fault == 'no-marker' else f' (next bb{k} 128)'
        zeros = ''.join(f' (next bb{j} 0)' for j in range(k + 1, 64)) if fault != 'no-zeros' else ''
        spill = k >= 56 if fault != 'no-spill' else False
        edge(f'rd{k}', 'la', f'end the stream at byte {k}: the marker, the zeros, and whether the length fits', ' (on-end)' + pad + zeros + (' (next md extra)' if spill else ' (next md last)'))
    edge('la', 'lb', 'twice the byte count', ' (next ln (atom add32 (old cnt) (old cnt)))')
    edge('lb', 'lc', 'four times the byte count', ' (next ln (atom add32 (old ln) (old ln)))')
    edge('lc', 'pk', 'eight times the byte count, the bit length', ' (next ln (atom add32 (old ln) (old ln)))' if fault != 'bit-length' else ' (next ln (old cnt))')
    work = ''.join(f' (next {c} (old hh{i}))' for i, c in enumerate('abcdefgh'))
    view = lambda i: f' (next (name w (val {i})) (atom add32 (view bb{4*i} bb{4*i+1} bb{4*i+2} bb{4*i+3}) 0))' if False else f' (next w{i} (atom add32 (view bb{4*i} bb{4*i+1} bb{4*i+2} bb{4*i+3}) 0))'
    full = ''.join(view(i) for i in range(16))
    head = ''.join(view(i) for i in range(14))
    edge('pk', 'ss16x0', 'a full block, as it was read', ' (on-value md (set more extra tail))' + full + work)
    edge('pk', 'ss16x0', 'the last block: the marker and the zeros then the bit length', ' (on-value md (set last))' + head + (' (next w14 0) (next w15 (old ln))' if fault != 'swap-length' else ' (next w14 (old ln)) (next w15 0)') + work)
    edge('fin', 'nx', 'feed forward into the chaining words', ''.join(f' (next hh{i} (atom add32 (old hh{i}) (old {c})))' for i, c in enumerate('abcdefgh')))
    edge('nx', 'rd0', 'a full block was hashed: read the next one', ' (on-value md (set more))')
    edge('nx', 'rx', 'the length did not fit: wait for the end to be asked again, then hash one more block', ' (on-value md (set extra))')
    edge('rx', 'tp', 'the end is asked again', ' (on-end)')
    edge('rx', 'bad', 'a byte after the end of the stream is refused', ' (on-symbol word any)')
    edge('nx', 'done', 'the last block was hashed: write the digest', ' (on-value md (set last tail))' + ' (output ' + ' '.join(f'(byte {j} hh{i})' for i in range(8) for j in range(4)) + ')')
    edge('tp', 'ss16x0', 'the extra block: zeros then the bit length', ''.join(f' (next w{i} 0)' for i in range(14)) + ' (next w14 0) (next w15 (old ln)) (next md tail)' + work)
    return '\n'.join(out) + ')\n'

if __name__ == '__main__':
    root = sys.argv[1]
    sys.stdout.write(build(open(os.path.join(root, 'fsm', 'rune-sha256-block-v1.machine.rune')).read()))
