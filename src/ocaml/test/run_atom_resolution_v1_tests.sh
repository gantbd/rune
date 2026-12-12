#!/bin/sh
# machine-data-v1, slice 3b: atom resolution of the Weave (fsm/rune-weave-atom-resolution-v1). atom_catalogue.ml recomputes
# every entry digest, binds every receipt to the sources this binary was built from and folds the fidelity phase; the
# qualification readings of the same facts (test/atom_receipts.py, test/evidence_fold.py) are independent. They are compared
# on the shipped catalogue and on generated catalogues and receipts with one fault each; resolution is checked case by case;
# each check in the module, removed, is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
tool="$ocaml/_build/default/frontdoor/machine_data_oracle.exe"
rune="$ocaml/_build/default/frontdoor/rune.exe"
cat_src="$root/fsm/rune-lowering-catalogue-v1.config.rune"
rec_src="$root/fsm/rune-atom-receipts-v1.config.rune"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./frontdoor/machine_data_oracle.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }   # a mutant child builds only in its own clone
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

suite() { # QUIET
  python3 - "$rune" "$tool" "$tmp/w" "$here" "$cat_src" "$rec_src" "$1" <<'PY'
import sys, os, random, subprocess, shutil, re
rune, tool, work, here, cat_src, rec_src, quiet = sys.argv[1:]
sys.path.insert(0, here)
import atom_receipts as ar, evidence_fold as ef
shutil.rmtree(work, ignore_errors=True); os.makedirs(work)
log = (lambda m: None) if quiet == '1' else print
bad = 0
def note(m):
    global bad; bad += 1; print('  ' + m, file=sys.stderr)
    if quiet == '1': sys.exit(1)

def scry(text, tag):
    src = os.path.join(work, tag + '.config.rune'); ir = src + '.ir'
    open(src, 'w').write(text)
    if os.path.exists(ir): os.remove(ir)
    p = subprocess.run([rune, 'scry', src, '-o', ir], capture_output=True, text=True)
    return open(ir).read() if p.returncode == 0 else None

def run(cat_ir, rec_ir, *args, tag='x'):
    c, r = os.path.join(work, tag + '.c.ir'), os.path.join(work, tag + '.r.ir')
    open(c, 'w').write(cat_ir); open(r, 'w').write(rec_ir)
    p = subprocess.run([tool, args[0], c, r, *args[1:]], capture_output=True, text=True)
    return p.stdout.strip().split('\n') if p.stdout.strip() else [], p.returncode

# the independent reading of the same facts
def independent(cat_ir, rec_ir):
    entries, theorems = ef.load(cat_ir)
    valid, _ = ar.valid(rec_ir, cat_ir)
    ph = ef.fold(entries, theorems, valid)
    digests = {n: ar.entry_digest(cat_ir, n) for n in entries}
    return ph, valid, digests

def compare(cat_ir, rec_ir, tag):
    lines, rc = run(cat_ir, rec_ir, 'phases', tag=tag)
    if rc != 0: note(f'{tag}: phases refused: {lines}'); return
    ph, valid, digests = independent(cat_ir, rec_ir)
    got = {}; gvalid = set()
    for l in lines:
        w = l.split()
        if w[0] == 'phase': got[(w[1], w[2])] = (w[3], w[4])
        elif w[0] == 'valid': gvalid.add(w[1])
    if gvalid != valid: note(f'{tag}: valid receipts differ: {sorted(gvalid ^ valid)}')
    want = {k: (p, digests[k[0]]) for k, p in ph.items()}
    if got != want:
        diff = [k for k in set(got) | set(want) if got.get(k) != want.get(k)]
        note(f'{tag}: phases or digests differ at {sorted(diff)[:4]}')

cat_text, rec_text = open(cat_src).read(), open(rec_src).read()
cat_ir, rec_ir = scry(cat_text, 'cat'), scry(rec_text, 'rec')
assert cat_ir and rec_ir, 'Scry refused the shipped catalogue or receipts'

# 1. the shipped catalogue
compare(cat_ir, rec_ir, 'shipped')

# 2. resolution, case by case
def resolve(lowering, *names, c=None, r=None, tag='res'):
    return run(c or cat_ir, r or rec_ir, 'resolve', lowering, *names, tag=tag)
lines, rc = resolve('vm', 'xor1', 'and1', 'lt8', 'eq8', 'or1', 'not1')
names = [l.split()[1] for l in lines]
if rc != 0 or names != sorted(names) or len(names) != 6: note(f'vm generators: {lines}')
costs = {l.split()[1]: l.split()[5] for l in lines}
if any(v != 'cost=1' for v in costs.values()): note(f'costs: {costs}')
if not lines[0].startswith('resolved and1 ') : note(f'first resolved: {lines[0]}')
lines, rc = resolve('vm', 'xor1', 'xor1', 'and1')
if rc != 0 or len(lines) != 2: note(f'a repeated atom is resolved once: {lines}')
def expect(kind, lowering, *names, c=None, r=None, what=''):
    l, rc = resolve(lowering, *names, c=c, r=r)
    if rc != 3 or not l or not l[0].startswith('refused ' + kind): note(f'{what or names}: expected {kind}, got {l}')
expect('UnknownAtom', 'vm', 'nosuch', what='an unlisted atom')
expect('MissingLoweringImplementation', 'vm', 'add64', what='no receipt')
expect('UnknownAtom', 'vm', 'rotr32', what='the old family name is no entry: one entry per amount')
l, rc = resolve('aarch64', 'rotr32-07')
if rc != 0 or not l or not l[0].startswith('resolved rotr32-07 ') or 'corpus-rotr32-07-aarch64 aarch64' not in l[0]: note(f'a fixed amount entry resolves on aarch64 through its corpus receipt: got {l}')
expect('UnknownAtom', 'vm', 'rotr32-08', what='an amount outside the closed set')
expect('MissingLoweringImplementation', 'aarch64', 'or1', what='the lowering has no receipt')
expect('MissingLoweringImplementation', 'x86-64', 'xor1', what='a lowering the entry does not list')
expect('AtomMismatch', 'vm', 'add16c', what='two results cannot be written to one component')
l, rc = resolve('aarch64', 'or1')
if rc != 3: note('or1 on aarch64 must refuse')
l, rc = resolve('aarch64', 'and1')
if rc != 0: note('and1 on aarch64 resolves through its receipt')

# 3. one fault each: the independent reading must agree on every one
rng = random.Random(7)
atoms = re.findall(r'\(atom (\S+)', cat_text)
receipts_ids = re.findall(r'\(receipt (\S+)', rec_text)
def fault_catalogue(k):
    a = rng.choice(atoms)
    i = cat_text.index('(atom %s\n' % a) if ('(atom %s\n' % a) in cat_text else cat_text.index('(atom %s' % a)
    j = cat_text.index('(what "', i) + len('(what "')
    return cat_text[:j] + 'altered ' + cat_text[j:], a
def fault_receipt(rid, field):
    i = rec_text.index('(receipt %s' % rid)
    end = rec_text.find('(receipt ', i + 1)
    end = len(rec_text) if end < 0 else end
    m = re.compile(r'\(%s ([0-9a-f]{64})\)' % field).search(rec_text, i, end)
    if not m: return None
    d = m.group(1); flipped = ('0' if d[0] != '0' else '1') + d[1:]
    return rec_text[:m.start(1)] + flipped + rec_text[m.end(1):]
n = 0
for k in range(30):
    text, a = fault_catalogue(k)
    ci = scry(text, 'fc')
    if ci is None: note(f'altered catalogue {a} refused by Scry'); continue
    compare(ci, rec_ir, f'cat-fault-{k}-{a}'); n += 1
for rid in receipts_ids:
    for field in ('entry-digest', 'oracle-digest', 'builtin-digest', 'native-digest', 'table-digest', 'sequence-digest'):
        text = fault_receipt(rid, field)
        if text is None: continue
        ri = scry(text, 'fr')
        if ri is None: note(f'altered receipt {rid} refused by Scry'); continue
        compare(cat_ir, ri, f'rec-fault-{rid}-{field}'); n += 1
# a dropped receipt makes its lowering a quantum and nothing else
dropped = re.sub(r'\(receipt exhaustive-and1-vm.*?\(faults-caught \d+\)\)\n', '', rec_text, flags=re.S)
ri = scry(dropped, 'drop')
compare(cat_ir, ri, 'dropped'); n += 1
expect('MissingLoweringImplementation', 'vm', 'and1', c=cat_ir, r=ri, what='a dropped receipt')
# a stale receipt: the schema of and1 edited
text = cat_text.replace('(atom and1\n', '(atom and1\n', 1)
i = text.index('(atom and1'); j = text.index('(what "', i) + 7
ci = scry(text[:j] + 'edited ' + text[j:], 'stale')
expect('MissingLoweringImplementation', 'vm', 'and1', c=ci, what='a stale receipt')
l, rc = resolve('vm', 'xor1', c=ci)
if rc != 0: note('the edit of one entry must not stale another')
# entries must be strictly ascending
parts = cat_text.split('\n  (atom ')
ci = scry('\n  (atom '.join([parts[0], parts[2], parts[1]] + parts[3:]), 'order')
if ci is not None: expect('InvalidCatalogue', 'vm', 'and1', c=ci, what='entries out of order')
else: note('the swapped catalogue was refused by Scry, so the ascending check is not tested')
# the cost must be a positive integer
ci = scry(re.sub(r'\(cost 1\)', '(cost 0)', cat_text, count=1), 'cost0')
if ci is not None: expect('InvalidCatalogue', 'vm', 'and1', c=ci, what='a cost of zero')
else: note('the zero cost was refused by Scry, so the positive-cost check is not tested')
log(f'  {n} generated catalogues and receipts: the OCaml fold equals the independent fold and the receipts agree')
print(f'  PASS atom resolution: shipped, cases, {n} generated faults' if bad == 0 else '  atom resolution: %d differences' % bad)
sys.exit(1 if bad else 0)
PY
}

