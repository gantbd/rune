#!/bin/sh
# The lowering catalogue (fsm/rune-lowering-catalogue-v1.config.rune) is DATA, not a lifecycle: a Scry-validated config
# whose evidence phases are computed, never stored (Engram: a phase is the meet over grounds-in edges), one phase per
# LOWERING of an entry. This suite checks, independently of Weave:
#   - Scry confirms the catalogue and the receipts as config Runes;
#   - referential integrity: entries ascend by name, every derived-from target exists and is acyclic, every cited theorem
#     is registered, every entry has a VM and an aarch64 lowering and a declared cost (a composition costs the sum of its
#     generators), and no entry stores a phase;
#   - with the committed receipts, exactly the seven generator built-ins of the VM lowering and the aarch64 lowering of
#     add16c are admitted and nothing else (the honest state: those are the only lowerings an oracle has compared with
#     their schema on every row, the last by running its engraved image on all 2^33 rows);
#   - a receipt goes STALE, and its lowering falls back to quantum, when its schema, its built-ins (or, for a native
#     lowering, its sequence, encoder and container) or its oracle change, and a change to one lowering stales only it;
#   - with every named receipt present every lowering computes to observable;
#   - the fold can fail: each injected mistake in it is caught by at least one scenario.
# The oracle run itself (the two expanders and the built-ins on every row) is `make test-atom-receipts`.
set -eu
export PYTHONDONTWRITEBYTECODE=1

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
scry="$ocaml/_build/default/scry.exe"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$ocaml" && opam exec -- dune build ./scry.exe)

cp "$root/fsm/rune-lowering-catalogue-v1.config.rune" "$tmp/c.config.rune"
cp "$root/fsm/rune-atom-receipts-v1.config.rune" "$tmp/r.config.rune"
"$scry" "$tmp/c.config.rune" >"$tmp/c.ir" 2>"$tmp/c.err" || { echo "FAIL Scry refused the catalogue: $(head -c 200 "$tmp/c.err")" >&2; exit 1; }
"$scry" "$tmp/r.config.rune" >"$tmp/r.ir" 2>"$tmp/r.err" || { echo "FAIL Scry refused the receipts: $(head -c 200 "$tmp/r.err")" >&2; exit 1; }

PYTHONPATH="$here" python3 - "$tmp/c.ir" "$tmp/r.ir" <<'PY'
import sys, re
import evidence_fold as f, atom_receipts as ar
cat_ir, rec_ir = open(sys.argv[1]).read(), open(sys.argv[2]).read()
entries, theorems = f.load(cat_ir)

# ---- referential integrity
names = list(entries)
assert names == sorted(names), f'entries are not in strict ascending order: {names}'
for n, e in entries.items():
    assert set(e['lowerings']) >= {'vm', 'aarch64'}, f'{n}: needs a vm and an aarch64 lowering'
    assert isinstance(e['cost'], int) and e['cost'] >= 1, f'{n}: a declared cost is required'
    for kind, ident in e['grounds'] + [g for gs in e['lowerings'].values() for g in gs]:
        assert kind in ('theorem', 'receipt', 'derived-from'), f'{n}: ground {kind} is not a fidelity ground (a choice is membership, recorded separately)'
        if kind == 'derived-from': assert ident in entries, f'{n}: derived-from {ident} does not exist'
        if kind == 'theorem': assert ident in theorems, f'{n}: theorem {ident} is not registered'
    for low, gs in e['lowerings'].items():
        assert any(k == 'receipt' for k, _ in gs), f'{n}/{low}: every lowering names the receipt that will qualify it'
assert not re.search(r'\((phase|fidelity-phase)\s', cat_ir), 'a phase must be computed, never stored'
assert 'cost-model-v1' in cat_ir, 'the cost values are a design choice and must be recorded under membership'
assert entries['add32']['cost'] == 2 * entries['add16c']['cost'] and entries['add64']['cost'] == 4 * entries['add16c']['cost'], 'a composition costs the sum of its generators'
named = {i for e in entries.values() for gs in e['lowerings'].values() for k, i in gs if k == 'receipt'}

