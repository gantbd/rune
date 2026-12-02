#!/bin/sh
# The isa subset (fsm/rune-isa-subset-v1.config.rune) is DATA. Scry confirms it; isa_subset_check.py
# checks operation coverage in every isa, the a64 names against the real aarch64.ml, and every x86-64
# sample against the system assembler and disassembler; every injected mistake must be caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
scry="$root/src/ocaml/_build/default/scry.exe"
src="$root/fsm/rune-isa-subset-v1.config.rune"
a64="$root/src/ocaml/frontdoor/aarch64.ml"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM
(cd "$root/src/ocaml" && opam exec -- dune build ./scry.exe)
command -v clang >/dev/null && command -v objdump >/dev/null || { echo 'SKIP isa subset: needs clang and objdump'; exit 0; }
cp "$src" "$tmp/c.config.rune"
"$scry" "$tmp/c.config.rune" >"$tmp/c.ir" 2>"$tmp/c.err" || { echo "FAIL Scry refused the isa subset: $(head -c 200 "$tmp/c.err")" >&2; exit 1; }
n=$(python3 "$here/isa_subset_check.py" "$src" "$a64") || { echo "FAIL checker refused the isa subset" >&2; exit 1; }
mutant() {
  python3 - "$src" "$tmp/m.config.rune" "$2" <<'PY'
import sys, re
def R(text, a, b):
    # layout-insensitive replace of the first occurrence: any run of whitespace in the anchor matches any run
    pat = r'\s+'.join(re.escape(t) for t in a.split())
    return re.sub(pat, lambda m: b, text, count=1)
s = open(sys.argv[1]).read(); o = s; exec(sys.argv[3]); assert s != o, 'mutation did not apply'; open(sys.argv[2], 'w').write(s)
PY
  if "$scry" "$tmp/m.config.rune" >/dev/null 2>&1 && python3 "$here/isa_subset_check.py" "$tmp/m.config.rune" "$a64" >/dev/null 2>&1; then
    echo "FAIL mutant survived: $1" >&2; exit 1
  fi
  echo "caught: $1"
}
mutant "x86-64 form missing"            's = R(s, "    (form xor-reg (sample \"xorq %rcx, %rax\") (mnemonic xorq))", "")'
mutant "a64 form missing"               's = R(s, "    (form sub-imm (function sub_imm))\n", "")'
mutant "a64 function does not exist"    's = R(s, "(function rev)", "(function byte_reverse)")'
mutant "a64 constructor does not exist" 's = R(s, "(constructor Bcond)", "(constructor Bsometimes)")'
mutant "x86-64 sample wrong mnemonic"   's = R(s, "(sample \"bswapq %rax\") (mnemonic bswapq)", "(sample \"bswapq %rax\") (mnemonic bswapl)")'
mutant "x86-64 sample does not assemble" 's = R(s, "movzwl 4(%rbx), %eax", "movzwl 4(%rbx), %eaxx")'
mutant "form for unknown operation"     's = R(s, "  (isa x86-64", "  (isa x86-64\n    (form teleport (sample \"nop\") (mnemonic nop))")'
mutant "operations out of order"        's = R(s, "(operation add-imm (what \"register plus constant\"))\n    (operation add-reg (what \"register plus register\"))", "(operation add-reg (what \"register plus register\"))\n    (operation add-imm (what \"register plus constant\"))")'
mutant "form with both function and constructor" 's = R(s, "(form jump-uncond (constructor B))", "(form jump-uncond (constructor B) (function ret))")'
echo "PASS isa subset v1: $n in a64 and x86-64, a64 names equal aarch64.ml, x86-64 samples equal the system assembler, 9 mutants caught"
