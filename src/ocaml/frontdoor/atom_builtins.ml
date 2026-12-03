(* The VM built-ins of the lowering catalogue (fsm/rune-lowering-catalogue-v1.config.rune, lowering "vm builtin").

   One total function per catalogue atom, on the exact widths its entry declares: an operand outside its width is a
   defect of the caller, never repaired here (the instance bind refuses an out-of-range value before any atom runs).
   These are the production definitions, written the way the host computes (native add, compare, logic); the
   canonical SCHEMA of each atom is expanded by two independent expanders in different languages (atom_schema.ml and
   test/atom_expander.py), and a receipt exists for an atom only when this module equals that table on every row.
   `make qualify-atoms` runs that comparison. *)

(* a (u16) + b (u16) + carry-in (u1): the sum modulo 2^16 and the carry-out *)
let add16c_sum a b c = (a + b + c) land 0xFFFF
let add16c_carry a b c = (a + b + c) lsr 16
let add16c a b c = (add16c_sum a b c, add16c_carry a b c)

let and1 a b = a land b
let or1 a b = a lor b
let xor1 a b = a lxor b
let not1 a = a lxor 1

(* two bytes: equal, and strictly below as unsigned integers *)
let eq8 a b = if a = b then 1 else 0
let lt8 a b = if a < b then 1 else 0

(* 32 bit words: the pointwise entries, the sum modulo 2^32, and the rotate and shift by an amount the catalogue names (an entry each) *)
let rotr32_amounts = [ 2; 6; 7; 11; 13; 17; 18; 19; 22; 25 ]
let shr32_amounts = [ 3; 10 ]
let mask32 = 0xFFFFFFFF
let and32 a b = a land b
let xor32 a b = a lxor b
let not32 a = a lxor mask32
let add32 a b = (a + b) land mask32
let rotr32 k a = ((a lsr k) lor (a lsl (32 - k))) land mask32
let shr32 k a = a lsr k
