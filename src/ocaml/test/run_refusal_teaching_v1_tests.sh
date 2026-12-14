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

suite() {
  python3 - "$root" "$1" <<'PY'
import sys, os, re, subprocess
root, quiet = sys.argv[1:]
bad = 0
def note(m):
    global bad; bad += 1; print('  FAIL ' + m, file=sys.stderr)
table = os.path.join(root, 'src/ocaml/teaching/rune-refusal-teaching-machine-data-v1.grounding.rune')
src = open(table).read()
entries = re.findall(r'\(entry (\S+) guidance "(.*)"\)', src)
ids = [i for i, _ in entries]
if len(set(ids)) != len(ids): note('two entries for one rule')
scry = open(os.path.join(root, 'src/ocaml/scry.ml')).read()
a = scry.index('let data_errors'); b = scry.index('let rec collect_node_errors')
body = scry[a:b]
emitted = set(re.findall(r'\berr "([a-z-]+)"', scry)) | set(re.findall(r'\btile_err "([a-z-]+)"', body)) | set(re.findall(r'Rule_error \("([a-z-]+)"', scry)) | set(re.findall(r'\bnamed "([a-z-]+)"', scry)) | set(re.findall(r'\bsemantic_error "([a-z-]+)"', scry)) | set(re.findall(r'~rule:"([a-z-]+)"', scry)) | set(re.findall(r'\badd_rule "([a-z0-9-]+)"', scry)) | set(re.findall(r'\badd "([a-z0-9-]+)"', scry)) | set(re.findall(r'\brefuse_rule (?:~[a-z]+(?::\S+)? )*"([a-z0-9-]+)"', scry)) | set(re.findall(r'Error "([a-z0-9]+-[a-z0-9-]+)"', scry))
# the rules that every phase runs, written once in the shared library (fsm/rune-data-admission-shared-v1): a refusal there is { rule = "NAME"; ...
shared = open(os.path.join(root, 'src/ocaml/admission/data_admission.ml')).read()
emitted |= set(re.findall(r'rule = "([a-z-]+)"', shared)) | set(re.findall(r'\b(?:refuse|fail) "([a-z-]+)"', shared))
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
if len(src) > 49152: note(f'the table is {len(src)} bytes, past three quarters of the topic view bound of 65536: split it into topics before it grows past the bound')
if quiet != '1': print(f'    {len(entries)} entries, {len(emitted)} rules named by the code')
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./scry.exe ./frontdoor/rune.exe"; modrel=src/ocaml/teaching/rune-refusal-teaching-machine-data-v1.grounding.rune; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then echo "  PASS the teaching table and the rules that name its entries are one set, within their bounds"; else fail "the teaching table"; fi; fi
mutant "an entry is removed" '    (entry compute-cycle guidance' '    (entry compute-cycle-gone guidance'
mutant "an entry has a slot with a gap before it" 'at most {2} components and this one has {1}.' 'at most {3} components and this one has {1}.'
mutant "a slot is left out of an entry" 'bits wide and these are {1}.' 'bits wide and these are many.'
mutant "an entry names a rule that nothing names" '    (entry state-two-ends guidance' '    (entry state-two-ends-old guidance'
run_mutants
[ "$failures" -eq 0 ] || { echo "FAIL $failures check(s)" >&2; exit 1; }
echo "PASS refusal-teaching-v1"
