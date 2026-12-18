#!/usr/bin/env python3
"""An independent reader of rune.melts/1, profile boolean-single/1 (req/melts-v1.md): trust first, then structure, then the decision recomputed
against the pinned table. It never loads the producer and trusts nothing the bundle says about itself. Usage: melts_reader.py DIR TRUSTED_SHA256.
Prints one JSON object with the verdict (verified, incomplete, divergent, invalid, unsupported); exit 0 only for verified."""
import hashlib, json, os, re, sys

LIMIT = 65536

def fail(verdict, why):
    raise Failure(verdict, why)

class Failure(Exception):
    pass

def need(ok, why, verdict='invalid'):
    if not ok:
        fail(verdict, why)

def load(directory, name):
    path = os.path.join(directory, name)
    try:
        st = os.lstat(path)
    except FileNotFoundError:
        fail('incomplete', 'missing ' + name)
    need(os.path.isfile(path) and not os.path.islink(path), 'regular file ' + name)
    need(st.st_size <= LIMIT, 'file limit ' + name)
    return open(path, 'rb').read()

def obj(raw):
    def pairs(items):
        d = dict(items)
        need(len(d) == len(items), 'duplicate key')
        return d
    def const(_):
        fail('invalid', 'nonfinite number')
    try:
        value = json.loads(raw.decode('utf-8'), object_pairs_hook=pairs, parse_constant=const)
    except (ValueError, UnicodeDecodeError):
        fail('invalid', 'not json')
    need(isinstance(value, dict), 'object required')
    return value

def keys(item, names, **types):
    want = set(names.split()) | set(types)
    need(isinstance(item, dict) and set(item) == want, 'field set')
    for name in names.split():
        need(isinstance(item[name], str) and item[name] != '', 'string field ' + name)
    for name, kind in types.items():
        need(type(item[name]) is kind, 'type of ' + name)
        if kind is int:
            need(item[name] >= 0, 'negative ' + name)

def verify(directory, trusted):
    out = {'verdict': 'invalid', 'verified_through': 0}
    try:
        raw = load(directory, 'manifest.json')
        need(hashlib.sha256(raw).hexdigest() == trusted, 'the manifest is not the trusted one')
        manifest = obj(raw)
        need(manifest.get('schema') == 'rune.melts/1' and manifest.get('profile') == 'boolean-single/1', 'profile', 'unsupported')
        keys(manifest, 'schema profile run producer generation machine_sha256 records_sha256', count=int)
        need(manifest['count'] == 6, 'count')
        for k in ('machine_sha256', 'records_sha256'):
            need(re.fullmatch('[0-9a-f]{64}', manifest[k]) is not None, 'digest form')
        machine_raw = load(directory, 'machine.json')
        need(hashlib.sha256(machine_raw).hexdigest() == manifest['machine_sha256'], 'machine digest')
        machine = obj(machine_raw)
        keys(machine, 'machine initial gate', yes=dict, no=dict)
        for k in ('yes', 'no'):
            keys(machine[k], 'edge to signal')
        need(machine['yes']['edge'] != machine['no']['edge'], 'one edge for both answers')
        records_raw = load(directory, 'records.jsonl')
        need(records_raw.endswith(b'\n'), 'the segment is not sealed', 'incomplete')
        lines = records_raw[:-1].split(b'\n')
        need(len(lines) >= 6, 'records are missing', 'incomplete')
        need(len(lines) == 6 and hashlib.sha256(records_raw).hexdigest() == manifest['records_sha256'], 'segment digest')
        rows = []
        for n, line in enumerate(lines, 1):
            need(len(line) + 1 <= 8192 and b'\r' not in line, 'line')
            row = obj(line)
            keys(row, 'run producer generation span kind', seq=int, ns=int, data=dict)
            need(all(row[k] == manifest[k] for k in ('run', 'producer', 'generation')), 'identity')
            need(row['seq'] == n, 'sequence')
            need(row['kind'] == ('enter', 'decision', 'signal', 'log', 'metric', 'exit')[n - 1], 'kind order')
            if rows:
                need(row['span'] == rows[0]['span'] and row['ns'] >= rows[-1]['ns'], 'span and time')
            rows.append(row)
        shapes = [('state', {}), ('from gate edge to', {'answer': bool}), ('symbol direction edge occurrence', {}), ('code', {'decision_seq': int}),
                  ('name unit', {'value': int}), ('state outcome', {})]
        for row, (names, types) in zip(rows, shapes):
            keys(row['data'], names, **types)
        initial = machine['initial']
        branch = machine['yes' if rows[1]['data']['answer'] else 'no']
        expected = [{'state': initial},
                    {'from': initial, 'gate': machine['gate'], 'edge': branch['edge'], 'to': branch['to']},
                    {'symbol': branch['signal'], 'direction': 'emit', 'edge': branch['edge']},
                    {'code': 'edge-verified', 'decision_seq': 2},
                    {'name': 'decision.duration', 'unit': 'ns', 'value': rows[1]['ns'] - rows[0]['ns']},
                    {'state': branch['to'], 'outcome': 'returned'}]
        for n, (row, want) in enumerate(zip(rows, expected), 1):
            for k, v in want.items():
                need(row['data'][k] == v, f"{row['kind']}.{k}", 'divergent')
            out['verified_through'] = n
        out.update(verdict='verified', last_state=branch['to'], signal=branch['signal'], outcome='returned', run=manifest['run'])
    except Failure as e:
        out.update(verdict=e.args[0], reason=e.args[1])
    return out

if __name__ == '__main__':
    report = verify(sys.argv[1], sys.argv[2])
    print(json.dumps(report, sort_keys=True))
    sys.exit(0 if report['verdict'] == 'verified' else 1)
