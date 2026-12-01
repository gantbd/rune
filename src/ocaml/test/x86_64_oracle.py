"""Cases for the x86-64 encoder: each case is (assembler text, encoder vector line). The system
assembler is the oracle; the encoder under test (x86_64_vectors.exe) must give identical bytes."""
import re, subprocess, sys, tempfile, os

R64 = ['rax','rcx','rdx','rbx','rsp','rbp','rsi','rdi'] + [f'r{i}' for i in range(8, 16)]
R32 = ['eax','ecx','edx','ebx','esp','ebp','esi','edi'] + [f'r{i}d' for i in range(8, 16)]
R16 = ['ax','cx','dx','bx','sp','bp','si','di'] + [f'r{i}w' for i in range(8, 16)]
R8 = ['al','cl','dl','bl','spl','bpl','sil','dil'] + [f'r{i}b' for i in range(8, 16)]
DISPS = [0, 4, -4, 127, -128, 128, -129, 4096, -4096, 0x7fffffff]
IMMS = [-129, -128, -1, 0, 1, 8, 127, 128, 4096, -4096, 0x7fffffff, -0x80000000]
CONDS = {'b': 2, 'ae': 3, 'e': 4, 'ne': 5, 'be': 6, 'a': 7, 'l': 0xC, 'ge': 0xD, 'le': 0xE, 'g': 0xF}

def mem(base, disp):
    return f'{disp}(%{R64[base]})'

def cases():
    out = []
    A = lambda asm, vec: out.append((asm, vec))
    for op, form in [('movq', 'mov_reg'), ('addq', 'add_reg'), ('andq', 'and_reg'), ('orq', 'or_reg'), ('xorq', 'xor_reg')]:
        for d in range(16):
            for s in range(16): A(f'{op} %{R64[s]}, %{R64[d]}', f'{form} {d} {s}')
    for n in range(16):
        for m in range(16): A(f'cmpq %{R64[m]}, %{R64[n]}', f'cmp_reg {n} {m}')
    for op, form in [('addq', 'add_imm'), ('subq', 'sub_imm'), ('cmpq', 'cmp_imm')]:
        for r in range(16):
            for i in IMMS: A(f'{op} ${i}, %{R64[r]}', f'{form} {r} {i}')
    for r in range(16):
        for i in [-0x80000000, -1, 0, 60, 0x7fffffff]: A(f'movq ${i}, %{R64[r]}', f'move_imm {r} {i}')
        for i in [0x80000000, 0x123456789a, -0x80000001]: A(f'movabsq ${i}, %{R64[r]}', f'move_imm {r} {i}')
        for n in [1, 2, 8, 31, 63]: A(f'shrq ${n}, %{R64[r]}', f'shift_right {r} {n}')
        A(f'bswapq %{R64[r]}', f'byte_swap {r}')
        for c, cc in CONDS.items(): A(f'set{c} %{R8[r]}', f'set_cond {cc} {r}')
        for d in [0, 8, -8, 4096, 0x7fffffff, -0x80000000]: A(f'leaq {d}(%rip), %{R64[r]}', f'lea_rip {r} {d}')
    for b in range(16):
        for d in DISPS:
            for r in range(16):
                A(f'movq {mem(b, d)}, %{R64[r]}', f'load_u64 {r} {b} {d}')
                A(f'movzwl {mem(b, d)}, %{R32[r]}', f'load_u16 {r} {b} {d}')
                A(f'movzbl {mem(b, d)}, %{R32[r]}', f'load_u8 {r} {b} {d}')
                A(f'movq %{R64[r]}, {mem(b, d)}', f'store_u64 {r} {b} {d}')
                A(f'movw %{R16[r]}, {mem(b, d)}', f'store_u16 {r} {b} {d}')
                A(f'movb %{R8[r]}, {mem(b, d)}', f'store_u8 {r} {b} {d}')
    for c, cc in CONDS.items():
        for rel in [-128, -1, 0, 5, 127]: A(f'j{c} .+({2 + rel})', f'jcc_short {cc} {rel}')
        for rel in [128, 300, -140, -300, 100000]: A(f'j{c} .+({6 + rel})', f'jcc_near {cc} {rel}')
    for rel in [-128, 0, 127]: A(f'jmp .+({2 + rel})', f'jmp_short {rel}')
    for rel in [128, -140, 100000]: A(f'jmp .+({5 + rel})', f'jmp_near {rel}')
    for d in [0, 8, -8, 4096, 0x7fffffff, -0x80000000]: A(f'callq *{d}(%rip)', f'call_rip {d}')
    A('ud2', 'ud2'); A('retq', 'ret')
    return out

def assemble(texts):
    with tempfile.TemporaryDirectory() as t:
        open(f'{t}/a.s', 'w').write('.text\n' + '\n'.join(texts) + '\n')
        r = subprocess.run(['clang', '-target', 'x86_64-unknown-linux-gnu', '-c', f'{t}/a.s', '-o', f'{t}/a.o'], capture_output=True, text=True)
        assert r.returncode == 0, r.stderr[:300]
        dis = subprocess.run(['objdump', '-d', f'{t}/a.o'], capture_output=True, text=True).stdout
    rows = []
    for line in dis.splitlines():
        m = re.match(r'\s+[0-9a-f]+:\s+([0-9a-f]{2}(?: [0-9a-f]{2})*)\s*(\t|$)', line)
        if m: rows.append(m.group(1).replace(' ', ''))
    return rows

def run(vectors):
    cs = cases()
    want = assemble([a for a, _ in cs])
    assert len(want) == len(cs), f'assembler produced {len(want)} instructions for {len(cs)} cases'
    got = subprocess.run([vectors], input='\n'.join(v for _, v in cs) + '\n', capture_output=True, text=True)
    assert got.returncode == 0, got.stderr[:200]
    got = got.stdout.split('\n')[:-1]
    assert len(got) == len(cs), f'encoder produced {len(got)} lines for {len(cs)} cases'
    for (asm, vec), g, w in zip(cs, got, want):
        if g != w: raise SystemExit(f'DIFF {vec!r}: encoder {g} assembler {w} ({asm})')
    return len(cs)

if __name__ == '__main__':
    print(run(sys.argv[1]))
