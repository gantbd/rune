#!/bin/sh
# machine-compose-v1, slice 3 (req/machine-compose-v1.md, fsm/rune-weave-machine-compose-v1): Weave takes the typed IR of a composition and the stage objects, checks what Scry left to it,
# derives the certificate from the plans of the stages and seals it, with the digest of every stage object, in an object that `rune invoke OBJ --plan` prints. The oracle is the reference
# (compose_ref.py), which derives the same certificate independently from the same plans: every bound and every step count of every statement must be equal, for the cascade and for
# variants of it. Every composition the reference refuses with the plans must be refused by Weave; the inspector must refuse an object whose certificate, seal or stage digest was
# changed even when the digest of the payload was made right again; a stage object that is not the machine of the source, or is not a machine at all, is refused; and each mutant
# of Weave is caught.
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
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET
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
objs = {'frame': stage_obj('rune-container-frame-v1', 'container-frame-v1'), 'body': stage_obj('rune-container-body-v1', 'container-body-v1'),
        'hash': stage_obj('rune-sha256-stream-v1', 'sha256-stream-v1'), 'sig': stage_obj('rune-container-sig-v1', 'container-sig-v1')}
layout_obj = stage_obj('rune-container-layout-v1', 'container-layout-v1')
stages = {n: cr.Stage(rune, o) for n, o in objs.items()}
plans = {n: s.plan for n, s in stages.items()}
plans['lay'] = cr.Stage(rune, layout_obj).plan
src = open(os.path.join(here, 'fixtures', 'compose', 'container-cascade-v1.composition.rune')).read()
cnt = [0]
def weave(text, stage_paths=None, entry=None, tag=None):
    """scry then weave; (object path or None, the refusal text)"""
    cnt[0] += 1; d = os.path.join(work, f'c{cnt[0]}'); os.makedirs(d)
    s = os.path.join(d, 'c.composition.rune'); open(s, 'w').write(text); ir, obj = os.path.join(d, 'c.rune.ir'), os.path.join(d, 'c.rune.obj')
    r = sh(rune, 'scry', s, '-o', ir)
    if r.returncode != 0: return None, 'scry'
    args = [rune, 'weave', '--profile', 'machine-compose-v1', '--entry', entry or re.search(r'\(composition (\S+)', text).group(1)]
    for l, p in (stage_paths if stage_paths is not None else objs).items(): args += ['--stage', f'{l}={p}']
    r = sh(*args, ir, '-o', obj)
    if b'Fatal error' in r.stderr or b'exception' in r.stderr.lower(): note('Weave stopped on an exception instead of a refusal: ' + r.stderr.decode()[:120])
    return (obj if r.returncode == 0 else None), 'weave'
def plan_of(obj):
    r = sh(rune, 'invoke', obj, '--plan')
    return r.stdout.decode() if r.returncode == 0 else None
def numbers(plan):
    lets = {}
    for l in plan.split('\n'):
        m = re.match(r'(let|input) (\S+) (?:(\S+) )?(?:bytes=(\d+) )?(?:bound=(\d+))?(?:steps=(\d+))?', l)
        if m and m.group(1) == 'let': lets[m.group(2)] = (int(re.search(r'bytes=(\d+)', l).group(1)), int(re.search(r'steps=(\d+)', l).group(1)))
    tot = int(re.search(r'total_steps=(\d+)', plan).group(1)); out = int(re.search(r'output_bound=(\d+)', plan).group(1))
    return lets, tot, out
def agrees(text, label, **kw):
    obj, _ = weave(text, **kw)
    if obj is None: note(f'{label}: Weave refused a composition the reference admits'); return None
    plan = plan_of(obj)
    if plan is None: note(f'{label}: the object is refused by its own inspector'); return None
    comp = cr.Composition(text); env, steps, out = comp.certificate(plans)
    lets, tot, o = numbers(plan)
    for n, _ in comp.lets:
        if lets.get(n) != (env[n], steps.get(n, 0)): note(f'{label}: statement {n} is {lets.get(n)} in the object, {(env[n], steps.get(n, 0))} in the reference'); return None
    if tot != sum(steps.values()) or o != out: note(f'{label}: total {tot} and output {o} against {sum(steps.values())} and {out}'); return None
    return obj
