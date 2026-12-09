#!/bin/sh
# machine-data fixed-shape target, slice 1 (req/machine-compose-v1.md 8.1 and 8.2, fsm/rune-engrave-machine-data-fixed-v1): `rune engrave --target aarch64-apple-darwin-machine-data-fixed-v1 OBJ`
# writes the same engine as the machine-data-v1 image, whose frame geometry is a record of twelve u64 that heads the constant and is read where it is used, so that no size of the frame is an immediate
# of the code. The oracle is the shipped target: for every stream machine of the container cascade and the SHA-256 stream, the same stream of requests, cut at several sizes, gets the same replies
# byte for byte from both images (every class, state, count, instance and emitted byte), and every request cut wrongly gets the same refusal. The shipped images are held by test-native-golden.
# Each mutant of the generator (a field read from the wrong place, a frame never taken, a table that is not where the code looks) is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || [ "${1:-}" = "--suite" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET: 1 is the fail-fast run of the mutants (fewer machines and trials)
  python3 - "$rune" "$root" "$tmp/w" "$1" <<'PY'
import sys, os, re, random, subprocess
rune, root, work, quiet = sys.argv[1:5]; os.makedirs(work, exist_ok=True)
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
def log(m):
    if quiet != '1': print(m)
def sh(*a, inp=None):
    # a mutant of the engine may loop for ever: an image that does not answer in thirty seconds has answered wrongly
    try: return subprocess.run(list(a), input=inp, capture_output=True, timeout=30)
    except subprocess.TimeoutExpired: return subprocess.CompletedProcess(list(a), -9, b'timeout', b'')
CAT, REC = os.path.join(work, 'cat.rune.ir'), os.path.join(work, 'rec.rune.ir')
assert sh(rune, 'scry', os.path.join(root, 'fsm', 'rune-lowering-catalogue-v1.config.rune'), '-o', CAT).returncode == 0
assert sh(rune, 'scry', os.path.join(root, 'fsm', 'rune-atom-receipts-v1.config.rune'), '-o', REC).returncode == 0
FIXED = 'aarch64-apple-darwin-machine-data-fixed-v1'
machines = [('rune-sha256-stream-v1', 'sha256-stream-v1'), ('rune-flat-v1', 'flat-v1'), ('rune-container-body-v1', 'container-body-v1'), ('rune-container-frame-v1', 'container-frame-v1'),
            ('rune-container-tag-v1', 'container-tag-v1'), ('rune-container-sig-v1', 'container-sig-v1')]
def ros(t): return f'(rosetta (intent "{t}") (values exact-input) (outcomes "{t}") (who "the fixed-shape test") (what "{t}") (when "on the path") (where "boundary") (why "width") (how "generated") (extent "one") (examples "{t}"))'
def wide(width, emit=True):
    # a stream machine over symbols of WIDTH bytes that emits one byte for each symbol: the width is the only thing that differs between the cases
    e = [f'(machine wide-{width}', '  ' + ros('wide'), '  (initial rd)', f'  (input-symbol word (bytes {width}))', '  (input-stream (vector 4096 word))',
         f'  (input-cost (on-symbol {width + 1}) (on-end 1) (transition 1) (emit 1))', '  (component c (u 8))']
    for n in ('rd', 'done'): e.append(f'  (state {n} {ros(n)})')
    e.append(f'  (edge (from rd) (to rd) {ros("rr")} (on-symbol word any)' + (' (output 7))' if emit else ')'))
    e.append(f'  (edge (from rd) (to done) {ros("rd")} (on-end))')
    return '\n'.join(e) + ')\n'
