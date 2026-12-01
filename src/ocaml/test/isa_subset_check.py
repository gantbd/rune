"""Independent checker of fsm/rune-isa-subset-v1.config.rune: coverage, a64 names against the real
aarch64.ml, and x86-64 samples against the system assembler and disassembler."""
import re, subprocess, sys, tempfile, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from target_table_check import parse

def load(text):
    tree = parse(text)
    ops = [x[1] for x in [y for y in tree[2:] if y[0] == 'operations'][0][1:]]
    isas = {y[1]: y[2:] for y in tree[2:] if y[0] == 'isa'}
    return ops, isas

def kv(form):
    return {x[0]: x[1].strip('"') for x in form[2:] if isinstance(x, list) and len(x) == 2}

def check(text, aarch64_src, assemble=True):
    ops, isas = load(text)
    assert ops == sorted(ops) and len(set(ops)) == len(ops), 'operations must ascend strictly'
    assert set(isas) == {'a64', 'x86-64'}, 'isa rows'
    for name, forms in isas.items():
        names = [f[1] for f in forms]
        assert names == sorted(names) and len(set(names)) == len(names), f'{name}: forms must ascend strictly and be unique'
        missing = set(ops) - set(names); extra = set(names) - set(ops)
        assert not missing, f'{name}: operations without a form (MissingLoweringImplementation): {sorted(missing)}'
        assert not extra, f'{name}: forms for unknown operations: {sorted(extra)}'
    defs = set(re.findall(r'^let (?:rec )?([a-z_0-9]+)', aarch64_src, re.M))
    items = set(re.findall(r'\|\s*([A-Z][A-Za-z_]*)\b', aarch64_src.split('type item')[1].split('\n\n')[0]))
    for f in isas['a64']:
        d = kv(f)
        assert ('function' in d) != ('constructor' in d), f'{f[1]}: exactly one of function or constructor'
        if 'function' in d: assert d['function'] in defs, f'{f[1]}: aarch64.ml has no function {d["function"]}'
        else: assert d['constructor'] in items, f'{f[1]}: aarch64.ml has no item constructor {d["constructor"]}'
    for f in isas['x86-64']:
        d = kv(f)
        assert set(d) == {'sample', 'mnemonic'}, f'{f[1]}: needs exactly sample and mnemonic'
        if assemble:
            with tempfile.TemporaryDirectory() as t:
                open(f'{t}/s.s', 'w').write('.text\n' + d['sample'].replace(';', '\n') + '\n')
                a = subprocess.run(['clang', '-target', 'x86_64-unknown-linux-gnu', '-c', f'{t}/s.s', '-o', f'{t}/s.o'], capture_output=True, text=True)
                assert a.returncode == 0, f'{f[1]}: sample does not assemble: {a.stderr[:120]}'
                dis = subprocess.run(['objdump', '-d', f'{t}/s.o'], capture_output=True, text=True).stdout
                first = [l for l in dis.splitlines() if re.match(r'\s+[0-9a-f]+:', l)]
                assert first and d['mnemonic'] == first[0].split('\t')[1].split()[0], f'{f[1]}: first instruction is not {d["mnemonic"]}: {first[:1]}'
    return ops

if __name__ == '__main__':
    print(len(check(open(sys.argv[1]).read(), open(sys.argv[2]).read())), 'operations covered')
