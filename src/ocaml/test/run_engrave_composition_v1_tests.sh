#!/bin/sh
# machine-compose-v1, slice 5 (req/machine-compose-v1.md, fsm/rune-engrave-machine-compose-v1): `rune engrave COMP --stage L=OBJ... -o IMG` writes one signed native executable that runs the composition: a
# scheduler that interprets the statements as a table, and one routine of the engine of the machine-data image for each stage (the same generator). It reads one request on standard input (for each input in order a
# u32be length and the bytes) and writes one reply (a class byte, a u32be length, the output); the exit status is the class. The oracles are independent of it: the digests that hashlib computes, the Invoke of the same
# composition (the denotation), the numbers the reference walks for the layout machine, and for the container cascade the file the OCaml builder wrote. Every request the image must refuse is refused with its class and
# no output; Engrave refuses what it cannot hold; each mutant of the image is caught. The mutants run the small compositions only (the cascade is run once, in the full suite).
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

suite() { # QUIET: 1 is the fail-fast run of the mutants, which leaves out the cascade
  python3 - "$rune" "$root" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, subprocess, shutil, hashlib, re
rune, root, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import compose_ref as cr
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
log = (lambda m: None) if quiet == '1' else print
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
def sh(*a, **k): return subprocess.run(list(a), capture_output=True, **k)
def config(name):
    out = os.path.join(work, name + '.rune.ir')
    assert sh(rune, 'scry', os.path.join(root, 'fsm', name), '-o', out).returncode == 0, name
    return out
CAT, REC = config('rune-lowering-catalogue-v1.config.rune'), config('rune-atom-receipts-v1.config.rune')
def stage_obj(base, entry):
    d = os.path.join(work, 'st-' + entry); os.makedirs(d)
    s = os.path.join(d, base.replace('rune-', '') + '.machine.rune'); open(s, 'w').write(open(os.path.join(root, 'fsm', base + '.machine.rune')).read())
    ir, obj = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj')
    assert sh(rune, 'scry', s, '-o', ir).returncode == 0 and sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', entry, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', obj).returncode == 0, base
    return obj
cnt = [0]
def weave(text, objs):
    cnt[0] += 1; d = os.path.join(work, f'c{cnt[0]}'); os.makedirs(d)
    s = os.path.join(d, 'c.composition.rune'); open(s, 'w').write(text); ir, obj = os.path.join(d, 'c.rune.ir'), os.path.join(d, 'c.rune.obj')
    assert sh(rune, 'scry', s, '-o', ir).returncode == 0, 'scry'
    args = [rune, 'weave', '--profile', 'machine-compose-v1', '--entry', re.search(r'\(composition (\S+)', text).group(1)]
    for l, p in objs.items(): args += ['--stage', f'{l}={p}']
    r = sh(*args, ir, '-o', obj); assert r.returncode == 0, r.stderr
    return obj
def engrave(comp, objs, out=None):
    cnt[0] += 1; out = out or os.path.join(work, f'img{cnt[0]}.exe')
    args = [rune, 'engrave', '--catalogue', CAT, '--receipts', REC]
    for l, p in objs.items(): args += ['--stage', f'{l}={p}']
    r = sh(*args, comp, '-o', out)
    return r, out
def invoke(comp, objs, ins, out):
    args = [rune, 'invoke', comp]
    for l, p in objs.items(): args += ['--stage', f'{l}={p}']
    for n, p in ins.items(): args += ['--input', f'{n}={p}']
    return sh(*args, '-o', out)
def put(name, data):
    p = os.path.join(work, name); open(p, 'wb').write(data); return p
