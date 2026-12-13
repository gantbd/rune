#!/bin/sh
# The refusals of the data forms of machine-data-v1 name their rule, subject, facts and teaching text (design: fsm/rune-scry-refusal-teaching-v1). The base is one lawful machine; every case changes it by one mistake
# that an author makes and states the rule, the subject (a 1-based position of an edge, a state or a component) and the integer facts that the front door must print, with the exact text of the entry of the teaching
# table, read here independently of the code that renders it. The first refusal is the exact one (L10), so each case holds one mistake.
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

suite() {
  python3 - "$rune" "$tmp/w" "$here" "$1" <<'PY'
import sys, os, re, subprocess, shutil
rune, work, here, quiet = sys.argv[1:]
sys.path.insert(0, here)
import data_fixtures as f
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)
TEACH = dict(re.findall(r'\(entry (\S+) guidance "(.*)"\)', open(os.path.join(here, '..', 'teaching', 'rune-refusal-teaching-machine-data-v1.grounding.rune')).read()))
def teach(rule, facts):
    t = TEACH[rule]
    for k, v in enumerate(facts, 1): t = t.replace('{%d}' % k, v)
    return t
def edge(frm, to, **k): d = dict(frm=frm, to=to, nexts=[], onvalue=None, label=None); d.update(k); return d
def base():
    return dict(comps=[('x', ('u', 8)), ('w', ('u', 32)), ('e', ('enum', ['red', 'green']))], states=['s0', 's1', 's2'], input=1, edges=[
        edge('s0', 's1', nexts=[('x', ('symbol',)), ('w', ('atom', 'add32', [('old', 'w'), ('lit', '1')]))], label=('any',)),
        edge('s0', 's2', label=('end',)),
        edge('s1', 's0', onvalue=('x', ('range', '0', '255')))])
def refusal(src):
    p = os.path.join(work, 'c.rune')
    open(p, 'w').write(src)
    r = subprocess.run([rune, 'scry', p, '-o', p + '.ir'], capture_output=True)
    if r.returncode == 0: return None
    lines = r.stderr.decode('utf-8', 'replace').strip().split('\n')
    return lines[0], '\n'.join(lines[1:])
