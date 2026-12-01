#!/bin/sh
# The ELF container layer (fsm/rune-container-elf-v1.config.rune) is DATA read by a reference
# builder (elf_reference.py). Scry confirms the config; the reference image for x86-64 and aarch64
# is accepted by an independent validator AND by the system's ELF reader (file, objdump), the entry
# disassembles to the expected exit program, and every injected corruption of the image is caught.
# Execution on Linux is not possible on this host: that is reported, never silently skipped.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
scry="$root/src/ocaml/_build/default/scry.exe"
cfg="$root/fsm/rune-container-elf-v1.config.rune"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$root/src/ocaml" && opam exec -- dune build ./scry.exe)
cp "$cfg" "$tmp/c.config.rune"
"$scry" "$tmp/c.config.rune" >"$tmp/c.ir" 2>"$tmp/c.err" || { echo "FAIL Scry refused the ELF container config: $(head -c 200 "$tmp/c.err")" >&2; exit 1; }
PYTHONPATH="$here" python3 - "$cfg" "$tmp" <<'PY'
import sys, subprocess, elf_reference as e
cfg = e.table(sys.argv[1]); tmp = sys.argv[2]
const = bytes(range(37))
progs = {'x86-64': bytes.fromhex('b83c000000' '31ff' '0f05'),                       # mov $60,%eax; xor %edi,%edi; syscall
         'a64':    bytes.fromhex('a80b80d2' '000080d2' '010000d4')}                  # mov x8,#93; mov x0,#0; svc #0
want = {'x86-64': ['movl\t$0x3c, %eax', 'xorl\t%edi, %edi', 'syscall'], 'a64': ['mov\tx8, #0x5d', 'mov\tx0, #0x0', 'svc\t#0']}
for mach, prog in progs.items():
    img = e.build(cfg, mach, prog, const)
    assert img == e.build(cfg, mach, prog, const), 'builder not deterministic'
    e.validate(cfg, img, mach, prog, const)
    path = f'{tmp}/{mach}.elf'; open(path, 'wb').write(img)
    f = subprocess.run(['file', path], capture_output=True, text=True).stdout
    assert 'ELF 64-bit LSB executable' in f and ('x86-64' in f if mach == 'x86-64' else 'ARM aarch64' in f), f
    import struct
    entry = struct.unpack('<Q', img[24:32])[0]
    d = subprocess.run(['objdump', '-d', f'--start-address={entry}', f'--stop-address={entry + len(prog)}', path], capture_output=True, text=True).stdout
    assert 'unknown' not in d and 'add' not in d.split('>:')[-1], d
    assert all(w.replace('\t', ' ').split()[0] in d for w in want[mach]), (mach, d)
    # mutants: every corruption must be rejected by the validator
    def corrupt(name, fn):
        b = bytearray(img); fn(b)
        try: e.validate(cfg, bytes(b), mach, prog, const)
        except AssertionError: print(f'  caught {mach}: {name}'); return
        raise SystemExit(f'FAIL survivor {mach}: {name}')
    corrupt('wrong machine', lambda b: b.__setitem__(18, b[18] ^ 1))
    corrupt('writable load', lambda b: b.__setitem__(68, 7))
    corrupt('executable stack', lambda b: b.__setitem__(124, 7))
    corrupt('entry off by 16', lambda b: b.__setitem__(24, b[24] + 16))
    corrupt('section headers present', lambda b: b.__setitem__(60, 1))
    corrupt('file size lies', lambda b: b.__setitem__(96, b[96] ^ 1))
    corrupt('program byte', lambda b: b.__setitem__(176, b[176] ^ 1))
    corrupt('dirty padding', lambda b: b.__setitem__(len(b) - len(const) - 1, 9))
    corrupt('class 32', lambda b: b.__setitem__(4, 1))
for bad, args, why in [('x86-64', (b'', const), 'ProgramEmpty'), ('riscv', (progs['a64'], const), 'UnknownMachine')]:
    try: e.build(cfg, bad, *args)
    except ValueError as x: assert str(x) == why
    else: raise SystemExit(f'FAIL {why} not refused')
print('PASS container elf v1: Scry confirms, reference image for x86-64 and aarch64 valid under the independent validator, file and objdump, 18 corruptions caught')
PY
echo "NOTE: execution of a Linux image needs a Linux host or container; none is reachable here (docker daemon not running), so the executable differential stays a recorded gap and the targets stay designed"