. "$here/mutant_lib.sh"; mut_targets="./frontdoor/rune.exe ./frontdoor/machine_data_oracle.exe"; modrel=src/ocaml/frontdoor/atom_catalogue.ml; mutant_init "$@"
if [ "$mut_mode" = all ]; then if suite 0; then :; else fail "the atom resolution suite"; fi; fi

mutant "the schema is left out of the entry digest" 'Some ("kind" | "type" | "schema") -> clauses' 'Some ("kind" | "type") -> clauses' 1 src/ocaml/atoms/atom_entries.ml
mutant "a receipt is valid for any entry digest" 'r.rentry = e.digest && source_ok' '(ignore e.digest; true) && source_ok'
mutant "the source digest of a receipt is not checked" 'else r.rbuiltin = Some Atom_bindings.builtin_digest' 'else true'
mutant "the native digest of a receipt is not checked" 'r.rnative = Some Atom_bindings.native_digest' 'true'
mutant "the oracle digest of a receipt is not checked" '&& r.roracle = Atom_bindings.oracle_digest' ''
mutant "the fold takes the best ground and not the meet" 'let meet a b = if rank a <= rank b then a else b' 'let meet a b = if rank a >= rank b then a else b'
mutant "an absent receipt grounds observable" '| Receipt id -> if List.mem id ids then Observable else Quantum' '| Receipt id -> ignore (id, ids); Observable'
mutant "a phase below observable is admitted" 'if rank p < rank Observable then' 'if false && rank p < rank Observable then'
mutant "an unlisted atom is a mismatch" 'refuse "UnknownAtom" (Printf.sprintf' 'refuse "AtomMismatch" (Printf.sprintf'
mutant "an atom of two results is admitted" '| _ -> refuse "AtomMismatch" (Printf.sprintf "%s has %d results' '| _ -> () (* *) ; ignore (Printf.sprintf "%s has %d results'
mutant "an atom is resolved once for every use" '(List.sort_uniq String.compare names)' '(List.sort String.compare names)'
mutant "the entries need not be ascending" 'if not (ascending entries) then' 'if false && not (ascending entries) then' 1 src/ocaml/atoms/atom_entries.ml
run_mutants
[ "$failures" = 0 ] && echo "PASS atom-resolution-v1" || { echo "FAIL atom-resolution-v1: $failures"; exit 1; }
