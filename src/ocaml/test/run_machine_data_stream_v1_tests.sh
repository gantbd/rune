#!/bin/sh
# machine-data-v1, the stream (fsm/rune-data-stream-v1): rune invoke OBJ --stream with the request on standard input
# (state u16, count u16, end flag u8, the instance, the symbols). The reply carries the stopping class, the state, the symbols
# consumed, the next instance and the emitted bytes. An independent walk over the step denotation (weave_data_oracle.py) consumes
# the whole stream one attempt at a time; Invoke, given the same stream in chunks of one symbol, of seven and of the chunk bound,
# must reach the same class, state, instance and output (the chunked replay law). Named cases check the faults of a request.
# Each check, removed, is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET
  python3 - "$rune" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, random, subprocess, shutil
rune, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import data_fixtures as f, weave_data_gen as g, weave_data_oracle as o
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
log = (lambda m: None) if quiet == '1' else print
bad = 0
def note(m):
    global bad; bad += 1; print('  ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
def scry(spec, tag='m'):
    src = os.path.join(work, tag + '.rune'); ir = src + '.ir'
    open(src, 'w').write(f.source(spec))
    if os.path.exists(ir): os.remove(ir)
    p = subprocess.run([rune, 'scry', src, '-o', ir], capture_output=True, text=True)
    return ir if p.returncode == 0 else None
def config_ir(name):
    src = os.path.join(here, '..', '..', '..', 'fsm', name); out = os.path.join(work, name + '.ir')
    if os.path.exists(out): os.remove(out)
    subprocess.run([rune, 'scry', src, '-o', out], check=True, capture_output=True)
    return out
CAT, REC = config_ir('rune-lowering-catalogue-v1.config.rune'), config_ir('rune-atom-receipts-v1.config.rune')
o.configure(open(CAT).read(), open(REC).read())
def weave(ir, obj):
    if os.path.exists(obj): os.remove(obj)
    return subprocess.run([rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'data-demo', '--catalogue', CAT, '--receipts', REC, ir, '-o', obj], capture_output=True)
CHUNK = 4096
def request(si, inst, syms, W, ended):
    return si.to_bytes(2, 'big') + len(syms).to_bytes(2, 'big') + bytes([1 if ended else 0]) + bytes.fromhex(inst) + b''.join(s.to_bytes(W, 'big') for s in syms)
def stream_invoke(obj, si, inst, syms, W, ended):
    p = subprocess.run([rune, 'invoke', obj, '--stream'], input=request(si, inst, syms, W, ended), capture_output=True)
    return p.returncode, p.stdout.decode('utf-8', 'replace'), p.stderr.decode('utf-8', 'replace')
def parse(out, ilen):
    h = bytes.fromhex(out.split('\n')[0])
    n = int.from_bytes(h[5 + ilen:9 + ilen], 'big')
    return dict(cls=h[0], state=int.from_bytes(h[1:3], 'big'), consumed=int.from_bytes(h[3:5], 'big'), inst=h[5:5 + ilen].hex(), out=h[9 + ilen:9 + ilen + n].hex(), length=len(h))
def reading(spec, si): return o.scrutinee(spec, spec['states'][si]) == ('symbol',)
def walk(spec, si, inst, syms, ended):
    """the independent walk: one attempt at a time over the step denotation, resting where the stream is exhausted"""
    used, sent, out, cls = 0, False, '', None
    tp = tuple_of(spec, inst)
    for _ in range(100000):
        if reading(spec, si):
            if used < len(syms): inp, nxt = syms[used], 1
            elif ended and not sent: inp, nxt = 'end', 0
            else: cls = 0; break
        else: inp, nxt = None, 0
        a = o.step(spec, si, tp, inp)
        if a == 'no-edge': cls = 2 if reading(spec, si) else 1; break
        if a == 'missing-symbol': cls = 3; break
        w = dict(x.split('=') for x in a.split()[1:])
        si = int(w['dest']); inst = '' if w['tuple'] == '-' else w['tuple']; tp = tuple_of(spec, inst)
        out += w.get('output', '')
        used += nxt; sent = sent or inp == 'end'
    return dict(cls=cls, state=si, consumed=used, inst=inst, out=out)
def tuple_of(spec, inst):
    return unpack_tuple(spec, inst)
def unpack_tuple(spec, inst):
    bits = ''.join(format(b, '08b') for b in bytes.fromhex(inst)) if inst else ''
    vals, pos = [], 0
    for _, t in spec['comps']:
        n = o.bits(t)
        vals.append(int(bits[pos:pos + n], 2) if n else 0); pos += n
    return tuple(vals)

rng = random.Random(20261206)
machines = streams = emitting = cuts = 0
for case in range(150):
    spec = g.lawful(rng, small=True)
    if case % 2 == 1: spec = g.with_atoms(rng, spec)
    if case % 3 != 1: spec = f.with_output(random.Random(case), spec)
    if not spec.get('input'): continue
    ir = scry(spec)
    if ir is None or o.refusal(spec) is not None: continue
    obj = os.path.join(work, 'm.rune.obj')
    if weave(ir, obj).returncode != 0: continue
    W = spec['input']; machines += 1
    ilen = (sum(o.bits(t) for _, t in spec['comps']) + 7) // 8
    smax = spec.get('stream', 8)
    for _ in range(4):
        tp = tuple(rng.randrange(o.states_of(t)) for _, t in spec['comps'])
        inst = '' if o.pack(spec, tp) == '-' else o.pack(spec, tp)
        syms = [rng.randrange(256 ** W) for _ in range(rng.randrange(smax + 1))]
        ended = rng.random() < 0.5
        si = 0
        want = walk(spec, si, inst, syms, ended); streams += 1
        if want['out']: emitting += 1
        for size in (1, 7, CHUNK):
            cur, ci, used, got_out, cls, ok = inst, si, 0, '', None, True
            pieces = [syms[k:k + size] for k in range(0, len(syms), size)] or [[]]
            for k, piece in enumerate(pieces):
                last = k == len(pieces) - 1
                code, out, err = stream_invoke(obj, ci, cur, piece, W, ended and last)
                if not out: note(f'case {case}: chunk {size}: no reply: {err[:120]}'); ok = False; break
                r = parse(out, ilen); cuts += 1
                cur, ci, got_out, cls = r['inst'], r['state'], got_out + r['out'], r['cls']
                used += r['consumed']
                if code != r['cls']: note(f'case {case}: exit status {code} is not the class {r["cls"]}'); ok = False
                if r['cls'] != 0 and r['consumed'] < len(piece) or r['cls'] in (1, 2, 3): break
            got = dict(cls=cls, state=ci, consumed=used, inst=cur, out=got_out)
            if ok and got != want: note(f'case {case}: chunks of {size}: {got} differs from the walk {want}')
log(f'  {machines} machines, {streams} streams, {cuts} requests: chunks of 1, 7 and {CHUNK} equal the one-attempt walk')
if machines < 30: note(f'too few machines: {machines}')
if emitting < 20: note(f'too few streams that emit: {emitting}')
log(f'  {emitting} streams returned emitted bytes equal to the walk')

# named: the faults of a request, on a machine that reads one byte and counts
rd = dict(input=1, comps=[('a', ('u', 3)), ('sym', ('u', 8))], states=['s0', 's1'],
          edges=[dict(frm='s0', to='s0', nexts=[('sym', ('symbol',))], onvalue=None, label=('any',)),
                 dict(frm='s0', to='s1', nexts=[], onvalue=None, label=('end',))])
ir = scry(rd, 'rd'); obj = os.path.join(work, 'rd.rune.obj')
if ir is None or weave(ir, obj).returncode != 0: note('the reading machine was not woven')
else:
    inst = '0000'
    def case(name, want_code, needle, data):
        p = subprocess.run([rune, 'invoke', obj, '--stream'], input=data, capture_output=True)
        text = (p.stdout + p.stderr).decode('utf-8', 'replace')
        if p.returncode != want_code or needle not in text: note(f'{name}: exit {p.returncode}, {text[:120]!r}')
    case('a stream of two symbols and the end', 1, 'halted', request(0, inst, [5, 9], 1, True))
    case('the count exceeds the stream bound', 2, 'stream-count-exceeds-the-bound', (0).to_bytes(2, 'big') + (9).to_bytes(2, 'big') + b'\x00' + bytes.fromhex(inst) + bytes(9))
    case('the request is truncated', 2, 'stream-request-is-truncated', b'\x00\x00')
    case('the request length is not its count', 2, 'stream-request-length-is-not-its-count', (0).to_bytes(2, 'big') + (2).to_bytes(2, 'big') + b'\x00' + bytes.fromhex(inst) + bytes(1))
    case('the end flag is two', 2, 'stream-end-flag-is-zero-or-one', (0).to_bytes(2, 'big') + (0).to_bytes(2, 'big') + b'\x02' + bytes.fromhex(inst))
    case('a state outside the table', 3, 'MalformedCodec', request(9, inst, [], 1, False))
    case('the request is above the chunk bound', 2, 'stream-request-exceeds-the-chunk-bound', bytes(5 + 2 + CHUNK + 5))
sys.exit(1 if bad else 0)
PY
}
. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe"; modrel=src/ocaml/frontdoor/machine_data.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS machine-data-v1 stream: chunks of any size equal the one-attempt walk; the faults of a request are refused"; else fail "the machine-data-v1 stream suite"; fi; fi