def request(*inputs): return b''.join(len(x).to_bytes(4, 'big') + x for x in inputs)
def reply(p): return p.stdout[0], p.stdout[1:5], p.stdout[5:]
hash_obj, sig_obj = stage_obj('rune-sha256-stream-v1', 'sha256-stream-v1'), stage_obj('rune-container-sig-v1', 'container-sig-v1')
small = '''(composition small-v1
  (rosetta
    (intent "run the SHA-256 stage over small inputs, whole, in pages and in two chunks")
    (values exact-input)
    (outcomes "the bytes equal the digests that hashlib computes")
    (who "the invoke of a composition")
    (what "a run, a product, a slice, a declared bound")
    (when "after the weave of the composition")
    (where "the machine-compose-v1 invoke test")
    (why "the run of a composition is checked against two oracles")
    (how "straight-line statements over one stage")
    (extent "one composition")
    (examples "the digest of 160 bytes, three pages of 64 bytes"))
  (stage hash sha256-stream-v1)
  (input a (bytes 100))
  (input b (bytes 60))
  (input big (bytes 5000))
  (let whole (run hash (stream (cat a b))))
  (let paged (product hash (cut 64) (max 3) (stream (cat a b))))
  (let head (slice whole 0 16))
  (let tail (slice b 30 20))
  (let capped (run hash (stream (cat (zeros 10) head)) (bound 32)))
  (let bigh (run hash (stream big)))
  (output (cat head paged tail capped bigh (bytes 1 2 3))))
'''
A, B, BIG = bytes(range(100)), bytes(range(200, 240)), bytes((i * 7 + 3) % 256 for i in range(4500))
H = lambda x: hashlib.sha256(x).digest()
want = H(A + B)[:16] + b''.join(H((A + B)[i:i + 64]) for i in range(0, 140, 64)) + B[30:50] + H(bytes(10) + H(A + B)[:16]) + H(BIG) + bytes([1, 2, 3])
objs = {'hash': hash_obj}
comp = weave(small, objs)
r, img = engrave(comp, objs)
if r.returncode != 0: note('Engrave refused the small composition: ' + r.stderr.decode()[:200]); sys.exit(1)
p = sh(img, input=request(A, B, BIG))
cls, n, body = reply(p)
if p.returncode != 0 or cls != 0 or int.from_bytes(n, 'big') != len(want) or body != want: note(f'the image yields class {cls}, {len(body)} bytes, exit {p.returncode}; hashlib computes {len(want)} bytes')
else: log(f'  PASS the image of the small composition yields the {len(body)} bytes that hashlib computes (a run, a product of 3 pages, a short slice, a bound, a stream of two chunks) from a {os.path.getsize(img)} byte executable')
ins = {'a': put('a', A), 'b': put('b', B), 'big': put('big', BIG)}
iv = invoke(comp, objs, ins, os.path.join(work, 'inv.bin'))
if iv.returncode != 0 or open(os.path.join(work, 'inv.bin'), 'rb').read() != body: note('the image and Invoke yield different bytes')
else: log('  PASS the image yields the bytes Invoke yields')
r2, img2 = engrave(comp, objs)
if open(img, 'rb').read() != open(img2, 'rb').read(): note('two engraves of one composition differ')
else: log('  PASS two engraves are the same bytes')
if quiet != '1' and sh('codesign', '--verify', '--strict', img).returncode != 0: note('codesign does not verify the image')
# ---- what the image refuses, with its class and no output
def refuses(label, data, cls_want, image=None):
    p = sh(image or img, input=data)
    if len(p.stdout) != 5 or p.stdout[0] != cls_want or p.stdout[1:] != bytes(4) or p.returncode != cls_want: note(f'the image answers {label} with {p.stdout[:8].hex()} and exit {p.returncode}, not class {cls_want}')
    else: log(f'  PASS the image refuses {label} with class {cls_want} and no output')
