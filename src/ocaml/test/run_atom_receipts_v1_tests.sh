#!/bin/sh
# The oracle of the lowering catalogue, run for real and shown able to fail (make test-atom-receipts):
#   1. every VM built-in is recomputed against the table of its canonical schema on every row (2^33 rows for add16c) by the
#      two independent expanders, OCaml and Python, and the committed receipts equal that fresh run;
#   2. the native lowering of add16c is recomputed too: its five words against the system assembler, and its engraved image
#      RUN on every row against the schema digest;
#   3. each injected fault in a built-in, in either expander, in the native sequence, in its harness or in the encoder is
#      caught with its reason: a built-in or an image that differs from the schema on one row, two expanders that disagree,
#      a word that differs from the system assembler, or a sequence that is not straight-line.
set -eu
export PYTHONDONTWRITEBYTECODE=1
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
root=${RUNE_ROOT:-$(CDPATH= cd -- "$here/../../.." && pwd)}
ocaml="$root/src/ocaml"
tmp=$(mktemp -d)
b="$ocaml/frontdoor/atom_builtins.ml"; sc="$ocaml/frontdoor/atom_schema.ml"; ex="$root/src/ocaml/test/atom_expander.py"
nat="$ocaml/frontdoor/atom_native.ml"; enc="$ocaml/frontdoor/aarch64.ml"
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
script=$(CDPATH= cd -- "$(dirname "$0")" && pwd)/$(basename "$0")
build() { (cd "$ocaml" && opam exec -- dune build ./frontdoor/atom_oracle.exe ./frontdoor/rune.exe ./scry.exe 2>/dev/null); }
[ "${1:-}" = "--mutant" ] || build || { echo "FAIL build" >&2; [ -n "${MUTANT_CHILD:-}" ] && exit 5; exit 1; }
failures=0
fail() { echo "  FAIL $1" >&2; failures=$((failures + 1)); }


# the check a mutant is run with, in the clone it was built in: ARG is "ATOM|MESSAGE" (the check of that atom must fail with that message)
# or "selftest" (the straight-line proof). Exit 1: caught as expected; 0: survived; 3: failed for another reason.
selftest() { "$ocaml/_build/default/frontdoor/atom_oracle.exe" straight-line-selftest 2>&1; }
suite() {
  case "$1" in
    selftest) if selftest >/dev/null 2>&1; then return 0; else return 1; fi ;;
    *) atom=${1%%|*}; want=${1#*|}
       res=$(cd "$root/src/ocaml/test" && python3 atom_qualify.py check "$atom" 2>&1) && return 0
       if echo "$res" | grep -q "$want"; then return 1; else return 3; fi ;;
  esac
}
. "$here/mutant_lib.sh"; mut_targets="./frontdoor/atom_oracle.exe ./frontdoor/rune.exe ./scry.exe"; modrel=src/ocaml/frontdoor/atom_builtins.ml; mutant_init "$@"

# 1. the whole catalogue, recomputed
if [ "$mut_mode" = all ]; then
out=$(cd "$here" && python3 atom_qualify.py check 2>&1) && { echo "$out" | sed 's/^/  /'; echo "  PASS receipts: the committed receipts equal a fresh exhaustive run"; } || { echo "$out" >&2; fail "the committed receipts differ from a fresh run"; }
fi

