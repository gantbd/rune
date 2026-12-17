#!/bin/sh
# Scry admission is complete (the rule of the owner, 2026-12-10): once Scry admits a .rune to .rune.ir there are no downstream surprises on the language side. The corpus is the
# one of the machine-data Weave suite (weave_data_gen: lawful machines whose scrutinees tile exactly, and machines with one fault) and its independent oracle
# (weave_data_oracle.refusal, which says whether Weave must refuse and why). Every machine that the oracle refuses for a language reason must be refused by `rune scry`, none that the
# oracle admits may be, and every machine that Scry admits is admitted by Weave. Scry reads the closed catalogue that the toolchain carries, so an atom that it does not know, or whose widths or arity differ from its entry, is refused here; the exception list
# (CATALOGUE) is empty, must be exactly the faults that are still admitted, and only shrinks.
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

suite() { # QUIET: 1 is the fail-fast run of the mutants (fewer machines)
  # the report is total: the cases of the corpus that list several faults (a mutant that cuts the report, or hides a fault behind another, must fail here)
  CORPUS_FILTER=total-report sh "$here/run_refusal_corpus_v1_tests.sh" --suite >/dev/null 2>&1 || { echo "  FAIL the total report of the corpus" >&2; return 1; }
  python3 - "$rune" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, re, random, subprocess, shutil, collections
rune, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import data_fixtures as f, weave_data_gen as g, weave_data_oracle as o
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
def run(*a): return subprocess.run(list(a), capture_output=True, timeout=120)
def cfg(name):
    out = os.path.join(work, name + '.ir')
    run(rune, 'scry', os.path.join(here, '..', '..', '..', 'fsm', name), '-o', out)
    return out
CAT, REC = cfg('rune-lowering-catalogue-v1.config.rune'), cfg('rune-atom-receipts-v1.config.rune')
o.configure(open(CAT).read(), open(REC).read())
def scry(spec, tag):
    src = os.path.join(work, tag + '.rune'); ir = src + '.ir'
    open(src, 'w').write(f.source(spec))
    if os.path.exists(ir): os.remove(ir)
    return ir if run(rune, 'scry', src, '-o', ir).returncode == 0 else None
def weave(ir):
    obj = ir[:-len('.ir')] + '.obj'
    if os.path.exists(obj): os.remove(obj)
    return run(rune, 'weave', '--profile', 'machine-data-v1', '--entry', 'data-demo', '--catalogue', CAT, '--receipts', REC, ir, '-o', obj).returncode == 0
def why_scry(tag):
    shutil.copy(os.path.join(work, tag + '.rune'), os.environ.get('SCRY_KEEP', os.devnull) + f'.{abs(hash(open(os.path.join(work, tag + ".rune")).read())) % 10000}.rune') if os.environ.get('SCRY_KEEP') else None
    p = subprocess.run([os.path.join(os.path.dirname(rune), '..', 'scry.exe'), os.path.join(work, tag + '.rune')], capture_output=True, text=True, errors='replace')
    return (p.stderr or p.stdout).strip().splitlines()[0][:230] if (p.stderr or p.stdout).strip() else '?'
# faults that still need what Scry does not see: the named exceptions (none: the signature of an atom is read from the pinned catalogue)
CATALOGUE = set()
def language_refusal(spec):
    """the oracle of the Weave suite, and the two checks of the language that Scry owns and that oracle does not model: a literal above its component, a state that no path reaches"""
    why = o.refusal(spec)
    if why is not None: return why
    comps = dict(spec['comps'])
    for e in spec['edges']:
        for c, ex in e['nexts']:
            if ex[0] == 'lit' and comps[c][0] == 'u' and int(ex[1]) > o.top(comps[c]): return 'literal range'
    seen, todo = {spec['states'][0]}, [spec['states'][0]]
    while todo:
        x = todo.pop()
        for e in spec['edges']:
            if e['frm'] == x and e['to'] not in seen: seen.add(e['to']); todo.append(e['to'])
    if len(seen) != len(spec['states']): return 'unreachable'
    if len(spec['comps']) > 65535: return 'components'
    return None
rng = random.Random(20261210)
CASES = 150 if quiet == '1' else 600
kinds = collections.defaultdict(lambda: [0, 0])   # fault -> [machines, admitted by Scry]
lawful = admitted_faults = 0
for case in range(CASES):
    small = case % 3 != 0
    spec = g.lawful(rng, small=small)
    if case % 3 == 1 and small: spec = g.with_atoms(rng, spec)
    if case % 3 == 2 and small: spec = g.with_words(rng, spec)
    fault = None
    if case >= CASES // 3:
        if case % 15 == 0:
            spec = __import__('copy').deepcopy(spec); spec['edges'][0]['output'] = [('lit', '7')] * 33; fault = 'output-bound'
        else: spec, fault = g.with_fault(rng, spec)
        if fault is None: continue
    why = language_refusal(spec)
    ir = scry(spec, 'm')
    if fault is None:
        if why is not None: continue
        lawful += 1
        if ir is None: note(f'case {case}: Scry refused a lawful machine: ' + why_scry('m')); continue
        if not weave(ir): note(f'case {case}: Scry admitted a lawful machine that Weave refused')
        continue
    kinds[fault][0] += 1
    if why is None:
        if ir is None: note(f'case {case} fault {fault}: Scry refused a machine that the oracle admits: ' + why_scry('m'))
        continue
    if ir is not None:
        kinds[fault][1] += 1
        if weave(ir): note(f'case {case} fault {fault}: the oracle refuses ({why}) and both Scry and Weave admitted')
# ---- the hand made corpus: one machine for each rule, lawful and faulty, with the verdict stated (this also holds the oracle to account)
def base(**ov):
    sp = dict(comps=[('x', ('u', 8))], states=['s0', 's1', 's2'], input=1, edges=[
        dict(frm='s0', to='s1', nexts=[('x', ('symbol',))], onvalue=None, label=('any',)),
        dict(frm='s0', to='s2', nexts=[], onvalue=None, label=('end',)),
        dict(frm='s1', to='s0', nexts=[], onvalue=('x', ('range', '0', '255')), label=None)])
    sp.update(ov); return sp
def edge(frm, to, **k): d = dict(frm=frm, to=to, nexts=[], onvalue=None, label=None); d.update(k); return d
def with_edges(sp, edges, states=None):
    sp = dict(sp); sp['edges'] = edges
    if states: sp['states'] = states
    return sp
rd = [edge('s0', 's1', nexts=[('x', ('symbol',))], label=('any',)), edge('s0', 's2', label=('end',))]
hand = []   # (name, spec, refused, weave)  weave: Weave is run on an admitted machine
hand.append(('a lawful reading machine', base(), False, True))
hand.append(('a gap in a tiling', with_edges(base(), rd + [edge('s1', 's0', onvalue=('x', ('range', '0', '254')))]), True, True))
hand.append(('two edges for one value', with_edges(base(), rd + [edge('s1', 's0', onvalue=('x', ('range', '0', '200'))), edge('s1', 's3', onvalue=('x', ('range', '100', '255')))], ['s0', 's1', 's2', 's3']), True, True))
hand.append(('a cycle of three compute edges', with_edges(base(), rd + [edge('s1', 's3'), edge('s3', 's4'), edge('s4', 's1')], ['s0', 's1', 's2', 's3', 's4']), True, True))
hand.append(('an edge from a state to itself', with_edges(base(), rd + [edge('s1', 's1')]), True, True))
hand.append(('a cycle through a scrutinised state', with_edges(base(), rd + [edge('s1', 's3', onvalue=('x', ('range', '0', '127'))), edge('s1', 's4', onvalue=('x', ('range', '128', '255'))), edge('s3', 's1')], ['s0', 's1', 's2', 's3', 's4']), True, True))
hand.append(('two unconditional edges from a state', with_edges(base(), rd + [edge('s1', 's0'), edge('s1', 's2')]), True, True))
hand.append(('two end edges', with_edges(base(), rd + [edge('s0', 's1', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))]), True, True))
hand.append(('a reading state with no symbol edge', with_edges(base(), [edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255'))), edge('s2', 's1')]), True, True))
hand.append(('32 output bytes', with_edges(base(), rd + [edge('s1', 's0', onvalue=('x', ('range', '0', '255')), output=[('lit', '7')] * 32)]), False, True))
hand.append(('33 output bytes', with_edges(base(), rd + [edge('s1', 's0', onvalue=('x', ('range', '0', '255')), output=[('lit', '7')] * 33)]), True, True))
hand.append(('a symbol of 8 bytes', with_edges(base(input=8, comps=[('x', ('u', 8))]), [edge('s0', 's1', label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))]), False, True))
hand.append(('a symbol of 9 bytes', with_edges(base(input=9, comps=[('x', ('u', 8))]), [edge('s0', 's1', label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))]), True, True))
hand.append(('a literal narrower than the symbol', with_edges(base(input=2), [edge('s0', 's1', label=('lit', 1, '00')), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))]), True, True))
lit256 = [edge('s0', 's1', label=('lit', 1, f'{i:02x}')) for i in range(256)]
tail = [edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))]
hand.append(('256 literals cover a byte', with_edges(base(), lit256 + tail), False, True))
hand.append(('255 literals leave a gap', with_edges(base(), lit256[:255] + tail), True, True))
hand.append(('a literal twice and another missing', with_edges(base(), lit256[:255] + [edge('s0', 's1', label=('lit', 1, '00'))] + tail), True, True))
hand.append(('255 literals of a byte and an empty one make 256 values', with_edges(base(), lit256[:255] + [edge('s0', 's1', label=('lit', 0, ''))] + tail), True, True))
hand.append(('a u64 tiled in two ranges', with_edges(base(comps=[('x', ('u', 64))]), rd[:0] + [edge('s0', 's1', label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '9223372036854775807'))), edge('s1', 's2', onvalue=('x', ('range', '9223372036854775808', '18446744073709551615')))]), False, True))
hand.append(('a u64 without its top value', with_edges(base(comps=[('x', ('u', 64))]), [edge('s0', 's1', label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '9223372036854775807'))), edge('s1', 's2', onvalue=('x', ('range', '9223372036854775808', '18446744073709551614')))]), True, True))
en = ('enum', ['red', 'green', 'blue'])
hand.append(('an enum tiled by sets', with_edges(base(comps=[('x', en)]), [edge('s0', 's1', label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('set', ['red', 'blue']))), edge('s1', 's2', onvalue=('x', ('set', ['green'])))]), False, True))
hand.append(('an enum with a member left out', with_edges(base(comps=[('x', en)]), [edge('s0', 's1', label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('set', ['red', 'blue'])))]), True, True))
vb = [(f'vb{i}', ('u', 8)) for i in range(4)] + [('w', ('u', 32)), ('big', ('u', 32))]
def viewed(names): return with_edges(base(comps=vb + [('x', ('u', 8))]), [edge('s0', 's1', nexts=[('w', ('atom', 'add32', [('view', names), ('lit', '1')]))], label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))])
hand.append(('a view of four distinct bytes', viewed(['vb0', 'vb1', 'vb2', 'vb3']), False, True))
hand.append(('a view that repeats a byte', viewed(['vb0', 'vb1', 'vb2', 'vb2']), True, True))
hand.append(('a view of a component that is not a byte', viewed(['vb0', 'vb1', 'vb2', 'big']), True, True))
hand.append(('65535 components', base(comps=[('x', ('u', 8))] + [(f'z{i}', ('u', 0)) for i in range(65534)]), False, False))
hand.append(('65536 components', base(comps=[('x', ('u', 8))] + [(f'z{i}', ('u', 0)) for i in range(65535)]), True, False))
hand.append(('a product of exactly 1048576 bits', base(comps=[('x', ('u', 8))] + [(f'w{i}', ('u', 64)) for i in range(16383)] + [('z', ('u', 56))]), False, False))
hand.append(('a product of 1048577 bits', base(comps=[('x', ('u', 8))] + [(f'w{i}', ('u', 64)) for i in range(16383)] + [('z', ('u', 57))]), True, False))
hand.append(('a literal above a zero width component', with_edges(base(comps=[('x', ('u', 8)), ('z', ('u', 0))]), [edge('s0', 's1', nexts=[('z', ('lit', '1'))], label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))]), True, True))
hand.append(('a state that no path reaches', with_edges(base(), rd + [edge('s1', 's0', onvalue=('x', ('range', '0', '255'))), edge('s3', 's0')], ['s0', 's1', 's2', 's3']), True, True))
hand.append(('an atom whose operand has the wrong width (the result is wider than its component)', with_edges(base(comps=[('x', ('u', 8)), ('y', ('u', 32))]), [edge('s0', 's1', nexts=[('x', ('atom', 'add32', [('old', 'y'), ('lit', '1')]))], label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))]), True, True))
def atomed(nexts, comps=None, inp=1):
    sp = base(comps=comps or [('x', ('u', 8)), ('w', ('u', 32))], input=inp)
    return with_edges(sp, [edge('s0', 's1', nexts=nexts, label=('any',)), edge('s0', 's2', label=('end',)), edge('s1', 's0', onvalue=('x', ('range', '0', '255')))])