cascade = agrees(src, 'the cascade')
if cascade is None: sys.exit(1)
log(f'  PASS the cascade: every bound and every step count of the sealed certificate equals the reference ({numbers(plan_of(cascade))[1]} steps)')
variants = [
 ('a product over 8 pages of 8192', src.replace('(cut 16384)', '(cut 8192)').replace('(max 32)', '(max 64)').replace('(bound 1024)', '(bound 2048)')),
 ('no declared bounds on the runs', re.sub(r' \(bound \d+\)', '', src).replace('(max 32)', '(max 32)').replace('(stream body1)', '(stream (slice body1 0 524288))')),
 ('an instance of the stage width', src.replace('(instance (cat bnum (zeros 16)))', '(instance (cat bnum (zeros 74)))')),
 ('a slice at the end of its bytes', src.replace('(slice digest 0 16)', '(slice digest 16 16)')),
]
for label, text in variants:
    try: cr.Composition(text).certificate(plans)
    except cr.Refusal:
        log(f'  (the reference refuses {label}; skipped as a variant)'); continue
    if agrees(text, label): log(f'  PASS {label}: the certificate equals the reference')
# a stage that reads no symbols is walked on its instance: the cascade with the layout machine as a stage (version two of the profile)
lsrc = open(os.path.join(here, 'fixtures', 'compose', 'container-cascade-layout-v1.composition.rune')).read()
lobjs = dict(objs, lay=layout_obj)
if agrees(lsrc, 'the cascade with the layout machine', stage_paths=lobjs): log('  PASS the cascade with the layout machine as a stage: the certificate equals the reference (a walk is one chain, no symbol and no end)')
# ---- determinism, and the stage objects are part of the object
a = open(cascade, 'rb').read(); b2, _ = weave(src); b = open(b2, 'rb').read()
if a != b: note('two weaves of one composition differ')
else: log('  PASS two weaves of one composition are the same bytes')
# ---- refusals the reference makes with the plans
def refused(label, text, **kw):
    obj, where = weave(text, **kw)
    if obj is not None: note(f'Weave admits {label}')
    else: log(f'  PASS Weave refuses {label} (at {where})')
def mut(old, new, text=src):
    assert text.count(old) == 1, old
    return text.replace(old, new)