cc=src/ocaml/frontdoor/composition_core.ml
mutant "the compute chain after a symbol is not run" 'if not reads then (Some Nothing, used, end_sent)' 'if not reads then (None, used, end_sent)'
mutant "the end of the stream is never sent" 'else if ended && not end_sent then (Some End, used, true)' 'else if false && ended && not end_sent then (Some End, used, true)'
mutant "a consumed symbol is not counted" 'then (Some (Symbol_bytes (String.sub symbols (used * w) w)), used + 1, end_sent)' 'then (Some (Symbol_bytes (String.sub symbols (used * w) w)), used, end_sent)'
mutant "the output of an attempt is dropped" 'if emits then (let k = b (5 + width) in Buffer.add_string out (String.sub reply (6 + width) k));' 'if emits && false then (let k = b (5 + width) in Buffer.add_string out (String.sub reply (6 + width) k));'
mutant "a symbol that matches no edge is a halt" "finish (if reads then Unmatched else Halted)" "finish Halted"
mutant "the next instance is not carried" 'go dest (String.sub reply 5 width) used'"'"' end_sent'"'"'' 'go dest instance used'"'"' end_sent'"'"''
mutant "the emitted bytes are left out of the reply" 'Buffer.add_string b r.emitted;' 'ignore r.emitted;' 1 $cc
mutant "the stream bound is not checked" '|| count > table.Machine_data.stream_max then' '|| false then' 1 $cc
mutant "the chunk bound is not checked on the request" 'if String.length request > limit then' 'if String.length request > limit && false then' 1 $cc
mutant "the length of the request is not its count" 'if String.length request <> 5 + width + (count * sw) then' 'if false then' 1 $cc
mutant "the end flag is not checked" "if request.[4] <> '\\000' && request.[4] <> '\\001' then" 'if false then' 1 $cc
run_mutants
[ "$failures" = 0 ] && echo "PASS stream-v1" || { echo "FAIL stream-v1: $failures"; exit 1; }
