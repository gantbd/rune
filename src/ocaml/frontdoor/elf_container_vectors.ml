(* Prints the hex of the Elf_container image for: MACHINE PROGRAM_HEX CONST_HEX [MAX_IMAGE].
   A test compares it with the Python reference builder. A refusal prints its name. *)
let of_hex h =
  String.init (String.length h / 2) (fun i -> Char.chr (int_of_string ("0x" ^ String.sub h (2 * i) 2)))

let () =
  let a = Sys.argv in
  if Array.length a < 4 then (prerr_endline "usage: elf_container_vectors MACHINE PROGRAM_HEX CONST_HEX [MAX]"; exit 2);
  let machine = match a.(1) with "a64" -> Elf_container.A64 | "x86-64" -> Elf_container.X86_64 | _ -> (prerr_endline "unknown machine"; exit 2) in
  let max_image = if Array.length a > 4 then int_of_string a.(4) else 1 lsl 20 in
  match Elf_container.build ~machine ~max_image ~program:(of_hex a.(2)) ~const:(of_hex a.(3)) with
  | Error Elf_container.Program_empty -> print_string "ProgramEmpty"
  | Error Elf_container.Image_too_large -> print_string "ImageTooLarge"
  | Ok image -> String.iter (fun c -> Printf.printf "%02x" (Char.code c)) image
