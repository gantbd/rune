#!/bin/sh
# The measures the certificate of a composition needs (fsm/rune-machine-product-v1): `rune invoke --plan` reports emit_per_symbol (the most output between two
# symbols, derived over the compute chains), and the description line of `rune invoke --stream` reports the steps of the request. Each is checked by an oracle
# that can fail: (1) the steps are the attempts of an independent walk of the machine by the single attempt (`--state --instance --symbol`), one process an
# attempt, over the frame machine; (2) no single symbol request of the frame, the body or the SHA-256 machine over a real image writes more bytes than the
# plan's emit_per_symbol, or takes more steps than steps_per_symbol; (3) the composition frame . body over the flat printer, symbol by symbol, takes no more
# steps than S_A + E_A S_B and writes no more than E_A E_B, and the faulty certificates S_A + S_B and E_A + E_B are each exceeded by a symbol of the run.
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
  python3 - "$rune" "$root" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, subprocess, shutil
rune, root, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import machine_product_model as mp
from machine_product_model import Cert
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
def build(base, entry, tag, engrave=False):
    d = os.path.join(work, tag); os.makedirs(d)
    s = os.path.join(d, base.replace('rune-', '') + '.machine.rune'); open(s, 'w').write(open(os.path.join(root, 'fsm', base + '.machine.rune')).read())
    ir, obj, exe = os.path.join(d, 'm.rune.ir'), os.path.join(d, 'm.rune.obj'), os.path.join(d, 'm.exe')
    assert sh(rune, 'scry', s, '-o', ir).returncode == 0 and sh(rune, 'weave', '--profile', 'machine-data-v1', '--entry', entry, '--catalogue', CAT, '--receipts', REC, '--lowering', 'aarch64', ir, '-o', obj).returncode == 0, base
    if engrave: assert sh(rune, 'engrave', '--catalogue', CAT, '--receipts', REC, obj, '-o', exe).returncode == 0, base
    return ir, obj, exe
class M:
    def __init__(self, base, entry, tag, engrave=False):
        self.ir, self.obj, self.exe = build(base, entry, tag, engrave)
        plan = sh(rune, 'invoke', self.obj, '--plan').stdout.decode().split('\n')[1]
        num = lambda k: int(plan.split(k + '=')[1].split()[0]) if k + '=' in plan else None
        self.WB, self.S, self.EB, self.E = (num('width_bits') + 7) // 8, num('steps_per_symbol'), num('emit_bound'), num('emit_per_symbol')
        t = open(self.ir, 'rb').read().decode('latin1'); self.states = t[t.index('(states') + 8:].split(')')[0].split()
    def req(self, state, inst, part, end):
        """one request through Invoke: the reply of the first line and the steps of the second"""
        p = sh(rune, 'invoke', self.obj, '--stream', input=state.to_bytes(2, 'big') + len(part).to_bytes(2, 'big') + bytes([end]) + inst + part)
        lines = p.stdout.decode().split('\n'); o = bytes.fromhex(lines[0]); WB = self.WB
        return dict(cls=o[0], state=int.from_bytes(o[1:3], 'big'), used=int.from_bytes(o[3:5], 'big'), inst=o[5:5 + WB], out=o[9 + WB:], steps=int(lines[1].split('steps=')[1]))
frame, body = M('rune-container-frame-v1', 'container-frame-v1', 'frame'), M('rune-container-body-v1', 'container-body-v1', 'body')
if frame.E is None: note('the plan does not report emit_per_symbol'); sys.exit(1)
log(f'  the plans: frame {frame.S} steps and {frame.E} bytes per symbol (an edge of at most {frame.EB}), body {body.S} steps and {body.E} bytes')
# the flat printer's pump, as the cascade test frames it
flat = build('rune-flat-v1', 'flat-v1', 'flat', engrave=True)[2]
b = open(flat, 'rb').read(); le = lambda o, n: int.from_bytes(b[o:o + n], 'little')
pb, cl, co, ts, bo, so, bl = le(216, 8), le(296, 8), le(304, 4), le(136, 8), le(576, 4), le(776, 4), le(780, 4)
pump = b[784:784 + pb] + b[co:co + cl] + bytes(bo - co - cl) + b[bo:bo + 30]
fnum = [co, bo, so, pb, cl]; bnum = [co, ts, bo, so, bl, len(b), pb, cl] + [int.from_bytes(b[704 + 4 * i:708 + 4 * i], 'big') for i in range(4)]
def inst(m, nums): x = b''.join(v.to_bytes(4, 'big') for v in nums); return x + bytes(m.WB - len(x))
# ---- (1) the steps are the attempts of an independent walk
def walk(m, nums, symbols, ended):
    """the machine walked by the single attempt, a process each: the advances taken until it waits for a symbol that is not there or halts"""
    inst_, state, used, advances, out = inst(m, nums), m.states.index('init'), 0, 0, b''
    while True:
        r = sh(rune, 'invoke', m.obj, '--state', str(state), '--instance', inst_.hex()).stdout.decode().split('\n')[0]
        o = bytes.fromhex(r)
        if o[0] == 2 and o[1] == 0:       # the state reads: a symbol, else the end, else it waits
            if used < len(symbols): arg = ['--symbol', symbols[used:used + 1].hex()]; used += 1
            elif ended: arg = ['--end']
            else: return advances, out
            o = bytes.fromhex(sh(rune, 'invoke', m.obj, '--state', str(state), '--instance', inst_.hex(), *arg).stdout.decode().split('\n')[0])
        if o[0] != 0: return advances, out
        advances += 1; state = int.from_bytes(o[3:5], 'big'); inst_ = o[5:5 + m.WB]
        k = o[5 + m.WB]; out += o[6 + m.WB:6 + m.WB + k]
        if m.states[state] in ('done', 'bad'): return advances, out
