#!/bin/sh
# The lowering catalogue (fsm/rune-lowering-catalogue-v1.config.rune) is DATA, not a lifecycle: a
# Scry-validated config whose evidence phases are computed, never stored (Engram: a phase is the
# meet over grounds-in edges). This suite checks, independently of Weave:
#   - Scry confirms the catalogue as a config Rune and its IR is canonical;
#   - referential integrity: entries ascend by name, every derived-from target exists and is acyclic,
#     every cited theorem is registered (a typo is not silently a quantum), every entry has a VM
#     and an aarch64 lowering, and no entry stores a phase;
#   - today, with an empty receipts registry, EVERY entry is a quantum and nothing is admitted (the
#     honest state: no oracle receipt exists yet);
#   - with every needed receipt present each entry computes to observable and all are admitted; with
#     only the add16c receipt just add16c, add32 and add64 are admitted;
#   - the fold can fail: each injected mistake in it is caught by at least one scenario.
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
"$scry" "$tmp/c.config.rune" >"$tmp/c.ir" 2>"$tmp/c.err" || { echo "FAIL Scry refused the catalogue: $(head -c 200 "$tmp/c.err")" >&2; exit 1; }

PYTHONPATH="$here" python3 - "$tmp/c.ir" <<'PY'
import sys, re
import evidence_fold as f
ir = open(sys.argv[1]).read()
entries, theorems, receipts = f.load(ir)

# ---- referential integrity
names = list(entries)
assert names == sorted(names), f'entries are not in strict ascending order: {names}'
assert len(set(names)) == len(names)
for n, e in entries.items():
    assert set(e['lowerings']) >= {'vm', 'aarch64'}, f'{n}: needs a vm and an aarch64 lowering'
    for kind, ident in e['grounds']:
        assert kind in ('theorem', 'receipt', 'choice', 'derived-from'), f'{n}: unknown ground {kind}'
        if kind == 'derived-from': assert ident in entries, f'{n}: derived-from {ident} does not exist'
        if kind == 'theorem': assert ident in theorems, f'{n}: theorem {ident} is not registered'
assert not re.search(r'\((phase|fidelity-phase)\s', ir), 'a phase must be computed, never stored'
assert not any(k == 'choice' for e in entries.values() for k, _ in e['grounds']), 'a choice must not appear in a fidelity ground (membership is recorded separately)'
needed = {i for e in entries.values() for k, i in e['grounds'] if k == 'receipt'}

# ---- scenarios
def run(rc, variant='reference'):
    return f.fold(entries, theorems, rc, variant)

today = run(receipts)
assert receipts == set(), 'the receipts registry must be empty until an oracle writes a receipt'
assert set(today.values()) == {'quantum'}, today
assert f.admitted(today) == [], 'nothing may be admitted without receipts'

full = run(needed)
assert set(full.values()) == {'observable'}, full
assert f.admitted(full) == sorted(entries)

partial = run({'exhaustive-add16c'})
assert f.admitted(partial) == ['add16c', 'add32', 'add64'], partial
assert partial['and'] == 'quantum' and partial['rotr32'] == 'quantum'

# synthetic cases for the meet law
syn_e = {
    'g':  {'grounds': [('receipt', 'r')], 'lowerings': ['vm', 'aarch64']},
    'ch': {'grounds': [('theorem', 't'), ('choice', 'c')], 'lowerings': []},
    'em': {'grounds': [], 'lowerings': []},
    'dv': {'grounds': [('theorem', 't'), ('derived-from', 'g')], 'lowerings': []},
    'th': {'grounds': [('theorem', 't')], 'lowerings': []},
    'dd': {'grounds': [('derived-from', 'th')], 'lowerings': []},
}
syn = lambda v='reference', r={'r'}: f.fold(syn_e, {'t'}, r, v)
ref = syn()
assert ref == {'g': 'observable', 'ch': 'designed', 'em': 'quantum', 'dv': 'observable', 'th': 'axiom', 'dd': 'derived'}, ref
assert syn(r=set())['g'] == 'quantum' and syn(r=set())['dv'] == 'quantum'

# a cycle in derived-from is refused
try:
    f.fold({'a': {'grounds': [('derived-from', 'b')]}, 'b': {'grounds': [('derived-from', 'a')]}}, set(), set())
    raise SystemExit('a derived-from cycle was accepted')
except AssertionError as e:
    assert 'cycle' in str(e)

# ---- the fold can fail: every mutant disagrees with the expectations somewhere
def passes(variant):
    try:
        t = run(receipts, variant); assert set(t.values()) == {'quantum'}
        assert run(needed, variant) == full
        assert f.admitted(run({'exhaustive-add16c'}, variant)) == ['add16c', 'add32', 'add64']
        assert syn(variant) == ref
        return True
    except AssertionError:
        return False
for v in ['unregistered-receipt-counts', 'choice-ignored', 'empty-is-designed', 'derivation-ignored', 'max-not-meet']:
    assert not passes(v), f'the evidence fold mutant survived: {v}'
    print(f'  caught: {v}')
assert passes('reference')
print(f'  {len(entries)} entries; today all quantum and none admitted; with receipts all observable; the fold equals its expectations')
PY
echo 'PASS lowering catalogue: Scry confirms the data, every phase is computed by an independent meet, nothing is admitted without a receipt, and the fold can fail'
