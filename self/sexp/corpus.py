"""Every typed IR in a directory must round trip byte for byte through the reference printer.
usage: corpus.py DIR"""
import sys, os, glob, subprocess, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hum_reference as H

def parse(text):
    pos = 0
    n = len(text)
    def ws():
        nonlocal pos
        while pos < n and text[pos] in ' \n\t\r':
            pos += 1
    def atom_or_list():
        nonlocal pos
        ws()
        c = text[pos]
        if c == '(':
            pos += 1
            items = []
            while True:
                ws()
                if text[pos] == ')':
                    pos += 1
                    return items
                items.append(atom_or_list())
        if c == '"':
            pos += 1
            out = []
            while text[pos] != '"':
                ch = text[pos]
                if ch == '\\':
                    pos += 1
                    e = text[pos]
                    if e == 'n': out.append('\n'); pos += 1
                    elif e == 't': out.append('\t'); pos += 1
                    elif e == 'r': out.append('\r'); pos += 1
                    elif e == 'b': out.append('\b'); pos += 1
                    elif e in '"\\': out.append(e); pos += 1
                    elif e.isdigit(): out.append(chr(int(text[pos:pos+3]))); pos += 3
                    elif e == '\n':
                        pos += 1
                        while text[pos] in ' \t': pos += 1
                    else: raise ValueError('escape ' + e)
                else:
                    out.append(ch); pos += 1
            pos += 1
            return ''.join(out)
        start = pos
        while pos < n and text[pos] not in ' \n\t\r()"':
            pos += 1
        return text[start:pos]
    x = atom_or_list()
    ws()
    assert pos == n, 'trailing'
    return x

files = sorted(glob.glob(os.path.join(sys.argv[1], '*.ir')))
bad = 0
for f in files:
    text = open(f, encoding='latin-1').read()
    try:
        tree = parse(text)
        got = H.to_string_hum(tree) + '\n'
    except Exception as e:
        print('ERR', os.path.basename(f), e); bad += 1; continue
    if got != text:
        bad += 1
        i = next((k for k in range(min(len(got), len(text))) if got[k] != text[k]), min(len(got), len(text)))
        print('MISMATCH', os.path.basename(f), 'at', i, repr(text[max(0,i-30):i+30]), repr(got[max(0,i-30):i+30]))
print(f'{len(files)} IR files, {bad} mismatches')
sys.exit(1 if bad or not files else 0)