hand.append(('an atom the catalogue does not know', atomed([('w', ('atom', 'nosuch', [('lit', '1')]))]), True, True))
hand.append(('an atom of two results', atomed([('w', ('atom', 'add16c', [('lit', '1'), ('lit', '2'), ('lit', '0')]))], [('x', ('u', 8)), ('w', ('u', 16))]), True, True))
hand.append(('an atom with one operand too few', atomed([('w', ('atom', 'add32', [('lit', '1')]))]), True, True))
hand.append(('an atom with a literal above its operand', atomed([('w', ('atom', 'add32', [('lit', '4294967296'), ('lit', '1')]))]), True, True))
hand.append(('an atom with a copy of the wrong width', atomed([('w', ('atom', 'add32', [('old', 'x'), ('lit', '1')]))]), True, True))
hand.append(('an atom reading a symbol of the wrong width', atomed([('w', ('atom', 'add32', [('symbol',), ('lit', '1')]))]), True, True))
hand.append(('an atom reading the symbol of a machine without input', with_edges(base(input=None, comps=[('x', ('u', 8)), ('w', ('u', 32))]), [edge('s0', 's1', nexts=[('w', ('atom', 'add32', [('symbol',), ('lit', '1')]))])], ['s0', 's1']), True, True))
hand.append(('a view read as a one bit operand', atomed([('b', ('atom', 'and1', [('view', ['vb0', 'vb1', 'vb2', 'vb3']), ('lit', '1')]))], vb + [('x', ('u', 8)), ('b', ('u', 1))]), True, True))
hand.append(('an atom of its signature', atomed([('w', ('atom', 'add32', [('lit', '4294967295'), ('lit', '1')]))]), False, True))
# the rule and the subject that the front door names for the first refusal: a closed rule name and the 1-based position of a state or an edge in the source
LOCATE = {
 'a gap in a tiling': ('tiling-gap;state=2', ['255', '8']), 'two edges for one value': ('tiling-overlap;state=2', ['100']),
 'a cycle of three compute edges': ('compute-cycle;state=2', []), 'an edge from a state to itself': ('compute-cycle;state=2', []),
 'a cycle through a scrutinised state': ('compute-cycle;state=2', []), 'two unconditional edges from a state': ('state-needs-scrutinee;state=2', ['2']),
 'two end edges': ('state-two-ends;state=1', ['2']), 'a reading state with no symbol edge': ('state-no-symbol-edge;state=1', []),
 '33 output bytes': ('edge-output-bound;edge=3', ['33', '32']), 'a symbol of 9 bytes': ('symbol-width;machine=0', ['9', '8']),
 'a literal narrower than the symbol': ('symbol-literal-narrow;state=1', ['2']), '255 literals leave a gap': ('tiling-gap;state=1', ['255', '8']),
 'a literal twice and another missing': ('tiling-overlap;state=1', ['0']), '255 literals of a byte and an empty one make 256 values': ('symbol-literal-narrow;state=1', ['1']),
 'a u64 without its top value': ('tiling-gap;state=2', ['18446744073709551615', '64']), 'an enum with a member left out': ('tiling-gap;state=2', ['1', '2']),
 'an atom whose operand has the wrong width (the result is wider than its component)': ('atom-result-width;edge=1', ['32', '8']),
 'an atom the catalogue does not know': ('atom-unknown;edge=1', []), 'an atom of two results': ('atom-no-fixed-signature;edge=1', ['2']),
 'an atom with one operand too few': ('atom-arity;edge=1', ['1', '2']), 'an atom with a literal above its operand': ('atom-operand-width;edge=1', ['1', '32']),
 'an atom with a copy of the wrong width': ('atom-operand-width;edge=1', ['1', '32']), 'an atom reading a symbol of the wrong width': ('atom-operand-width;edge=1', ['1', '32']),
 'an atom reading the symbol of a machine without input': ('symbol-no-input;edge=1', []), 'a view read as a one bit operand': ('atom-operand-width;edge=1', ['1', '1']),
 'a view that repeats a byte': ('view-distinct;edge=1', []), 'a view of a component that is not a byte': ('view-width;edge=1', []),
 '65536 components': ('component-count;machine=0', ['65536', '65535']), 'a product of 1048577 bits': ('width-product;machine=0', ['1048577', '1048576']),
}
# the teaching table, read here independently of the code that renders it
import glob
TEACH = dict(e for t in sorted(glob.glob(os.path.join(here, '..', 'teaching', 'rune-refusal-teaching-*.grounding.rune'))) for e in re.findall(r'\(entry (\S+) guidance "(.*)"\)', open(t).read()))
def teach(rule, facts):
    t = TEACH[rule]
    for k, v in enumerate(facts, 1): t = t.replace('{%d}' % k, v)
    return t
