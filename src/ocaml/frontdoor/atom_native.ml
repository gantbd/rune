(* The first native lowering of a catalogue atom (fsm/rune-atom-native-lowering-v1): add16c on aarch64.

   A lowering is a straight-line sequence of words from the closed encoder (aarch64.ml, whose words are checked against
   the system assembler by run_domain_native_v1_tests.sh), with a register contract. The evaluation image is a Mach-O
   built by the same container as every other native cell (macho_container.ml); it holds the sequence verbatim and a row
   loop that chooses nothing from a value. It decides no equality: the comparison and the receipt belong to
   atom_oracle and test/atom_qualify.py (RuneAtomEquivalenceV1).

   Register contract of add16c: x0 = a (u16), x1 = b (u16), x2 = carry in (u1); results x3 = sum (u16), x4 = carry out
   (u1); x5 is scratch. Nothing else is read, written or addressed. *)

module A = Aarch64

type lowering = {
  atom : string;
  target : string;
  inputs : int list;     (* registers read before they are written *)
  outputs : int list;    (* registers that hold the results, in the order of the atom's outputs *)
  scratch : int list;
  words : int32 array;
}

(* a fault replaces one word of the correct sequence (the oracle must see every one) *)
let add16c_words ?fault () =
  let mask = if fault = Some "mask-fffe" then 0xFFFE else 0xFFFF in
  let shift = if fault = Some "lsr15" then 15 else 16 in
  let body =
    [ A.movz ~rd:5 ~imm:mask ~shift:0;              (* x5 = 0xFFFF *)
      A.add_reg_lsl ~rd:3 ~rn:0 ~rm:1 ~amount:0;    (* x3 = a + b *)
      A.add_reg_lsl ~rd:3 ~rn:3 ~rm:2 ~amount:0;    (* x3 = a + b + cin *)
      A.lsr_w ~rd:4 ~rn:3 ~amount:shift;            (* x4 = carry out *)
      A.and_ ~rd:3 ~rn:3 ~rm:5 ]                    (* x3 = sum *)
  in
  let body = if fault = Some "no-carry-in" then List.filteri (fun i _ -> i <> 2) body else body in
  Array.of_list body

let add16c ?fault () =
  { atom = "add16c"; target = "aarch64-apple-darwin"; inputs = [ 0; 1; 2 ]; outputs = [ 3; 4 ]; scratch = [ 5 ];
    words = add16c_words ?fault () }

(* ---- the 32 bit word atoms (fsm/rune-data-word-atoms-v1): one word each on aarch64 ----

   Register contract: x0 = a (u32, zero extended), x1 = b (u32, zero extended, read only by the binary entries); the
   result is x3 (u32, zero extended). The 32 bit forms zero extend, so no mask is needed. A fault replaces the one word. *)

let word_entry id =
  match id with
  | "and32" | "xor32" | "add32" | "and1" | "xor1" -> Some `Binary
  | "not32" | "not1" -> Some `Unary
  | _ ->
      let n = String.length id in
      if n = 9 && String.sub id 0 6 = "rotr32" || n = 8 && String.sub id 0 5 = "shr32" then Some `Shift else None

let word_amount id = int_of_string (String.sub id (String.length id - 2) 2)

let word_words ?fault id =
  let k () = word_amount id in
  let one =
    match id, fault with
    | "and32", None -> A.and_w ~rd:3 ~rn:0 ~rm:1
    | "and32", Some "or-instead" -> A.orr_w ~rd:3 ~rn:0 ~rm:1
    | "xor32", None -> A.eor_w ~rd:3 ~rn:0 ~rm:1
    | "xor32", Some "or-instead" -> A.orr_w ~rd:3 ~rn:0 ~rm:1
    | "not32", None -> A.mvn_w ~rd:3 ~rm:0
    | "and1", None -> A.and_w ~rd:3 ~rn:0 ~rm:1
    | "and1", Some "or-instead" -> A.orr_w ~rd:3 ~rn:0 ~rm:1
    | "xor1", None -> A.eor_w ~rd:3 ~rn:0 ~rm:1
    | "xor1", Some "or-instead" -> A.orr_w ~rd:3 ~rn:0 ~rm:1
    | "not1", None -> A.eor_one ~rd:3 ~rn:0
    | "not1", Some "identity" -> A.mov_w_reg ~rd:3 ~rm:0
    | "not32", Some "identity" -> A.mov_w_reg ~rd:3 ~rm:0
    | "add32", None -> A.add_w ~rd:3 ~rn:0 ~rm:1
    | "add32", Some "sub-instead" -> A.sub_w ~rd:3 ~rn:0 ~rm:1
    | _, None when word_entry id = Some `Shift && String.sub id 0 6 = "rotr32" -> A.ror_w ~rd:3 ~rn:0 ~amount:(k ())
    | _, Some "lsr-instead" -> A.lsr_w ~rd:3 ~rn:0 ~amount:(k ())
    | _, Some "amount-plus-one" -> A.ror_w ~rd:3 ~rn:0 ~amount:(k () + 1)
    | _, None when word_entry id = Some `Shift -> A.lsr_w ~rd:3 ~rn:0 ~amount:(k ())
    | _, Some "ror-instead" -> A.ror_w ~rd:3 ~rn:0 ~amount:(k ())
    | _ -> failwith ("no native lowering or fault for " ^ id)
  in
  [| one |]

let word_lowering ?fault id =
  let inputs = match word_entry id with Some `Binary -> [ 0; 1 ] | _ -> [ 0 ] in
  { atom = id; target = "aarch64-apple-darwin"; inputs; outputs = [ 3 ]; scratch = []; words = word_words ?fault id }

(* ---- the straight-line proof: a decoder for the word forms the sequence may use ---- *)

let ( & ) = ( land )

let decode word =
  let v = Int32.to_int word land 0xFFFFFFFF in
  let rd = v & 31 and rn = (v lsr 5) & 31 and rm = (v lsr 16) & 31 in
  if v land 0xFF800000 = 0xD2800000 then Some (`Movz, rd, [])                        (* movz xd, #imm, lsl #n *)
  else if v land 0xFFE0FC00 = 0x8B000000 then Some (`Add, rd, [ rn; rm ])            (* add xd, xn, xm *)
  else if v land 0xFFE0FC00 = 0x8A000000 then Some (`And, rd, [ rn; rm ])            (* and xd, xn, xm *)
  else if v land 0xFFE0FC00 = 0x53007C00 then Some (`Lsr, rd, [ rn ])                (* lsr wd, wn, #n *)
  else if v land 0xFFE0FC00 = 0x0B000000 then Some (`Addw, rd, [ rn; rm ])           (* add wd, wn, wm *)
  else if v land 0xFFE0FC00 = 0x4B000000 then Some (`Subw, rd, [ rn; rm ])
  else if v land 0xFFE0FC00 = 0x0A000000 then Some (`Andw, rd, [ rn; rm ])
  else if v land 0xFFFFFC00 = 0xD2400000 then Some (`Eor1, rd, [ rn ])               (* eor xd, xn, #1 *)
  else if v land 0xFFE0FFE0 = 0x2A0003E0 then Some (`Movw, rd, [ rm ])                (* orr wd, wzr, wm *)
  else if v land 0xFFE0FC00 = 0x2A000000 then Some (`Orrw, rd, [ rn; rm ])
  else if v land 0xFFE0FC00 = 0x4A000000 then Some (`Eorw, rd, [ rn; rm ])
  else if v land 0xFFE0FFE0 = 0x2A2003E0 then Some (`Mvnw, rd, [ rm ])                (* orn wd, wzr, wm *)
  else if v land 0xFFE00000 = 0x13800000 && rm = rn then Some (`Rorw, rd, [ rn ])    (* extr wd, wn, wn, #n *)
  else None

let bound = 16

(* Ok () when the sequence is total and bounded: only those four forms, no branch, call, memory access or stack effect
   (none of them is in the list), every read register an input or already written, every write inside the contract,
   every output written, and at most [bound] words. *)
let straight_line (l : lowering) =
  let n = Array.length l.words in
  if n = 0 || n > bound then Error (Printf.sprintf "length %d is outside 1..%d" n bound)
  else begin
    let written = Hashtbl.create 8 in
    List.iter (fun r -> Hashtbl.replace written r ()) l.inputs;
    let allowed_write = l.outputs @ l.scratch in
    let result = ref (Ok ()) in
    Array.iteri
      (fun i w ->
        if !result = Ok () then
          match decode w with
          | None -> result := Error (Printf.sprintf "word %d (%08lx) is not one of the admitted forms" i w)
          | Some (_, rd, reads) ->
              (match List.find_opt (fun r -> not (Hashtbl.mem written r)) reads with
               | Some r -> result := Error (Printf.sprintf "word %d reads x%d before it is written" i r)
               | None ->
                   if not (List.mem rd allowed_write) then result := Error (Printf.sprintf "word %d writes x%d outside the contract" i rd)
                   else Hashtbl.replace written rd ()))
      l.words;
    if !result <> Ok () then !result
    else match List.find_opt (fun r -> not (Hashtbl.mem written r)) l.outputs with
      | Some r -> Error (Printf.sprintf "result x%d is never written" r)
      | None -> Ok ()
  end

(* ---- the evaluation image of add16c ----

   stdin: four bytes, the first chunk key and the last chunk key (inclusive), each u16 big endian. The table of add16c
   has 33 input bits, the chunk key is the top 16 (the operand a), and a chunk is the 2^17 rows of (b, cin). For each
   key in range the image writes the 3 bytes of each row (sum u16 big endian, carry u8), in row order, to stdout. Exit 0
   after the last key, 1 on a short read or a failed write. *)

let identity = "rune.atom-native.add16c.v1"

let program ?harness_fault (l : lowering) =
  let items = ref [] and pos = ref 0 and got = ref [] in
  let emit i = items := i :: !items; (match i with A.Label _ -> () | _ -> incr pos) in
  let w x = emit (A.I x) in
  let lbl n = emit (A.Label n) in
  let got_call slot =
    got := !pos :: !got;
    w (A.adrp_placeholder ~rd:16); w (A.ldr_got ~rt:16 ~rn:16 ~slot); w (A.blr ~rn:16)
  in
  let imm ~rd v = w (A.movz ~rd ~imm:v ~shift:0) in
  w A.stp_fp_lr_push; w A.mov_fp_sp;
  for _ = 1 to 4 do w (A.sub_sp ~imm:4080) done;
  w (A.add_imm ~rd:22 ~rn:31 ~imm:0);                       (* x22 = request buffer *)
  imm ~rd:0 0; w (A.mov ~rd:1 ~rm:22); imm ~rd:2 4;
  got_call 0;                                               (* read(0, x22, 4) *)
  w (A.cmp_imm ~rn:0 ~imm:4); emit (A.Bcond (A.ne, "bad"));
  w (A.ldurb ~rt:3 ~rn:22 ~imm:0); w (A.ldurb ~rt:4 ~rn:22 ~imm:1);
  w (A.orr_lsl ~rd:19 ~rn:4 ~rm:3 ~amount:8);               (* x19 = first key *)
  w (A.ldurb ~rt:3 ~rn:22 ~imm:2); w (A.ldurb ~rt:4 ~rn:22 ~imm:3);
  w (A.orr_lsl ~rd:20 ~rn:4 ~rm:3 ~amount:8);               (* x20 = last key *)
  w (A.add_imm ~rd:24 ~rn:22 ~imm:16);                      (* x24 = output buffer, 12288 bytes *)
  imm ~rd:25 12288; w (A.add_reg_lsl ~rd:25 ~rn:25 ~rm:24 ~amount:0);   (* x25 = its end *)
  w (A.movz ~rd:26 ~imm:2 ~shift:16);                       (* x26 = 2^17 rows per chunk *)
  lbl "chunk";
  w (A.cmp_reg ~rn:19 ~rm:20); emit (A.Bcond (A.hi, "done"));
  imm ~rd:21 0;                                             (* x21 = row within the chunk *)
  w (A.add_imm ~rd:23 ~rn:24 ~imm:0);                       (* x23 = write cursor *)
  lbl "row";
  w (A.mov ~rd:0 ~rm:19);                                   (* a = the chunk key *)
  w (A.lsr_w ~rd:1 ~rn:21 ~amount:(if harness_fault = Some "b-skew" then 2 else 1));   (* b = row >> 1 *)
  w (A.and_one ~rd:2 ~rn:21);                               (* cin = row land 1 *)
  Array.iter w l.words;
  w (A.lsr_w ~rd:6 ~rn:3 ~amount:8);
  w (A.sturb ~rt:6 ~rn:23 ~imm:0); w (A.sturb ~rt:3 ~rn:23 ~imm:1); w (A.sturb ~rt:4 ~rn:23 ~imm:2);
  w (A.add_imm ~rd:23 ~rn:23 ~imm:3);
  w (A.add_imm ~rd:21 ~rn:21 ~imm:1);
  w (A.cmp_reg ~rn:23 ~rm:25); emit (A.Bcond (A.ne, "next"));
  (* flush: write(1, buffer, 12288), looping on a short write *)
  w (A.add_imm ~rd:27 ~rn:24 ~imm:0); imm ~rd:28 12288;
  lbl "wloop";
  imm ~rd:0 1; w (A.mov ~rd:1 ~rm:27); w (A.mov ~rd:2 ~rm:28);
  got_call 1;
  w (A.cmp_reg ~rn:0 ~rm:28); emit (A.Bcond (A.hi, "bad"));
  w (A.add_reg_lsl ~rd:27 ~rn:27 ~rm:0 ~amount:0); w (A.sub_reg ~rd:28 ~rn:28 ~rm:0);
  emit (A.Cbnz (28, "wloop"));
  w (A.add_imm ~rd:23 ~rn:24 ~imm:0);
  lbl "next";
  w (A.cmp_reg ~rn:21 ~rm:26); emit (A.Bcond (A.ne, "row"));
  w (A.add_imm ~rd:19 ~rn:19 ~imm:1);
  emit (A.B "chunk");
  lbl "done"; imm ~rd:0 0; got_call 2;
  lbl "bad"; imm ~rd:0 1; got_call 2;
  (A.assemble (List.rev !items), List.rev !got)

let image ?harness_fault (l : lowering) =
  let program, got_adrps = program ?harness_fault l in
  Macho_container.build ~identity ~program ~got_adrps ~table_patch:None ~const:"rune atom native lowering\000"

(* ---- the evaluation image of a 32 bit word entry ----

   stdin: rows of eight bytes, a then b, each u32 big endian (the corpus rows are chosen by the harness, so the image
   holds no corpus). For each row the image runs the sequence and writes the four bytes of x3, big endian, to stdout.
   End of input exactly between rows is exit 0; a short row, a failed read or a failed write is exit 1. The image
   decides no equality and chooses nothing from a value. *)

let word_identity = "rune.atom-native.word.v1"

let word_program ?harness_fault (l : lowering) =
  let items = ref [] and pos = ref 0 and got = ref [] in
  let emit i = items := i :: !items; (match i with A.Label _ -> () | _ -> incr pos) in
  let w x = emit (A.I x) in
  let lbl n = emit (A.Label n) in
  let got_call slot =
    got := !pos :: !got;
    w (A.adrp_placeholder ~rd:16); w (A.ldr_got ~rt:16 ~rn:16 ~slot); w (A.blr ~rn:16)
  in
  let imm ~rd v = w (A.movz ~rd ~imm:v ~shift:0) in
  w A.stp_fp_lr_push; w A.mov_fp_sp;
  w (A.sub_sp ~imm:64);
  w (A.add_imm ~rd:22 ~rn:31 ~imm:0);                        (* x22 = the row buffer (8 bytes) then the result (4 bytes at +16) *)
  lbl "row";
  w (A.add_imm ~rd:23 ~rn:22 ~imm:0); imm ~rd:24 8;          (* x23 = read cursor, x24 = bytes still wanted *)
  lbl "rloop";
  imm ~rd:0 0; w (A.mov ~rd:1 ~rm:23); w (A.mov ~rd:2 ~rm:24);
  got_call 0;
  emit (A.Cbnz (0, "got"));
  w (A.cmp_imm ~rn:24 ~imm:8); emit (A.Bcond (A.eq, "done")); emit (A.B "bad");     (* end of input only between rows *)
  lbl "got";
  w (A.cmp_reg ~rn:0 ~rm:24); emit (A.Bcond (A.hi, "bad"));
  w (A.add_reg_lsl ~rd:23 ~rn:23 ~rm:0 ~amount:0); w (A.sub_reg ~rd:24 ~rn:24 ~rm:0);
  emit (A.Cbnz (24, "rloop"));
  let load ~rd ~off =
    w (A.ldurb ~rt:rd ~rn:22 ~imm:off);
    for i = 1 to 3 do
      let i = if harness_fault = Some "le-input" && rd = 0 then 3 - i else i in
      w (A.ldurb ~rt:3 ~rn:22 ~imm:(off + i)); w (A.orr_lsl ~rd ~rn:3 ~rm:rd ~amount:8)
    done
  in
  load ~rd:0 ~off:0; load ~rd:1 ~off:4;
  Array.iter w l.words;
  w (A.lsr_w ~rd:6 ~rn:3 ~amount:24); w (A.sturb ~rt:6 ~rn:22 ~imm:16);
  w (A.lsr_w ~rd:6 ~rn:3 ~amount:16); w (A.sturb ~rt:6 ~rn:22 ~imm:17);
  w (A.lsr_w ~rd:6 ~rn:3 ~amount:8); w (A.sturb ~rt:6 ~rn:22 ~imm:18);
  w (A.sturb ~rt:3 ~rn:22 ~imm:19);
  w (A.add_imm ~rd:25 ~rn:22 ~imm:16); imm ~rd:26 4;
  lbl "wloop";
  imm ~rd:0 1; w (A.mov ~rd:1 ~rm:25); w (A.mov ~rd:2 ~rm:26);
  got_call 1;
  w (A.cmp_reg ~rn:0 ~rm:26); emit (A.Bcond (A.hi, "bad"));
  w (A.add_reg_lsl ~rd:25 ~rn:25 ~rm:0 ~amount:0); w (A.sub_reg ~rd:26 ~rn:26 ~rm:0);
  emit (A.Cbnz (26, "wloop"));
  emit (A.B "row");
  lbl "done"; imm ~rd:0 0; got_call 2;
  lbl "bad"; imm ~rd:0 1; got_call 2;
  (A.assemble (List.rev !items), List.rev !got)

let word_image ?harness_fault (l : lowering) =
  let program, got_adrps = word_program ?harness_fault l in
  Macho_container.build ~identity:word_identity ~program ~got_adrps ~table_patch:None ~const:"rune atom native lowering\000"
