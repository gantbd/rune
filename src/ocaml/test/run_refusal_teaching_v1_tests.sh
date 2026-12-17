#!/bin/sh
# The closed teaching table of the refusals of machine-data-v1 (design: fsm/rune-scry-refusal-teaching-v1). The table is one .rune source that Scry embeds and the Oracle will print, so what is checked here is the table
# against the code that names its rules: every rule that scry.ml can name has exactly one entry, every entry has a rule that names it (an entry without a rule teaches a refusal that never happens), every
# entry is within its bound, its slots are {1} to {k} without a gap and every slot is one that the code supplies a fact for. The text of a refusal against the table is held by run_scry_admission_v1_tests.sh.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./scry.exe ./frontdoor/rune.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || [ "${1:-}" = "--suite" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

table_suite() {
  python3 - "$root" "$1" <<'PY'
import sys, os, re, subprocess
root, quiet = sys.argv[1:]
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
import glob
tables = sorted(glob.glob(os.path.join(root, 'src/ocaml/teaching/rune-refusal-teaching-*.grounding.rune')))
src = ''
entries = []
for table in tables:
    text = open(table).read()
    src += text
    mine = re.findall(r'\(entry (\S+) guidance "(.*)"\)', text)
    entries += mine
    # a table holds at most 64 entries and is admitted by Scry as any grounding is: no table is a file that Scry has not read
    if len(mine) > 64: note(f'{os.path.basename(table)} holds {len(mine)} entries, above 64')
    if len(mine) == 0: note(f'{os.path.basename(table)} holds no entry')
    r = subprocess.run([os.path.join(root, 'src/ocaml/_build/default/scry.exe'), table], capture_output=True)
    if r.returncode != 0: note(f'Scry refuses {os.path.basename(table)}: {r.stderr.decode()[:140]}')
ids = [i for i, _ in entries]
if len(set(ids)) != len(ids): note('two entries for one rule')
scry = open(os.path.join(root, 'src/ocaml/scry.ml')).read()
a = scry.index('let data_errors'); b = scry.index('let rec collect_node_errors')
body = scry[a:b]
expand = open(os.path.join(root, 'src/ocaml/rune_expand.ml')).read()
flow = open(os.path.join(root, 'src/ocaml/flow/flow_model.ml')).read()
emitted = set(re.findall(r'\bwr "([a-z0-9-]+)"', scry)) | set(re.findall(r'\bfail (?:~at:\S+ )?"([a-z0-9-]+)"', flow)) | set(re.findall(r'\brefuse \S+ "([a-z0-9-]+)"', expand)) | set(re.findall(r'\berr "([a-z-]+)"', scry)) | set(re.findall(r'\btile_err "([a-z-]+)"', body)) | set(re.findall(r'Rule_error \("([a-z-]+)"', scry)) | set(re.findall(r'\bnamed "([a-z-]+)"', scry)) | set(re.findall(r'\bsemantic_error "([a-z-]+)"', scry)) | set(re.findall(r'~rule:"([a-z-]+)"', scry)) | set(re.findall(r'\badd_rule "([a-z0-9-]+)"', scry)) | set(re.findall(r'\b(?:add[f]?|fault) "([a-z0-9-]+)"', scry)) | set(re.findall(r'\brefuse_rule (?:~[a-z]+(?::\S+)? )*"([a-z0-9-]+)"', scry)) | set(re.findall(r'Error "([a-z0-9]+-[a-z0-9-]+)"', scry))
# the rules that every phase runs, written once in the shared library (fsm/rune-data-admission-shared-v1): a refusal there is { rule = "NAME"; ...
shared = open(os.path.join(root, 'src/ocaml/admission/data_admission.ml')).read()
emitted |= set(re.findall(r'Data_admission\.rule = "([a-z-]+)"', scry)) | set(re.findall(r'rule = "([a-z-]+)"', shared)) | set(re.findall(r'\b(?:refuse|fail) "([a-z-]+)"', shared))
for r in sorted(emitted - set(ids)): note(f'the rule {r} has no entry')
for r in sorted(set(ids) - emitted): note(f'the entry {r} has no rule that names it')
for i, t in entries:
    if len(t.encode()) > 480: note(f'{i}: above 480 bytes')
    slots = sorted(set(int(x) for x in re.findall(r'\{(\d)\}', t)))
    if slots != list(range(1, len(slots) + 1)): note(f'{i}: the slots {slots} are not {{1}} to {{k}}')
    if re.findall(r'\{(?!\d\})', t): note(f'{i}: a brace that is not a slot')
    if '\n' in t: note(f'{i}: a newline in an entry')
    if not t.endswith('.'): note(f'{i}: an entry ends with a full stop')
    if re.search(r'\bstate [a-z]\w*\b(?<!state \{)', t) and False: pass
# the facts the code supplies for each rule, as the number of slots of its entry
facts = {}
for m in re.finditer(r'\berr "([a-z-]+)" "(?:machine|edge|state)" [^\[]*\[([^\]]*)\]', body):
    n = 0 if m.group(2).strip() == '' else len([x for x in re.split(r';(?![^()]*\))', m.group(2)) if x.strip()])
    facts.setdefault(m.group(1), set()).add(n)
# the forms that Scry names while it reads them: named RULE KIND IX [FACTS] AT
for m in re.finditer(r'\bnamed "([a-z-]+)" "[a-z]+" \d+ \[([^\]]*)\]', scry):
    n = 0 if m.group(2).strip() == '' else len([x for x in m.group(2).split(';') if x.strip()])
    facts.setdefault(m.group(1), set()).add(n)
facts['tiling-gap'] = {2}; facts['tiling-overlap'] = {1}
for i, t in entries:
    k = max([int(x) for x in re.findall(r'\{(\d)\}', t)] or [0])
    if i in facts and facts[i] != {k}: note(f'{i}: the code gives {sorted(facts[i])} facts and the entry has {k} slots')
if quiet != '1': print(f'    {len(entries)} entries in {len(tables)} tables, {len(emitted)} rules named by the code')
sys.exit(1 if bad else 0)
PY
}

