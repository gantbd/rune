#!/bin/sh
# The oracle of the lowering catalogue, run for real and shown able to fail (make test-atom-receipts):
#   1. every VM built-in is recomputed against the table of its canonical schema on every row (2^33 rows for add16c) by the
#      two independent expanders, OCaml and Python, and the committed receipts equal that fresh run;
#   2. each injected fault in a built-in, and each in either expander, is caught with its reason: a built-in that differs from
#      the schema on one row, or two expanders that disagree.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
tmp=$(mktemp -d)
b="$ocaml/frontdoor/atom_builtins.ml"; sc="$ocaml/frontdoor/atom_schema.ml"; ex="$here/atom_expander.py"
cp "$b" "$tmp/b"; cp "$sc" "$tmp/sc"; cp "$ex" "$tmp/ex"
restore() { cp "$tmp/b" "$b"; cp "$tmp/sc" "$sc"; cp "$tmp/ex" "$ex"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/atom_oracle.exe ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
build || { echo "FAIL build" >&2; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }

# 1. the whole catalogue, recomputed
out=$(cd "$here" && python3 atom_qualify.py check 2>&1) && { echo "$out" | sed 's/^/  /'; echo "  PASS receipts: the committed receipts equal a fresh exhaustive run"; } || { echo "$out" >&2; fail "the committed receipts differ from a fresh run"; }

# 2. each fault is caught, with its reason
mutant() { # DESCRIPTION FILE OLD NEW ATOM EXPECTED-MESSAGE
  desc=$1; file=$2; old=$3; new=$4; atom=$5; want=$6
  python3 - "$file" "$old" "$new" <<'PY'
import sys
p, old, new = sys.argv[1:]
s = open(p).read()
assert old in s, f'mutation does not apply: {old}'
open(p, 'w').write(s.replace(old, new, 1))
PY
  if build; then
    res=$(cd "$here" && python3 atom_qualify.py check "$atom" 2>&1) && r=0 || r=1
  else r=build; fi
  restore
  if [ "$r" = 1 ] && echo "$res" | grep -q "$want"; then echo "  PASS caught: $desc"; else fail "mutant not caught as expected: $desc ($r: $(echo "$res" | tail -1 | cut -c1-120))"; fi
}
mutant "add16c carry taken from bit 15" "$b" 'let add16c_carry a b c = (a + b + c) lsr 16' 'let add16c_carry a b c = (a + b + c) lsr 15' add16c 'differs from the canonical schema'
mutant "add16c ignores the carry in" "$b" 'let add16c_sum a b c = (a + b + c) land 0xFFFF' 'let add16c_sum a b c = (a + b + (c land 0)) land 0xFFFF' add16c 'differs from the canonical schema'
mutant "eq8 is a less-or-equal" "$b" 'let eq8 a b = if a = b then 1 else 0' 'let eq8 a b = if a <= b then 1 else 0' eq8 'differs from the canonical schema'
mutant "lt8 is a less-or-equal" "$b" 'let lt8 a b = if a < b then 1 else 0' 'let lt8 a b = if a <= b then 1 else 0' lt8 'differs from the canonical schema'
mutant "xor1 is an or" "$b" 'let xor1 a b = a lxor b' 'let xor1 a b = a lor b' xor1 'differs from the canonical schema'
mutant "not1 is the identity" "$b" 'let not1 a = a lxor 1' 'let not1 a = a lxor 0' not1 'differs from the canonical schema'
mutant "the OCaml expander drops the last carry" "$sc" 'carry := (x land y) lor (!carry land (x lxor y))' 'carry := (x land y)' add16c 'expanders disagree'
mutant "the Python expander takes the wrong modulus" "$ex" 'total % np.uint64(65536)' 'total % np.uint64(65535)' add16c 'expanders disagree'
build
[ "$failures" = 0 ] && echo "PASS atom-receipts-v1" || { echo "FAIL atom-receipts-v1: $failures"; exit 1; }
