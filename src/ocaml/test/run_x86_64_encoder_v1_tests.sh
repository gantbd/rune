#!/bin/sh
# The x86-64 encoder (src/ocaml/frontdoor/x86_64.ml) equals the system assembler byte for byte on every
# form of fsm/rune-isa-subset-v1.config.rune over registers, displacements, immediates, conditions and
# branch distances; and the comparison can fail: each injected fault in the encoder is caught.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
. "$here/isolate.sh"
vec="$root/src/ocaml/_build/default/frontdoor/x86_64_vectors.exe"
mod="$root/src/ocaml/frontdoor/x86_64.ml"
command -v clang >/dev/null && command -v objdump >/dev/null || { echo 'SKIP x86-64 encoder: needs clang and objdump'; exit 0; }
tmp=$(mktemp -d)
cp "$mod" "$tmp/x86_64.ml.orig"
restore() { cp "$tmp/x86_64.ml.orig" "$mod"; }
trap 'restore; rm -rf "$tmp"' EXIT HUP INT TERM
build() { (cd "$root/src/ocaml" && opam exec -- dune build ./frontdoor/x86_64_vectors.exe 2>/dev/null); }
build || { echo "FAIL x86-64 encoder does not build" >&2; exit 1; }
n=$(python3 "$here/x86_64_oracle.py" "$vec") || { echo "FAIL encoder differs from the assembler" >&2; exit 1; }
mutant() { # name, old, new
  python3 - "$mod" "$2" "$3" <<'PY'
import sys
p, a, b = sys.argv[1:]; s = open(p).read(); assert a in s, 'anchor missing: ' + a; open(p, 'w').write(s.replace(a, b, 1))
PY
  if build; then
    if python3 "$here/x86_64_oracle.py" "$vec" >/dev/null 2>&1; then restore; echo "FAIL mutant survived: $1" >&2; exit 1; fi
  else restore; echo "FAIL mutant did not build: $1" >&2; exit 1
  fi
  restore; echo "  caught: $1"
}
mutant "REX.W dropped on register forms"  "rex ~w:true ~r:(reg r) ~b:(reg rm) ~force:false ^ byte opcode" "rex ~w:false ~r:(reg r) ~b:(reg rm) ~force:false ^ byte opcode"
mutant "SIB byte wrong for rsp and r12"   "then byte 0x24 else" "then byte 0x25 else"
mutant "disp8 range off by one"           "let fits8 v = v >= -128 && v <= 127" "let fits8 v = v >= -127 && v <= 127"
mutant "rbp and r13 base without disp"    "let md = if disp = 0 && b <> 5" "let md = if disp = 0 && b <> 6"
mutant "byte register needs REX"          "~force:(rs >= 4) ^ byte 0x88" "~force:(rs >= 8) ^ byte 0x88"
mutant "setcc needs REX"                  "~force:(rd >= 4) ^ bytes [ 0x0F; 0x90 lor cond ]" "~force:(rd >= 8) ^ bytes [ 0x0F; 0x90 lor cond ]"
mutant "rax short immediate form"         "else if rd = 0 then byte 0x48 ^ byte short" "else if rd = 99 then byte 0x48 ^ byte short"
mutant "halfword store prefix"            "byte 0x66 ^ rex ~w:false" "rex ~w:false"
mutant "compare operand order"            "rr64 0x39 ~reg:rm ~rm:rn" "rr64 0x39 ~reg:rn ~rm:rm"
mutant "near branch opcode"               "bytes [ 0x0F; 0x80 lor cond ] ^ le32 rel" "bytes [ 0x0F; 0x81 lor cond ] ^ le32 rel"
mutant "shift by one form"                "if amount = 1 then" "if amount = 99 then"
mutant "bswap register extension"         "bytes [ 0x0F; 0xC8 lor (rd land 7) ]" "bytes [ 0x0F; 0xC9 lor (rd land 7) ]"
mutant "zero extend opcode"               "let load_u16 = load_zx 0xB7" "let load_u16 = load_zx 0xB6"
mutant "rip relative mod bits"            "let modrm_rip ~reg:r ~disp = byte (((r land 7) lsl 3) lor 5)" "let modrm_rip ~reg:r ~disp = byte (((r land 7) lsl 3) lor 4)"
mutant "movabs opcode"                    "byte (0xB8 lor (rd land 7)) ^ le64 imm" "byte (0xB9 lor (rd land 7)) ^ le64 imm"
build
echo "PASS x86-64 encoder v1: $n encodings equal the system assembler byte for byte, 15 encoder mutants caught"
