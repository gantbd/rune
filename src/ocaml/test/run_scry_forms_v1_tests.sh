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
import glob
TEACH = dict(e for t in sorted(glob.glob(os.path.join(here, '..', 'teaching', 'rune-refusal-teaching-*.grounding.rune'))) for e in re.findall(r'\(entry (\S+) guidance "(.*)"\)', open(t).read()))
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
# components, relations, conditions, gates and edges whose shape is wrong (rules named while the form is read)
C1 = '(component x (u 8))'
text('two components of one name', [(C1, C1 + ' ' + C1)], 'component-twice', 'component=2')
text('a component of width 65', [(C1, '(component x (u 65))')], 'component-width', 'component=1')
text('a component with no type', [(C1, '(component x)')], 'component-shape', 'component=1')
text('a component of a type that is not one', [(C1, '(component x (v 8))')], 'component-type-shape', 'component=1')
text('an enum with no value', [(C1, '(component x (enum))')], 'enum-empty', 'component=1')
text('an enum value that is a list', [(C1, '(component x (enum (a)))')], 'enum-not-atom', 'component=1')
text('an enum value that is an integer', [(C1, '(component x (enum 7))')], 'enum-integer', 'component=1')
text('an enum that repeats a value', [(C1, '(component x (enum a a))')], 'enum-repeat', 'component=1')
RL = '(relation r1 ' + ROS + ' (walks depends-on) (bound well-founded))'
GT = lambda crit: f'(gate g1 {ROS} (criteria {crit}))'
def gated(crit): return plain(False, '(gate g1)', extra=GT(crit))
src('a relation with no walks clause', plain(False, extra='(relation r1 ' + ROS + ' (bound well-founded))'), 'relation-no-walks', 'node=0')
src('a relation with no bound clause', plain(False, extra='(relation r1 ' + ROS + ' (walks depends-on))'), 'relation-no-bound', 'node=0')
src('a relation with no name', plain(False, extra='(relation (walks depends-on))'), 'relation-shape', 'node=0')
src('a condition with no name', plain(False, extra='(condition (rosetta))'), 'condition-shape', 'node=0')
src('a criteria clause with two expressions', plain(False, '(gate g1)', extra=f'(gate g1 {ROS} (criteria human agent))'), 'criteria-one-expression', 'node=0')
src('an empty all group', gated('(all)'), 'criteria-group-empty', 'node=0')
src('a criterion whose argument is a list', gated('(claim (a) b)'), 'criterion-args-not-atoms', 'node=0')
src('a criterion that is a bare name', gated('human'), 'criterion-shape', 'node=0')
src('a state used as a criterion', gated('(in-state s0)'), 'criterion-precondition', 'node=0')
src('a predicate given too many arguments', gated('(human x)'), 'criterion-arity', 'node=0', ['0', '1'])
src('a relation given two arguments', plain(False, '(gate g1)', extra=RL + ' ' + GT('(r1 a b)')), 'relation-criterion-arity', 'node=0', ['2'])
src('a condition given an argument', plain(False, '(gate g1)', extra='(condition c1 ' + ROS + ') ' + GT('(c1 a)')), 'condition-criterion-arity', 'node=0', ['1'])
src('a criterion that nothing declares', gated('(nobody)'), 'criterion-unknown', 'node=0')
# the form of a node, its semantic declarations, its typed preconditions and the bounds of the input (rules named while the form is read)
SEM = '(semantic-read (semantic-key k) (tags a b) (purpose p) (required true) (limit 1))'
src('a criteria clause on a machine', plain(False, extra='(criteria human)'), 'criteria-not-gate', 'node=0')
src('input declarations on a state', plain(False).replace('(state s0 ' + ROS + ')', '(state s0 ' + ROS + ' (input-symbol word (bytes 1)))', 1), 'input-not-machine', 'node=0')
src('an epistemic tier that is not one', plain(False, extra='(epistemic-tier zz)'), 'epistemic-tier-shape', 'node=0')
src('an empty context', plain(False, extra='(context)'), 'context-empty', 'node=0')
src('a context with a list in it', plain(False, extra='(context (a))'), 'context-not-atoms', 'node=0')
src('a state that carries an initial state', plain(False).replace('(state s0 ' + ROS + ')', '(state s0 ' + ROS + ' (initial s1))', 1), 'node-immobile', 'node=0')
src('a machine with no initial state', plain(False).replace('(initial s0)', '', 1), 'initial-missing', 'node=0')
src('an exits clause that is not pairs', plain(False, extra='(exits ok)'), 'exits-shape', 'node=0')
src('a state with no name', plain(False, extra='(state (x))'), 'node-shape', 'node=0')
src('a semantic read with a limit of zero', plain(False, extra=SEM.replace('(limit 1)', '(limit 0)')), 'semantic-limit-range', 'node=0')
src('a semantic read twice', plain(False, extra=SEM + ' ' + SEM), 'semantic-read-twice', 'node=0')
src('a semantic read with no limit clause', plain(False, extra=SEM.replace(' (limit 1)', '')), 'semantic-child-count', 'node=0')
src('a semantic elevation without the maybe tier', plain(False, extra='(semantic-elevation (semantic-key k) (tags a) (scope room))'), 'semantic-tier-missing', 'node=0')
src('an empty typed precondition', plain(False, '(precondition ())'), 'predicate-empty-list', 'edge=1')
src('a typed precondition headed by a state', plain(False, '(precondition (state x))'), 'predicate-head-fsm', 'edge=1')
src('a typed precondition with a head nobody reserved', plain(False, '(precondition (frob x))'), 'predicate-head-unreserved', 'edge=1')
src('a literal predicate with no argument', plain(False, '(precondition (lit-int))'), 'predicate-leaf-argument', 'edge=1')
src('a typed precondition with a headless part', plain(False, '(precondition (and ((x))))'), 'predicate-malformed', 'edge=1')
text('an input symbol of width 33', [('(bytes 1)', '(bytes 33)')], 'input-symbol-width', 'declaration=1', ['32'])
text('an input stream bound of 65536', [('(vector 8 word)', '(vector 65536 word)')], 'input-stream-bound', 'declaration=2', ['65535'])
text('input declarations out of order', [('  (input-stream (vector 8 word))\n', ''), ('(input-symbol word (bytes 1))', '(input-stream (vector 8 word)) (input-symbol word (bytes 1))')], 'input-declaration-order', 'declaration=1')
text('input costs out of order', [('(on-symbol 2) (on-end 1)', '(on-end 1) (on-symbol 2)')], 'input-cost-order', 'declaration=3')
text('an input cost that is not an integer', [('(on-symbol 2)', '(on-symbol x)')], 'input-cost-integer', 'declaration=3')
# rosetta completeness, references, reachability, the effect lattice and the place of nested forms (rules named while the machine is validated)
THIN = '(rosetta (intent "x"))'
src('a state with a thin rosetta', plain(False).replace('(state s1 ' + ROS + ')', '(state s1 ' + THIN + ')', 1), 'rosetta-incomplete', 'node=0', ['10'])
src('an edge with a thin rosetta', plain(False).replace('(edge (from s0) (to s1) ' + ROS, '(edge (from s0) (to s1) ' + THIN, 1), 'rosetta-incomplete', 'edge=1', ['10'])
src('a relation with a thin rosetta', plain(False, extra='(relation r1 ' + THIN + ' (walks depends-on) (bound well-founded))'), 'rosetta-incomplete', 'relation=0', ['10'])
src('a condition with a thin rosetta', plain(False, extra='(condition c1 ' + THIN + ')'), 'rosetta-incomplete', 'condition=0', ['10'])
src('a reference to a relation that nobody lists', plain(False, extra='(ref zzz t)'), 'ref-unknown-relation', 'node=0')
src('a state that no edge reaches', plain(False, extra='(state s2 ' + ROS + ')'), 'state-unreachable', 'state=1')
src('an effect outside the permits of its region', plain(False, '(writes d)', extra='(permits read)'), 'effect-outside-lattice', 'edge=1')
src('exits on the root machine', plain(False, extra='(exits (ok done))'), 'exits-on-root', 'node=0')
src('a component in a nested machine', plain(False, extra='(machine inner ' + ROS + ' (initial a) (component q (u 8)) (state a ' + ROS + '))'), 'data-forms-nested', 'node=0')
# the dialects: realm, grounding (surfaces and citations), lattice and fold (rules named while the form is validated)
RS = '(rosetta (intent "i") (values v) (outcomes "o") (who "w") (what "w") (when "w") (where "w") (why "w") (how "h") (extent "e") (examples "x"))'
def dia(name, form, rule, facts=()): src(name, form + '\n', rule, 'node=0', facts)
RES0 = f'(resource r0 {RS})'
dia('a realm that is not a realm', '(realm)', 'realm-shape')
dia('a realm with a thin rosetta', '(realm q (rosetta (intent "i")))', 'rosetta-incomplete', ['10'])
dia('a realm with a tier that is not one', f'(realm q {RS} (epistemic-tier zz))', 'epistemic-tier-shape')
dia('a resource with a reference of another kind', f'(realm q {RS} (resource r0 {RS} (ref owns r0)))', 'resource-ref-kind')
dia('a resource that belongs to nothing declared', f'(realm q {RS} (resource r0 {RS} (ref belongs-to zz)))', 'resource-parent-undeclared')
dia('resources that belong to each other', f'(realm q {RS} (resource a {RS} (ref belongs-to b)) (resource b {RS} (ref belongs-to a)))', 'resource-cycle')
dia('a principal with no kind', f'(realm q {RS} (principal p {RS}))', 'principal-kind-missing')
dia('a principal that owns nothing declared', f'(realm q {RS} (principal p {RS} (kind human) (ref owns zz)))', 'principal-owns-undeclared')
dia('a principal that is a member of nothing declared', f'(realm q {RS} (principal p {RS} (kind human) (ref member zz)))', 'principal-member-undeclared')
dia('a principal with a reference of another kind', f'(realm q {RS} (principal p {RS} (kind human) (ref belongs-to p)))', 'principal-ref-kind')
dia('principals that are members of each other', f'(realm q {RS} (principal a {RS} (kind human) (ref member b)) (principal b {RS} (kind human) (ref member a)))', 'principal-cycle')
def gr(body, found='(foundations (citation "k"))', stand='(standards (citation "k"))', head=f'(rosetta {RS[9:-1]})'):
    return f'(grounding g {RS} {body} {found} {stand})'