refuses('an empty request', b'', 3)
refuses('a request cut inside a length', request(A, B, BIG)[:2], 3)
refuses('a request cut inside the bytes of an input', request(A, B, BIG)[:-1], 3)
refuses('bytes after the last input', request(A, B, BIG) + b'x', 3)
refuses('an input longer than its declared bytes', request(bytes(101), B, BIG), 3)
refuses('a request with an input missing', request(A, B), 3)
tight = weave(small.replace('(let whole (run hash (stream (cat a b))))', '(let whole (run hash (stream (cat a b)) (bound 16)))'), objs)
rt, timg = engrave(tight, objs)
if rt.returncode != 0: note('Engrave refused the composition with a declared bound')
else: refuses('a stage that writes more than its declared bound', request(A, B, BIG), 4, timg)
# ---- Engrave refuses what it cannot hold, and writes nothing
def refused(label, comp_path, objs_, want=None):
    r, out = engrave(comp_path, objs_)
    if r.returncode == 0 or os.path.exists(out): note(f'Engrave accepts {label}')
    elif b'Fatal error' in r.stderr or b'exception' in r.stderr.lower(): note(f'Engrave stopped on an exception for {label}: ' + r.stderr.decode()[:120])
    elif want and want not in r.stderr.decode(): note(f'Engrave refuses {label} for another reason: {r.stderr.decode()[:160]}')
    else: log(f'  PASS Engrave refuses {label}, nothing written')
refused('a stage object that is not the sealed one', comp, {'hash': sig_obj}, 'sealed')
refused('a stage that was not supplied', comp, {})
refused('a stage that is not declared', comp, dict(objs, extra=sig_obj))
bad_comp = bytearray(open(comp, 'rb').read()); bad_comp[-40] ^= 1; bc = put('corrupt.obj', bytes(bad_comp))
refused('a corrupted composition object', bc, objs)
computed = small.replace('(let tail (slice b 30 20))', '(let tail (slice (cat a b) 30 20))')
refused('a slice of a computed value', weave(computed, objs), objs, 'computed')
huge = small.replace('(input big (bytes 5000))', '(input big (bytes 7000000))')
refused('a frame above the bound of the image', weave(huge, objs), objs, 'frame')
walk = '''(composition walk-v1
  (rosetta
    (intent "walk the layout machine on three lengths")
    (values exact-input)
    (outcomes "the ten numbers of the layout equal the numbers the reference walks")
    (who "the invoke of a composition")
    (what "a run of a stage that reads no symbols")
    (when "after the weave of the composition")
    (where "the machine-compose-v1 invoke test")
    (why "the layout of the container is a stage of the cascade")
    (how "one run with an instance and no stream")
    (extent "one composition")
    (examples "8192 words, 4096 const bytes, 80 bytes of identity"))
  (stage lay container-layout-v1)
  (input lens (bytes 12))
  (let nums (run lay (instance lens)))
  (let first (slice nums 0 4))
  (output (cat nums first)))
'''
lay_obj = stage_obj('rune-container-layout-v1', 'container-layout-v1')
wobjs = {'lay': lay_obj}
wcomp = weave(walk, wobjs)
lens = (8192).to_bytes(4, 'big') + (4096).to_bytes(4, 'big') + (80).to_bytes(4, 'big')
rw, wimg = engrave(wcomp, wobjs)
if rw.returncode != 0: note('Engrave refused the walk of the layout machine: ' + rw.stderr.decode()[:200])
else:
    p = sh(wimg, input=request(lens)); cls, n, body = reply(p)
    wc = cr.Composition(walk); wref, _, _ = wc.run({'lay': cr.Stage(rune, lay_obj)}, {'lens': lens})
    if cls != 0 or body != wref or len(body) != 44: note(f'the image of the walk yields {body.hex()}, the reference {wref.hex()}')
    else: log(f'  PASS the image walks the layout machine as a stage and yields the numbers the reference walks')
    tw = weave(walk.replace('(let nums (run lay (instance lens)))', '(let nums (run lay (instance lens) (bound 8)))'), wobjs)
    rt, twimg = engrave(tw, wobjs)
    if rt.returncode != 0: note('Engrave refused the walk with a declared bound')
    else: refuses('a walk that writes more than its declared bound', request(lens), 4, twimg)
    # the stream that is the walk's value is read by the next stage without a copy, so the bound of the walk is the only check of it
    both = walk.replace('(stage lay container-layout-v1)', '(stage lay container-layout-v1)\n  (stage hash sha256-stream-v1)').replace('(let nums (run lay (instance lens)))', '(let nums (run lay (instance lens) (bound 8)))\n  (let digest (run hash (stream nums)))').replace('(output (cat nums first))', '(output digest)').replace('(let first (slice nums 0 4))\n  ', '')
    bobjs = {'lay': lay_obj, 'hash': hash_obj}
    rb, bimg = engrave(weave(both, bobjs), bobjs)
    if rb.returncode != 0: note('Engrave refused the walk read by a stage: ' + rb.stderr.decode()[:200])
    else: refuses('a walk whose bytes are read by a stage beyond its declared bound', request(lens), 4, bimg)
