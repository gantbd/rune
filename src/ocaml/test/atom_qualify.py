"""Qualify the VM built-ins of the lowering catalogue: for every atom, the two independent expanders of its canonical
schema (OCaml, Python) must produce the same table digest; the built-ins must produce that digest too, on every row;
and every injected fault in the built-in must change it (an oracle that cannot fail grounds nothing).

  atom_qualify.py check [ATOM ...]  recompute everything (or only the named atoms) and compare with fsm/rune-atom-receipts-v1.config.rune (exit 1 on a difference)
  atom_qualify.py write     recompute everything and write the receipts
Both need the oracle built:  (cd src/ocaml && dune build ./frontdoor/atom_oracle.exe ./scry.exe)"""
import os, subprocess, sys
import atom_receipts as r

ORACLE = os.path.join(r.OCAML, '_build', 'default', 'frontdoor', 'atom_oracle.exe')
SCRY = os.path.join(r.OCAML, '_build', 'default', 'scry.exe')
CATALOGUE = os.path.join(r.ROOT, 'fsm', 'rune-lowering-catalogue-v1.config.rune')
RECEIPTS = os.path.join(r.ROOT, 'fsm', 'rune-atom-receipts-v1.config.rune')

FAULTS = {
    'add16c': ['one-row', 'carry-bit15', 'cin-ignored', 'no-wrap'],
    'and1': ['one-row', 'or-instead'], 'or1': ['one-row', 'xor-instead'], 'xor1': ['one-row', 'or-instead'],
    'not1': ['one-row', 'identity'], 'eq8': ['one-row', 'le-instead'], 'lt8': ['one-row', 'le-instead', 'signed'],
}

def run(cmd):
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode != 0: raise SystemExit(f'{" ".join(cmd)}: {p.stderr.strip()[:200]}')
    kv = dict(x.split('=', 1) for x in p.stdout.split())
    return int(kv['rows']), int(kv['chunks']), kv['table']

def qualify(atom, log=print):
    rows, chunks, ocaml = run([ORACLE, 'schema', atom])
    rows2, chunks2, python = run([sys.executable, os.path.join(r.HERE, 'atom_expander.py'), atom])
    if (rows, chunks, ocaml) != (rows2, chunks2, python):
        raise SystemExit(f'{atom}: the two expanders disagree: ocaml {ocaml} python {python}')
    _, _, builtin = run([ORACLE, 'builtin', atom])
    if builtin != ocaml:
        raise SystemExit(f'{atom}: the built-in differs from the canonical schema on some row ({builtin} against {ocaml})')
    for fault in FAULTS[atom]:
        _, _, bad = run([ORACLE, 'builtin', atom, '--fault', fault])
        if bad == ocaml: raise SystemExit(f'{atom}: the injected fault {fault} was NOT detected, so this oracle cannot fail')
    log(f'  {atom}: {rows} rows; the OCaml and Python expanders and the built-in agree; {len(FAULTS[atom])} injected faults each change the digest')
    return rows, chunks, ocaml

def records(log=print, only=None):
    cat = subprocess.run([SCRY, CATALOGUE], capture_output=True, text=True, check=True).stdout
    out = {}
    for atom in sorted(FAULTS):
        if only and atom not in only: continue
        rows, chunks, table = qualify(atom, log)
        out[f'exhaustive-{atom}-vm'] = dict(atom=atom, lowering='vm', rows=str(rows), chunks=str(chunks), table_digest=table,
                                            entry_digest=r.entry_digest(cat, atom), builtin_digest=r.builtin_digest(),
                                            oracle_digest=r.oracle_digest(), faults=str(len(FAULTS[atom])))
    return out

def render(recs):
    lines = ['(config rune-atom-receipts-v1', '  (codec', '    (version 1)',
             '    (maturity (what "receipts of the oracle that compares each VM built-in of the lowering catalogue with the table of its canonical schema on every row; written by make qualify-atoms and recomputed by make test-atom-receipts; a receipt is valid only while its three bindings hold")))']
    for rid in sorted(recs):
        v = recs[rid]
        lines += [f'  (receipt {rid}', f'    (atom {v["atom"]}) (lowering {v["lowering"]})', f'    (rows {v["rows"]}) (chunks {v["chunks"]})',
                  f'    (table-digest {v["table_digest"]}) (entry-digest {v["entry_digest"]})',
                  f'    (builtin-digest {v["builtin_digest"]}) (oracle-digest {v["oracle_digest"]})',
                  f'    (expanders ocaml python) (faults-caught {v["faults"]}))']
    return '\n'.join(lines) + ')\n'

if __name__ == '__main__':
    mode = sys.argv[1] if len(sys.argv) > 1 else ''
    only = set(sys.argv[2:]) or None
    if mode not in ('check', 'write') or (mode == 'write' and only): sys.exit(__doc__)
    recs = records(only=only)
    text = render(recs)
    if mode == 'write':
        open(RECEIPTS, 'w').write(text)
        subprocess.run([os.path.join(r.OCAML, '_build', 'default', 'frontdoor', 'rune.exe'), 'scribe', RECEIPTS], check=True)
        print(f'wrote {len(recs)} receipts to {RECEIPTS}')
    else:
        ir = subprocess.run([SCRY, RECEIPTS], capture_output=True, text=True, check=True).stdout
        have = r.load(ir)
        want = {rid: {'atom': v['atom'], 'lowering': v['lowering'], 'rows': v['rows'], 'chunks': v['chunks'], 'table-digest': v['table_digest'],
                      'entry-digest': v['entry_digest'], 'builtin-digest': v['builtin_digest'], 'oracle-digest': v['oracle_digest']}
                for rid, v in recs.items()}
        have = {k: v for k, v in have.items() if not only or v['atom'] in only}
        bad = [rid for rid in sorted(set(have) | set(want)) if {k: have.get(rid, {}).get(k) for k in want.get(rid, {})} != want.get(rid)]
        if bad: sys.exit('the committed receipts differ from a fresh run: ' + ', '.join(bad))
        print(f'the {len(have)} committed receipts equal a fresh run')