def located(sp):
    src = os.path.join(work, 'h.rune')
    p = run(rune, 'scry', src, '-o', src + '.ir')
    lines = p.stderr.decode('utf-8', 'replace').strip().split('\n')
    head = lines[0].split(';phase=5;', 1)[1] if ';phase=5;' in lines[0] else lines[0]
    rest = lines[1:]
    cut = next((k for k, l in enumerate(rest) if l.startswith('rune scry also: ') or l.startswith('rune scry follows: ')), len(rest))
    return head, '\n'.join(rest[:cut])   # the text of the first refusal; the faults after it are the lines that follow
for i, (name, sp, refused, wv) in enumerate(hand):
    want_refusal = language_refusal(sp) is not None
    ir = scry(sp, 'h')
    if refused == 'catalogue':
        if ir is None: note(f'{name}: Scry refused, so the exception for the catalogue is stale')
        elif weave(ir): note(f'{name}: the catalogue exception is a machine that Weave admits')
        continue
    if want_refusal != refused: note(f'{name}: the oracle says {language_refusal(sp)!r} but the corpus says refused={refused}'); continue
    if refused and ir is not None: note(f'{name}: Scry admitted a machine that Weave must refuse ({language_refusal(sp)})'); continue
    if refused and name in LOCATE:
        subject, facts = LOCATE[name]
        head, text = located(sp)
        m = re.fullmatch(r'rule=([a-z-]+;[a-z]+=\d+);line=(\d+);col=(\d+)', head)
        if not m or m.group(1) != subject: note(f'{name}: the refusal names {head!r}, expected rule={subject}')
        elif text != teach(subject.split(';')[0], facts): note(f'{name}: the text is {text!r}, expected {teach(subject.split(";")[0], facts)!r}')
    elif refused and name not in ('a literal above a zero width component', 'a state that no path reaches'): note(f'{name}: no located expectation')
    if not refused:
        if ir is None: note(f'{name}: Scry refused a lawful machine: ' + why_scry('h')); continue
        if wv and not weave(ir): note(f'{name}: Scry admitted a lawful machine that Weave refused')