if quiet == '1': machines = machines[:2] + machines[3:4]
machines += [(f'wide-{w}', f'wide-{w}') for w in ((2, 3) if quiet == '1' else (2, 3, 5, 8))]
# a stream machine that emits nothing, a walk that emits (the layout machine) and a walk that neither streams nor emits: the flags of the record select what each image does
machines += [(f'quiet-{w}', f'wide-{w}') for w in ((2,) if quiet == '1' else (1, 3))] + [('rune-container-layout-v1', 'container-layout-v1'), ('plain-1', 'plain-1')]
def plain():
    e = ['(machine plain-1', '  ' + ros('p'), '  (initial a)', '  (component c (u 8))']
    for n in ('a', 'b', 'done'): e.append(f'  (state {n} {ros(n)})')
    e.append(f'  (edge (from a) (to b) {ros("ab")})'); e.append(f'  (edge (from b) (to done) {ros("bd")})')
    return '\n'.join(e) + ')\n'
rng = random.Random(5)
fixed_imgs = []
for base, entry in machines:
    d = os.path.join(work, base); os.makedirs(d, exist_ok=True)
    src = wide(int(base[5:])) if base.startswith('wide-') else wide(int(base[6:]), False).replace('wide-', 'wide-', 1) if base.startswith('quiet-') else plain() if base == 'plain-1' else open(os.path.join(root, 'fsm', base + '.machine.rune')).read(); s = os.path.join(d, base.replace('rune-', '', 1) + '.machine.rune'); open(s, 'w').write(src)
    ir, obj, a, f = [os.path.join(d, x) for x in ('m.rune.ir', 'm.rune.obj', 'm.exe', 'fixed.exe')]
    if sh(rune, 'scry', s, '-o', ir).returncode != 0 or sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', entry, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', obj).returncode != 0:
        note(f'{base}: refused before Engrave'); continue
    ra = sh(rune, 'engrave', '--catalogue', CAT, '--receipts', REC, obj, '-o', a); rf = sh(rune, 'engrave', '--target', FIXED, '--catalogue', CAT, '--receipts', REC, obj, '-o', f)
    if ra.returncode != 0 or rf.returncode != 0: note(f'{base}: Engrave refused: ' + (ra.stderr + rf.stderr).decode()[:200]); continue
    if sh('codesign', '--verify', '--strict', f).returncode != 0: note(f'{base}: codesign does not verify the fixed-shape image')
    fixed_imgs.append((base, f))
    text = open(ir, 'rb').read().decode('latin1'); states = text[text.index('(states') + 8:].split(')')[0].split(); init = states.index(re.search(r'\(initial (\S+?)\)', src).group(1))
    plan = sh(rune, 'invoke', obj, '--plan').stdout.decode(); wb = (int(plan.split('width_bits=')[1].split()[0]) + 7) // 8
    sm = re.search(r'stream_max=(\d+)', plan); smax = int(sm.group(1)) if sm else 0
    symm = re.search(r'\(input-symbol \S+ \(bytes (\d+)\)', src); sym = int(symm.group(1)) if symm else 1
    if not smax:
        # a walk: single attempts from the initial state, the same replies from both images at every step
        inst0 = (100).to_bytes(4, 'big') + (1000).to_bytes(4, 'big') + (20).to_bytes(4, 'big') if 'layout' in base else b''
        inst0 += bytes(wb - len(inst0)); st, inst, steps, halted = init, inst0, 0, False
        for _ in range(300):
            q = st.to_bytes(2, 'big') + b'\x00\x00' + inst
            x, y = sh(a, inp=q), sh(f, inp=q)
            if (x.returncode, x.stdout) != (y.returncode, y.stdout): note(f'{base}: step {steps}: the fixed-shape image answers {y.stdout[:9].hex()}, the shipped {x.stdout[:9].hex()}'); break
            o = x.stdout; steps += 1
            if len(o) < 5 + wb or o[0] != 0: halted = True; break
            st, inst = int.from_bytes(o[3:5], 'big'), o[5:5 + wb]
        else: pass
        refused = sh(f, inp=init.to_bytes(2, 'big') + b'\x03\x00\x00\x00\x01' + bytes(wb))
        if refused.stdout[:2] != b'\x02\x05' and refused.stdout[:1] != b'\x02': note(f'{base}: a table that does not stream must refuse the stream mode, it answered {refused.stdout[:4].hex()}')
        x = sh(a, inp=init.to_bytes(2, 'big') + b'\x03\x00\x00\x00\x01' + bytes(wb))
        if (x.returncode, x.stdout) != (refused.returncode, refused.stdout): note(f'{base}: the stream mode is refused differently')
        if not halted or steps < 2: note(f'{base}: the walk did not reach a halt ({steps} steps)')
        else: log(f'  PASS {base}: a walk of {steps} attempts gets the same replies from the fixed-shape image as from the shipped one, and the stream mode is refused alike')
        continue
    done = ended = 0; trials = 12 if quiet == '1' else 60
    for trial in range(trials):
        n = rng.choice([0, 1, 2, 7, 63, 64, 65, 200, 1000]); data = bytes(rng.randrange(256) for _ in range(n * sym)) if trial % 3 else bytes(n * sym)
        chunk = rng.choice([1, 7, 64, min(4096, smax)]); st, inst, pos = init, bytes(wb), 0; same = True
        for _ in range(2 * n + 8):
            part = data[pos:pos + chunk * sym]; end = 1 if pos + len(part) >= len(data) else 0
            q = st.to_bytes(2, 'big') + b'\x03\x00' + (len(part) // sym).to_bytes(2, 'big') + bytes([end]) + inst + part
            x, y = sh(a, inp=q), sh(f, inp=q)
            if (x.returncode, x.stdout) != (y.returncode, y.stdout): note(f'{base}: trial {trial}: the fixed-shape image answers {y.stdout[:9].hex()} (exit {y.returncode}), the shipped {x.stdout[:9].hex()} (exit {x.returncode})'); same = False; break
            o = x.stdout
            if len(o) < 9 + wb: break
            st, used, inst = int.from_bytes(o[1:3], 'big'), int.from_bytes(o[3:5], 'big'), o[5:5 + wb]; pos += used * sym
            if o[0] != 0: ended += 1; break
        if not same: break
        done += 1
    # requests cut wrongly: the same refusal from both
    for q in (b'', b'\x00', bytes(7), bytes([0, 0, 3, 0, 0, 1, 1]) + bytes(wb - 1), bytes([0, 0, 3, 0, 0xff, 0xff, 1]) + bytes(wb), bytes([0xff, 0xff, 3, 0, 0, 0, 1]) + bytes(wb), bytes([0, 0, 3, 0, 0, 0, 2]) + bytes(wb),
              init.to_bytes(2, 'big') + b'\x03\x00' + min(4096, smax).to_bytes(2, 'big') + b'\x01' + bytes(wb) + bytes(min(4096, smax) * sym + 1)):   # the last is one byte past the capacity of the request
        x, y = sh(a, inp=q), sh(f, inp=q)
        if (x.returncode, x.stdout) != (y.returncode, y.stdout): note(f'{base}: a request cut wrongly ({q[:8].hex()}) is answered differently'); break
    else: log(f'  PASS {base}: {done} streams in cuts of 1 to {min(4096, smax)} get the same replies from the fixed-shape image ({os.path.getsize(f)} bytes) as from the shipped one ({os.path.getsize(a)} bytes), {ended} to the end; wrong cuts are refused alike')
    if done == 0 or ended == 0: note(f'{base}: no stream reached its end, so the check holds nothing')
# the program is a constant (req/machine-compose-v1.md 8.1): the code section of every fixed-shape image is the same bytes, whatever the table, except the page of the
# four loads of the GOT that the container patches (adrp x16) and whose distance is the size of the constant
def text_of(path):
    o = sh('otool', '-l', path).stdout.decode(); i = o.index('sectname __text'); seg = o[i:i + 400]
    size = int(re.search(r'size (0x[0-9a-f]+)', seg).group(1), 16); off = int(re.search(r'offset (\d+)', seg).group(1)); raw = open(path, 'rb').read()[off:off + size]
    words = [int.from_bytes(raw[k:k + 4], 'little') for k in range(0, len(raw), 4)]
    return [0x90000010 if (w & 0x9F00001F) == 0x90000010 else w for w in words], sum(1 for w in words if (w & 0x9F00001F) == 0x90000010)
if fixed_imgs:
    ref, nref = text_of(fixed_imgs[0][1])
    for base, path in fixed_imgs[1:]:
        t, n = text_of(path)
        if t != ref or n != nref: note(f'{base}: the code section of the fixed-shape image differs from that of {fixed_imgs[0][0]} in {sum(1 for x, y in zip(t, ref) if x != y)} words')
    else: log(f'  PASS the program is a constant: the code section ({len(ref) * 4} bytes) of the {len(fixed_imgs)} fixed-shape images, from tables of widths, components, atoms and flags that differ, is the same bytes but for the {nref} loads of the GOT')
# the entry lattice: a record of geometry or a table header above the compiled maxima is refused before anything is read, with class 3 (the exit code) and no reply
import struct, shutil, stat
if fixed_imgs:
    src = fixed_imgs[0][1]; raw = open(src, 'rb').read()
    o = sh('otool', '-l', src).stdout.decode(); i = o.index('sectname __const'); coff = int(re.search(r'offset (\d+)', o[i:i + 400]).group(1))
    frame = struct.unpack('<Q', raw[coff:coff + 8])[0]; probe = os.path.join(work, 'probe.exe')
    def tampered(at, v):
        d = bytearray(raw); d[at:at + 8] = struct.pack('<Q', v); open(probe, 'wb').write(d); sh('codesign', '-f', '-s', '-', probe); os.chmod(probe, 0o755)
        r = sh(probe, inp=bytes(4)); return r.returncode, r.stdout
    ok = tampered(coff + 8 * 10, struct.unpack('<Q', raw[coff + 80:coff + 88])[0])   # the same record, re-signed: not refused at entry
    if ok[0] == 3: note('a record that is within the maxima is refused at entry')
    cases = [('frame above the compiled maximum', 0, 2097153), ('request capacity at the frame', 1, frame), ('values offset at the frame', 2, frame), ('next offset at the frame', 3, frame),
             ('reply offset at the frame', 4, frame), ('output offset at the frame', 5, frame), ('slots offset at the frame', 6, frame), ('chunk above the compiled maximum', 8, 4097), ('symbol width above eight', 9, 9),
             ('instance width above the compiled maximum', 10, 4097), ('streams flag not a flag', 12, 2), ('emits flag not a flag', 13, 2)]
    refused = 0
    for name, k, v in cases:
        got = tampered(coff + 8 * k, v)
        if got != (3, b''): note(f'entry: {name}: the image answered exit {got[0]}, {got[1][:4].hex()} and not class 3 with no reply')
        else: refused += 1
    for name, at, v in [('components above the compiled maximum', coff + 112, 1025), ('instance bits above the compiled maximum', coff + 112 + 32, 32769)]:
        got = tampered(at, v)
        if got != (3, b''): note(f'entry: {name}: the image answered exit {got[0]}, {got[1][:4].hex()} and not class 3 with no reply')
        else: refused += 1
    log(f'  PASS entry lattice: {refused} of {len(cases) + 2} records and headers above the compiled maxima are refused at entry with class 3 and no reply, and the same record within them is not')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/native_data_image.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS fixed-shape target: the engine whose geometry is a record answers what the shipped engine answers"; else fail "the fixed-shape suite"; fi; fi

mutant "the values buffer is read from the next-values field" '"values" -> 2' '"values" -> 3'
mutant "the output buffer is read from the wrong field" '"out" -> 5' '"out" -> 4'
mutant "the slots are read from the wrong field" '"slots" -> 6' '"slots" -> 5'
mutant "the instance width is read from the wrong field" '"inst" -> 10' '"inst" -> 9'
mutant "the fuel and the chunk of the record are swapped" 'g.fuel0; g.chunk;' 'g.chunk; g.fuel0;'
mutant "the frame is never taken from the stack" 'w (Int32.of_int 0xCB2063FF);' 'w (Int32.of_int 0xD503201F);'
mutant "the table is taken at the head of the record" 'w (A.add_imm ~rd:7 ~rn:7 ~imm:geom_size); w (A.mov ~rd:24 ~rm:7);' 'w (A.mov ~rd:24 ~rm:7);'
mutant "the count of symbols is multiplied by one width too many" 'gld ~rt:16 "sw" sw; w (A.sub_imm ~rd:16 ~rn:16 ~imm:1);' 'gld ~rt:16 "sw" sw;'
mutant "the symbol is read from the second byte" 'w (A.ldurb ~rt:5 ~rn:17 ~imm:0); w (A.orr_lsl ~rd:22' 'w (A.ldurb ~rt:5 ~rn:17 ~imm:1); w (A.orr_lsl ~rd:22'
mutant "the symbol is read one byte short" 'w (A.mov ~rd:17 ~rm:4); gld ~rt:16 "sw" sw;' 'w (A.mov ~rd:17 ~rm:4); gld ~rt:16 "sw" sw; w (A.sub_imm ~rd:16 ~rn:16 ~imm:1);'
mutant "a table that does not stream accepts the stream mode" 'if fixed then (gld ~rt:16 "streams" 0; emit (A.Cbz (16, "malformed")));' '();'
mutant "a table that emits never gathers its output" 'if fixed then (gld ~rt:16 "emits" 0; emit (A.Cbz (16, "emit_skip_a")));' 'if fixed then (emit (A.B "emit_skip_a"));'
mutant "a table that does not emit gathers output" 'if fixed then (gld ~rt:16 "emits" 0; emit (A.Cbz (16, "emit_skip_a")));' '();'
mutant "a stream that emits never appends its bytes to the reply" 'if fixed then (gld ~rt:16 "emits" 0; emit (A.Cbz (16, "emit_skip_b")));' 'if fixed then (emit (A.B "emit_skip_b"));'
mutant "a stream that emits never copies the bytes of an attempt" 'if fixed then (gld ~rt:16 "emits" 0; emit (A.Cbz (16, "emit_skip_c")));' 'if fixed then (emit (A.B "emit_skip_c"));'
mutant "a table stores the index into its own atoms, not the catalogue position" 'let ai = if fixed then (match fixed_position t.M.atoms.(ai).Atom_catalogue.atom with Some p -> p | None -> invalid_arg "atom outside the fixed catalogue") else ai in' 'let ai = ai in'
mutant "a table stores the position after the one of its atom" 'with Some p -> p | None -> invalid_arg "atom outside' 'with Some p -> p + 1 | None -> invalid_arg "atom outside'
mutant "the program dispatches on the atoms of the table, not the catalogue" 'let names = if fixed then Array.of_list fixed_atoms else' 'let names = if false then Array.of_list fixed_atoms else'
mutant "a geometry field is a constant of the table again, so the program depends on it" 'let gld ~rt name v = if fixed then' 'let gld ~rt name v = if false then'
mutant "the frame is not bounded at entry" 'le_const ~off:(goff "frame") ~bound:max_frame;' '();'
mutant "an offset of the record may equal the frame" 'emit (A.Bcond (A.hs, "entry_refused")))' 'emit (A.Bcond (A.hi, "entry_refused")))'
mutant "the symbol width is not bounded at entry" 'le_const ~off:(goff "sw") ~bound:M.max_symbol_bytes;' '();'
mutant "the components of the header are not bounded at entry" 'le_const ~off:0 ~bound:max_components;' '();'
mutant "the bits of an instance are not bounded at entry" 'le_const ~off:32 ~bound:max_width_bits;' '();'
mutant "the flags are not bounded at entry" 'le_const ~off:(goff "emits") ~bound:1;' '();'
mutant "an entry refusal answers class 2" 'lbl "entry_refused"; imm ~rd:0 3;' 'lbl "entry_refused"; imm ~rd:0 2;'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS engrave-fixed-v1"