# The relation of cascades (a rule follows from other rules) is checked when the program starts: every name is a rule, a cascade has a cause, and the relation
# has no cycle. A table that breaks one of these makes the program refuse to start, so each is shown on a copy of the tree whose structure table says it.
relation_variant() { # NAME OLD NEW EXPECTED-WORDS
  c="$tmp/rel-$1"; rm -rf "$c"; cp -cR "$root" "$c" 2>/dev/null || cp -R "$root" "$c" || return 1
  python3 - "$c/src/ocaml/teaching/rune-refusal-teaching-structure-v1.grounding.rune" "$2" "$3" <<'PY' || { rm -rf "$c"; return 1; }
import sys
path, old, new = sys.argv[1:]
t = open(path).read()
if t.count(old) != 1: sys.exit(1)
open(path, 'w').write(t.replace(old, new))
PY
  (cd "$c/src/ocaml" && opam exec -- dune build ./scry.exe 2>/dev/null) || { rm -rf "$c"; return 1; }
  if out=$("$c/src/ocaml/_build/default/scry.exe" "$c/fsm/rune-sha256-v1.machine.rune" 2>&1); then rm -rf "$c"; return 1; fi
  rm -rf "$c"
  case "$out" in *"$4"*) return 0 ;; *) return 1 ;; esac
}
relation_checks() {
  relation_variant cycle '    (entry state-unreachable reference "edge-from-undeclared edge-to-undeclared data-forms-nested"))' '    (entry state-unreachable reference "edge-from-undeclared edge-to-undeclared data-forms-nested")
    (entry edge-to-undeclared reference "state-unreachable"))' "follows from itself" || return 1
  relation_variant unknown 'edge-to-undeclared data-forms-nested"' 'edge-to-undeclared data-forms-nested no-such-rule"' "which is no rule" || return 1
  relation_variant empty 'reference "edge-from-undeclared edge-to-undeclared data-forms-nested"' 'reference ""' "with no cause" || return 1
}

suite() { if [ "${1:-}" = 2 ]; then relation_checks >/dev/null 2>&1; else table_suite "${1:-1}"; fi; }
. "$here/mutant_lib.sh"; mut_targets="./scry.exe ./frontdoor/rune.exe"; modrel=src/ocaml/teaching/rune-refusal-teaching-machine-data-v1.grounding.rune; mutant_init "$@"
if [ "$mut_mode" = all ]; then if relation_checks; then echo "  PASS a cascade of no rule, of no cause, or in a cycle makes the program refuse to start"; else fail "the relation of cascades is not checked when the program starts"; fi; fi
if [ "$mut_mode" = all ]; then if table_suite 0; then echo "  PASS the teaching table and the rules that name its entries are one set, within their bounds"; else fail "the teaching table"; fi; fi
mutant "a cycle of cascades is allowed" 'if reaches [ r ] r then failwith ("teaching table: " ^ r ^ " follows from itself")' 'if reaches [ r ] r && false then failwith ("teaching table: " ^ r ^ " follows from itself")' 2 src/ocaml/teaching/refusal_teaching.ml
mutant "a cascade of a name that is no rule is allowed" 'if not (List.mem c rules) then failwith ("teaching table: " ^ r ^ " follows " ^ c ^ ", which is no rule")' 'if false then failwith ("teaching table: " ^ r ^ " follows " ^ c ^ ", which is no rule")' 2 src/ocaml/teaching/refusal_teaching.ml
mutant "a cascade with no cause is allowed" 'if cs = [] then failwith ("teaching table: a cascade of " ^ r ^ " with no cause")' 'if false then failwith ("teaching table: a cascade of " ^ r ^ " with no cause")' 2 src/ocaml/teaching/refusal_teaching.ml
mutant "an entry is removed" '    (entry compute-cycle guidance' '    (entry compute-cycle-gone guidance'
mutant "an entry has a slot with a gap before it" 'at most {2} components and this one has {1}.' 'at most {3} components and this one has {1}.'
mutant "a slot is left out of an entry" 'bits wide and these are {1}.' 'bits wide and these are many.'
mutant "an entry names a rule that nothing names" '    (entry state-two-ends guidance' '    (entry state-two-ends-old guidance'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS refusal-teaching-v1"
