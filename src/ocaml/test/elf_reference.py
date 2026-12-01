"""Reference ELF builder and independent validator for fsm/rune-container-elf-v1.config.rune.
The builder is the specification a later OCaml container module must match byte for byte; the
validator checks invariants of ELF bytes without using the builder's formulas."""
import struct, sys
sys.path.insert(0, __file__.rsplit('/', 1)[0])
from target_table_check import parse

def table(path):
    tree = parse(open(path).read())
    def sect(n):
        return [x for x in tree[2:] if isinstance(x, list) and x[0] == n][0][1:]
    def kv(items):
        return {x[0]: x[1] for x in items if isinstance(x, list) and len(x) == 2}
    machines = {m[1]: kv(m[2:]) for m in sect('machines')}
    for m in machines.values():
        for k in m: m[k] = int(m[k])
    return {'ident': {k: int(v) for k, v in kv(sect('identification')).items()}, 'machines': machines,
            'hdr': {k: int(v) for k, v in kv(sect('headers')).items()},
            'align': {k: int(v) for k, v in kv(sect('alignment')).items()}}

def build(cfg, machine, program, const):
    if machine not in cfg['machines']: raise ValueError('UnknownMachine')
    if not program: raise ValueError('ProgramEmpty')
    m, h, a = cfg['machines'][machine], cfg['hdr'], cfg['align']
    up = lambda v, u: (v + u - 1) // u * u
    headers = h['elf-header-size'] + h['program-header-size'] * h['program-header-count']
    p_off = up(headers, a['program'])
    c_off = up(p_off + len(program), a['constant'])
    size = c_off + len(const)
    i = cfg['ident']
    ident = bytes([0x7f, 0x45, 0x4c, 0x46, i['class'], i['data'], i['version'], i['osabi'], i['abiversion']]) + bytes(7)
    ehdr = ident + struct.pack('<HHIQQQIHHHHHH', i['type'], m['code'], 1, m['base'] + p_off, 64, 0, 0,
                               64, 56, 2, 0, 0, 0)
    load = struct.pack('<IIQQQQQQ', 1, 5, 0, m['base'], m['base'], size, size, m['page-align'])
    stack = struct.pack('<IIQQQQQQ', 0x6474e551, 6, 0, 0, 0, 0, 0, 16)
    image = bytearray(size)
    image[0:64] = ehdr; image[64:120] = load; image[120:176] = stack
    image[p_off:p_off + len(program)] = program
    image[c_off:c_off + len(const)] = const
    return bytes(image)

def validate(cfg, image, machine, program, const):
    """Raises AssertionError on the first broken invariant."""
    m = cfg['machines'][machine]
    assert image[:4] == b'\x7fELF', 'magic'
    assert image[4] == 2 and image[5] == 1 and image[6] == 1 and image[7] == 0, 'class/data/version/osabi'
    typ, mach, ver, entry, phoff, shoff, flags, ehsize, phentsize, phnum, shentsize, shnum, shstrndx = \
        struct.unpack('<HHIQQQIHHHHHH', image[16:64])
    assert typ == 2, 'not ET_EXEC'
    assert mach == m['code'], 'machine'
    assert phoff == 64 and phentsize == 56 and phnum == 2 and ehsize == 64, 'header sizes'
    assert shoff == 0 and shnum == 0 and shstrndx == 0, 'no section headers'
    segs = [struct.unpack('<IIQQQQQQ', image[phoff + 56 * k: phoff + 56 * (k + 1)]) for k in range(phnum)]
    loads = [s for s in segs if s[0] == 1]
    assert len(loads) == 1, 'exactly one PT_LOAD'
    kind, flg, off, va, pa, fsz, msz, al = loads[0]
    assert flg == 5, 'load must be read+execute, never writable'
    assert off == 0 and va == m['base'] and fsz == msz == len(image), 'load covers the whole file at the base'
    assert al == m['page-align'] and (va - off) % al == 0, 'load alignment'
    stacks = [s for s in segs if s[0] == 0x6474e551]
    assert len(stacks) == 1 and stacks[0][1] == 6, 'GNU stack must be read+write, never execute'
    assert not [s for s in segs if s[0] not in (1, 0x6474e551)], 'no other segment kinds'
    start = entry - va
    assert 0 < start < len(image) and start % 16 == 0, 'entry inside the image and aligned'
    assert image[start:start + len(program)] == program, 'program at the entry'
    cstart = image.find(const, start + len(program)) if const else len(image)
    assert cstart % 16 == 0 and cstart >= start + len(program), 'constant bytes aligned after program'
    assert image[cstart:] == const, 'constant bytes are the tail'
    assert not any(image[start + len(program):cstart]), 'padding is zero'
    assert not any(image[176:start]), 'padding is zero'
