#!/bin/sh
# machine-compose-v1, slice 4 (req/machine-compose-v1.md): `rune invoke COMP --stage L=OBJ... --input N=FILE... -o OUT` runs a composition object: the stages in order over the
# stage objects the caller supplies (each must be the object whose digest the composition sealed), every statement held against the sealed certificate. Two oracles decide.
# The reference (compose_ref.py), which runs the same composition through `rune invoke --stream` one request at a time, must yield the same bytes and the same bytes and steps for
# every statement; and a small composition of the SHA-256 stage has a second, independent oracle (hashlib), while the container cascade must yield the file the OCaml builder wrote.
# Every refusal leaves the destination unwritten, and each mutant of the run is caught. The mutants run the small composition only (the cascade is run once, in the full suite).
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
    ir, obj, exe = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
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
def invoke(comp, objs, ins, out, extra=()):
    args = [rune, 'invoke', comp]
    for l, p in objs.items(): args += ['--stage', f'{l}={p}']
    for n, p in ins.items(): args += ['--input', f'{n}={p}']
    return sh(*args, *extra, *(['-o', out] if out else []))
def put(name, data):
    p = os.path.join(work, name); open(p, 'wb').write(data); return p
def lets_of(stdout):
    return {m.group(1): (int(m.group(2)), int(m.group(3))) for m in re.finditer(r'let (\S+) bytes=(\d+) steps=(\d+)', stdout.decode())}
hash_obj, sig_obj = stage_obj('rune-sha256-stream-v1', 'sha256-stream-v1'), stage_obj('rune-container-sig-v1', 'container-sig-v1')
# ---- a small composition of the SHA-256 stage: a run, a product over pages, a slice shorter than its bytes, a declared bound, a stream of two chunks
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
ins = {'a': put('a', A), 'b': put('b', B), 'big': put('big', BIG)}
out = os.path.join(work, 'out.bin')
r = invoke(comp, objs, ins, out)
if r.returncode != 0: note('Invoke refused the small composition: ' + r.stderr.decode()[:200]); sys.exit(1)
got = open(out, 'rb').read()
if got != want: note(f'the small composition yields {len(got)} bytes that differ from the hashlib oracle (want {len(want)})')
else: log(f'  PASS the small composition yields the {len(got)} bytes that hashlib computes (a run, a product of 3 pages, a short slice, a bound, a stream of two chunks)')
# the reference runs the same composition one request at a time: bytes and steps of every statement must equal
c = cr.Composition(small); st = {'hash': cr.Stage(rune, hash_obj)}
ref_out, ref_trace, _ = c.run(st, {'a': A, 'b': B, 'big': BIG})
mine = lets_of(r.stdout)
if ref_out != got: note('the reference yields other bytes than Invoke')
elif any(mine.get(n) != ref_trace[n] for n in ref_trace if n not in ('head', 'tail')) or mine.get('head', (0,))[0] != 16 or mine.get('tail', (0,))[0] != 10:
    note(f'the bytes and steps of the statements differ from the reference: {mine} against {ref_trace}')
else: log(f'  PASS the bytes and steps of every statement equal the reference ({sum(s for _, s in mine.values())} steps)')
# a run is deterministic and leaves nothing but its output
r2 = invoke(comp, objs, ins, os.path.join(work, 'out2.bin'))
if r2.stdout != r.stdout or open(os.path.join(work, 'out2.bin'), 'rb').read() != got: note('two runs differ')
else: log('  PASS two runs are the same bytes')
# ---- refusals: each leaves the destination unwritten
def refused(label, comp_path, objs_, ins_, extra=(), want_text=None):
    d = os.path.join(work, f'r{cnt[0]}'); cnt[0] += 1
    r = invoke(comp_path, objs_, ins_, d, extra)
    if r.returncode == 0 or os.path.exists(d): note(f'Invoke accepts {label}')
    elif b'Fatal error' in r.stderr or b'exception' in r.stderr.lower(): note(f'Invoke stopped on an exception for {label}: ' + r.stderr.decode()[:120])
    elif want_text and want_text not in r.stderr.decode(): note(f'Invoke refuses {label} for another reason: {r.stderr.decode()[:160]}')
    else: log(f'  PASS Invoke refuses {label}, nothing written')
