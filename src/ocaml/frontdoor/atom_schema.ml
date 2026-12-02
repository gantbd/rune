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

let atoms = [ add16c; and1; eq8; lt8; not1; or1; xor1 ]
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
