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

# 3. differential: native executable versus the compiled Rust projection, per fixture
for pair in scalars:Scalars shapes:Shapes ints:Ints seqs:Seqs; do
  fixture=${pair%%:*} entry=${pair#*:}
  python3 "$here/domain_native_diff.py" "$rune" "$fixtures/$fixture.domain.rune" "$entry" "$tmp/diff-$fixture" \
    || fail "differential $fixture"
done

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
refuse ports 5 "$fixtures/ledger.domain.rune" Ledger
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

# the differential must be able to fail: faults injected into the native integer operations
if [ -z "${MUTANT_RUN:-}" ] && [ "$failures" -eq 0 ]; then
  src="$ocaml/frontdoor/domain_native.ml"
  cp "$src" "$tmp/domain_native.ml.orig"
  restore_src() { cp "$tmp/domain_native.ml.orig" "$src"; }
  trap 'restore_src; (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe >/dev/null 2>&1) || true; rm -rf "$tmp"' EXIT HUP INT TERM
  # mutant FIXTURE ENTRY LABEL FROM TO: the differential on FIXTURE must fail with the fault injected
  int_mutant() { mutant ints Ints "$@"; }
  seq_mutant() { mutant seqs Seqs "$@"; }
  mutant() {
    fixture=$1 entry=$2 label=$3 from=$4 to=$5
    restore_src
    python3 - "$src" "$from" "$to" <<'PY'
import sys
p, a, b = sys.argv[1:4]
s = open(p).read()
assert s.count(a) == 1, a
open(p, 'w').write(s.replace(a, b))
PY
    (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe >/dev/null 2>&1) || { echo "  FAIL mutant does not build: $label" >&2; failures=$((failures + 1)); return; }
    if python3 "$here/domain_native_diff.py" "$rune" "$fixtures/$fixture.domain.rune" "$entry" "$tmp/mut-$$" >/dev/null 2>&1; then
      echo "  FAIL integer mutant survived: $label" >&2; failures=$((failures + 1))
    else echo "  caught integer fault: $label"; fi
    rm -rf "$tmp/mut-$$"
  }
  int_mutant "wrapping result not masked to its width" "      mask g t; push_x0 g
  | R.Bitop" "      push_x0 g
  | R.Bitop"
  int_mutant "rotate direction swapped" 'let r = if String.equal op "rotr" then n else (bits - n) mod bits in' 'let r = if String.equal op "rotl" then n else (bits - n) mod bits in'
  int_mutant "narrowing cast not masked" "      word g (A.ldr_off ~rt:0 ~rn:31 ~imm:0); mask g t;
      word g (A.str_off ~rt:0 ~rn:31 ~imm:0)
  | R.Order" "      word g (A.ldr_off ~rt:0 ~rn:31 ~imm:0); ignore t;
      word g (A.str_off ~rt:0 ~rn:31 ~imm:0)
  | R.Order"
  int_mutant "multiplication computed as addition" "| _ -> word g (A.mul ~rd:0 ~rn:0 ~rm:2));" "| _ -> word g (A.adds ~rd:0 ~rn:0 ~rm:2));"
  int_mutant "narrow request range off by one" 'load_imm g 1 maximum; word g (A.cmp_reg ~rn:0 ~rm:1); emit g (A.Bcond (A.hi, "bad"))' 'load_imm g 1 maximum; word g (A.cmp_reg ~rn:0 ~rm:1); emit g (A.Bcond (A.hs, "bad"))'
  int_mutant "bit-not not masked" "word g (A.mvn ~rd:0 ~rm:0); mask g t;" "word g (A.mvn ~rd:0 ~rm:0);"
  # faults in the sequence runtime: ownership, capacity, bounds, iteration, copying, the wire
  seq_mutant "every read treated as the last: values alias" "let is_last e = List.memq e !lasts" "let is_last _ = true"
  seq_mutant "push ignores capacity" "word g (A.cmp_reg ~rn:3 ~rm:4); emit g (A.Bcond (A.hs, l_full));" "word g (A.cmp_reg ~rn:3 ~rm:4); emit g (A.Bcond (A.hi, l_full));"
  seq_mutant "seq-get bound off by one" "word g (A.cmp_reg ~rn:2 ~rm:3); emit g (A.Bcond (A.hs, l_none));" "word g (A.cmp_reg ~rn:2 ~rm:3); emit g (A.Bcond (A.hi, l_none));"
  seq_mutant "fold runs one iteration too many" "word g (A.ldr_off ~rt:6 ~rn:4 ~imm:0); word g (A.cmp_reg ~rn:5 ~rm:6); emit g (A.Bcond (A.hs, l_done));" "word g (A.ldr_off ~rt:6 ~rn:4 ~imm:0); word g (A.cmp_reg ~rn:5 ~rm:6); emit g (A.Bcond (A.hi, l_done));"
  seq_mutant "clone omits the length word" "word g (A.ldr_off ~rt:5 ~rn:4 ~imm:0); word g (A.add_imm ~rd:6 ~rn:5 ~imm:1); word g (A.movz ~rd:7 ~imm:0 ~shift:0);" "word g (A.ldr_off ~rt:5 ~rn:4 ~imm:0); word g (A.add_imm ~rd:6 ~rn:5 ~imm:0); word g (A.movz ~rd:7 ~imm:0 ~shift:0);"
  seq_mutant "request padding not checked" "emit g (A.Cbnz (8, \"bad\")); word g (A.add_imm ~rd:7 ~rn:7 ~imm:1); emit g (A.B \"sl_pad\");" "word g (A.add_imm ~rd:7 ~rn:7 ~imm:1); emit g (A.B \"sl_pad\");"
  seq_mutant "reply padding is not zero" "word g (A.add_reg_lsl ~rd:11 ~rn:1 ~rm:7 ~amount:3); word g (A.str_off ~rt:31 ~rn:11 ~imm:8);" "word g (A.add_reg_lsl ~rd:11 ~rn:1 ~rm:7 ~amount:3); word g (A.str_off ~rt:7 ~rn:11 ~imm:8);"
  restore_src
  (cd "$ocaml" && opam exec -- dune build ./frontdoor/rune.exe)
fi

if [ "$failures" -ne 0 ]; then echo "FAIL domain-native-v1: $failures failure(s)" >&2; exit 1; fi
echo 'PASS domain-native-v1: domain slice compiled natively, encodings equal the assembler, results equal compiled Rust'
