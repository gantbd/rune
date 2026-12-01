#!/bin/sh
# Execution differential for the ELF container: the images built by the reference builder AND by the
# OCaml module run in real Linux containers (linux/amd64 and linux/arm64) and must (a) exit with the
# program's status and (b) echo stdin to stdout byte for byte. A host that cannot reach a docker daemon
# reports SKIP with its reason; the Linux target rows stay `designed` until this passes.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
cfg="$root/fsm/rune-container-elf-v1.config.rune"
vec="$root/src/ocaml/_build/default/frontdoor/elf_container_vectors.exe"
if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then echo "SKIP elf execution: no reachable docker daemon (Linux images not executed; Linux target rows stay designed)"; exit 0; fi
command -v clang >/dev/null || { echo 'SKIP elf execution: needs clang to assemble the test programs'; exit 0; }
(cd "$root/src/ocaml" && opam exec -- dune build ./frontdoor/elf_container_vectors.exe)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM
PYTHONPATH="$here" python3 - "$cfg" "$vec" "$tmp" <<'PY'
import sys, subprocess, tempfile, re, os, elf_reference as e
cfg = e.table(sys.argv[1]); vec = sys.argv[2]; out = sys.argv[3]
def asm(target, text):
    with tempfile.TemporaryDirectory() as t:
        open(f'{t}/a.s', 'w').write('.text\n' + text + '\n')
        r = subprocess.run(['clang', '-target', target, '-c', f'{t}/a.s', '-o', f'{t}/a.o'], capture_output=True, text=True)
        assert r.returncode == 0, r.stderr[:200]
        d = subprocess.run(['objdump', '-d', f'{t}/a.o'], capture_output=True, text=True).stdout
    out_ = b''
    for l in d.splitlines():
        m = re.match(r'\s+[0-9a-f]+:\s+([0-9a-f]{2}(?: [0-9a-f]{2})*|[0-9a-f]{8})\s*(\t|$)', l)
        if not m: continue
        raw = bytes.fromhex(m.group(1).replace(' ', ''))
        out_ += raw[::-1] if 'aarch64' in target else raw   # aarch64 objdump prints each word big endian
    return out_
progs = {
 ('x86-64', 'exit7'): asm('x86_64-unknown-linux-gnu', 'movl $7, %edi\nmovl $60, %eax\nsyscall'),
 ('x86-64', 'echo'):  asm('x86_64-unknown-linux-gnu', 'subq $64, %rsp\nmovq %rsp, %rsi\nxorl %edi, %edi\nmovl $64, %edx\nxorl %eax, %eax\nsyscall\nmovq %rax, %rdx\nmovl $1, %edi\nmovl $1, %eax\nsyscall\nxorl %edi, %edi\nmovl $60, %eax\nsyscall'),
 ('a64', 'exit7'):    asm('aarch64-unknown-linux-gnu', 'mov x0, #7\nmov x8, #93\nsvc #0'),
 ('a64', 'echo'):     asm('aarch64-unknown-linux-gnu', 'sub sp, sp, #64\nmov x1, sp\nmov x0, #0\nmov x2, #64\nmov x8, #63\nsvc #0\nmov x2, x0\nmov x0, #1\nmov x8, #64\nsvc #0\nmov x0, #0\nmov x8, #93\nsvc #0'),
}
const = bytes(range(37))
plat = {'x86-64': 'linux/amd64', 'a64': 'linux/arm64'}
payload = b'rune engraved request \x00\x01\xff\xfe'
for (m, name), prog in progs.items():
    for who in ('reference', 'ocaml'):
        img = e.build(cfg, m, prog, const) if who == 'reference' else bytes.fromhex(subprocess.run([vec, m, prog.hex(), const.hex()], capture_output=True, text=True).stdout)
        path = f'{out}/{m}-{name}-{who}'
        open(path, 'wb').write(img); os.chmod(path, 0o755)
        r = subprocess.run(['docker', 'run', '--rm', '-i', '--platform', plat[m], '-v', f'{out}:/t:ro', 'alpine', f'/t/{m}-{name}-{who}'],
                           input=payload, capture_output=True)
        if name == 'exit7': ok = r.returncode == 7 and r.stdout == b''
        else: ok = r.returncode == 0 and r.stdout == payload
        assert ok, f'{m} {name} {who}: exit {r.returncode} stdout {r.stdout!r} stderr {r.stderr[:120]!r}'
        print(f'  ran {m} {name} ({who}): exit {r.returncode}, {len(r.stdout)} bytes out')
for m in ('x86-64', 'a64'):
    # a corrupted image must NOT behave like the real one: the entry point is the ELF header itself
    bad = bytearray(e.build(cfg, m, progs[(m, 'echo')], const)); bad[24:32] = (cfg['machines'][m]['base']).to_bytes(8, 'little')
    path = f'{out}/{m}-bad'; open(path, 'wb').write(bytes(bad)); os.chmod(path, 0o755)
    r = subprocess.run(['docker', 'run', '--rm', '-i', '--platform', plat[m], '-v', f'{out}:/t:ro', 'alpine', f'/t/{m}-bad'], input=payload, capture_output=True)
    assert r.returncode != 0 and r.stdout != payload, f'{m}: a corrupted entry still ran cleanly'
    print(f'  ran {m} with its entry on the ELF header: exit {r.returncode}, no echo')
print('PASS elf execution v1: reference and OCaml images run in Linux containers for x86-64 and aarch64, exit codes and stdin to stdout echo are exact, a corrupted entry fails')
PY
