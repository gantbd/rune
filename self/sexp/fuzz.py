"""Fuzz the hum reference printer against the OCaml oracle (SEXP_HUM_ORACLE).
usage: fuzz.py SEED COUNT"""
import random, subprocess, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hum_reference as H
ORACLE = os.environ['SEXP_HUM_ORACLE']

def to_text(x):
    """A machine rendering the oracle's parser reads back to the same tree."""
    if isinstance(x, str):
        if x and not H.must_escape_from(x, len(x) - 1) and x not in ('#',):
            return x
        return '"' + ''.join(c if (32 <= ord(c) < 127 and c not in '"\\') else
                             {'"': '\\"', '\\': '\\\\', '\n': '\\n', '\t': '\\t', '\r': '\\r'}.get(c, '\\%03d' % ord(c)) for c in x) + '"'
    return '(' + ' '.join(to_text(y) for y in x) + ')'

def rand_atom(r):
    kind = r.random()
    n = r.choice([1, 1, 2, 3, 5, 8, 13, 22, 40])
    if kind < 0.6:
        return ''.join(r.choice('abcdefghijklmnopqrstuvwxyz-_0123456789') for _ in range(n))
    if kind < 0.9:
        return ' '.join(''.join(r.choice('abcdefgh') for _ in range(r.randint(1, 6))) for _ in range(n))
    return ''.join(r.choice(['a', ' ', '"', '\\', '\n', '\t', '(', ')', ';', '|', '#', '\x01', 'é', 'z']) for _ in range(n))

def rand_sexp(r, depth, width):
    if depth == 0 or r.random() < 0.25:
        a = rand_atom(r)
        return a
    n = r.choice([0, 1, 2, 3, 4, 6, 9]) if width else r.choice([1, 2, 3])
    return [rand_sexp(r, depth - 1, width) for _ in range(n)]

def main(seed, count):
    r = random.Random(seed)
    bad = 0
    for i in range(count):
        x = rand_sexp(r, r.choice([2, 3, 4, 5, 6]), True)
        if isinstance(x, str):
            x = [x]
        text = to_text(x)
        o = subprocess.run([ORACLE], input=text.encode('utf-8', 'surrogateescape'), capture_output=True)
        if o.returncode != 0:
            continue
        want = o.stdout.decode('utf-8', 'surrogateescape')
        got = H.to_string_hum(x)
        if got != want:
            bad += 1
            if bad <= 3:
                print('MISMATCH', repr(text[:200])); print('--- oracle'); print(want); print('--- reference'); print(got)
    print(f'seed {seed}: {count} cases, {bad} mismatches')
    return bad

if __name__ == '__main__':
    sys.exit(1 if main(int(sys.argv[1]), int(sys.argv[2])) else 0)
