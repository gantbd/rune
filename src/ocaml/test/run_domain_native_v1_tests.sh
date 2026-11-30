#!/bin/sh
# Qualify domain-native-v1 (fsm/rune-weave-domain-native-v1, fsm/rune-engrave-domain-native-v1):
# the scalar slice of the domain language compiled to a signed aarch64 executable by Rune
# alone. Qualification is differential: the same IR is also projected to Rust (the already
# qualified backend), compiled by rustc, and every function is compared on a boundary
# covering vector set. Every instruction encoding is compared with the system assembler,
# which is a test oracle only and never runs during emission.
set -eu

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
rune="$ocaml/_build/default/frontdoor/rune.exe"
fixtures="$here/fixtures/domain"
target=aarch64-apple-darwin-domain-native-v1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
command -v python3 >/dev/null || { echo 'FAIL python3 required' >&2; exit 1; }
if [ "$(uname -s)-$(uname -m)" != Darwin-arm64 ]; then echo 'SKIP domain-native-v1: needs arm64 macOS'; exit 0; fi

(cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe ./scry.exe ./frontdoor/aarch64_test.exe)
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

# FSM digests are pinned in the code and bound by the Oracle
for pair in "weave:profile_digest_hex" "engrave:engrave_digest_hex"; do
  cell=${pair%%:*} var=${pair#*:}
  pinned=$(sed -n "/^let $var =/{n;s/^  \"\\([0-9a-f]\\{64\\}\\)\"\$/\\1/p;}" "$ocaml/frontdoor/domain_native.ml")
  actual=$(shasum -a 256 "$root/fsm/rune-$cell-domain-native-v1.machine.rune" | cut -d' ' -f1)
  [ "$pinned" = "$actual" ] || fail "$cell FSM digest pin $pinned differs from $actual"
  grep -q "$actual" "$root/fsm/rune-oracle-core-v7.grounding.rune" || fail "Oracle grounding does not bind the $cell FSM digest"
done

# 1. every encoder equals the system assembler's word
"$ocaml/_build/default/frontdoor/aarch64_test.exe" >"$tmp/enc.txt"
python3 - "$tmp" <<'PY' || failures=$((failures + 1))
import re, subprocess, sys
tmp = sys.argv[1]
lines = [l.split('|') for l in open(f'{tmp}/enc.txt').read().split('\n') if l]
open(f'{tmp}/enc.s', 'w').write('.text\n' + '\n'.join(t for t, _ in lines) + '\n')
subprocess.run(['clang', '-c', '-arch', 'arm64', f'{tmp}/enc.s', '-o', f'{tmp}/enc.o'], check=True)
out = subprocess.check_output(['otool', '-tvj', f'{tmp}/enc.o']).decode().split('\n')
words = [l.split()[1] for l in out if re.match(r'^[0-9a-f]{16}\s', l)]
assert len(words) == len(lines), (len(words), len(lines))
for (text, word), got in zip(lines, words):
    assert word == got, (text, word, got)
print(f'  encoders: {len(lines)} instruction forms equal the system assembler')
PY

# 2. weave, engrave, determinism, custody, observation
mkdir "$tmp/s"; cp "$fixtures/scalars.domain.rune" "$tmp/s/"
"$rune" weave --profile domain-native-v1 --entry Scalars "$tmp/s/scalars.domain.rune" 2>"$tmp/s.err" || fail "weave scalars: $(head -c 120 "$tmp/s.err")"
[ "$(wc -c <"$tmp/s.err" | tr -d ' ')" = 407 ] && [ "$(head -c 8 "$tmp/s.err")" = RUNEWR01 ] || fail "weave receipt is not the unchanged RUNEWR01 record"
"$rune" engrave --target $target "$tmp/s/scalars.domain.rune.obj" -o "$tmp/s/native" 2>"$tmp/engrave.err" || fail "engrave: $(head -c 200 "$tmp/engrave.err")"
codesign --verify --strict "$tmp/s/native" 2>/dev/null || fail "codesign --verify --strict"
[ "$(otool -L "$tmp/s/native" | tail -n +2 | wc -l | tr -d ' ')" = 1 ] || fail "more than libSystem"
mkdir "$tmp/t"; cp "$fixtures/scalars.domain.rune" "$tmp/t/"
"$rune" engrave --target $target --profile domain-native-v1 --entry Scalars "$tmp/t/scalars.domain.rune" -o "$tmp/t/native" 2>/dev/null || fail "engrave from source"
cmp -s "$tmp/t/native" "$tmp/s/native" || fail "source route differs from object route"
"$rune" engrave --target $target "$tmp/s/scalars.domain.rune.obj" -o "$tmp/s/native" 2>/dev/null || fail "exact reuse refused"
printf 'x' >"$tmp/s/other"; chmod 700 "$tmp/s/other"
if "$rune" engrave --target $target "$tmp/s/scalars.domain.rune.obj" -o "$tmp/s/other" 2>/dev/null; then fail "overwrote a differing file"; fi
[ "$(cat "$tmp/s/other")" = x ] || fail "differing file modified"

# 3. differential: native executable versus the compiled Rust projection
"$rune" weave --target rust --out-dir "$tmp/rs" "$tmp/s/scalars.domain.rune.ir" 2>/dev/null || fail "rust projection"
python3 - "$rune" "$tmp" <<'PY' || failures=$((failures + 1))
import re, struct, subprocess, sys
rune, tmp = sys.argv[1:3]
ir = open(f'{tmp}/s/scalars.domain.rune.ir').read()
# signatures straight from the typed IR
funcs = []
for m in re.finditer(r'\(function (\w+)\s*\(args((?:\s*\(arg \w+ \w+\))*)\)\s*\(returns (\(option \w+\)|\w+)\)', ir):
    name, args, ret = m.groups()
    funcs.append((name, re.findall(r'\(arg \w+ (\w+)\)', args), ret))
assert len(funcs) >= 15, funcs
M = 2**64 - 1
big = [0, 1, 2, 19, 20, 21, 49, 50, 51, 99, 100, 101, 2**63, M - 1, M]
small = [0, 1, 20, 50, 100, M]
def vectors(types):
    pool = {'u64': big if len(types) < 3 else small, 'Qty': big if len(types) < 3 else small, 'bool': [0, 1]}
    out = [[]]
    for t in types:
        out = [v + [x] for v in out for x in pool[t]]
    return out
def lit(t, v):
    return {'u64': f'{v}u64', 'bool': 'true' if v else 'false', 'Qty': f'Qty({v}u64)'}[t]
rust = ['#[path = "rs/scalars.rs"]', 'mod generated;', 'use generated::scalars::*;', 'fn main() {']
cases = []
for idx, (name, types, ret) in enumerate(funcs):
    for v in vectors(types):
        call = f'{name}({", ".join(lit(t, x) for t, x in zip(types, v))})'
        if ret.startswith('(option'):
            body = f'match {call} {{ Some(x) => println!("{idx} {len(cases)} 1 {{}}", {"x.0" if "Qty" in ret else "x"}), None => println!("{idx} {len(cases)} 2 0") }}'
        elif ret == 'bool':
            body = f'println!("{idx} {len(cases)} 0 {{}}", {call} as u64)'
        elif ret == 'Qty':
            body = f'println!("{idx} {len(cases)} 0 {{}}", {call}.0)'
        else:
            body = f'println!("{idx} {len(cases)} 0 {{}}", {call})'
        rust.append('    ' + body + ';')
        cases.append((idx, v, types))
rust.append('}')
open(f'{tmp}/diff.rs', 'w').write('\n'.join(rust) + '\n')
subprocess.run(['rustc', '--edition', '2021', '-A', 'warnings', '-o', f'{tmp}/diff', f'{tmp}/diff.rs'], check=True, capture_output=True)
expected = {}
for line in subprocess.check_output([f'{tmp}/diff']).decode().split('\n'):
    if line:
        i, n, kind, value = line.split()
        expected[int(n)] = (int(kind), int(value))
exe = f'{tmp}/s/native'
for n, (idx, v, types) in enumerate(cases):
    req = struct.pack('>H', idx) + b''.join(struct.pack('>Q', x) for x in v)
    r = subprocess.run([exe], input=req, capture_output=True)
    assert r.returncode == 0 and len(r.stdout) == 9, (funcs[idx][0], v, r)
    got = (r.stdout[0], struct.unpack('>Q', r.stdout[1:])[0])
    assert got == expected[n], (funcs[idx][0], v, got, expected[n])
# malformed requests exit 64 with no output
for req in (b'', b'\x00', struct.pack('>H', 0) + b'\x00' * 15, struct.pack('>H', 0) + b'\x00' * 17,
            struct.pack('>H', 99) + b'\x00' * 16, struct.pack('>H', 5) + struct.pack('>Q', 2) + struct.pack('>Q', 0)):
    r = subprocess.run([exe], input=req, capture_output=True)
    assert r.returncode == 64 and r.stdout == b'', (req, r)
print(f'  differential: {len(cases)} calls over {len(funcs)} functions equal the compiled Rust projection')
PY

# 4. out-of-slice domains refuse closed at Weave with the frozen ordinals
refuse() {
  label=$1 want=$2 file=$3 entry=$4
  mkdir "$tmp/$label"; cp "$file" "$tmp/$label/d.domain.rune"
  if "$rune" weave --profile domain-native-v1 --entry "$entry" "$tmp/$label/d.domain.rune" >"$tmp/$label.out" 2>"$tmp/$label.err"; then fail "$label accepted"; return; fi
  [ ! -e "$tmp/$label/d.domain.rune.obj" ] || fail "$label: object exists after refusal"
  [ ! -s "$tmp/$label.out" ] || fail "$label: stdout not empty"
  python3 - "$tmp/$label.err" "$want" <<'PY' || fail "$label: not a Weave refusal with ordinal $want"
import sys
d = open(sys.argv[1], 'rb').read()
assert len(d) == 407 and d[:8] == b'RUNEWR01', d[:80]
assert int.from_bytes(d[331:333], 'big') == int(sys.argv[2]), int.from_bytes(d[331:333], 'big')
PY
}
refuse records 5 "$fixtures/ledger.domain.rune" Ledger
refuse collections 5 "$fixtures/bags.domain.rune" Bags
refuse wrongentry 7 "$fixtures/scalars.domain.rune" Other
for rejected in recursion unknown-type; do
  if [ -f "$fixtures/reject-$rejected.domain.rune" ]; then
    mkdir "$tmp/rej-$rejected"; cp "$fixtures/reject-$rejected.domain.rune" "$tmp/rej-$rejected/d.domain.rune"
    if "$rune" weave --profile domain-native-v1 --entry X "$tmp/rej-$rejected/d.domain.rune" >/dev/null 2>&1; then fail "rejected domain $rejected accepted"; fi
  fi
done
cp "$tmp/s/scalars.domain.rune.obj" "$tmp/corrupt.rune.obj"; printf 'x' >>"$tmp/corrupt.rune.obj"
if "$rune" engrave --target $target "$tmp/corrupt.rune.obj" -o "$tmp/corrupt.exe" >/dev/null 2>&1; then fail "corrupt object accepted"; fi
[ ! -e "$tmp/corrupt.exe" ] || fail "corrupt object produced an executable"
# a machine-kernel object is not a domain object
mkdir "$tmp/k"; r='(rosetta (intent "x") (values v) (outcomes "x") (who "x") (what "x") (when "x") (where "x") (why "x") (how "x") (extent "x") (examples "x"))'
printf '(machine door %s (initial a) (state a %s) (state b %s) (edge (from a) (to b) %s))\n' "$r" "$r" "$r" "$r" >"$tmp/k/door.machine.rune"
"$rune" weave --profile machine-kernel-v1 --entry door "$tmp/k/door.machine.rune" 2>/dev/null
if "$rune" engrave --target $target "$tmp/k/door.machine.rune.obj" -o "$tmp/k/x.exe" >/dev/null 2>&1; then fail "kernel object engraved as domain"; fi

# 5. L16: the edges of both cells are observed
mkdir "$tmp/o"; cp "$fixtures/scalars.domain.rune" "$tmp/o/"
RUNE_OBSERVATIONS="$tmp/obs.jsonl" "$rune" weave --profile domain-native-v1 --entry Scalars "$tmp/o/scalars.domain.rune" 2>/dev/null
RUNE_OBSERVATIONS="$tmp/obs.jsonl" "$rune" engrave --target $target "$tmp/o/scalars.domain.rune.obj" -o "$tmp/o/native" 2>/dev/null
python3 - "$tmp/obs.jsonl" <<'PY' || failures=$((failures + 1))
import json, sys
rec = [json.loads(l) for l in open(sys.argv[1])]
w, e = rec[0], rec[1]
assert [x["edge"] for x in w["edges"]] == ["request-received__profile-resolved", "profile-resolved__domain-admitted",
    "domain-admitted__object-emitted", "object-emitted__object-settled"], w["edges"]
assert [x["edge"] for x in e["edges"]] == ["request-received__object-verified", "object-verified__image-built",
    "image-built__image-settled"], e["edges"]
assert w["route"] == "profile-domain-native-v1" and e["route"] == "target-aarch64-apple-darwin-domain-native-v1"
PY

if [ "$failures" -ne 0 ]; then echo "FAIL domain-native-v1: $failures failure(s)" >&2; exit 1; fi
echo 'PASS domain-native-v1: scalar domain compiled natively, encodings equal the assembler, results equal compiled Rust'
