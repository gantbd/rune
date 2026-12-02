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

ATOMS = {
    'add16c': (33, 'in:u16,u16,u1;out:u16,u1', s_add16c),
    'and1': (2, 'in:u1,u1;out:u1', s_and1), 'or1': (2, 'in:u1,u1;out:u1', s_or1), 'xor1': (2, 'in:u1,u1;out:u1', s_xor1),
    'not1': (1, 'in:u1;out:u1', s_not1),
    'eq8': (16, 'in:u8,u8;out:u1', s_eq8), 'lt8': (16, 'in:u8,u8;out:u1', s_lt8),
}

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
