(* ELF container layer (req/native-targets-v1.md; data: fsm/rune-container-elf-v1.config.rune).
   One static ELF64 executable: no interpreter, no sections, one read+execute PT_LOAD covering the
   whole file, and a non-executable PT_GNU_STACK. Bytes and offsets in, an image out; it reads
   nothing of any machine. The reference is src/ocaml/test/elf_reference.py and the two must agree
   byte for byte (run_container_elf_v1_tests.sh). *)

type machine = A64 | X86_64

type refusal = Program_empty | Image_too_large

let machine_code = function A64 -> 183 | X86_64 -> 62
let page_align = function A64 -> 65536 | X86_64 -> 4096
let base = 4194304

let elf_header_size = 64
let program_header_size = 56
let program_header_count = 2
let program_alignment = 16
let constant_alignment = 16

let round_up value unit = (value + unit - 1) / unit * unit

let build ~machine ~max_image ~program ~const =
  if String.length program = 0 then Error Program_empty
  else begin
    let headers = elf_header_size + (program_header_size * program_header_count) in
    let program_offset = round_up headers program_alignment in
    let const_offset = round_up (program_offset + String.length program) constant_alignment in
    let size = const_offset + String.length const in
    if size > max_image then Error Image_too_large
    else begin
      let image = Bytes.make size '\000' in
      let u8 o v = Bytes.set image o (Char.chr (v land 0xff)) in
      let u16 o v = u8 o v; u8 (o + 1) (v lsr 8) in
      let u32 o v = u16 o (v land 0xffff); u16 (o + 2) (v lsr 16) in
      let u64 o v = u32 o (v land 0xffffffff); u32 (o + 4) (v lsr 32) in
      (* identification: magic, class 64, little endian, version 1, System V, ABI version 0 *)
      Bytes.blit_string "\x7fELF" 0 image 0 4;
      u8 4 2; u8 5 1; u8 6 1; u8 7 0; u8 8 0;
      u16 16 2;                                  (* ET_EXEC *)
      u16 18 (machine_code machine);
      u32 20 1;
      u64 24 (base + program_offset);            (* entry *)
      u64 32 elf_header_size;                    (* program header offset *)
      u64 40 0;                                  (* no section headers *)
      u32 48 0;
      u16 52 elf_header_size;
      u16 54 program_header_size;
      u16 56 program_header_count;
      u16 58 0; u16 60 0; u16 62 0;
      (* PT_LOAD: read and execute, the whole file at the base *)
      let ph = elf_header_size in
      u32 ph 1; u32 (ph + 4) 5;
      u64 (ph + 8) 0; u64 (ph + 16) base; u64 (ph + 24) base;
      u64 (ph + 32) size; u64 (ph + 40) size; u64 (ph + 48) (page_align machine);
      (* PT_GNU_STACK: read and write, never execute *)
      let ph = elf_header_size + program_header_size in
      u32 ph 0x6474e551; u32 (ph + 4) 6;
      u64 (ph + 48) 16;
      Bytes.blit_string program 0 image program_offset (String.length program);
      Bytes.blit_string const 0 image const_offset (String.length const);
      Ok (Bytes.unsafe_to_string image)
    end
  end
