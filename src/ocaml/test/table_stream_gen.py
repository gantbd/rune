"""The table stream (req/machine-compose-v1.md, slice 4e): the transcription of the serialiser that fsm/rune-table-stream-v1 will be, the stream builder
that makes a stream from the table of a real image, and the faults. Nothing here is read by Engrave.

table_of_image cuts the table out of a fixed-shape image: the table is the bytes before the banner whose header says it ends there (the fixed shape has a 104 byte
header and its components at 104). stream_of_table leaves out of that table the fields the serialiser computes, which the stream holds as zero. serialise is the
transcription: stream in, table out, or a refusal (a string) when the stream is not canonical or is above a cap.
"""
import struct

MAGIC = b'RUNETS01'
BANNER = b'rune machine-data engrave\x00'
CAPS = dict(comps=1024, states=65535, edges=16384, ivs=32768, writes=32768, outs=32768, ops=32768, sw=8, bits=32768)
IMAGE_BOUND = 524288
CATALOGUE = 19
HEAD = 52
SIZE = dict(comp=32, state=8, edge=32, iv=16, write=16, desc=16, out=16, op=24)
NONE = 0xFFFFFFFF
def u64(b, o): return struct.unpack_from('<Q', b, o)[0]
def u16(b, o): return struct.unpack_from('<H', b, o)[0]

def table_of_image(img):
    """the table bytes of a fixed-shape image, or None"""
    end = img.find(BANNER)
    if end < 0: return None
    for start in range(end - 104, max(0, end - IMAGE_BOUND) - 1, -1):
        if start < 0: break
        if u64(img, start + 48) != 104: continue
        ncomp, nstate, nedge = u64(img, start), u64(img, start + 8), u64(img, start + 16)
        if not (0 < ncomp <= 1024 and 0 < nstate and 0 < nedge): continue
        if u64(img, start + 56) != 104 + 32 * ncomp: continue
        t = img[start:end]
        if len(t) == expected_length(t): return t
    return None

def expected_length(t): return _length(t)

def _length(t):
    nedge = u64(t, 16)
    edges_off = u64(t, 64); ivs_off = u64(t, 72); writes_off = u64(t, 80); ops_off = u64(t, 88); out_off = u64(t, 96)
    niv = sum(u16(t, edges_off + 32 * i + 6) for i in range(nedge))
    nwr = sum(u64(t, edges_off + 32 * i + 16) for i in range(nedge))
    assert ivs_off + 16 * niv == writes_off
    wend = writes_off + 16 * nwr
    outs = 0
    if out_off:
        outs = 16 * nedge + 16 * sum(u64(t, out_off + 16 * i) for i in range(nedge))
    end = wend + outs
    if ops_off:
        nops = 0
        for i in range(nwr):
            o = writes_off + 16 * i
            if u16(t, o + 2) == 3: nops += u16(t, o + 6)
        end += 24 * nops
    return end

def parse(t):
    """the counts of a table"""
    nedge = u64(t, 16); edges_off = u64(t, 64); writes_off = u64(t, 80); out_off = u64(t, 96); ops_off = u64(t, 88)
    niv = sum(u16(t, edges_off + 32 * i + 6) for i in range(nedge))
    nwr = sum(u64(t, edges_off + 32 * i + 16) for i in range(nedge))
    nout = sum(u64(t, out_off + 16 * i) for i in range(nedge)) if out_off else 0
    nops = sum(u16(t, writes_off + 16 * i + 6) for i in range(nwr) if u16(t, writes_off + 16 * i + 2) == 3)
    return dict(comps=u64(t, 0), states=u64(t, 8), edges=nedge, ivs=niv, writes=nwr, outs=nout, ops=nops, atoms=1 if ops_off else 0)