dia('a grounding that is not one', '(grounding)', 'grounding-shape')
dia('an empty concern', gr('(concern)'), 'grounding-concern-empty')
dia('a concern with a list in it', gr('(concern (a))'), 'grounding-concern-not-atoms')
dia('a grounding with no foundations', gr('', found=''), 'grounding-foundations-missing')
dia('a grounding with empty foundations', gr('', found='(foundations)'), 'grounding-foundations-empty')
dia('a grounding with no standards', gr('', stand=''), 'grounding-standards-missing')
dia('a grounding with empty standards', gr('', stand='(standards)'), 'grounding-standards-empty')
dia('a citation that is a bare string', gr('', found='(foundations "k")'), 'citation-shape')
dia('a citation with an empty rationale', gr('', found='(foundations (citation "k" (rationale "")))'), 'citation-rationale-shape')
dia('a citation with another clause', gr('', found='(foundations (citation "k" (why "x")))'), 'citation-subclause')
dia('a citation with no key', gr('', found='(foundations (citation))'), 'citation-key-missing')
dia('a surface of a depth that is not one', gr('(surface zz (entry guidance "t"))'), 'surface-depth')
dia('a surface depth written twice', gr('(surface ambient (entry guidance "t")) (surface ambient (entry guidance "t"))'), 'surface-depth-twice')
dia('a surface with no entry', gr('(surface ambient)'), 'surface-empty')
dia('a surface of 65 entries', gr('(surface ambient ' + ' '.join('(entry guidance "t")' for _ in range(65)) + ')'), 'surface-too-long', ['64'])
dia('a surface of identified and anonymous entries', gr('(surface ambient (entry guidance "t") (entry aa guidance "t"))'), 'surface-mixed')
dia('an entry of a kind that is not one', gr('(surface ambient (entry zz "t"))'), 'surface-entry-kind')
dia('an entry with empty text', gr('(surface ambient (entry guidance ""))'), 'surface-entry-text')
dia('an entry with an id that is not kebab case', gr('(surface ambient (entry Aa guidance "t"))'), 'surface-entry-id')
dia('two entries of one id', gr('(surface ambient (entry aa guidance "t") (entry aa guidance "t"))'), 'surface-entry-id-twice')
dia('an entry of no form', gr('(surface ambient (entry))'), 'surface-entry-shape')
dia('a surface of no form', gr('(surface)'), 'surface-shape')
def lat(body): return f'(lattice l {RS} {body})'
dia('a lattice that is not one', '(lattice)', 'lattice-shape')
dia('a lattice with no facet', lat(''), 'lattice-no-facet')
dia('a facet with no member', lat('(facet f)'), 'facet-empty')
dia('a member with one tag', lat('(facet f (member a))'), 'member-shape')
dia('a pair that belongs to two facets', lat('(facet f (member a b)) (facet g (member a b))'), 'member-in-other-facet')
dia('a pair stated twice in a facet', lat('(facet f (member a b) (member a b))'), 'member-twice')
dia('two facets of one name', lat('(facet f (member a b)) (facet f (member c d))'), 'facet-twice')
def fo(body): return f'(fold fo {RS} {body})'
dia('a fold that is not one', '(fold)', 'fold-shape')
dia('a fold with no rule', fo(''), 'fold-no-rule')
dia('a rule with no role', fo('(rule t)'), 'fold-rule-no-roles')
dia('a rule with a role that is a list', fo('(rule t (a))'), 'fold-role-not-atom')
dia('a rule with no tag', fo('(rule)'), 'fold-rule-no-tag')
dia('a tag in two rules', fo('(rule t a) (rule t b)'), 'fold-tag-twice')
# compositions, domains and domain tests (rules named while the form is validated)
def comp(*parts): return '(composition c ' + RS + ' ' + ' '.join(parts) + ')'
ST, IN2 = '(stage s m)', '(input i (bytes 2))'
dia('a composition that is not one', '(composition)', 'composition-shape')
dia('a composition with a name that is not one', '(composition 1c ' + RS + ' ' + ST + ' ' + IN2 + ' (output i))', 'composition-name-invalid')
dia('a composition with no output', comp(ST, IN2), 'composition-output-count')
dia('a statement after the output', comp(ST, IN2, '(output i)', '(let r i)'), 'composition-after-output')
dia('a name used before it is defined', comp(ST, IN2, '(output q)'), 'composition-used-before-defined')
dia('a byte above 255', comp(ST, IN2, '(let r (bytes 300))', '(output r)'), 'composition-byte-range')
dia('a length that is not a constant', comp(ST, '(input i (bytes x))', '(output i)'), 'composition-constant')
dia('a byte expression of no form', comp(ST, IN2, '(let r (frob))', '(output r)'), 'composition-expression-shape')
dia('a name defined twice', comp(ST, IN2, '(let i (bytes 1))', '(output i)'), 'composition-defined-twice')
dia('a stage declared twice', comp(ST, ST, IN2, '(output i)'), 'composition-stage-twice')
dia('a stage with a name that is not one', comp('(stage 1s m)', IN2, '(output i)'), 'composition-stage-names')
dia('a stage of no form', comp('(stage s)', IN2, '(output i)'), 'composition-stage-shape')
dia('an input of no form', comp(ST, '(input i)', '(output i)'), 'composition-input-shape')
dia('a run of a stage that is not declared', comp(ST, IN2, '(let r (run zz (instance i)))', '(output r)'), 'composition-stage-undeclared')
dia('an option given twice', comp(ST, IN2, '(let r (run s (instance i) (instance i)))', '(output r)'), 'composition-option-twice')
dia('a cut of zero', comp(ST, IN2, '(let r (product s (cut 0) (max 1) (stream i)))', '(output r)'), 'composition-option-positive')
dia('an option that is not a constant', comp(ST, IN2, '(let r (run s (bound i)))', '(output r)'), 'composition-constant')
dia('an option that a run does not take', comp(ST, IN2, '(let r (run s (cut 1)))', '(output r)'), 'composition-option-unknown')
dia('a product with no cut', comp(ST, IN2, '(let r (product s (max 1) (stream i)))', '(output r)'), 'composition-product-options')
dia('a statement of no form', comp(ST, IN2, '(let)', '(output i)'), 'composition-statement-shape')
dia('an output of no form', comp(ST, IN2, '(output)'), 'composition-output-shape')
D0 = '(domain D (version 1) (module m) (types) (ports) (functions) (codecs))'
def dom(types='', ports='', funcs='', codecs='', extra=''): return f'(domain D (version 1) (module m) (types {types}) (ports {ports}) (functions {funcs}) (codecs {codecs}) {extra})'
dia('a domain that is not one', '(domain)', 'domain-shape')
dia('a domain with no codecs section', '(domain D (version 1) (module m) (types) (ports) (functions))', 'domain-section-missing')
dia('a domain with a section nobody lists', dom(extra='(frob)'), 'domain-section-unknown')
dia('a domain with a section of no form', dom(extra='frob'), 'domain-section-shape')
dia('a type with a name that is not one', dom('(newtype 1x u64)'), 'domain-name-invalid')
dia('a name declared twice', dom('(newtype A u64) (newtype A u64)'), 'domain-declaration-twice')
dia('a record with no field', dom('(record R)'), 'domain-record-shape')
dia('a type declaration nobody lists', dom('(frob X)'), 'domain-type-unsupported')
dia('a port of no form', dom(ports='(port)'), 'domain-port-shape')
dia('a function with a name that is not one', dom(funcs='(function 1f (args) (returns u64) (body (bool true)))'), 'domain-function-name')
dia('a function of no form', dom(funcs='(function)'), 'domain-function-syntax')
dia('a codec of no form', dom(codecs='(codec)'), 'domain-codec-shape')
dia('a byte chunk expression with no source', dom(funcs='(function f (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4)))'), 'bcm4-source-count')
dia('a byte chunk expression of an unknown source', dom(funcs='(function f (args) (returns ByteChunkMaterializeResultV4) (body (byte-chunk-materialize-v4 (zz))))'), 'bcm4-source-variant')
T0 = '(domain-test T (version 1) (subject p/x.rune sha256:' + '0' * 64 + ') (cases (case c (expect-true (bool true)))))'
dia('a domain test that is not one', '(domain-test)', 'domain-test-shape')
dia('a domain test with no case', T0.replace('(case c (expect-true (bool true)))', ''), 'domain-test-no-case')
dia('a domain test with no subject', '(domain-test T (version 1) (cases (case c (expect-true (bool true)))))', 'domain-test-section-missing')
dia('a domain test with a section nobody lists', T0[:-1] + ' (frob))', 'domain-test-section-unknown')
dia('a domain test with a section of no form', T0[:-1] + ' frob)', 'domain-test-section-shape')
dia('a domain test with a subject that is not a digest', T0.replace('sha256:' + '0' * 64, 'x'), 'domain-test-subject')
dia('a domain test with a case of no form', T0.replace('(expect-true (bool true))', '(frob)'), 'domain-test-case-shape')
dia('a rune with a head nobody lists', '(frobnicate x)', 'rune-head-unrecognized')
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
    if os.environ.get('DUMP_CORPUS'):
        # materialize the case as a file of the refusal corpus (src/ocaml/test/corpus/refusals): the source and, beside it, what Scry must answer
        slug = re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-')
        open(os.path.join(os.environ['DUMP_CORPUS'], slug + '.rune'), 'w').write(src)
        open(os.path.join(os.environ['DUMP_CORPUS'], slug + '.expect'), 'w').write(f"rule={rule} subject={subject} facts={','.join(map(str, facts))}\n")
        continue
    got = refusal(src)
    if got is None: note(f'{name}: admitted'); continue
    head, tx = got
    tx = re.split(r'\nrune scry (?:also|follows): ', tx)[0]   # the first refusal; the further faults of a source are held by the corpus (the further lines of .expect)
    m = re.fullmatch(r'rune scry refused: ordinal=\d+;detail=\d+;phase=\d+;rule=([a-z0-9-]+);([a-z]+=\d+);line=\d+;col=\d+', head)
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
mutant "the states of a machine are numbered from zero when one is unreachable" 'add (Rule_error ("state-unreachable", "state", ix 1 state_names, [], s))' 'add (Rule_error ("state-unreachable", "state", ix 0 state_names, [], s))'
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
mutant "a second component of one name is admitted" 'if List.mem_assoc name acc then named "component-twice" "component" i [] machine_name' 'if false then named "component-twice" "component" i [] machine_name'
mutant "the components of a machine are numbered from zero" '  go 0 [] clauses' '  go 1 [] clauses'
mutant "a criterion that nothing declares is admitted" 'add (Rule_error ("criterion-unknown", "node", 0, [], gate));' '();'
mutant "the argument count of a criterion is not stated" '[ string_of_int arity; string_of_int (List.length args) ]' '[ string_of_int arity; string_of_int arity ]'
mutant "a relation with no bound is admitted" '| _ -> named "relation-no-bound" "node" 0 [] rd_name' '| _ -> Ok "recursive"'
mutant "a criteria clause on a machine is admitted" 'named "criteria-not-gate" "node" 0 [] n_name' 'Ok None'
mutant "a machine with no initial state is admitted" '| _ -> named "initial-missing" "node" 0 [] n_name' '| _ -> Ok "s0"'
mutant "a limit outside its range is admitted" 'Some limit when limit >= 1 && limit <= 256 -> Ok ()' 'Some _ -> Ok ()'
mutant "an input symbol of any width is admitted" 'when n >= 0 && n <= max_value -> Ok n' 'when n >= 0 -> Ok n'
mutant "an empty typed precondition is admitted" 'named "predicate-empty-list" "edge" 0 [] e_from' 'Ok ()'
mutant "a composition with no output is admitted" 'if !outputs <> 1 then add "composition-output-count"' 'if false then add "composition-output-count"'
mutant "a record with no field is admitted" 'add_rule "domain-record-shape" []' '()'
mutant "a domain with a missing section is admitted" 'add_rule "domain-section-missing" []' '()'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS scry-forms-v1"
