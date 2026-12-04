"""Qualify the lowerings of the lowering catalogue. The VM built-ins: of the lowering catalogue: for every atom, the two independent expanders of its canonical
schema (OCaml, Python) must produce the same table digest; the built-ins must produce that digest too, on every row;
and every injected fault in the built-in must change it (an oracle that cannot fail grounds nothing). A native lowering
(add16c on aarch64) must in addition equal the system assembler word for word, be straight-line, and produce the same table
digest when its engraved image is RUN on every row; its own injected faults, in the sequence and in the harness, must each
change that digest.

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

# the 32 bit word atoms: a corpus, not a table, grounds them (rune-word-corpus-v1); their receipts are named corpus-ATOM-vm
FAULTS.update({'and32': ['one-row', 'or-instead'], 'xor32': ['one-row', 'or-instead'], 'not32': ['one-row', 'identity', 'low-half'],
               'add32': ['one-row', 'carry-dropped', 'saturate']})
for _k in (2, 6, 7, 11, 13, 17, 18, 19, 22, 25): FAULTS[f'rotr32-{_k:02d}'] = ['one-row', 'rotate-left', 'amount-plus-one']
for _k in (3, 10): FAULTS[f'shr32-{_k:02d}'] = ['one-row', 'rotate-instead', 'arithmetic']
CORPUS = {a for a in FAULTS if a.endswith('32') or '32-' in a}

def receipt_id(atom, lowering): return f'{"corpus" if atom in CORPUS else "exhaustive"}-{atom}-{lowering}'

# the native lowerings: the assembler text of each word, and the faults of the sequence and of its harness
NATIVE = {'add16c': dict(asm=['movz x5, #0xffff', 'add x3, x0, x1', 'add x3, x3, x2', 'lsr w4, w3, #16', 'and x3, x3, x5'],
                         faults=['lsr15', 'no-carry-in', 'mask-fffe', 'b-skew'])}

# the 32 bit word entries: one word each, run by the word image on the 4096 corpus rows (le-input is a fault of the harness)
NATIVE.update({'and1': dict(asm=['and w3, w0, w1'], faults=['or-instead', 'le-input']),
               'xor1': dict(asm=['eor w3, w0, w1'], faults=['or-instead', 'le-input']),
               'not1': dict(asm=['eor x3, x0, #1'], faults=['identity', 'le-input']),
               'and32': dict(asm=['and w3, w0, w1'], faults=['or-instead', 'le-input']),
               'xor32': dict(asm=['eor w3, w0, w1'], faults=['or-instead', 'le-input']),
               'not32': dict(asm=['mvn w3, w0'], faults=['identity', 'le-input']),
               'add32': dict(asm=['add w3, w0, w1'], faults=['sub-instead', 'le-input'])})
for _k in (2, 6, 7, 11, 13, 17, 18, 19, 22, 25):
    NATIVE[f'rotr32-{_k:02d}'] = dict(asm=[f'ror w3, w0, #{_k}'], faults=['lsr-instead', 'amount-plus-one', 'le-input'])
for _k in (3, 10):
    NATIVE[f'shr32-{_k:02d}'] = dict(asm=[f'lsr w3, w0, #{_k}'], faults=['ror-instead', 'amount-plus-one', 'le-input'])

def words(atom):
    p = subprocess.run([ORACLE, 'words', atom], capture_output=True, text=True, check=True)
    return p.stdout.split()

def assembler_words(lines):
    import re, tempfile
    with tempfile.TemporaryDirectory() as d:
        open(f'{d}/a.s', 'w').write('.text\n' + '\n'.join(lines) + '\n')
        subprocess.run(['clang', '-c', '-arch', 'arm64', f'{d}/a.s', '-o', f'{d}/a.o'], check=True)
        out = subprocess.check_output(['otool', '-tvj', f'{d}/a.o']).decode().split('\n')
    return [l.split()[1] for l in out if re.match(r'^[0-9a-f]{16}\s', l)]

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

def qualify_native(atom, schema_digest, log=print):
    spec = NATIVE[atom]
    have, want = words(atom), assembler_words(spec['asm'])
    if have != want: raise SystemExit(f'{atom}: the sequence differs from the system assembler: {have} against {want}')
    rows, chunks, native = run([ORACLE, 'native', atom])
    if native != schema_digest:
        raise SystemExit(f'{atom}: the native lowering differs from the canonical schema on some row ({native} against {schema_digest})')
    for fault in spec['faults']:
        _, _, bad = run([ORACLE, 'native', atom, '--fault', fault])
        if bad == schema_digest: raise SystemExit(f'{atom}: the injected native fault {fault} was NOT detected, so this oracle cannot fail')
    log(f'  {atom} on aarch64: {len(have)} words equal the assembler; the engraved image run on {rows} rows gives the schema digest; {len(spec["faults"])} injected faults each change it')
    return r.sha(' '.join(have).encode())

def records(log=print, only=None):
    cat = subprocess.run([SCRY, CATALOGUE], capture_output=True, text=True, check=True).stdout
    out = {}
    for atom in sorted(FAULTS):
        if only and atom not in only: continue
        rows, chunks, table = qualify(atom, log)
        out[receipt_id(atom, 'vm')] = dict(atom=atom, lowering='vm', rows=str(rows), chunks=str(chunks), table_digest=table,
                                            entry_digest=r.entry_digest(cat, atom), builtin_digest=r.builtin_digest(),
                                            oracle_digest=r.oracle_digest(), faults=str(len(FAULTS[atom])))
        if atom in NATIVE:
            seq = qualify_native(atom, table, log)
            out[receipt_id(atom, 'aarch64')] = dict(atom=atom, lowering='aarch64', rows=str(rows), chunks=str(chunks), table_digest=table,
                                                     entry_digest=r.entry_digest(cat, atom), native_digest=r.native_digest(),
                                                     sequence_digest=seq, oracle_digest=r.oracle_digest(), faults=str(len(NATIVE[atom]['faults'])))
    return out

def render(recs):
    lines = ['(config rune-atom-receipts-v1', '  (codec', '    (version 1)',
             '    (maturity (what "receipts of the oracle that compares each VM built-in of the lowering catalogue with the table of its canonical schema on every row (a generator) or on the fixed corpus rune-word-corpus-v1 (a 32 bit word entry, which a table cannot enumerate and a theorem carries to every row); written by make qualify-atoms and recomputed by make test-atom-receipts; a receipt is valid only while its three bindings hold")))']
    for rid in sorted(recs):
        v = recs[rid]
        lines += [f'  (receipt {rid}', f'    (atom {v["atom"]}) (lowering {v["lowering"]})', f'    (rows {v["rows"]}) (chunks {v["chunks"]})',
                  f'    (table-digest {v["table_digest"]}) (entry-digest {v["entry_digest"]})',
                  (f'    (native-digest {v["native_digest"]}) (sequence-digest {v["sequence_digest"]}) (oracle-digest {v["oracle_digest"]})'
                   if v['lowering'] == 'aarch64' else f'    (builtin-digest {v["builtin_digest"]}) (oracle-digest {v["oracle_digest"]})'),
                  f'    (expanders ocaml python{" native" if v["lowering"] == "aarch64" else ""}) (faults-caught {v["faults"]}))']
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
                      'entry-digest': v['entry_digest'], 'oracle-digest': v['oracle_digest'],
                      **({'native-digest': v['native_digest'], 'sequence-digest': v['sequence_digest']} if v['lowering'] == 'aarch64'
                         else {'builtin-digest': v['builtin_digest']})}
                for rid, v in recs.items()}
        have = {k: v for k, v in have.items() if not only or v['atom'] in only}
        bad = [rid for rid in sorted(set(have) | set(want)) if {k: have.get(rid, {}).get(k) for k in want.get(rid, {})} != want.get(rid)]
        if bad: sys.exit('the committed receipts differ from a fresh run: ' + ', '.join(bad))
        print(f'the {len(have)} committed receipts equal a fresh run')