def stream_of_table(t, fault=None):
    """the stream of a table: the same bytes with the computed fields zero and the header of counts"""
    c = parse(t)
    sw = u64(t, 24); sw = NONE if sw >= 1 << 63 else sw
    h = MAGIC + struct.pack('<11I', c['comps'], c['states'], c['edges'], c['ivs'], c['writes'], c['outs'], c['ops'], c['atoms'], sw, u64(t, 32), u64(t, 40))
    b = bytearray(t[104:])
    base = 104
    def at(off): return off - base
    edges_off, writes_off, out_off = u64(t, 64), u64(t, 80), u64(t, 96)
    for i in range(c['edges']):
        o = at(edges_off) + 32 * i
        b[o + 8:o + 16] = bytes(8); b[o + 24:o + 32] = bytes(8)
    for i in range(c['writes']):
        o = at(writes_off) + 16 * i
        if u16(b, o + 2) == 3: b[o + 8:o + 16] = bytes(8)
    if out_off:
        for i in range(c['edges']): o = at(out_off) + 16 * i; b[o + 8:o + 16] = bytes(8)
    s = bytearray(h + bytes(b))
    if fault == 'edge-first-iv': o = HEAD + (edges_off - 104) + 8; s[o] = 1
    elif fault == 'edge-first-write': o = HEAD + (edges_off - 104) + 24; s[o] = 1
    elif fault == 'operand-offset':
        for i in range(c['writes']):
            o = HEAD + (writes_off - 104) + 16 * i
            if s[o + 2] == 3: s[o + 8] = 1; break
        else: return None
    elif fault == 'atom-position':
        for i in range(c['writes']):
            o = HEAD + (writes_off - 104) + 16 * i
            if s[o + 2] == 3: s[o + 4] = CATALOGUE; break
        else: return None
    elif fault == 'edge-niv' and c['edges']: s[HEAD + (edges_off - 104) + 6] ^= 1
    elif fault == 'edge-nwr' and c['edges']: s[HEAD + (edges_off - 104) + 16] ^= 1
    elif fault == 'desc-count' and out_off: s[HEAD + (out_off - 104)] ^= 1
    elif fault == 'write-nov':
        for i in range(c['writes']):
            o = HEAD + (writes_off - 104) + 16 * i
            if s[o + 2] == 3: s[o + 6] ^= 1; break
        else: return None
    elif fault in ('edge-niv', 'edge-nwr', 'desc-count'): return None
    elif fault == 'short': s = s[:-1]
    elif fault == 'long': s += b'\x00'
    elif fault == 'flag': s[8 + 28] = 2
    elif fault == 'count-over-cap': s[8 + 12:8 + 16] = struct.pack('<I', CAPS['ivs'] + 1)
    elif fault == 'sum-of-writes':
        s[8 + 16:8 + 20] = struct.pack('<I', c['writes'] + 1)
    elif fault == 'magic': s[0] ^= 1
    elif fault: raise ValueError(fault)
    return bytes(s)

FAULTS = ('edge-niv', 'edge-nwr', 'desc-count', 'write-nov', 'edge-first-iv', 'edge-first-write', 'operand-offset', 'atom-position', 'short', 'long', 'flag', 'count-over-cap', 'sum-of-writes', 'magic')

def serialise(s, header_only=False):
    """the transcription: a stream in, the table of the fixed shape out, or a refusal as a string.
    header_only: the first slice of the machine reads the 52 bytes of the header and writes the 104 bytes of the table header (the stream ends there)"""
    if len(s) < HEAD or s[:8] != MAGIC: return 'header'
    n = struct.unpack_from('<11I', s, 8)
    comps, states, edges, ivs, writes, outs, ops, flags, sw, bits, nbytes = n
    for name, v in (('comps', comps), ('states', states), ('edges', edges), ('ivs', ivs), ('writes', writes), ('outs', outs), ('ops', ops)):
        if v > CAPS[name]: return 'cap ' + name
    if flags > 1: return 'flag'
    if sw != NONE and sw > CAPS['sw']: return 'cap sw'
    if bits > CAPS['bits']: return 'cap bits'
    emits = outs > 0
    sizes = [('comp', comps), ('state', states), ('edge', edges), ('iv', ivs), ('write', writes)] + ([('desc', edges), ('out', outs)] if emits else []) + [('op', ops)]
    body = sum(SIZE[k] * c for k, c in sizes)
    if 104 + body > IMAGE_BOUND: return 'image bound'
    if not flags and ops: return 'operands without atoms'
    off = {}; o = 104
    for k, c in sizes: off[k] = o; o += SIZE[k] * c
    writes_end = off['write'] + 16 * writes
    ops_off = (writes_end + (16 * edges + 16 * outs if emits else 0)) if flags else 0
    t = bytearray(104)
    struct.pack_into('<QQQQQQ', t, 0, comps, states, edges, (1 << 64) - 1 if sw == NONE else sw, bits, nbytes)
    struct.pack_into('<QQQQQ', t, 48, 104, off['state'], off['edge'], off['iv'], off['write'])
    struct.pack_into('<QQ', t, 88, ops_off, writes_end if emits else 0)
    if header_only: return bytes(t) if len(s) == HEAD else 'length'
    if len(s) != HEAD + body: return 'length'
    b = bytearray(s[HEAD:])
    pos = {}; p = 0
    for k, c in sizes: pos[k] = p; p += SIZE[k] * c
    first_iv = first_w = 0
    for i in range(edges):
        o = pos['edge'] + 32 * i
        if u64(b, o + 8) or u64(b, o + 24): return 'computed field'
        struct.pack_into('<Q', b, o + 8, first_iv); struct.pack_into('<Q', b, o + 24, first_w)
        first_iv += u16(b, o + 6); first_w += u64(b, o + 16)
    if first_iv != ivs or first_w != writes: return 'sum'
    opcount = 0
    for i in range(writes):
        o = pos['write'] + 16 * i
        if u16(b, o + 2) == 3:
            if u16(b, o + 4) >= CATALOGUE: return 'position'
            if u64(b, o + 8): return 'computed field'
            struct.pack_into('<Q', b, o + 8, 24 * opcount); opcount += u16(b, o + 6)
    if opcount != ops: return 'sum'
    if emits:
        first = 0
        for i in range(edges):
            o = pos['desc'] + 16 * i
            if u64(b, o + 8): return 'computed field'
            struct.pack_into('<Q', b, o + 8, first); first += u64(b, o)
        if first != outs: return 'sum'
    return bytes(t) + bytes(b)