refused('a stage object that is not the sealed one', comp, {'hash': sig_obj}, ins, want_text='sealed')
refused('a stage that was not supplied', comp, {}, ins)
refused('a stage that is not declared', comp, dict(objs, extra=sig_obj), ins)
refused('an input that was not supplied', comp, objs, {k: v for k, v in ins.items() if k != 'big'})
refused('an input that is not declared', comp, objs, dict(ins, more=put('more', b'x')))
refused('an input longer than its declared bytes', comp, objs, dict(ins, a=put('a101', bytes(101))))
refused('a missing input file', comp, objs, dict(ins, a=os.path.join(work, 'nowhere')))
bad_comp = bytearray(open(comp, 'rb').read()); bad_comp[-40] ^= 1; bc = put('corrupt.obj', bytes(bad_comp))
refused('a corrupted composition object', bc, objs, ins)
refused('a composition object that is a machine object', hash_obj, objs, ins)
r = invoke(comp, objs, ins, None)
if r.returncode == 0: note('Invoke runs without a destination')
else: log('  PASS Invoke refuses a run with no output file')
# a declared bound the stage exceeds is refused by the run, and the destination is not written
tight = weave(small.replace('(let whole (run hash (stream (cat a b))))', '(let whole (run hash (stream (cat a b)) (bound 16)))'), objs)
refused('a stage that writes more than its declared bound', tight, objs, ins, want_text='bound')
# ---- a stage that reads no symbols is walked on its instance (profile version two): the layout machine, against the reference, which walks it one attempt at a time
lay_obj = stage_obj('rune-container-layout-v1', 'container-layout-v1')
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
wobjs = {'lay': lay_obj}
wcomp = weave(walk, wobjs)
lens = (8192).to_bytes(4, 'big') + (4096).to_bytes(4, 'big') + (80).to_bytes(4, 'big')
wout = os.path.join(work, 'walk.bin'); r = invoke(wcomp, wobjs, {'lens': put('lens', lens)}, wout)
if r.returncode != 0: note('Invoke refused the walk of the layout machine: ' + r.stderr.decode()[:200])
else:
    wc = cr.Composition(walk); wref, wtrace, _ = wc.run({'lay': cr.Stage(rune, lay_obj)}, {'lens': lens})
    got = open(wout, 'rb').read(); mine = lets_of(r.stdout)
    if got != wref or len(got) != 44 or got[:4] != got[40:]: note(f'the walk yields {got.hex()}, the reference {wref.hex()}')
    elif mine['nums'] != wtrace['nums']: note(f'the walk takes {mine["nums"]} (bytes, steps), the reference {wtrace["nums"]}')
    else: log(f'  PASS the layout machine walked as a stage yields the numbers the reference walks, in {mine["nums"][1]} steps')