# 2. each fault is caught, with its reason
mutant 'add16c carry taken from bit 15' 'let add16c_carry a b c = (a + b + c) lsr 16' 'let add16c_carry a b c = (a + b + c) lsr 15' 'add16c|differs from the canonical schema' "$b"
mutant 'add16c ignores the carry in' 'let add16c_sum a b c = (a + b + c) land 0xFFFF' 'let add16c_sum a b c = (a + b + (c land 0)) land 0xFFFF' 'add16c|differs from the canonical schema' "$b"
mutant 'eq8 is a less-or-equal' 'let eq8 a b = if a = b then 1 else 0' 'let eq8 a b = if a <= b then 1 else 0' 'eq8|differs from the canonical schema' "$b"
mutant 'lt8 is a less-or-equal' 'let lt8 a b = if a < b then 1 else 0' 'let lt8 a b = if a <= b then 1 else 0' 'lt8|differs from the canonical schema' "$b"
mutant 'xor1 is an or' 'let xor1 a b = a lxor b' 'let xor1 a b = a lor b' 'xor1|differs from the canonical schema' "$b"
mutant 'not1 is the identity' 'let not1 a = a lxor 1' 'let not1 a = a lxor 0' 'not1|differs from the canonical schema' "$b"
mutant 'the OCaml expander drops the last carry' 'carry := (x land y) lor (!carry land (x lxor y))' 'carry := (x land y)' 'add16c|expanders disagree' "$sc"
mutant 'the Python expander takes the wrong modulus' 'total % np.uint64(65536)' 'total % np.uint64(65535)' 'add16c|expanders disagree' "$ex"
# the 32 bit word entries (a corpus grounds them): a built-in that differs on the corpus, and an expander that differs from the other
mutant 'rotr32-07 rotates left' 'let rotr32 k a = ((a lsr k) lor (a lsl (32 - k))) land mask32' 'let rotr32 k a = ((a lsl k) lor (a lsr (32 - k))) land mask32' 'rotr32-07|differs from the canonical schema' "$b"
mutant 'shr32-10 fills with the sign' 'let shr32 k a = a lsr k' 'let shr32 k a = (if a >= 0x80000000 then a - 0x100000000 else a) asr k land mask32' 'shr32-10|differs from the canonical schema' "$b"
mutant 'add32 saturates' 'let add32 a b = (a + b) land mask32' 'let add32 a b = min (a + b) mask32' 'add32|differs from the canonical schema' "$b"
mutant 'xor32 is an or' 'let xor32 a b = a lxor b' 'let xor32 a b = a lor b' 'xor32|differs from the canonical schema' "$b"
mutant 'and32 is an or' 'let and32 a b = a land b' 'let and32 a b = a lor b' 'and32|differs from the canonical schema' "$b"
mutant 'not32 flips only the low half' 'let not32 a = a lxor mask32' 'let not32 a = a lxor 0xFFFF' 'not32|differs from the canonical schema' "$b"
mutant 'the OCaml expander rotates by one too many' '(fun a _ -> of_coords (fun i -> bit a ((i + k) mod 32)))' '(fun a _ -> of_coords (fun i -> bit a ((i + k + 1) mod 32)))' 'rotr32-13|expanders disagree' "$sc"
mutant 'the OCaml expander drops the carry between the halves of add32' 'let lo, c = stage (a land 0xFFFF) (b land 0xFFFF) 0 in' 'let lo, c = stage (a land 0xFFFF) (b land 0xFFFF) 0 in let c = c land 0 in' 'add32|expanders disagree' "$sc"
mutant 'the Python expander shifts the wrong way' 'def w_shr(k): return lambda a, b: a // (1 << k)' 'def w_shr(k): return lambda a, b: (a * (1 << k)) % (1 << 32)' 'shr32-03|expanders disagree' "$ex"
# the straight-line proof: it accepts the real sequence and refuses nine bad ones, and each weakening of it is seen
if [ "$mut_mode" = all ]; then
res=$(selftest) && [ "$(echo "$res" | grep -c '^refused')" = 9 ] && echo "$res" | grep -q '^accepted' && echo "  PASS straight-line proof: the real sequence is accepted and nine bad ones are refused" || fail "the straight-line proof: $res"
fi
mutant 'reads before writes are allowed' 'List.find_opt (fun r -> not (Hashtbl.mem written r)) reads' 'List.find_opt (fun _ -> false) reads' selftest "$nat"
mutant 'any register may be written' 'if not (List.mem rd allowed_write)' 'if false && not (List.mem rd allowed_write)' selftest "$nat"
mutant 'the length bound is lifted' 'if n = 0 || n > bound' 'if n = 0' selftest "$nat"
mutant 'an unwritten result is allowed' 'match List.find_opt (fun r -> not (Hashtbl.mem written r)) l.outputs with' 'match List.find_opt (fun _ -> false) l.outputs with' selftest "$nat"
mutant 'any word is admitted' '| None -> result := Error (Printf.sprintf "word %d (%08lx) is not one of the admitted forms" i w)' '| None -> ()' selftest "$nat"
mutant 'the native sequence takes the carry from bit 15' 'let shift = if fault = Some "lsr15" then 15 else 16' 'let shift = if fault = Some "lsr15" then 15 else 15' 'add16c|differs from the system assembler' "$nat"
mutant 'the native sequence gains a return' '      A.and_ ~rd:3 ~rn:3 ~rm:5 ]                    (* x3 = sum *)' '      A.and_ ~rd:3 ~rn:3 ~rm:5; A.ret ]' 'add16c|differs from the system assembler' "$nat"
mutant 'the encoder emits an or for an and' 'let and_ ~rd ~rn ~rm = w (0x8A000000' 'let and_ ~rd ~rn ~rm = w (0xAA000000' 'add16c|differs from the system assembler' "$enc"
mutant 'the rotate lowering emits a shift' 'String.sub id 0 6 = "rotr32" -> A.ror_w ~rd:3 ~rn:0 ~amount:(k ())' 'String.sub id 0 6 = "rotr32" -> A.lsr_w ~rd:3 ~rn:0 ~amount:(k ())' 'rotr32-02|differs from the system assembler' "$nat"
mutant 'the add32 sequence subtracts' '| "add32", None -> A.add_w ~rd:3 ~rn:0 ~rm:1' '| "add32", None -> A.sub_w ~rd:3 ~rn:0 ~rm:1' 'add32|differs from the system assembler' "$nat"
mutant 'the encoder emits an exclusive or for a 32 bit and' 'let and_w ~rd ~rn ~rm = w (0x0A000000' 'let and_w ~rd ~rn ~rm = w (0x4A000000' 'and32|differs from the system assembler' "$enc"
mutant 'the word image loads the operands in the wrong byte order' 'w (A.ldurb ~rt:3 ~rn:22 ~imm:(off + i)); w (A.orr_lsl ~rd ~rn:3 ~rm:rd ~amount:8)' 'w (A.ldurb ~rt:3 ~rn:22 ~imm:(off + 3 - i)); w (A.orr_lsl ~rd ~rn:3 ~rm:rd ~amount:8)' 'add32|differs from the canonical schema' "$nat"
mutant 'the word image stores the result little endian' 'w (A.lsr_w ~rd:6 ~rn:3 ~amount:24); w (A.sturb ~rt:6 ~rn:22 ~imm:16);' 'w (A.lsr_w ~rd:6 ~rn:3 ~amount:24); w (A.sturb ~rt:6 ~rn:22 ~imm:19);' 'add32|differs from the canonical schema' "$nat"
mutant 'the harness takes b from the wrong bit' '(if harness_fault = Some "b-skew" then 2 else 1)' '(if harness_fault = Some "b-skew" then 2 else 2)' 'add16c|differs from the canonical schema' "$nat"
run_mutants
[ "$failures" = 0 ] && echo "PASS atom-receipts-v1" || { echo "FAIL atom-receipts-v1: $failures"; exit 1; }
