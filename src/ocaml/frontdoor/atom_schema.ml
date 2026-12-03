(* The first offline expander of the canonical schema of a catalogue atom (the OCaml one). It computes each atom from
   the MEANING in its schema text by a different route than the production built-in: bit by bit, never with the host's
   native add or compare. The second expander (test/atom_expander.py) is written in Python. The table digest below is
   the same function in both, and the two digests must be equal before a built-in is compared with either.

   Table digest, for an atom with n input bits (operands concatenated, the first most significant) and output widths
   w1..wm: row i (0 <= i < 2^n) is the concatenation of each output as ceil(wj/8) bytes big endian; with t = min 16 n,
   chunk k (0 <= k < 2^t) is BLAKE2b-256 of the rows i with i >> (n - t) = k in increasing i; the digest is BLAKE2b-256
   of "rune-atom-table-v1" NUL id NUL type NUL rows (u64 big endian) chunks (u32 big endian) followed by the chunk
   digests in order. *)

type atom = {
  id : string;
  typestr : string;
  n : int;                                   (* input bits *)
  widths : int list;                         (* output widths in bits *)
  write : int -> Bytes.t -> int -> unit;     (* write the outputs of row i at an offset *)
}

let bytes_of w = (w + 7) / 8

let put_be buf pos width v =
  for k = 0 to bytes_of width - 1 do
    Bytes.unsafe_set buf (pos + bytes_of width - 1 - k) (Char.unsafe_chr ((v lsr (8 * k)) land 0xFF))
  done

let row_bytes widths = List.fold_left (fun acc w -> acc + bytes_of w) 0 widths

(* the schema of the carry chain, one full adder per bit: sum bit x xor y xor c, carry (x and y) or (c and (x xor y)).
   Written without allocation: the table has 2^33 rows and a tuple per bit would stall every domain at each minor
   collection. *)
let add16c =
  { id = "add16c"; typestr = "in:u16,u16,u1;out:u16,u1"; n = 33; widths = [ 16; 1 ];
    write = (fun i buf pos ->
      let a = i lsr 17 and b = (i lsr 1) land 0xFFFF and c = i land 1 in
      let sum = ref 0 and carry = ref c in
      for k = 0 to 15 do
        let x = (a lsr k) land 1 and y = (b lsr k) land 1 in
        sum := !sum lor ((x lxor y lxor !carry) lsl k);
        carry := (x land y) lor (!carry land (x lxor y))
      done;
      put_be buf pos 16 !sum;
      put_be buf (pos + 2) 1 !carry) }

let truth2 name table =
  { id = name; typestr = "in:u1,u1;out:u1"; n = 2; widths = [ 1 ];
    write = (fun i buf pos -> put_be buf pos 1 table.(i)) }

(* rows ordered (a b) = 00 01 10 11 *)
let and1 = truth2 "and1" [| 0; 0; 0; 1 |]
let or1 = truth2 "or1" [| 0; 1; 1; 1 |]
let xor1 = truth2 "xor1" [| 0; 1; 1; 0 |]
let not1 = { id = "not1"; typestr = "in:u1;out:u1"; n = 1; widths = [ 1 ]; write = (fun i buf pos -> put_be buf pos 1 (1 - i)) }

(* eight coordinates compared from the most significant: equal when every pair agrees, below at the first disagreement *)
let compare8 i =
  let a = i lsr 8 and b = i land 0xFF in
  let rec go k =
    if k < 0 then 0
    else
      let x = (a lsr k) land 1 and y = (b lsr k) land 1 in
      if x = y then go (k - 1) else if x < y then -1 else 1
  in
  go 7

let eq8 = { id = "eq8"; typestr = "in:u8,u8;out:u1"; n = 16; widths = [ 1 ]; write = (fun i buf pos -> put_be buf pos 1 (if compare8 i = 0 then 1 else 0)) }
let lt8 = { id = "lt8"; typestr = "in:u8,u8;out:u1"; n = 16; widths = [ 1 ]; write = (fun i buf pos -> put_be buf pos 1 (if compare8 i < 0 then 1 else 0)) }

(* ---- the 32 bit word atoms: a table of 2^64 rows cannot be enumerated, so the domain is a fixed corpus of 4096 operand pairs
   (rune-word-corpus-v1), the same in both expanders: rows 0..127 set one coordinate in each operand (coordinate i = row / 4,
   the four combinations of the two bits), rows 128..159 are the carry boundaries (a from 8 values, b from 4), and the rest are
   the splitmix64 stream seeded with 0x52554E45, a the low and b the high half of each output. The schema of each atom is its
   meaning coordinate by coordinate; the grounds of the theorem (a pointwise entry is natural over the product, a rotate or a shift
   is a fixed index map) carry the rest. *)