src0_text = f.source(base())
lawful = refusal(f.source(base()))
if lawful is not None: note(f'the base machine is refused: {lawful}')
E1 = '(next x (symbol)) (next w (atom add32 (old w) 1))'
cases = []   # name, spec or (old, new) pairs on the source, rule, subject, facts
def text(name, subs, rule, subject, facts=()): cases.append((name, ('text', subs), rule, subject, list(facts)))
def spec(name, sp, rule, subject, facts=()): cases.append((name, ('spec', sp), rule, subject, list(facts)))
text('a component named as a state', [('(component e (enum red green))', '(component s1 (enum red green))')], 'component-name-clash', 'component=3')
text('a write to an undeclared component', [('(next x (symbol))', '(next q (symbol))')], 'component-undeclared', 'edge=1')
text('a symbol on an edge with no label', [('(on-value x (range 0 255))', '(next w (atom add32 (old w) (symbol))) (on-value x (range 0 255))')], 'symbol-unlabelled', 'edge=3')
text('a symbol of 9 bytes read as one value', [('(bytes 1)', '(bytes 9)'), ('(on-symbol 2)', '(on-symbol 10)')], 'symbol-read-wide', 'edge=1', ['9'])
text('an operand that is a bare word', [('(old w) 1)', '(old w) one)')], 'operand-word', 'edge=1')
text('an atom nested in an atom', [('(old w) 1)', '(old w) (atom add32 (old w) 1))')], 'operand-nested-atom', 'edge=1')
text('an operand of no known form', [('(old w) 1)', '(old w) (foo))')], 'operand-shape', 'edge=1')
text('a component written twice', [('(next x (symbol))', '(next x (symbol)) (next x 3)')], 'component-written-twice', 'edge=1')
text('a literal above its component', [('(next x (symbol))', '(next x 256)')], 'literal-out-of-range', 'edge=1', ['8'])
text('an explicit keep', [('(next x (symbol))', '(next x (old x))')], 'explicit-keep', 'edge=1')
text('a copy between two types', [('(next x (symbol))', '(next x (old w))')], 'copy-type-mismatch', 'edge=1')
text('an atom with a numeric name', [('(atom add32 (old w) 1)', '(atom 7 (old w) 1)')], 'atom-name-numeric', 'edge=1')
text('an atom with no operand', [('(atom add32 (old w) 1)', '(atom add32)')], 'atom-no-operand', 'edge=1')
text('a symbol of one byte into a component of 16 bits', [('(component x (u 8))', '(component x (u 16))')], 'symbol-write-width', 'edge=1', ['8'])
text('a write whose value is of no form', [('(next x (symbol))', '(next x (foo))')], 'write-value-shape', 'edge=1')
text('a write with no value', [('(next x (symbol))', '(next x)')], 'write-shape', 'edge=1')
text('an empty output', [(E1, E1 + ' (output)')], 'output-empty', 'edge=1')
text('an output byte above 255', [(E1, E1 + ' (output 256)')], 'output-byte-shape', 'edge=1')
text('an output of a component of 32 bits', [(E1, E1 + ' (output (old w))')], 'output-old-width', 'edge=1')
text('an output of a symbol of two bytes', [('(bytes 1)', '(bytes 2)'), ('(on-symbol 2)', '(on-symbol 3)'), ('(next x (symbol)) ', ''), (E1.split(' ', 3)[3] if False else '(next w (atom add32 (old w) 1))', '(next w (atom add32 (old w) 1)) (output (symbol))')], 'output-symbol-width', 'edge=1')
text('an output byte outside its component', [(E1, E1 + ' (output (byte 4 w))')], 'output-byte-outside', 'edge=1')
text('an output byte of an enum', [(E1, E1 + ' (output (byte 0 e))')], 'output-byte-component', 'edge=1')
text('an input label with a scrutinee', [(E1, E1 + ' (on-value x (range 0 255))')], 'scrutinee-twice', 'edge=1')
text('a set of no value', [('(range 0 255)', '(set)')], 'set-shape', 'edge=3')
text('a set above its component', [('(range 0 255)', '(set 256)')], 'set-outside', 'edge=3', ['8'])
text('a set that repeats a value', [('(range 0 255)', '(set 1 1)')], 'set-repeat', 'edge=3')
text('a range above its component', [('(range 0 255)', '(range 0 256)')], 'range-outside', 'edge=3', ['8'])
text('a range with its bounds swapped', [('(range 0 255)', '(range 5 2)')], 'range-order', 'edge=3')
text('a range over an enum', [('(on-value x (range 0 255))', '(on-value e (range 0 1))')], 'enum-range', 'edge=3')
text('a scrutinee of no form', [('(on-value x (range 0 255))', '(on-value x 5)')], 'scrutinee-shape', 'edge=3')
# the forms that Scry reads before it checks the machine: the input declarations and the clauses of an edge (rules named while the form is read)
EDGE1 = '(edge (from s0) (to s1) '
text('no input-stream declaration', [('  (input-stream (vector 8 word))\n', '')], 'input-count', 'declaration=1', ['1', '0', '1'])
text('an input symbol with no width', [('(bytes 1)', '(bytes)')], 'input-symbol-shape', 'declaration=1')
text('an input stream of another type', [('(vector 8 word)', '(vector 8 other)')], 'input-stream-shape', 'declaration=2')
text('an input cost with no integer', [('(emit 1)', '(emit 1 2)')], 'input-cost-shape', 'declaration=3', ['4'])
text('an input cost that is not one plus the width', [('(on-symbol 2)', '(on-symbol 3)')], 'input-cost-witness', 'declaration=3', ['2'])
text('a symbol literal with no length', [('(on-symbol word any)', '(on-symbol word 00)')], 'literal-form', 'edge=1')
text('a symbol literal of the wrong digit count', [('(on-symbol word any)', '(on-symbol word 1:0)')], 'literal-digits', 'edge=1', ['1'])
text('an edge with no from', [(EDGE1, '(edge (to s1) ')], 'edge-no-from', 'edge=1')
text('an edge with no to', [(EDGE1, '(edge (from s0) ')], 'edge-no-to', 'edge=1')
text('an edge that invokes twice', [(EDGE1, EDGE1 + '(invoke a) (invoke b) ')], 'edge-invoke-repeat', 'edge=1', ['2'])
text('an edge that invokes nothing named', [(EDGE1, EDGE1 + '(invoke a b) ')], 'edge-invoke-shape', 'edge=1')
text('an edge with two input labels', [('(on-symbol word any)', '(on-symbol word any) (on-end)')], 'edge-label-twice', 'edge=1', ['2'])
text('an input label with no literal', [('(on-symbol word any)', '(on-symbol word)')], 'edge-on-symbol-shape', 'edge=1')
text('an end label with an argument', [('(on-end))', '(on-end x))')], 'edge-on-end-args', 'edge=2')
text('an edge with no rosetta', [('(rosetta (intent "edge 0")', '(sosetta (intent "edge 0")')], 'edge-no-rosetta', 'edge=1')
text('an empty precondition', [('(on-symbol word any)', '(on-symbol word any) (precondition "")')], 'edge-precondition-empty', 'edge=1')
text('a precondition of no form', [('(on-symbol word any)', '(on-symbol word any) (precondition x y)')], 'edge-precondition-shape', 'edge=1')
text('an edge with two cases clauses', [('(on-value x (range 0 255))', '(on-value x (range 0 255)) (on-value x (range 0 255))')], 'edge-on-value-twice', 'edge=3', ['2'])
text('an edge with two output clauses', [(E1, E1 + ' (output 1) (output 2)')], 'edge-output-twice', 'edge=1', ['2'])
# the structure of a machine and the closed grammar of its clauses (rules named while the machine is collected)
_i = src0_text.index('(rosetta (intent "state s0")'); _j = src0_text.index('\n', _i); ROS = src0_text[_i:_j - 1]
text('an initial state that is not declared', [('(initial s0)', '(initial zz)')], 'initial-undeclared', 'initial=1')
text('an edge from a state that is not declared', [(EDGE1, '(edge (from zz) (to s1) ')], 'edge-from-undeclared', 'edge=1')
text('an edge to a state that is not declared', [(EDGE1, '(edge (from s0) (to zz) ')], 'edge-to-undeclared', 'edge=1')
text('a gate on an edge of a machine that reads input', [(EDGE1, EDGE1 + '(gate gg) ')], 'input-edge-excludes', 'edge=1')
text('two states of one name', [('  (edge (from s0) (to s1) ', '  (state s1 ' + ROS + ')\n  (edge (from s0) (to s1) ')], 'name-duplicate', 'node=4')
text('two signals of one name', [('  (edge (from s0) (to s1) ', '  (signal sg ' + ROS + ')\n  (signal sg ' + ROS + ')\n  (edge (from s0) (to s1) '), (EDGE1, EDGE1 + '(emit sg) ')], 'signal-duplicate', 'signal=2')
text('an emit of a signal that is not declared', [(EDGE1, EDGE1 + '(emit zz) ')], 'emit-undeclared', 'edge=1')
text('a signal that no edge emits', [('  (edge (from s0) (to s1) ', '  (signal sg ' + ROS + ')\n  (edge (from s0) (to s1) ')], 'signal-unused', 'signal=1')
text('an input label of another type', [('(on-symbol word any)', '(on-symbol other any)')], 'label-type-mismatch', 'edge=1')
text('a symbol literal wider than the symbol', [('(on-symbol word any)', '(on-symbol word 2:0000)')], 'literal-too-wide', 'edge=1', ['1'])
text('a gate beside the input declarations', [('  (edge (from s0) (to s1) ', '  (gate g1 ' + ROS + ')\n  (edge (from s0) (to s1) ')], 'input-excludes-form', 'node=0')
IN = '(input-symbol word (bytes 1)) (input-stream (vector 8 word)) (input-cost (on-symbol 2) (on-end 1) (transition 1) (emit 1))'
def plain(inp, e0='', e1='', extra=''):
    return f'(machine plain {ROS} (initial s0) {IN if inp else ""} {extra} (state s0 {ROS}) (state s1 {ROS}) (edge (from s0) (to s1) {ROS} {e0}) (edge (from s1) (to s0) {ROS} {e1}))\n'