if quiet != '1': print(f'    the hand made corpus: {len(hand)} machines, {sum(1 for h in hand if h[2] is True)} refused, {sum(1 for h in hand if h[2] is False)} lawful, ')
if quiet != '1':
    for k, (n, a) in sorted(kinds.items()):
        print(f'    {k:26s} {n:4d} machines, {a:4d} admitted by Scry' + ('  (catalogue)' if k in CATALOGUE else ''))
for k, (n, a) in sorted(kinds.items()):
    if k in CATALOGUE:
        if n and a == 0: note(f'{k} is refused by Scry now: remove it from the catalogue exceptions')
    elif a: note(f'{k}: Scry admitted {a} of {n} machines that Weave refuses for a language reason')
if lawful < 40 and not os.environ.get('MUTANT_CHILD'): note(f'too few lawful machines: {lawful}')
if quiet != '1': print(f'  {lawful} lawful machines admitted by Scry and Weave; {sum(n for n, a in kinds.values())} faulty machines in {len(kinds)} kinds')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/scry.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS Scry admits what Weave admits and refuses what Weave must refuse for a language reason"; else fail "the Scry admission suite"; fi; fi
mutant "the front door drops the rule and the subject" '  | Some (located, text) ->
    Printf.sprintf "rune scry refused: ordinal=%d;detail=%d;phase=%d;%s\n%s\n" ordinal detail phase located text' '  | Some (_, text) ->
    Printf.sprintf "rune scry refused: ordinal=%d;detail=%d;phase=%d\n%s\n" ordinal detail phase text'