let corpus_a = [| 0; 1; 0xFFFF; 0x10000; 0x7FFFFFFF; 0x80000000; 0xFFFFFFFF; 0xFFFF0000 |]
let corpus_b = [| 0; 1; 0xFFFFFFFF; 0x10000 |]

let corpus j =
  if j < 128 then
    let i = j lsr 2 and c = j land 3 in
    (((c lsr 1) land 1) lsl i, (c land 1) lsl i)
  else if j < 160 then (corpus_a.((j - 128) lsr 2), corpus_b.((j - 128) land 3))
  else begin
    let open Int64 in
    let z = add 0x52554E45L (mul (of_int (j - 160 + 1)) 0x9E3779B97F4A7C15L) in
    let z = mul (logxor z (shift_right_logical z 30)) 0xBF58476D1CE4E5B9L in
    let z = mul (logxor z (shift_right_logical z 27)) 0x94D049BB133111EBL in
    let z = logxor z (shift_right_logical z 31) in
    (to_int (logand z 0xFFFFFFFFL), to_int (shift_right_logical z 32))
  end

let bit v k = (v lsr k) land 1

(* a u32 built from its 32 coordinates, the least significant first *)
let of_coords f = let v = ref 0 in for k = 0 to 31 do v := !v lor (f k lsl k) done; !v

let word id typestr arity f =
  { id; typestr = typestr ^ ";corpus:rune-word-corpus-v1"; n = 12; widths = [ 32 ];
    write = (fun i buf pos -> let a, b = corpus i in put_be buf pos 32 (f a (if arity = 2 then b else 0))) }

let and32 = word "and32" "in:u32,u32;out:u32" 2 (fun a b -> of_coords (fun k -> bit a k * bit b k))
let xor32 = word "xor32" "in:u32,u32;out:u32" 2 (fun a b -> of_coords (fun k -> (bit a k + bit b k) mod 2))
let not32 = word "not32" "in:u32;out:u32" 1 (fun a _ -> of_coords (fun k -> 1 - bit a k))
(* the ripple of two add16c stages, low half first, the carry of the low stage the carry in of the high, the last carry dropped *)
let add32 =
  word "add32" "in:u32,u32;out:u32" 2 (fun a b ->
      let stage x y cin =
        let sum = ref 0 and carry = ref cin in
        for k = 0 to 15 do
          let p = bit x k and q = bit y k in
          sum := !sum lor ((p lxor q lxor !carry) lsl k);
          carry := (p land q) lor (!carry land (p lxor q))
        done;
        (!sum, !carry)
      in
      let lo, c = stage (a land 0xFFFF) (b land 0xFFFF) 0 in
      let hi, _ = stage (a lsr 16) (b lsr 16) c in
      lo lor (hi lsl 16))
let rotr32 k = word (Printf.sprintf "rotr32-%02d" k) "in:u32;out:u32" 1 (fun a _ -> of_coords (fun i -> bit a ((i + k) mod 32)))
let shr32 k = word (Printf.sprintf "shr32-%02d" k) "in:u32;out:u32" 1 (fun a _ -> of_coords (fun i -> if i + k < 32 then bit a (i + k) else 0))

let atoms =
  [ add16c; add32; and1; and32; eq8; lt8; not1; not32; or1; xor1; xor32 ]
  @ List.map rotr32 Atom_builtins.rotr32_amounts @ List.map shr32 Atom_builtins.shr32_amounts
let find id = List.find_opt (fun a -> a.id = id) atoms

(* ---- the digest, shared by the schema mode and the built-in mode of the harness ---- *)

let chunk_bits n = min 16 n

let chunk_digest (a : atom) k =
  let t = chunk_bits a.n in
  let rows = 1 lsl (a.n - t) in
  let rb = row_bytes a.widths in
  let buf = Bytes.create (rows * rb) in
  let base = k lsl (a.n - t) in
  for r = 0 to rows - 1 do a.write (base + r) buf (r * rb) done;
  Digest.BLAKE256.(to_hex (bytes buf))

let u64_be v = String.init 8 (fun k -> Char.chr ((v lsr (8 * (7 - k))) land 0xFF))
let u32_be v = String.init 4 (fun k -> Char.chr ((v lsr (8 * (3 - k))) land 0xFF))

let digest_of_chunks (a : atom) (chunks : string array) =
  let t = chunk_bits a.n in
  let b = Buffer.create (64 + (Array.length chunks * 32)) in
  Buffer.add_string b "rune-atom-table-v1\000";
  Buffer.add_string b a.id; Buffer.add_char b '\000';
  Buffer.add_string b a.typestr; Buffer.add_char b '\000';
  Buffer.add_string b (u64_be (1 lsl a.n));
  Buffer.add_string b (u32_be (1 lsl t));
  Array.iter (fun hex -> Buffer.add_string b (Digest.BLAKE256.of_hex hex)) chunks;
  Digest.BLAKE256.(to_hex (string (Buffer.contents b)))