def src(name, source, rule, subject, facts=()): cases.append((name, ('src', source), rule, subject, list(facts)))
src('an edge through a gate that is not declared', plain(False, '(gate gg)'), 'edge-gate-undeclared', 'edge=1')
src('two conditions of one name', plain(False, extra='(condition c1 ' + ROS + ') (condition c1 ' + ROS + ')'), 'condition-duplicate', 'condition=2')
src('two relations of one name', plain(False, extra='(relation r1 ' + ROS + ' (walks depends-on) (bound well-founded)) (relation r1 ' + ROS + ' (walks depends-on) (bound well-founded))'), 'relation-duplicate', 'relation=2')
src('an input label on a machine that reads no input', plain(False, '(on-end)'), 'label-without-input', 'edge=1')
text('a clause that the grammar does not list', [('(initial s0)', '(initial s0) (frob x)')], 'unknown-clause', 'clause=3')
text('a clause that is not a list', [('(initial s0)', '(initial s0) plain')], 'clause-not-headed', 'clause=3')
text('a permitted verb that is not a verb kind', [('(initial s0)', '(initial s0) (permits frob)')], 'permits-verb-unknown', 'clause=1')
text('a permitted verb written twice', [('(initial s0)', '(initial s0) (permits read read)')], 'permits-verb-twice', 'clause=2')
text('a permitted verb that is a list', [('(initial s0)', '(initial s0) (permits (read))')], 'permits-not-atom', 'clause=1')
text('a state with no rosetta', [('(state s0 (rosetta', '(state s0 (sosetta')], 'rosetta-missing', 'node=0')
text('a rosetta with no intent', [('(state s0 (rosetta (intent "state s0")', '(state s0 (rosetta (intentt "state s0")')], 'rosetta-no-intent', 'node=0')
text('a rosetta that states one key twice', [('(outcomes "state s0") (who "the generator tests")', '(outcomes "state s0") (who "a") (who "b")')], 'rosetta-key-twice', 'clause=5')
text('a rosetta key with no value', [('(outcomes "state s0") (who "the generator tests")', '(outcomes "state s0") (who)')], 'rosetta-key-empty', 'clause=4')
text('a rosetta key of no kind', [('(outcomes "state s0") (who "the generator tests")', '(outcomes "state s0") (frob "x")')], 'rosetta-key-unknown', 'clause=4')
sp = base(); sp['edges'] = sp['edges'] + [edge('s1', 's2')]
spec('a state with edges with and without a case', sp, 'state-mixed-value', 'state=2')
sp = base(); sp['edges'] = sp['edges'][:2] + [edge('s1', 's0', label=('any',)), edge('s1', 's2', onvalue=('x', ('range', '0', '255')))]
spec('a state scrutinised by the symbol and a component', sp, 'state-mixed-scrutinee', 'state=2')
sp = base(); sp['edges'] = sp['edges'][:2] + [edge('s1', 's0', onvalue=('x', ('range', '0', '255'))), edge('s1', 's2', onvalue=('e', ('set', ['red', 'green'])))]
spec('a state with two scrutinised components', sp, 'state-two-components', 'state=2')
sp = base(); sp['edges'] = sp['edges'] + [edge('s0', 's1')]
spec('a reading state with an edge with no label', sp, 'state-mixed-label', 'state=1')
sp = base(); sp['edges'] = [sp['edges'][0], edge('s0', 's1', label=('lit', 1, '00'))] + sp['edges'][1:]
spec('an any edge beside a literal', sp, 'any-beside-symbol', 'state=1')
sp = base(); sp['states'] = sp['states'] + ['s3']
spec('a state that no path reaches', sp, 'state-unreachable', 'state=4')
src0 = f.source(base())
for name, (kind, v), rule, subject, facts in cases:
    if kind == 'text':
        src = src0
        for old, new in v:
            if src.count(old) != 1: note(f'{name}: the source text {old!r} occurs {src.count(old)} times'); src = None; break
            src = src.replace(old, new)
        if src is None: continue
    elif kind == 'src': src = v
    else: src = f.source(v)
    got = refusal(src)
    if got is None: note(f'{name}: admitted'); continue
    head, tx = got
    m = re.fullmatch(r'rune scry refused: ordinal=\d+;detail=\d+;phase=\d+;rule=([a-z-]+);([a-z]+=\d+);line=\d+;col=\d+', head)
    if not m: note(f'{name}: the refusal is {head!r}'); continue
    if (m.group(1), m.group(2)) != (rule, subject): note(f'{name}: names {m.group(1)};{m.group(2)}, expected {rule};{subject}'); continue
    if tx != teach(rule, facts): note(f'{name}: the text is {tx!r}, expected {teach(rule, facts)!r}')
