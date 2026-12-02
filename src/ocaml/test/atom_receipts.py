"""Receipts of the lowering catalogue: what an oracle run records, and the bindings that make a receipt go STALE.

A receipt grounds one lowering of one atom. It is valid only while everything it was computed from is unchanged:
  entry-digest    SHA-256 of the entry's (kind, type, schema) clauses in Scry's canonical IR (so the schema it was
                  compared with is the schema now in the catalogue; the cost, a design choice, is not part of it)
  builtin-digest  SHA-256 of frontdoor/atom_builtins.ml, the VM built-ins that were compared
  oracle-digest   SHA-256 over the sources of the oracle itself (both expanders, the harness, the driver, this module)
  native-digest   (a native lowering only) SHA-256 over atom_native.ml, aarch64.ml and macho_container.ml: the sequence, the
                  encoder it comes from and the container of the evaluation image, in place of the VM built-ins
A stale receipt is not in the registry, so the fold computes quantum for the lowering and it is not admitted."""
import hashlib, os, sys
import evidence_fold as f

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
OCAML = os.path.join(ROOT, 'src', 'ocaml')
BUILTINS = os.path.join(OCAML, 'frontdoor', 'atom_builtins.ml')
ORACLE_SOURCES = [os.path.join(OCAML, 'frontdoor', 'atom_schema.ml'), os.path.join(OCAML, 'frontdoor', 'atom_oracle.ml'),
                  os.path.join(HERE, 'atom_expander.py'), os.path.join(HERE, 'atom_qualify.py'), os.path.join(HERE, 'atom_receipts.py')]

NATIVE_SOURCES = [os.path.join(OCAML, 'frontdoor', n) for n in ('atom_native.ml', 'aarch64.ml', 'macho_container.ml')]

def sha(b): return hashlib.sha256(b).hexdigest()
def file_sha(p): return sha(open(p, 'rb').read())

def show(x):
    return x if isinstance(x, str) else '(' + ' '.join(show(y) for y in x) + ')'

def entry_digest(catalogue_ir, atom):
    cfg = f.parse(catalogue_ir)
    for c in cfg[2:]:
        if f.head(c) == 'atom' and c[1] == atom:
            clauses = [x for x in c[2:] if f.head(x) in ('kind', 'type', 'schema')]
            return sha(show(['atom', atom] + clauses).encode())
    raise KeyError(atom)

def builtin_digest(): return file_sha(BUILTINS)
def native_digest(): return sha(''.join(file_sha(p) for p in NATIVE_SOURCES).encode())
def oracle_digest(): return sha(''.join(file_sha(p) for p in ORACLE_SOURCES).encode())

def load(receipts_ir):
    """{id: {field: value}}"""
    cfg = f.parse(receipts_ir)
    assert f.head(cfg) == 'config'
    out = {}
    for c in cfg[2:]:
        if f.head(c) == 'receipt':
            out[c[1]] = {x[0]: (x[1:] if len(x) > 2 else x[1]) for x in c[2:]}
    return out

def valid(receipts_ir, catalogue_ir):
    """the receipt ids that are still bound to what they were computed from"""
    out, why = set(), {}
    b, o, n = builtin_digest(), oracle_digest(), native_digest()
    for rid, r in load(receipts_ir).items():
        try:
            what = (r['native-digest'] == n) if r['lowering'] == 'aarch64' else (r['builtin-digest'] == b)
            ok = (r['entry-digest'] == entry_digest(catalogue_ir, r['atom']) and what and r['oracle-digest'] == o)
        except KeyError:
            ok = False
        if ok: out.add(rid)
        else: why[rid] = 'stale'
    return out, why