mutant "the front door drops the teaching text" '  | Some (located, text) ->
    Printf.sprintf "rune scry refused: ordinal=%d;detail=%d;phase=%d;%s\n%s\n" ordinal detail phase located text' '  | Some (located, _) ->
    Printf.sprintf "rune scry refused: ordinal=%d;detail=%d;phase=%d;%s\n" ordinal detail phase located'
mutant "the atom taxonomy reports only the first atom of a wrong class" '  walk Identifier sexp;
  if !found <> [] then refuse_rules !found;' '  walk Identifier sexp;
  if !found <> [] then refuse_rules [ List.hd !found ];'
mutant "the generator stops at the first fault it meets" '      with Refuse r -> note r; [])' '      with Refuse r -> note r; raise (Refuse r))' 1 src/ocaml/rune_expand.ml
mutant "an edge whose label is refused is tiled as if it were sound" 'let outs = List.filter (fun (e : n_edge) -> not (List.mem (edge_ix e) label_blocked)) all_outs in' 'let outs = List.filter (fun (_ : n_edge) -> ignore label_blocked; true) all_outs in'
mutant "a fault of what an edge writes keeps its state out of the tiling" 'if not (List.mem (state_ix st.n_name) blocked_states) && outs <> [] then' 'if not (List.mem (state_ix st.n_name) blocked_states || List.exists (fun (e : n_edge) -> List.mem (edge_ix e) blocked_edges) outs) && outs <> [] then'
mutant "a gap beside a refused label is a gap of its own" 'else if r.Data_admission.rule = "tiling-gap" then { r with Data_admission.rule = "tiling-gap-open" }' 'else if r.Data_admission.rule = "tiling-gap" then r'
mutant "the report lists only the first fault" 'more_rules := List.map (fun ((rule' 'more_rules := List.filteri (fun _ _ -> false) @@ List.map (fun ((rule'
mutant "a cascade is reported as a root" 'let roots = List.filter (fun (r, _, _, _, _, _) -> after r = []) faults in' 'let roots = List.filter (fun (_, _, _, _, _, _) -> true) faults in'
mutant "no fault follows from another" 'let causes_of rule = try List.assoc rule causes with Not_found -> []' 'let causes_of rule = ignore rule; []' 1 src/ocaml/teaching/refusal_teaching.ml
mutant "the data admission waits for every other fault" '(("state-unreachable" | "rosetta-incomplete" | "signal-unused"), _, _, _, _) -> ()' '(("state-unreachable" | "rosetta-incomplete" | "signal-unused"), _, _, _, _) -> incr seen_errors'
mutant "a slot is rendered one fact late" 'Buffer.add_string b (List.nth facts (Char.code text.[i + 1] - Char.code '"'"'1'"'"'));' 'Buffer.add_string b (List.nth facts ((Char.code text.[i + 1] - Char.code '"'"'1'"'"' + 1) mod (List.length facts)));' 1 src/ocaml/teaching/refusal_teaching.ml
mutant "a gap names the wrong value" 'let gap e = add { rule = "tiling-gap"; kind = "state"; ix = state; facts = [ u e;' 'let gap e = add { rule = "tiling-gap"; kind = "state"; ix = state; facts = [ u (Int64.add e 1L);' 1 src/ocaml/admission/data_admission.ml
mutant "a state is located one place late" 'if s.n_name = name then i else go (i + 1) r in go 1 states' 'if s.n_name = name then i + 1 else go (i + 1) r in go 1 states'
mutant "an edge is located one place late" 'let ix = i + 1 in
      List.iter
        (fun (w, src) ->
          match src with' 'let ix = i + 2 in
      List.iter
        (fun (w, src) ->
          match src with' 1 src/ocaml/admission/data_admission.ml
mutant "more than 65535 components are admitted" 'if n > max_components then refuse' 'if n > max_components + 1 then refuse' 1 src/ocaml/admission/data_admission.ml
mutant "a product of 1048577 bits is admitted" 'else if total > max_width_bits then' 'else if total > max_width_bits + 1 then' 1 src/ocaml/admission/data_admission.ml
mutant "a symbol of 9 bytes is admitted" 'Some w when w > max_symbol_bytes ->' 'Some w when w > max_symbol_bytes + 1 ->' 1 src/ocaml/admission/data_admission.ml
mutant "an edge of 33 output bytes is admitted" 'nbytes e > max_output then' 'nbytes e > max_output + 1 then' 1 src/ocaml/admission/data_admission.ml
mutant "a view that repeats a component is admitted" '<> Array.length cs then fail "view-distinct"' '< Array.length cs - 1 then fail "view-distinct"' 1 src/ocaml/admission/data_admission.ml
mutant "a view of a component that is not a byte is admitted" 'Array.exists (fun c -> comps.(c) <> U 8) cs' 'Array.exists (fun c -> comps.(c) <> U 7) cs' 1 src/ocaml/admission/data_admission.ml
mutant "an atom of two results is admitted" '| Atom { sg = No_fixed_signature n; _ } -> fail "atom-no-fixed-signature" ix [ si n ]' '| Atom { sg = No_fixed_signature _; _ } -> ()' 1 src/ocaml/admission/data_admission.ml
mutant "an unknown atom is admitted" '| Atom { sg = Unknown; _ } -> fail "atom-unknown" ix []' '| Atom { sg = Unknown; _ } -> ()' 1 src/ocaml/admission/data_admission.ml
mutant "an atom with too few operands is admitted" 'if given <> want then fail "atom-arity"' 'if given > want then fail "atom-arity"' 1 src/ocaml/admission/data_admission.ml
mutant "an atom result wider than its component is admitted" 'if comps.(w) <> U out then fail' 'if false && comps.(w) <> U out then fail' 1 src/ocaml/admission/data_admission.ml
mutant "a literal operand above its width is admitted" 'if ucmp v (max_value (U width)) > 0 then bad ()' 'if ucmp v (max_value (U width)) > 1 then bad ()' 1 src/ocaml/admission/data_admission.ml
mutant "a copy operand of the wrong width is admitted" 'Op_copy c -> if comps.(c) <> U width then bad ()' 'Op_copy c -> if false && comps.(c) <> U width then bad ()' 1 src/ocaml/admission/data_admission.ml
mutant "a symbol operand of the wrong width is admitted" '| Some sw -> if 8 * sw <> width then bad ())' '| Some sw -> if false && 8 * sw <> width then bad ())' 1 src/ocaml/admission/data_admission.ml
mutant "a symbol operand without input is admitted" 'None -> fail "symbol-no-input" ix []
                         | Some sw -> if 8 * sw' 'None -> ()
                         | Some sw -> if 8 * sw' 1 src/ocaml/admission/data_admission.ml
mutant "a view read at a width other than 32 is admitted" 'else if width <> 32 then bad ())' 'else if false then bad ())' 1 src/ocaml/admission/data_admission.ml
mutant "the pinned catalogue gives no signature" '[ Some o ], true -> Data_admission.Sig' '[ Some o ], false -> Data_admission.Sig' 1 src/ocaml/atoms/atom_pinned.ml
mutant "two end edges are admitted" '(if ends > 1 then [ { rule = "state-two-ends"' '(if ends > 2 then [ { rule = "state-two-ends"' 1 src/ocaml/admission/data_admission.ml
mutant "a reading state with no symbol edge is admitted" '@ (if symbols = [] then [ { rule = "state-no-symbol-edge"' '@ (if false then [ { rule = "state-no-symbol-edge"' 1 src/ocaml/admission/data_admission.ml
mutant "a symbol literal narrower than the symbol is admitted" 'let narrow = List.exists (fun b -> String.length b < width) lits in' 'let narrow = List.exists (fun b -> String.length b < width - 1) lits in'
mutant "255 literals are taken to cover a byte" 'Int64.sub (Int64.shift_left 1L (8 * w)) 1L' 'Int64.sub (Int64.shift_left 1L (8 * w)) 2L' 1 src/ocaml/admission/data_admission.ml
mutant "a gap between two cases is admitted" 'if ucmp lo e > 0 then gap e;' 'if false then gap e;' 1 src/ocaml/admission/data_admission.ml
mutant "two edges for one value are admitted" 'if ucmp lo e < 0 then (overlap lo; sweep (after e hi) rest)' 'if false then (overlap lo; sweep (after e hi) rest)' 1 src/ocaml/admission/data_admission.ml
mutant "a gap at the top of a range is admitted" '| [] -> (match expected with None -> () | Some e -> gap e)' '| [] -> (match expected with None -> () | Some _ -> ())' 1 src/ocaml/admission/data_admission.ml
mutant "two edges with no scrutinee are admitted" 'else if List.length outs > 1 && not open_ then err "state-needs-scrutinee"' 'else if List.length outs > 2 && not open_ then err "state-needs-scrutinee"'
mutant "a cycle of edges that read no symbol is admitted" 'if settled = n then Ok (List.rev !order)' 'if true then Ok (List.rev !order)' 1 src/ocaml/admission/data_admission.ml
mutant "an edge that reads a symbol counts as a compute edge" 'if Hashtbl.mem reading_t e.e_from || s = 0 || d = 0 then None' 'if s = 0 || d = 0 then None'
mutant "the admission is never run" 'if !seen_errors = 0 then data_admission ~blocked_edges:!blocked_edges ~label_blocked:!label_blocked ~blocked_states:!blocked_states n n.n_body add' 'if false then data_admission ~blocked_edges:!blocked_edges ~label_blocked:!label_blocked ~blocked_states:!blocked_states n n.n_body add'
mutant "the roots after the first are left in the order of the checks" 'let roots = match roots with first :: rest -> first :: by_position rest | [] -> [] in' 'let roots = match roots with first :: rest -> first :: rest | [] -> [] in'
mutant "the cascades are left in the order of the checks" 'let cascades = by_position cascades in' 'let cascades = cascades in'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS scry-admission-v1"