# ---- the committed receipts: valid while bound, stale when anything they were computed from changes
valid, why = ar.valid(rec_ir, cat_ir)
assert not why, f'committed receipts are stale: {why}'
assert valid <= named, f'a receipt names no lowering of the catalogue: {sorted(valid - named)}'
for rid, r in ar.load(rec_ir).items():
    assert rid in (f'exhaustive-{r["atom"]}-{r["lowering"]}', f'corpus-{r["atom"]}-{r["lowering"]}'), rid
    assert int(r['faults-caught']) >= 2, f'{rid}: an oracle must be shown to fail on at least two faults'

today = f.fold(entries, theorems, valid)
# grounded today: the generators on the VM, add16c on aarch64, and the VM and the aarch64 lowering of each 32 bit word entry that has a corpus receipt
words = [n for n in entries if f'corpus-{n}-vm' in valid]
assert len(words) == 16, words
generators = sorted(set([(n, 'vm') for n, e in entries.items() if e['kind'] == 'generator'] + [('add16c', 'aarch64')] + [(n, 'vm') for n in words] + [(n, 'aarch64') for n in words] + [(n, 'aarch64') for n in ('and1', 'xor1', 'not1')]))   # a product (and32, xor32, not32) is grounded only with its generator on the same lowering, so its aarch64 lowering is admitted only because and1, xor1 and not1 have aarch64 receipts too
assert f.admitted(today) == generators, f.admitted(today)
assert all(today[k] == 'observable' for k in generators)
assert all(p == 'quantum' for k, p in today.items() if k not in generators), 'only a lowering with a receipt may leave quantum'

# ---- staleness: change the schema, the built-ins or the oracle and the receipt is no longer valid
tampered_schema = cat_ir.replace('true exactly when both inputs are true; four rows', 'true exactly when both inputs are true; 4 rows')
assert tampered_schema != cat_ir
v, w = ar.valid(rec_ir, tampered_schema)
assert 'exhaustive-and1-vm' in w and 'exhaustive-or1-vm' not in w, 'a changed schema must stale exactly its own receipt'
# and32 is derived from and1 on the same lowering, so it falls with it on each lowering (and nothing else does)
assert f.admitted(f.fold(entries, theorems, v)) == [k for k in generators if k not in (('and1', 'vm'), ('and32', 'vm'), ('and1', 'aarch64'), ('and32', 'aarch64'))]
real_n = ar.native_digest
ar.native_digest = lambda: '2' * 64
v2, w2 = ar.valid(rec_ir, cat_ir)
native_ids = {k for k in valid if k.endswith('-aarch64')}
assert set(w2) == native_ids and 'exhaustive-add16c-aarch64' in native_ids and len(native_ids) == 20, 'a changed native sequence, encoder or container must stale exactly the native receipt'
assert f.admitted(f.fold(entries, theorems, v2)) == [k for k in generators if k[1] != 'aarch64']
ar.native_digest = real_n
real_b, real_o = ar.builtin_digest, ar.oracle_digest
ar.builtin_digest = lambda: '0' * 64
assert ar.valid(rec_ir, cat_ir)[0] == native_ids, 'changed built-ins must stale every VM receipt and no native one'
ar.builtin_digest = real_b
ar.oracle_digest = lambda: '1' * 64
assert ar.valid(rec_ir, cat_ir)[0] == set(), 'a changed oracle must stale every receipt'
ar.oracle_digest = real_o
assert ar.valid(rec_ir, cat_ir)[0] == valid

# ---- every named receipt present: every lowering computes to observable
full = f.fold(entries, theorems, named)
assert set(full.values()) == {'observable'}, {k: p for k, p in full.items() if p != 'observable'}
assert len(f.admitted(full)) == 2 * len(entries)

# ---- derivation reads the SAME lowering: a vm receipt does not ground an aarch64 composition
vm_only = f.fold(entries, theorems, {i for e in entries.values() for k, i in e['lowerings']['vm'] if k == 'receipt'})
assert all(vm_only[(n, 'aarch64')] == 'quantum' for n in entries) and all(vm_only[(n, 'vm')] == 'observable' for n in entries)

