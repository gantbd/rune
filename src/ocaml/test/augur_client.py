"""A scripted Language Server client and the oracle checks for `rune augur`. The server is a black box:
its diagnostics must equal `rune scry`'s verdict, its formatting must equal `rune scribe`, it serves nothing
else, and it writes nothing outside its private scratch directory."""
import json, os, subprocess, tempfile, glob

class Client:
    def __init__(self, rune, tmpdir):
        env = dict(os.environ, TMPDIR=tmpdir)
        self.p = subprocess.Popen([rune, 'augur'], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
        self.n = 0
    def send_raw(self, body):
        self.p.stdin.write(b'Content-Length: %d\r\n\r\n' % len(body) + body); self.p.stdin.flush()
    def send(self, obj): self.send_raw(json.dumps(obj).encode())
    def recv(self):
        n = None
        while True:
            line = self.p.stdout.readline()
            assert line, 'server closed its output: ' + self.p.stderr.read().decode()[:200]
            if line == b'\r\n': break
            if line.lower().startswith(b'content-length:'): n = int(line.split(b':')[1])
        return json.loads(self.p.stdout.read(n))
    def request(self, method, params=None):
        self.n += 1
        self.send({'jsonrpc': '2.0', 'id': self.n, 'method': method, 'params': params or {}})
        m = self.recv(); assert m.get('id') == self.n, m; return m
    def notify(self, method, params): self.send({'jsonrpc': '2.0', 'method': method, 'params': params})
    def open(self, uri, text, version=1):
        self.notify('textDocument/didOpen', {'textDocument': {'uri': uri, 'text': text, 'version': version}}); return self.recv()['params']
    def change(self, uri, text, version=2):
        self.notify('textDocument/didChange', {'textDocument': {'uri': uri, 'version': version}, 'contentChanges': [{'text': text}]}); return self.recv()['params']
    def close(self): self.notify('textDocument/didClose', {'textDocument': {'uri': 'x'}})
    def finish(self, shutdown=True):
        if shutdown: self.request('shutdown')
        self.notify('exit', {}); return self.p.wait()

def apply_edit(text, edits):
    if not edits: return text
    assert len(edits) == 1
    r = edits[0]['range']; lines = text.split('\n')
    assert r['start'] == {'line': 0, 'character': 0} and r['end']['line'] == len(lines) - 1, 'edit must replace the whole document'
    return edits[0]['newText']

def scry_ok(rune, path, work):
    return subprocess.run([rune, 'scry', path, '-o', path + '.ir'], capture_output=True).returncode == 0

def corpus_check(rune, root, work, files):
    tmp = os.path.join(work, 'tmp'); os.makedirs(tmp, exist_ok=True)
    c = Client(rune, tmp); init = c.request('initialize')['result']
    assert set(init['capabilities']) == {'textDocumentSync', 'documentFormattingProvider', 'positionEncoding'}, init
    agree = refused = 0
    for i, f in enumerate(files):
        text = open(f, encoding='utf-8').read()
        name = f'{i}-{os.path.basename(f)}'; src = os.path.join(work, name)
        open(src, 'w', encoding='utf-8').write(text)
        uri = 'file://' + src
        diags = c.open(uri, text)['diagnostics']
        ok = scry_ok(rune, src, work)
        assert (diags == []) == ok, f'{f}: diagnostics {diags[:1] if diags else "empty"} but rune scry {"accepts" if ok else "refuses"}'
        r = c.request('textDocument/formatting', {'textDocument': {'uri': uri}})
        if not ok:
            assert 'error' in r and r['error']['code'] == -32803, f'{f}: formatting a refused document must fail'; refused += 1
        else:
            out = os.path.join(work, 'out-' + name)
            assert subprocess.run([rune, 'scribe', '-o', out, src], capture_output=True).returncode == 0
            assert apply_edit(text, r['result']) == open(out, encoding='utf-8').read(), f'{f}: formatting differs from rune scribe'
            agree += 1
        c.notify('textDocument/didClose', {'textDocument': {'uri': uri}}); assert c.recv()['params']['diagnostics'] == []
    assert c.finish() == 0
    leftovers = os.listdir(tmp); assert not leftovers, f'scratch not removed: {leftovers}'
    return agree, refused

def behaviour_check(rune, root, work):
    tmp = os.path.join(work, 'btmp'); os.makedirs(tmp, exist_ok=True)
    # a request before initialize is refused; the server then initializes and shuts down cleanly
    c = Client(rune, tmp); r = c.request('textDocument/formatting', {}); assert r['error']['code'] == -32002, r
    c.request('initialize'); assert c.finish() == 0, 'shutdown then exit must exit 0'
    # exit without shutdown is a failure exit
    c = Client(rune, tmp); c.request('initialize'); assert c.finish(shutdown=False) == 1, 'exit without shutdown must exit 1'
    # nothing else is served; unknown notifications are ignored; bad JSON is answered, not fatal
    c = Client(rune, tmp); c.request('initialize')
    for method in ('textDocument/hover', 'textDocument/completion', 'textDocument/rename', 'workspace/symbol'):
        assert c.request(method)['error']['code'] == -32601, method
    c.notify('$/setTrace', {'value': 'off'}); c.notify('workspace/didChangeConfiguration', {})
    c.send_raw(b'{not json'); m = c.recv(); assert m['error']['code'] == -32700 and m['id'] is None, m
    # a real file on disk is never touched, and the document lifecycle is exact
    d = os.path.join(work, 'doc'); os.makedirs(d, exist_ok=True)
    path = os.path.join(d, 'a.machine.rune'); uri = 'file://' + path
    good = open(os.path.join(root, 'fsm', 'rune-engrave-target-layers-v1.machine.rune'), encoding='utf-8').read()
    open(path, 'w', encoding='utf-8').write('on disk, unsaved edits live only in the editor\n')
    before = (open(path, 'rb').read(), sorted(os.listdir(d)))
    assert c.open(uri, good)['diagnostics'] == []
    bad = '(machine caf\u00e9 (initial a) ; c\n)\n'
    dg = c.change(uri, bad)['diagnostics']
    assert len(dg) == 1 and dg[0].get('code') == 'comment-forbidden', dg
    # the report of Scry is total, so the document shows every fault, one diagnostic each, with its rule as the code
    several = open(os.path.join(root, 'src/ocaml/test/corpus/refusals/total-report-three-independent-faults.rune'), encoding='utf-8').read()
    dgs = c.open('file:///total/a.machine.rune', several)['diagnostics']
    assert [d.get('code') for d in dgs] == ['state-unreachable', 'state-two-ends', 'tiling-gap'], dgs
    # a cascade is a hint that names the faults it follows from; the root is the error
    casc = open(os.path.join(root, 'src/ocaml/test/corpus/refusals/total-report-cascades-follow-source-position.rune'), encoding='utf-8').read()
    dgc = c.open('file:///total/b.machine.rune', casc)['diagnostics']
    assert [(d.get('code'), d['severity']) for d in dgc] == [('edge-from-undeclared', 1), ('state-no-symbol-edge', 4), ('state-unreachable', 4)] and 'follows from edge-from-undeclared' in dgc[1]['message'], dgc
    # the column is Scry's byte column converted to UTF-16: the comment is the 27th character
    assert dg[0]['range']['start'] == {'line': 0, 'character': 26}, dg[0]['range']
    assert c.change(uri, good, 3)['diagnostics'] == [], 'a repaired document must clear'
    # formatting serves the document as last changed, not as first opened
    import sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import uglify
    other = uglify.uglify(open(os.path.join(root, 'fsm', 'rune-sha256-v1.machine.rune'), encoding='utf-8').read())
    assert c.change(uri, other, 4)['diagnostics'] == []
    want_path = os.path.join(d, 'want.machine.rune'); open(os.path.join(d, 'other.machine.rune'), 'w', encoding='utf-8').write(other)
    assert subprocess.run([rune, 'scribe', '-o', want_path, os.path.join(d, 'other.machine.rune')], capture_output=True).returncode == 0
    got = apply_edit(other, c.request('textDocument/formatting', {'textDocument': {'uri': uri}})['result'])
    assert got == open(want_path, encoding='utf-8').read(), 'formatting did not serve the last changed text'
    os.remove(want_path); os.remove(os.path.join(d, 'other.machine.rune'))
    assert c.change(uri, good, 5)['diagnostics'] == []
    fmt = c.request('textDocument/formatting', {'textDocument': {'uri': uri}}); assert 'result' in fmt
    c.notify('textDocument/didClose', {'textDocument': {'uri': uri}}); m = c.recv()
    assert m['params']['diagnostics'] == [] and m['params']['uri'] == uri
    assert c.request('textDocument/formatting', {'textDocument': {'uri': uri}})['error']['code'] == -32803, 'a closed document must not be formatted'
    # a ranged change cannot be applied under full sync: the document is stale and refused, never served
    assert c.open(uri, good)['diagnostics'] == []
    c.notify('textDocument/didChange', {'textDocument': {'uri': uri, 'version': 9}, 'contentChanges': [{'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}, 'text': 'x'}]})
    m = c.recv(); assert 'stale' in m['params']['diagnostics'][0]['message'], m
    assert c.request('textDocument/formatting', {'textDocument': {'uri': uri}})['error']['code'] == -32803
    # bounds: an oversized document and the 65th open document are refused, not partially served
    big = c.open('file:///big/a.machine.rune', 'x' * (1024 * 1024 + 1))['diagnostics']
    assert len(big) == 1 and 'bound' in big[0]['message'], big
    for k in range(63): c.open(f'file:///many/{k}.machine.rune', '(machine m)')
    over = c.open('file:///many/over.machine.rune', '(machine m)')['diagnostics']
    assert len(over) == 1 and 'too many' in over[0]['message'], over
    assert c.finish() == 0
    assert (open(path, 'rb').read(), sorted(os.listdir(d))) == before, 'augur touched a user path'
    assert not os.listdir(tmp), f'scratch not removed: {os.listdir(tmp)}'