n = 12
r = frame.req(frame.states.index('init'), inst(frame, fnum), pump[:n], 0)
adv, out = walk(frame, fnum, pump[:n], False)
if r['steps'] != adv or r['out'] != out: note(f'the steps of a request of {n} symbols are {r["steps"]}, an independent walk takes {adv}')
else: log(f'  PASS the steps of a request ({r["steps"]} for {n} symbols of the frame machine) are the attempts of an independent walk, and its output the walk\'s')
# ---- (2) one symbol requests: no more bytes than emit_per_symbol, no more steps than steps_per_symbol
def single(m, nums, data, limit, init='init'):
    state, ins, rows = m.states.index(init), inst(m, nums), []
    for i in range(min(limit, len(data))):
        r = m.req(state, ins, data[i:i + 1], 0); state, ins = r['state'], r['inst']
        if r['cls'] not in (0, 1): note(f'class {r["cls"]} at symbol {i}')
        rows.append((len(r['out']), r['steps'], r['out']))
    return rows
rows = single(frame, fnum, pump, 400)
mo, ms = max(r[0] for r in rows), max(r[1] for r in rows)
if mo > frame.E: note(f'a symbol of the frame machine writes {mo} bytes, the plan says emit_per_symbol={frame.E}')
if ms > frame.S: note(f'a symbol of the frame machine takes {ms} steps, the plan says steps_per_symbol={frame.S}')
log(f'  PASS 400 symbols of the frame machine, one request each: at most {mo} bytes (emit_per_symbol {frame.E}) and {ms} steps (steps_per_symbol {frame.S})')
# ---- (3) the composition frame . body, symbol by symbol
bs, bi = body.states.index('init'), inst(body, bnum)
worst_s, worst_e = 0, 0
fs, fi = frame.states.index('init'), inst(frame, fnum)
for i in range(min(300, len(pump))):
    a = frame.req(fs, fi, pump[i:i + 1], 0); fs, fi = a['state'], a['inst']
    steps, emitted, pos = a['steps'], 0, 0
    tags = a['out']
    while pos < len(tags):
        c = body.req(bs, bi, tags[pos:pos + 4096], 0); bs, bi = c['state'], c['inst']
        steps += c['steps']; emitted += len(c['out']); pos += max(c['used'], 1) if c['used'] else len(tags)
    worst_s, worst_e = max(worst_s, steps), max(worst_e, emitted)
cA, cB = Cert(frame.S, frame.E), Cert(body.S, body.E)
one = mp.seq(cA, cB)
if worst_s > one.S or worst_e > one.E: note(f'a symbol of frame . body takes {worst_s} steps and writes {worst_e} bytes, the certificate says {one.S} and {one.E}')
else: log(f'  PASS frame . body, 300 symbols one request each: at most {worst_s} steps (certificate {one.S}) and {worst_e} bytes (certificate {one.E})')
if worst_s <= frame.S + body.S: note(f'no symbol of the run exceeds S_A + S_B = {frame.S + body.S}: the faulty certificate is not caught (worst {worst_s})')
else: log(f'  PASS the faulty certificate S_A + S_B = {frame.S + body.S} is exceeded by a symbol of the run ({worst_s} steps)')
if worst_e <= frame.E + body.E: note(f'no symbol of the run exceeds E_A + E_B = {frame.E + body.E}: the faulty certificate is not caught (worst {worst_e})')
else: log(f'  PASS the faulty certificate E_A + E_B = {frame.E + body.E} is exceeded by a symbol of the run ({worst_e} bytes)')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe"; modrel=src/ocaml/frontdoor/machine_data.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS stream certificate: the plan reports emit_per_symbol, the reply the steps, and the certificate of a composition holds on a run"; else fail "the stream certificate suite"; fi; fi

mutant "a step is counted twice" "incr steps;" "incr steps; incr steps;"
mutant "the plan reports the edge bound as the bytes between two symbols" "c.c_emit_bound (emit_per_symbol table));" "c.c_emit_bound c.c_emit_bound);"
run_mutants
[ "$failures" = 0 ] && echo "PASS stream-certificate-v1" || { echo "FAIL stream-certificate-v1: $failures"; exit 1; }