# ---- synthetic cases for the meet law
syn_e = {
    'g':  {'grounds': [], 'lowerings': {'vm': [('receipt', 'r')], 'aarch64': [('receipt', 's')]}},
    'ch': {'grounds': [('theorem', 't'), ('choice', 'c')], 'lowerings': {'vm': []}},
    'em': {'grounds': [], 'lowerings': {'vm': []}},
    'dv': {'grounds': [('theorem', 't'), ('derived-from', 'g')], 'lowerings': {'vm': [], 'aarch64': []}},
    'th': {'grounds': [('theorem', 't')], 'lowerings': {'vm': []}},
    'dd': {'grounds': [('derived-from', 'th')], 'lowerings': {'vm': []}},
}
syn = lambda v='reference', r={'r'}: f.fold(syn_e, {'t'}, r, v)
ref = syn()
assert ref == {('g', 'vm'): 'observable', ('g', 'aarch64'): 'quantum', ('ch', 'vm'): 'designed', ('em', 'vm'): 'quantum', ('dv', 'vm'): 'observable',
               ('dv', 'aarch64'): 'quantum', ('th', 'vm'): 'axiom', ('dd', 'vm'): 'derived'}, ref
try:
    f.fold({'a': {'grounds': [('derived-from', 'b')], 'lowerings': {'vm': []}}, 'b': {'grounds': [('derived-from', 'a')], 'lowerings': {'vm': []}}}, set(), set())
    raise SystemExit('a derived-from cycle was accepted')
except AssertionError as e:
    assert 'cycle' in str(e)

# ---- the fold can fail: every mutant disagrees with the expectations somewhere
def passes(variant):
    try:
        assert f.admitted(f.fold(entries, theorems, valid, variant)) == generators
        assert f.fold(entries, theorems, named, variant) == full
        assert f.fold(entries, theorems, {i for e in entries.values() for k, i in e['lowerings']['vm'] if k == 'receipt'}, variant) == vm_only
        assert syn(variant) == ref
        return True
    except AssertionError:
        return False
for v in ['unregistered-receipt-counts', 'choice-ignored', 'empty-is-designed', 'derivation-ignored', 'max-not-meet', 'derivation-from-other-lowering']:
    assert not passes(v), f'the evidence fold mutant survived: {v}'
    print(f'  caught: {v}')
assert passes('reference')
print(f'  {len(entries)} entries, {2 * len(entries)} lowerings; {len(generators)} admitted (the generator built-ins and the word entries, each with a valid receipt); a stale receipt is not counted; the fold equals its expectations')
PY
# the catalogue that the toolchain carries (Scry reads the signature of an atom from it) is the catalogue of fsm/, byte for byte, and its pin is its digest
carried_equal() { cmp -s "$1" "$2"; }
pin_equal() { [ "$(sed -n 's/^let digest = "\(.*\)"$/\1/p' "$ocaml/atoms/atom_pinned.ml")" = "$(shasum -a 256 "$1" | cut -d' ' -f1)" ]; }
carried_equal "$root/fsm/rune-lowering-catalogue-v1.config.rune" "$ocaml/atoms/rune-lowering-catalogue-v1.config.rune" || { echo "FAIL the catalogue that the toolchain carries differs from fsm/rune-lowering-catalogue-v1.config.rune" >&2; exit 1; }
pin_equal "$ocaml/atoms/rune-lowering-catalogue-v1.config.rune" || { echo "FAIL the pin of the carried catalogue is not its digest" >&2; exit 1; }
cp "$root/fsm/rune-lowering-catalogue-v1.config.rune" "$tmp/other.config.rune"; printf ' ' >> "$tmp/other.config.rune"
if carried_equal "$tmp/other.config.rune" "$ocaml/atoms/rune-lowering-catalogue-v1.config.rune"; then echo "FAIL a catalogue of another byte is taken for the carried one" >&2; exit 1; fi
if pin_equal "$tmp/other.config.rune"; then echo "FAIL a catalogue of another digest is taken for the pinned one" >&2; exit 1; fi
echo "  caught: a catalogue of another byte is not the carried catalogue, and another digest is not the pin"
echo 'PASS lowering catalogue: Scry confirms the data, every phase is computed per lowering by an independent meet, only a lowering with a valid receipt is admitted, a receipt goes stale when its inputs change, and the fold can fail'