refused('an instance wider than the stage', mut('(instance (cat bnum (zeros 16)))', '(instance (cat bnum (zeros 400)))'))
# Scry refuses a slice past what a source declares; what only the plan shows is Weave's: a run of one byte of stream declared at 1000 bytes is 96 by its plan
refused('a slice outside the bytes that the plan of a run gives', mut('(let digest', '(let early (run hash (stream (bytes 1)) (bound 1000)))\n  (let late (slice early 0 900))\n  (let digest'))
refused('a product stream over its cut times its maximum', mut('(max 32)', '(max 2)'))
refused('an entry that names no composition', src, entry='another-name')
refused('a stream into a stage that reads no symbols', lsrc.replace('(let lout (run lay (instance lens)))', '(let lout (run lay (instance lens) (stream pump)))'), stage_paths=lobjs)
refused('a product of a stage that reads no symbols', lsrc.replace('(let lout (run lay (instance lens)))', '(let lout (product lay (cut 4) (max 4) (stream lens)))'), stage_paths=lobjs)
refused('an instance wider than the layout machine', lsrc.replace('(let lout (run lay (instance lens)))', '(let lout (run lay (instance (cat lens (zeros 400)))))'), stage_paths=lobjs)
refused('a stage that was not supplied', src, stage_paths={k: v for k, v in objs.items() if k != 'sig'})
refused('a stage that was supplied and not declared', src, stage_paths=dict(objs, extra=objs['sig']))
refused('a stage object of another machine', src, stage_paths=dict(objs, sig=objs['frame']))
refused('a stage that reads no symbols', mut('(stage sig container-sig-v1)', '(stage sig container-layout-v1)'), stage_paths=dict(objs, sig=layout_obj))
refused('a stage object that is not an object', src, stage_paths=dict(objs, sig=os.path.join(root, 'fsm', 'rune-container-sig-v1.machine.rune')))
bad_obj = os.path.join(work, 'corrupt.rune.obj'); data = bytearray(open(objs['sig'], 'rb').read()); data[-5] ^= 1; open(bad_obj, 'wb').write(bytes(data))
refused('a stage object that was corrupted', src, stage_paths=dict(objs, sig=bad_obj))
refused('a composition the reference refuses at scry (a use before its definition)', mut('(let body0 (run body (instance (cat bnum (zeros 16))) (stream tags) (bound 524288)))', '(let body0 (run body (instance (cat bnum (zeros 16))) (stream later) (bound 524288)))\n  (let later (run body (stream tags)))'))
# ---- the inspector: a changed certificate, seal or stage digest is refused even with the digest of the payload made right
def header(b):
    pos = 10
    def ident(p): n = int.from_bytes(b[p:p + 2], 'big'); return b[p + 2:p + 2 + n], p + 2 + n
    _, pos = ident(pos); pos += 2; _, pos = ident(pos); pos += 2 + 32; _, pos = ident(pos); pos += 2; _, pos = ident(pos)
    return pos   # the source digest starts here: 32, then u32 length, 32 digest, the payload
def resign(b, new_payload):
    pos = header(b); out = bytearray(b[:pos + 32]); out += len(new_payload).to_bytes(4, 'big') + hashlib.sha256(new_payload).digest() + new_payload
    return bytes(out)
good = open(cascade, 'rb').read(); p0 = header(good) + 32 + 4 + 32; payload = good[p0:]
def inspected(b):
    path = os.path.join(work, 'tamper.rune.obj'); open(path, 'wb').write(b)
    return sh(rune, 'invoke', path, '--plan').returncode == 0
if not inspected(good): note('the inspector refuses the object Weave wrote')
for label, off in (('the total of the certificate', len(payload) - 32 - 16 + 7), ('the seal', len(payload) - 3), ('a bound of a value', len(payload) - 32 - 16 - 8 * 6 - 8 * 11 + 7),
                   ('the digest of a stage object', payload.index(hashlib.sha256(open(objs['frame'], 'rb').read()).digest()) + 5)):
    t = bytearray(payload); t[off] ^= 1
    if inspected(resign(good, bytes(t))): note(f'the inspector accepts a changed {label}')
    else: log(f'  PASS the inspector refuses a changed {label}, the digest of the payload being right')
t = bytearray(good); t[p0 + 10] ^= 1
if inspected(bytes(t)): note('the inspector accepts a changed payload with the old digest')
else: log('  PASS the inspector refuses a changed payload under the old digest')
# ---- the profile digest is the digest of the profile rune
want = hashlib.sha256(open(os.path.join(root, 'fsm', 'rune-weave-machine-compose-v1.machine.rune'), 'rb').read()).hexdigest()
if want not in open(os.path.join(root, 'src', 'ocaml', 'frontdoor', 'machine_compose.ml')).read(): note('the profile digest of machine_compose.ml is not the digest of fsm/rune-weave-machine-compose-v1.machine.rune')
else: log('  PASS the profile digest is the digest of fsm/rune-weave-machine-compose-v1.machine.rune')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/machine_compose.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS Weave composition: the certificate equals the reference, every refusal is made, the inspector recomputes it"; else fail "the Weave composition suite"; fi; fi