if quiet != '1': print(f'    {len(cases)} faulty machines, each with its rule, subject, facts and text')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/scry.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS the refusals of the data forms name their rule, subject, facts and text"; else fail "the data forms refusals"; fi; fi
mutant "a literal above its component is admitted" 'if ucmp v (max_value ty) > 0 then fail "literal-out-of-range"' 'if false && ucmp v (max_value ty) > 0 then fail "literal-out-of-range"' 1 src/ocaml/admission/data_admission.ml
mutant "an explicit keep is admitted" 'if c = w then fail "explicit-keep"' 'if false then fail "explicit-keep"' 1 src/ocaml/admission/data_admission.ml
mutant "a range with its bounds swapped is admitted" 'else if not (dec_le lo hi) then err "range-order"' 'else if false then err "range-order"'
mutant "an unreachable state is refused without a rule" 'if c.n_components <> [] then begin' 'if false then begin'
mutant "the width fact of a literal is wrong" 'if ucmp v (max_value ty) > 0 then fail "literal-out-of-range" ix [ string_of_int (bits_of ty) ]' 'if ucmp v (max_value ty) > 0 then fail "literal-out-of-range" ix [ string_of_int 0 ]' 1 src/ocaml/admission/data_admission.ml
mutant "a component is located one place late" 'if k = name then i else go (i + 1) r in go 1 comps' 'if k = name then i + 1 else go (i + 1) r in go 1 comps'
mutant "a copy between types is admitted" 'else if comps.(c) <> ty then fail "copy-type-mismatch"' 'else if false && comps.(c) <> ty then fail "copy-type-mismatch"' 1 src/ocaml/admission/data_admission.ml
mutant "an edge refused while it is read is numbered one late" 'Error (Rule_error (rule, "edge", position, facts, at))' 'Error (Rule_error (rule, "edge", position + 1, facts, at))'
mutant "a second on-value clause is admitted" '| l -> named "edge-on-value-twice" "edge" 0 [ List.length l ] e_from' '| l -> Ok (Some (List.hd l))'
mutant "the cost witness of an input is not checked" 'if fi_on_symbol_cost <> Int64.of_int (1 + fi_width)' 'if false && fi_on_symbol_cost <> Int64.of_int (1 + fi_width)'
mutant "the length fact of a literal is wrong" 'named "literal-digits" "edge" 0 [ length ] atom' 'named "literal-digits" "edge" 0 [ 0 ] atom'
mutant "an edge to a state that is not declared is admitted" 'add (Rule_error ("edge-to-undeclared", "edge", edge_position c.n_edges e, [], e.e_to));' '();'
mutant "a clause the grammar does not list is admitted" 'else Error (Rule_error ("unknown-clause", "clause", i, [], h))' 'else go (i + 1) tl'
mutant "the clauses of a form are numbered from zero" '  go 1 clauses' '  go 0 clauses'
mutant "a second state of one name is admitted" 'if Hashtbl.mem seen nm then add (mk (i + 1) nm)' 'if Hashtbl.mem seen nm then ignore (mk (i + 1) nm)'
mutant "a rosetta key stated twice is admitted" 'if List.mem_assoc k acc then Error (Rule_error ("rosetta-key-twice", "clause", i, [], at))' 'if false then Error (Rule_error ("rosetta-key-twice", "clause", i, [], at))'
mutant "a signal that no edge emits is admitted" 'if not (List.mem s emitted) then add (Rule_error ("signal-unused", "signal", i + 1, [], s))' 'if not (List.mem s emitted) && false then add (Rule_error ("signal-unused", "signal", i + 1, [], s))'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS scry-forms-v1"
