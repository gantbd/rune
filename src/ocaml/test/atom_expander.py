"""The second offline expander of the canonical schema of a catalogue atom: Python and numpy, written from the schema
text and sharing no code with the OCaml expander (frontdoor/atom_schema.ml) or the built-ins (atom_builtins.ml).
The table digest is the same function in both:

  row i (0 <= i < 2^n): the outputs, each ceil(w/8) bytes big endian, operands concatenated first-most-significant
  chunk k (0 <= k < 2^t, t = min 16 n): BLAKE2b-256 of the rows with i >> (n - t) = k in increasing i
  digest: BLAKE2b-256 of  "rune-atom-table-v1" NUL id NUL type NUL rows (u64 BE) chunks (u32 BE)  then the chunk digests

usage: atom_expander.py ATOM        prints  atom=ID rows=N chunks=K table=HEX
"""
import hashlib, struct, sys
import numpy as np
from multiprocessing import Pool

def blake(b): return hashlib.blake2b(b, digest_size=32).digest()

def be(arr, width):
    """the column as ceil(width/8) big endian bytes per row"""
    nb = (width + 7) // 8
    a = arr.astype(np.uint64)
    cols = [((a >> np.uint64(8 * (nb - 1 - j))) & np.uint64(0xFF)).astype(np.uint8) for j in range(nb)]
    return np.stack(cols, axis=1)

# ---- the schemas, from their meaning: python integers and comparisons, no bit tricks shared with the OCaml side ----
def s_add16c(i):
    a, b, c = i >> np.uint64(17), (i >> np.uint64(1)) & np.uint64(0xFFFF), i & np.uint64(1)
    total = a + b + c                      # exact: at most 2^17 - 1
    return [(total % np.uint64(65536), 16), (total // np.uint64(65536), 1)]

def s_and1(i): return [(((i >> np.uint64(1)) & np.uint64(1)) * (i & np.uint64(1)), 1)]
def s_or1(i):
    a, b = (i >> np.uint64(1)) & np.uint64(1), i & np.uint64(1)
    return [(np.minimum(a + b, np.uint64(1)), 1)]
def s_xor1(i):
    a, b = (i >> np.uint64(1)) & np.uint64(1), i & np.uint64(1)
    return [((a + b) % np.uint64(2), 1)]
def s_not1(i): return [(np.uint64(1) - i, 1)]
def s_eq8(i):
    a, b = i >> np.uint64(8), i & np.uint64(0xFF)
    return [((a == b).astype(np.uint64), 1)]
def s_lt8(i):
    a, b = i >> np.uint64(8), i & np.uint64(0xFF)
    return [((a < b).astype(np.uint64), 1)]

# ---- the 32 bit word atoms over the corpus rune-word-corpus-v1 (written from its description in frontdoor/atom_schema.ml, with python integers) ----
MASK = (1 << 32) - 1
def corpus_pair(j):
    if j < 128:
        i, c = divmod(j, 4)
        return ((c // 2) << i, (c % 2) << i)
    if j < 160:
        A = [0, 1, 0xFFFF, 0x10000, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, 0xFFFF0000]; B = [0, 1, 0xFFFFFFFF, 0x10000]
        return (A[(j - 128) // 4], B[(j - 128) % 4])
    z = (0x52554E45 + (j - 160 + 1) * 0x9E3779B97F4A7C15) % (1 << 64)
    z = ((z ^ (z // (1 << 30))) * 0xBF58476D1CE4E5B9) % (1 << 64)
    z = ((z ^ (z // (1 << 27))) * 0x94D049BB133111EB) % (1 << 64)
    z = z ^ (z // (1 << 31))
    return (z % (1 << 32), z // (1 << 32))

def word_schema(f):
    def schema(i):
        pairs = [corpus_pair(int(j)) for j in i]
        return [(np.array([f(a, b) for a, b in pairs], dtype=np.uint64), 32)]
    return schema

def bits32(v): return [(v >> k) % 2 for k in range(32)]
def from_bits(bs): return sum(b << k for k, b in enumerate(bs))
def w_and(a, b): return from_bits([x * y for x, y in zip(bits32(a), bits32(b))])
def w_xor(a, b): return (a + b - 2 * w_and(a, b)) % (1 << 32)
def w_not(a, b): return MASK - a
def w_add(a, b): return (a + b) % (1 << 32)
def w_rotr(k): return lambda a, b: (a // (1 << k) + (a % (1 << k)) * (1 << (32 - k)))
def w_shr(k): return lambda a, b: a // (1 << k)

WORDS = {'and32': ('in:u32,u32;out:u32', w_and), 'xor32': ('in:u32,u32;out:u32', w_xor), 'not32': ('in:u32;out:u32', w_not), 'add32': ('in:u32,u32;out:u32', w_add)}
for k in (2, 6, 7, 11, 13, 17, 18, 19, 22, 25): WORDS[f'rotr32-{k:02d}'] = ('in:u32;out:u32', w_rotr(k))
for k in (3, 10): WORDS[f'shr32-{k:02d}'] = ('in:u32;out:u32', w_shr(k))

ATOMS = {
    'add16c': (33, 'in:u16,u16,u1;out:u16,u1', s_add16c),
    'and1': (2, 'in:u1,u1;out:u1', s_and1), 'or1': (2, 'in:u1,u1;out:u1', s_or1), 'xor1': (2, 'in:u1,u1;out:u1', s_xor1),
    'not1': (1, 'in:u1;out:u1', s_not1),
    'eq8': (16, 'in:u8,u8;out:u1', s_eq8), 'lt8': (16, 'in:u8,u8;out:u1', s_lt8),
}

for _name, (_ty, _f) in WORDS.items():
    ATOMS[_name] = (12, _ty + ';corpus:rune-word-corpus-v1', word_schema(_f))

def chunk(args):
    name, k = args
    n, _, schema = ATOMS[name]
    t = min(16, n)
    rows = 1 << (n - t)
    i = (np.uint64(k) << np.uint64(n - t)) + np.arange(rows, dtype=np.uint64)
    cols = [be(v if isinstance(v, np.ndarray) else np.full(rows, v, dtype=np.uint64), w) for v, w in schema(i)]
    return blake(np.concatenate(cols, axis=1).tobytes())

def table_digest(name, workers=None):
    n, typestr, _ = ATOMS[name]
    t = min(16, n)
    with Pool(workers) as pool:
        digests = pool.map(chunk, [(name, k) for k in range(1 << t)], chunksize=64)
    head = b'rune-atom-table-v1\0' + name.encode() + b'\0' + typestr.encode() + b'\0' + struct.pack('>Q', 1 << n) + struct.pack('>I', 1 << t)
    return 1 << n, 1 << t, blake(head + b''.join(digests)).hex()

if __name__ == '__main__':
    if len(sys.argv) != 2 or sys.argv[1] not in ATOMS:
        sys.exit('usage: atom_expander.py ATOM  (one of ' + ' '.join(sorted(ATOMS)) + ')')
    rows, chunks, digest = table_digest(sys.argv[1])
    print(f'atom={sys.argv[1]} rows={rows} chunks={chunks} table={digest}')