mutant "a declared stage that was not supplied is accepted" 'if not (List.mem_assoc l supplied) then refuse ord_object "a declared stage was not supplied"' 'if false && not (List.mem_assoc l supplied) then refuse ord_object "a declared stage was not supplied"'
mutant "a stage supplied and not declared is accepted" 'if not (List.exists (fun (x, _) -> x = l) decls) then refuse ord_object' 'if false && not (List.exists (fun (x, _) -> x = l) decls) then refuse ord_object'
mutant "a stage object of another machine is accepted" 'if not (String.equal table.Machine_data.name m) then refuse ord_identity' 'if false && not (String.equal table.Machine_data.name m) then refuse ord_identity'
mutant "an entry that names no composition is accepted" 'if not (String.equal entry name) then refuse ord_entry' 'if false && not (String.equal entry name) then refuse ord_entry'
mutant "a product of a stage that does not read symbols of one byte is accepted" 'if st.symbol <> 1 then refuse ord_ir "a stage that does not read symbols of one byte";
           if cut < 1' 'if false && st.symbol <> 1 then refuse ord_ir "a stage that does not read symbols of one byte";
           if cut < 1'
mutant "a slice outside its bytes is accepted" 'if o + l > expr_bound t values e then' 'if false && o + l > expr_bound t values e then'
mutant "a product stream over its cut times its maximum is accepted" 'if eb stream > check_number (cut * max) then' 'if false && eb stream > check_number (cut * max) then'
mutant "the steps of a run are for one byte less" 'else check_number (st.steps * (n + 2)));
           values.(ni + j) <- (match bound with Some b -> min emit (check_number b) | None -> emit)
       | Product' 'else check_number (st.steps * (n + 1)));
           values.(ni + j) <- (match bound with Some b -> min emit (check_number b) | None -> emit)
       | Product'
mutant "a product is certified as one run" 'steps.(j) <- check_number (max * check_number (st.steps * (cut + 2)));' 'steps.(j) <- check_number (st.steps * (cut + 2));'
mutant "the bytes of a run take the larger of the declared bound" 'values.(ni + j) <- (match bound with Some b -> min emit (check_number b) | None -> emit)
       | Product' 'values.(ni + j) <- (match bound with Some b -> max emit (check_number b) | None -> emit)
       | Product'
mutant "an instance wider than the stage is accepted in a run" 'if eb instance > st.width then refuse ord_bound "an instance wider than the stage";
           let n = eb stream in' 'if false && eb instance > st.width then refuse ord_bound "an instance wider than the stage";
           let n = eb stream in'
mutant "the seal does not cover the stage digests" 'Array.iter (fun s -> Buffer.add_string b s.object_digest) t.stages;
  digest' 'Array.iter (fun s -> Buffer.add_string b (String.make (String.length s.object_digest) (Char.chr 120))) t.stages;
  digest'
mutant "the inspector does not compare the certificate" 'if c'"'"'.value_bound <> c.value_bound || c'"'"'.step_bound <> c.step_bound || c'"'"'.total_steps <> c.total_steps || c'"'"'.output_bound <> c.output_bound then Error ord_digest' 'if (c'"'"'.value_bound <> c.value_bound || c'"'"'.step_bound <> c.step_bound || c'"'"'.total_steps <> c.total_steps || c'"'"'.output_bound <> c.output_bound) && false then Error ord_digest'
mutant "the inspector does not check the seal" 'else if seal <> certificate_digest t c'"'"' then Error ord_digest' 'else if false && seal <> certificate_digest t c'"'"' then Error ord_digest'
mutant "a stream into a stage that reads no symbols is accepted" 'if st.symbol = 0 && stream <> None then refuse ord_ir' 'if false && st.symbol = 0 && stream <> None then refuse ord_ir'
mutant "a walk is certified as a run of the symbols and the end" 'steps.(j) <- (if st.symbol = 0 then st.steps else' 'steps.(j) <- (if false then st.steps else'
run_mutants
[ "$failures" = 0 ] && echo "PASS weave-composition-v1" || { echo "FAIL weave-composition-v1: $failures"; exit 1; }