tight_walk = weave(walk.replace('(let nums (run lay (instance lens)))', '(let nums (run lay (instance lens) (bound 8)))'), wobjs)
refused('a walk that writes more than its declared bound', tight_walk, wobjs, {'lens': put('lens', lens)}, want_text='bound')
refused('a walk fed an input longer than its declared bytes', wcomp, wobjs, {'lens': put('lens13', lens + b'x')})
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
    for label, base, entry in (('the flat printer', 'rune-flat-v1', 'flat-v1'), ('the layout machine', 'rune-container-layout-v1', 'container-layout-v1')):
        image = build_image(base, entry, base)
        files = {k: put('in-' + k, v) for k, v in inputs_of(image).items()}
        o = os.path.join(work, 'cascade-' + base)
        r = invoke(ccomp, cobjs, files, o)
        if r.returncode != 0: note(f'{label}: Invoke refused the cascade: ' + r.stderr.decode()[:200]); continue
        got = open(o, 'rb').read()
        if got != image: note(f'{label}: the cascade yields {len(got)} bytes, the OCaml builder wrote {len(image)}')
        else: log(f'  PASS {label}: Invoke of the cascade yields the {len(got)} bytes the OCaml builder wrote ({sum(s for _, s in lets_of(r.stdout).values())} steps)')
        # the same file with the numbers of the layout computed by the layout machine, the host supplying only the lengths, the program bytes and the identity
        lfiles = {k: put('lin-' + k, v) for k, v in dict(lens=lensof(image), pump=inputs_of(image)['pump'], identity=inputs_of(image)['identity']).items()}
        lo = os.path.join(work, 'lcascade-' + base)
        r = invoke(lcomp, dict(cobjs, lay=lay_obj), lfiles, lo)
        if r.returncode != 0: note(f'{label}: Invoke refused the cascade with the layout stage: ' + r.stderr.decode()[:200])
        elif open(lo, 'rb').read() != image: note(f'{label}: the cascade with the layout machine as a stage differs from the OCaml builder file')
        else: log(f'  PASS {label}: the cascade with the layout machine as a stage, fed three lengths, yields the same {len(image)} bytes')
        if base == 'rune-flat-v1':
            os.chmod(o, 0o755)
            if sh('codesign', '--verify', '--strict', o).returncode != 0: note('codesign does not verify the file Invoke wrote')
            else: log('  PASS codesign verifies the file Invoke wrote')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/machine_compose.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS Invoke of a composition: two oracles agree on every statement, the cascade equals the OCaml builder, every refusal leaves nothing written"; else fail "the Invoke composition suite"; fi; fi

core=src/ocaml/frontdoor/composition_core.ml
mutant "the digest of a stage object is not compared with the sealed one" 'if not (String.equal (Machine_compose.digest b) s.Machine_compose.object_digest) then error "invoke"' 'if false && not (String.equal (Machine_compose.digest b) s.Machine_compose.object_digest) then error "invoke"' 1 "$core"
mutant "a stage supplied and not declared is accepted" 'if List.length supplied <> Array.length tables then error' 'if false && List.length supplied <> Array.length tables then error' 1 "$core"
mutant "an input supplied and not declared is accepted" 'if List.length given <> Array.length inputs then error' 'if false && List.length given <> Array.length inputs then error' 1 "$core"
mutant "the output is written when a run is refused" 'match Machine_compose.run t c ~tables ~inputs with' 'match (try Machine_compose.run t c ~tables ~inputs with Machine_compose.Run_refused _ -> (try Weave_core.atomic_publish destination "x" with _ -> ()); raise (Machine_compose.Run_refused "x")) with' 1 "$core"
mutant "a statement may write more than its bound" 'if String.length value > c.value_bound.(at) then run_refuse "a statement wrote more than its bound";' ''
mutant "the steps of a product are those of its last piece" 'Buffer.add_string out o; steps := !steps + st; pos := !pos + cut' 'Buffer.add_string out o; steps := st; pos := !pos + cut'
mutant "the pieces of a product are cut one byte too long" 'pos := !pos + cut
            done;' 'pos := !pos + cut + 1
            done;'
mutant "a slice past the end is not cut to the bytes that exist" 'let o = min o (String.length v) in String.sub v o (min l (String.length v - o))' 'String.sub v o l'
mutant "a second request starts again from the initial state" '| Machine_data.Waiting -> go (n + 1) r.Machine_data.sstate r.Machine_data.sinstance pos steps' '| Machine_data.Waiting -> go (n + 1) initial r.Machine_data.sinstance pos steps'
mutant "a second request forgets the instance" '| Machine_data.Waiting -> go (n + 1) r.Machine_data.sstate r.Machine_data.sinstance pos steps' '| Machine_data.Waiting -> go (n + 1) r.Machine_data.sstate instance pos steps'
mutant "the steps of a run are not counted" 'let steps = steps + r.Machine_data.steps and pos' 'let steps = steps and pos'
mutant "a stage that reads no symbols is run as a stream" 'stream = None; _ } when t.stages.(stage).symbol = 0 ->' 'stream = None; _ } when false && t.stages.(stage).symbol = 0 ->'
mutant "the steps of a walk are not counted" '| Machine_data.Halted -> (r.Machine_data.emitted, r.Machine_data.steps)' '| Machine_data.Halted -> (r.Machine_data.emitted, 0)'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS invoke-composition-v1"
