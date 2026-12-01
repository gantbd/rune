(* Reads lines "FORM arg..." (integers) on stdin and prints the hex of each encoding, one per line.
   A test compares them with the system assembler. *)
module X = X86_64

let () =
  let hex s = String.concat "" (List.init (String.length s) (fun i -> Printf.sprintf "%02x" (Char.code s.[i]))) in
  try
    while true do
      let line = input_line stdin in
      match String.split_on_char ' ' (String.trim line) with
      | [] | [ "" ] -> ()
      | form :: args ->
          let a = Array.of_list (List.map int_of_string args) in
          let out =
            match form with
            | "mov_reg" -> X.mov_reg ~rd:a.(0) ~rs:a.(1)
            | "add_reg" -> X.add_reg ~rd:a.(0) ~rs:a.(1)
            | "and_reg" -> X.and_reg ~rd:a.(0) ~rs:a.(1)
            | "or_reg" -> X.or_reg ~rd:a.(0) ~rs:a.(1)
            | "xor_reg" -> X.xor_reg ~rd:a.(0) ~rs:a.(1)
            | "cmp_reg" -> X.cmp_reg ~rn:a.(0) ~rm:a.(1)
            | "add_imm" -> X.add_imm ~rd:a.(0) ~imm:a.(1)
            | "sub_imm" -> X.sub_imm ~rd:a.(0) ~imm:a.(1)
            | "cmp_imm" -> X.cmp_imm ~rn:a.(0) ~imm:a.(1)
            | "move_imm" -> X.move_imm ~rd:a.(0) ~imm:a.(1)
            | "shift_right" -> X.shift_right ~rd:a.(0) ~amount:a.(1)
            | "byte_swap" -> X.byte_swap ~rd:a.(0)
            | "load_u64" -> X.load_u64 ~rd:a.(0) ~base:a.(1) ~disp:a.(2)
            | "load_u16" -> X.load_u16 ~rd:a.(0) ~base:a.(1) ~disp:a.(2)
            | "load_u8" -> X.load_u8 ~rd:a.(0) ~base:a.(1) ~disp:a.(2)
            | "store_u64" -> X.store_u64 ~rs:a.(0) ~base:a.(1) ~disp:a.(2)
            | "store_u16" -> X.store_u16 ~rs:a.(0) ~base:a.(1) ~disp:a.(2)
            | "store_u8" -> X.store_u8 ~rs:a.(0) ~base:a.(1) ~disp:a.(2)
            | "set_cond" -> X.set_cond ~cond:a.(0) ~rd:a.(1)
            | "jcc_short" -> X.jcc_short ~cond:a.(0) ~rel:a.(1)
            | "jcc_near" -> X.jcc_near ~cond:a.(0) ~rel:a.(1)
            | "jmp_short" -> X.jmp_short ~rel:a.(0)
            | "jmp_near" -> X.jmp_near ~rel:a.(0)
            | "lea_rip" -> X.lea_rip ~rd:a.(0) ~disp:a.(1)
            | "call_rip" -> X.call_rip ~disp:a.(0)
            | "ud2" -> X.ud2
            | "ret" -> X.ret
            | other -> failwith ("unknown form " ^ other)
          in
          print_endline (hex out)
    done
  with End_of_file -> ()