# ---- the container cascade equals the file the OCaml builder wrote (the full suite only)
if quiet != '1':
    frame_obj, body_obj = stage_obj('rune-container-frame-v1', 'container-frame-v1'), stage_obj('rune-container-body-v1', 'container-body-v1')
    cobjs = {'frame': frame_obj, 'body': body_obj, 'hash': hash_obj, 'sig': sig_obj}
    csrc = open(os.path.join(here, 'fixtures', 'compose', 'container-cascade-v1.composition.rune')).read()
    ccomp = weave(csrc, cobjs)
    lay = cr.Stage(rune, lay_obj)
    def build_image(base, entry, tag):
        d = os.path.join(work, 'img-' + tag); os.makedirs(d)
        s = os.path.join(d, base.replace('rune-', '') + '.machine.rune'); open(s, 'w').write(open(os.path.join(root, 'fsm', base + '.machine.rune')).read())
        ir, obj, exe = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
        assert sh(rune, 'scry', s, '-o', ir).returncode == 0 and sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', entry, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', obj).returncode == 0
        assert sh(rune, 'engrave', '--catalogue', CAT, '--receipts', REC, obj, '-o', exe).returncode == 0
        return open(exe, 'rb').read()
    def layout(nw, cl, il):
        inst = nw.to_bytes(4, 'big') + cl.to_bytes(4, 'big') + il.to_bytes(4, 'big'); inst += bytes(lay.WB - len(inst)); state, o = lay.initial, b''
        for _ in range(200):
            p = sh(rune, 'invoke', lay_obj, '--state', str(state), '--instance', inst.hex())
            q = bytes.fromhex(p.stdout.decode().split('\n')[0])
            if q[0] != 0: break
            state = int.from_bytes(q[3:5], 'big'); inst = q[5:5 + lay.WB]; k = q[5 + lay.WB]; o += q[6 + lay.WB:6 + lay.WB + k]
        return [int.from_bytes(o[4 * i:4 * i + 4], 'big') for i in range(10)]
    def inputs_of(b):
        le = lambda o, n: int.from_bytes(b[o:o + n], 'little')
        pb, cl = le(216, 8), le(296, 8); cdo = le(776, 4) + 20; il = int.from_bytes(b[cdo + 16:cdo + 20], 'big') - 88 - 1
        L = layout(pb // 4, cl, il)
        pump = b[784:784 + pb] + b[le(304, 4):le(304, 4) + cl] + bytes(L[2] - L[0] - cl) + b[L[2]:L[2] + 30]
        n32 = lambda *v: b''.join(x.to_bytes(4, 'big') for x in v)
        return dict(fnum=n32(L[0], L[2], L[3], pb, cl), bnum=n32(L[0], L[1], L[2], L[3], L[6], L[7], L[8], cl), snum=n32(L[6], L[5], L[9], L[4], L[3], L[1]), pump=pump, identity=b[cdo + 88:cdo + 88 + il + 1])
    lcomp = weave(open(os.path.join(here, 'fixtures', 'compose', 'container-cascade-layout-v1.composition.rune')).read(), dict(cobjs, lay=lay_obj))
    def lensof(b):
        le = lambda o, n: int.from_bytes(b[o:o + n], 'little')
        pb, cl = le(216, 8), le(296, 8); cdo = le(776, 4) + 20; il = int.from_bytes(b[cdo + 16:cdo + 20], 'big') - 88 - 1
        return (pb // 4).to_bytes(4, 'big') + cl.to_bytes(4, 'big') + il.to_bytes(4, 'big')
    rc, cimg = engrave(ccomp, cobjs)
    rl, limg = engrave(lcomp, dict(cobjs, lay=lay_obj))
    if rc.returncode != 0 or rl.returncode != 0: note('Engrave refused the cascade: ' + (rc.stderr + rl.stderr).decode()[:300])
    else:
        log(f'  PASS Engrave writes the cascade as a {os.path.getsize(cimg)} byte executable, and with the layout machine as a stage {os.path.getsize(limg)} bytes')
        for label, base, entry in (('the flat printer', 'rune-flat-v1', 'flat-v1'), ('the layout machine', 'rune-container-layout-v1', 'container-layout-v1')):
            image = build_image(base, entry, base)
            ins5 = inputs_of(image)
            for what, exe, req in (('the cascade', cimg, request(*[ins5[k] for k in ('fnum', 'bnum', 'snum', 'pump', 'identity')])),
                                   ('the cascade with the layout machine as a stage', limg, request(lensof(image), ins5['pump'], ins5['identity']))):
                p = sh(exe, input=req); cls, n, body = reply(p)
                if cls != 0 or body != image: note(f'{label}: the image of {what} yields class {cls} and {len(body)} bytes, the OCaml builder wrote {len(image)}')
                else: log(f'  PASS {label}: the image of {what} yields the {len(body)} bytes the OCaml builder wrote')
                if base == 'rune-flat-v1' and what == 'the cascade':
                    o = put('native-cascade.out', body); os.chmod(o, 0o755)
                    if sh('codesign', '--verify', '--strict', o).returncode != 0: note('codesign does not verify the file the image wrote')
                    else: log('  PASS codesign verifies the file the image wrote')
    # the fixed point: the engraved cascade, given its own bytes, writes its own bytes
    for what, exe, mk in (('the cascade', cimg, lambda b: request(*[inputs_of(b)[k] for k in ('fnum', 'bnum', 'snum', 'pump', 'identity')])),
                          ('the cascade with the layout machine as a stage', limg, lambda b: request(lensof(b), inputs_of(b)['pump'], inputs_of(b)['identity']))):
        image = open(exe, 'rb').read()
        p = sh(exe, input=mk(image)); cls, n, body = reply(p)
        if cls != 0 or body != image: note(f'fixed point: {what} given its own {len(image)} bytes yields class {cls} and {len(body)} bytes, which are not its own')
        else: log(f'  PASS fixed point: {what} given its own {len(image)} bytes writes them back')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/native_compose_image.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS Engrave of a composition: the image equals hashlib, Invoke, the reference and the OCaml builder, and refuses what it must"; else fail "the Engrave composition suite"; fi; fi

core=src/ocaml/frontdoor/composition_core.ml
mutant "the digest of a stage object is not compared with the sealed one at Engrave" 'if not (String.equal (Machine_compose.digest b) s.Machine_compose.object_digest) then error "engrave"' 'if false && not (String.equal (Machine_compose.digest b) s.Machine_compose.object_digest) then error "engrave"' 1 "$core"
mutant "a stage supplied and not declared is accepted at Engrave" 'if List.length supplied <> Array.length t.Machine_compose.stages then error "engrave"' 'if false && List.length supplied <> Array.length t.Machine_compose.stages then error "engrave"' 1 "$core"
mutant "a slice of a computed value is flattened to nothing" '| C.Cat _ -> refuse "a slice of a computed value has no native schedule")' '| C.Cat _ -> [])'
mutant "a frame above the bound is accepted" 'if frame > max_frame then refuse' 'if false && frame > max_frame then refuse'
mutant "bytes after the last input are accepted" 'ld 3 s_remaining; emit (A.Cbnz (3, "malformed"));' 'ld 3 s_remaining;'
mutant "an input longer than its declared bytes is accepted" 'w (A.cmp_reg ~rn:5 ~rm:7); emit (A.Bcond (A.hi, "malformed"));' 'w (A.cmp_reg ~rn:5 ~rm:7);'
mutant "a statement may write beyond its bound in a run" 'ld 10 s_dlen; ld 11 s_dcap; add 13 10 9; w (A.cmp_reg ~rn:13 ~rm:11); emit (A.Bcond (A.hi, "refuse"));
  ld 14 s_dptr; add 14 14 10; w (A.add_imm' 'ld 10 s_dlen; ld 11 s_dcap; add 13 10 9;
  ld 14 s_dptr; add 14 14 10; w (A.add_imm'
mutant "a statement may write beyond its bound in a walk" 'ld 10 s_dlen; ld 11 s_dcap; add 13 10 9; w (A.cmp_reg ~rn:13 ~rm:11); emit (A.Bcond (A.hi, "refuse"));
  ld 14 s_dptr; add 14 14 10; imm ~rd:15 0;' 'ld 10 s_dlen; ld 11 s_dcap; add 13 10 9;
  ld 14 s_dptr; add 14 14 10; imm ~rd:15 0;'
mutant "the next request starts from the initial state" 'ld 1 s_state; w (A.lsr_w ~rd:2 ~rn:1 ~amount:8); w (A.sturb ~rt:2 ~rn:28 ~imm:0); w (A.sturb ~rt:1 ~rn:28 ~imm:1);
  imm ~rd:2 3;' 'ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:64); w (A.lsr_w ~rd:2 ~rn:1 ~amount:8); w (A.sturb ~rt:2 ~rn:28 ~imm:0); w (A.sturb ~rt:1 ~rn:28 ~imm:1);
  imm ~rd:2 3;'
mutant "the instance is not carried to the next request" 'w (A.ldurb ~rt:12 ~rn:12 ~imm:5); add 13 10 11; w (A.sturb ~rt:12 ~rn:13 ~imm:0); w (A.add_imm ~rd:11 ~rn:11 ~imm:1); emit (A.B "r_ri");' 'w (A.ldurb ~rt:12 ~rn:12 ~imm:5); add 13 10 11; w (A.add_imm ~rd:11 ~rn:11 ~imm:1); emit (A.B "r_ri");'
mutant "the end of the stream is never asked" 'imm ~rd:8 1; add 9 6 7; w (A.cmp_reg ~rn:9 ~rm:5); emit (A.Bcond (A.hs, "r_end")); imm ~rd:8 0;' 'imm ~rd:8 0; add 9 6 7; w (A.cmp_reg ~rn:9 ~rm:5); emit (A.Bcond (A.hs, "r_end")); imm ~rd:8 0;'
mutant "a piece of a product is cut at its whole length" 'w (A.sub_reg ~rd:4 ~rn:2 ~rm:3); w (A.cmp_reg ~rn:4 ~rm:1); emit (A.Bcond (A.ls, "piece_len"));
  w (A.mov ~rd:4 ~rm:1);' 'w (A.sub_reg ~rd:4 ~rn:2 ~rm:3); w (A.cmp_reg ~rn:4 ~rm:1); emit (A.Bcond (A.ls, "piece_len"));
  w (A.mov ~rd:4 ~rm:2);'
mutant "a slice past the end is not cut to the bytes that exist" 'w (A.mov ~rd:11 ~rm:9); w (A.cmp_reg ~rn:9 ~rm:12); emit (A.Bcond (A.ls, "mat_copy")); w (A.mov ~rd:11 ~rm:12);' 'w (A.mov ~rd:11 ~rm:9); w (A.cmp_reg ~rn:9 ~rm:12); emit (A.Bcond (A.ls, "mat_copy"));'
mutant "a walk of a stage that emits keeps no bytes" 'ld 0 s_stmt; w (A.ldur ~rt:9 ~rn:0 ~imm:72);                    (* emits *)
  emit (A.Cbz (9, "w_iter"));' 'ld 0 s_stmt; w (A.ldur ~rt:9 ~rn:0 ~imm:72);                    (* emits *)
  emit (A.B "w_iter");'
mutant "a refused run answers class 5" 'lbl "refuse"; imm ~rd:21 4;' 'lbl "refuse"; imm ~rd:21 5;'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS engrave-composition-v1"
