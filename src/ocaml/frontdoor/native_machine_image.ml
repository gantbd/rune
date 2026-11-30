(* Engrave cell for machine-kernel-v1 (fsm/rune-engrave-machine-kernel-v1): one signed
   aarch64 Mach-O executable whose only behavior is the kernel step over the table of
   one verified object. Pure: bytes in, bytes out. No host tool, compiler, or
   fallback runs; the instruction words below are the fixed program, reviewed against
   the assembly in the comment.

   Contract of the executable: stdin is exactly six bytes, u16be state, u16be edge,
   u8 pre, u8 post, with pre and post 0 or 1; stdout is three bytes, u8 code then
   u16be state; the exit status is the code. Codes: 0 advanced, 1 InvalidState,
   2 InvalidEdge, 3 EdgeNotFromState, 4 PreconditionFalse, 5 PostconditionFalse.
   A refusal reports the state unchanged. Any other request exits 64 with no output. *)

let target = "aarch64-apple-darwin-machine-kernel-v1"
let identity = "rune.machine-kernel.v1"
(* sha256 of fsm/rune-engrave-machine-kernel-v1.machine.rune; tests recompute it. *)
let fsm_digest_hex =
  "a301907e1fc26fee670e41513158330f628e83b1f610736139a4a69768f3840a"

let text_offset = 784
let page = 0x4000

(* step: read 7 bytes, require 6, decode, decide in the kernel's fixed order, write
   the 3 byte reply, exit with the code. Indices 5, 55, 59, 64 load a GOT slot
   (read, write, exit, exit); 22 and 23 address the table. *)
let program =
  [| 0xa9bd7bfdl; 0x910003fdl; 0x52800000l; 0x910043e1l; 0xd28000e2l; 0x90000010l;
     0xf9400210l; 0xd63f0200l; 0xf100181fl; 0x540006c1l; 0x394043e1l; 0x394047e2l;
     0x2a012041l; 0x39404be3l; 0x39404fe4l; 0x2a032083l; 0x394053e5l; 0x394057e6l;
     0x710004bfl; 0x54000588l; 0x710004dfl; 0x54000548l; 0x90000007l; 0x910000e7l;
     0x794000e8l; 0x794004e9l; 0x5280002al; 0x6b08003fl; 0x54000282l; 0x5280004al;
     0x6b09007fl; 0x54000222l; 0x910010ebl; 0x8b030d6bl; 0x7940016cl; 0x5280006al;
     0x6b01019fl; 0x54000161l; 0x3940116dl; 0x5280008al; 0x3400004dl; 0x340000e5l;
     0x3940156dl; 0x528000aal; 0x3400004dl; 0x34000066l; 0x5280000al; 0x79400561l;
     0x390063eal; 0x53087c22l; 0x390067e2l; 0x39006be1l; 0x52800020l; 0x910063e1l;
     0xd2800062l; 0x90000010l; 0xf9400610l; 0xd63f0200l; 0x394063e0l; 0x90000010l;
     0xf9400a10l; 0xd63f0200l; 0xd4200000l; 0x52800800l; 0x90000010l; 0xf9400a10l;
     0xd63f0200l; 0xd4200000l |]

let program_bytes = 4 * Array.length program
let table_adrp = 22
let table_add = 23
let got_adrps = [ 5; 55; 59; 64 ]

let set_u8 b o v = Bytes.set b o (Char.chr (v land 0xff))
let set_u16le b o v = set_u8 b o v; set_u8 b (o + 1) (v lsr 8)

let set_u32le b o v =
  for i = 0 to 3 do
    set_u8 b (o + i) (Int32.to_int (Int32.logand (Int32.shift_right_logical v (8 * i)) 0xffl))
  done

let set_u64le b o v =
  for i = 0 to 7 do
    set_u8 b (o + i) (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * i)) 0xffL))
  done

let set_u32be b o v =
  for i = 0 to 3 do
    set_u8 b (o + i) (Int32.to_int (Int32.logand (Int32.shift_right_logical v (8 * (3 - i))) 0xffl))
  done

let set_u64be b o v =
  for i = 0 to 7 do
    set_u8 b (o + i) (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * (7 - i))) 0xffL))
  done

let set_string b o s = Bytes.blit_string s 0 b o (String.length s)

let set_name16 b o s =
  if String.length s > 16 then invalid_arg "segment name";
  set_string b o s

let set_segment b o ~name ~vmaddr ~vmsize ~fileoff ~filesize ~prot ~nsects ~flags ~cmdsize =
  set_u32le b o 0x19l; set_u32le b (o + 4) (Int32.of_int cmdsize);
  set_name16 b (o + 8) name;
  set_u64le b (o + 24) vmaddr; set_u64le b (o + 32) vmsize;
  set_u64le b (o + 40) fileoff; set_u64le b (o + 48) filesize;
  set_u32le b (o + 56) (Int32.of_int prot); set_u32le b (o + 60) (Int32.of_int prot);
  set_u32le b (o + 64) (Int32.of_int nsects); set_u32le b (o + 68) (Int32.of_int flags)

let set_section b o ~sect ~seg ~addr ~size ~fileoff ~align ~flags =
  set_name16 b o sect; set_name16 b (o + 16) seg;
  set_u64le b (o + 32) addr; set_u64le b (o + 40) size;
  set_u32le b (o + 48) (Int32.of_int fileoff); set_u32le b (o + 52) (Int32.of_int align);
  set_u32le b (o + 64) flags

let round_up value unit = (value + unit - 1) / unit * unit

(* The table: u16 states, u16 edges, then one 8 byte record per edge. The destination
   postcondition flag is resolved here so the program indexes and never searches. *)
let table_bytes (table : Machine_kernel.table) =
  let b = Buffer.create 64 in
  let u16 v = Buffer.add_char b (Char.chr (v land 0xff)); Buffer.add_char b (Char.chr (v lsr 8)) in
  u16 (Array.length table.states);
  u16 (Array.length table.edges);
  Array.iter
    (fun (e : Machine_kernel.edge) ->
      u16 e.source; u16 e.destination;
      Buffer.add_char b (if e.pre = None then '\000' else '\001');
      Buffer.add_char b (if table.posts.(e.destination) = None then '\000' else '\001');
      u16 0)
    table.edges;
  Buffer.contents b

let lineage ~object_sha ~fsm_digest = "RUNEMK01" ^ object_sha ^ fsm_digest

let bind_stream =
  "\x11\x51\x72\x00\x40_read\x00\x90\x40_write\x00\x90\x40_exit\x00\x90\x00"

(* Largest image: a 4095 edge table. *)
let max_image = 4 * 16384 + 1024

(* The one Mach-O and ad hoc signature builder, shared by every native cell. [table_patch]
   is (adrp index, add index) of an instruction pair that addresses the start of
   [const]; the GOT loads at [got_adrps] address read, write, and exit. *)
let build ~identity ~program ~got_adrps ~table_patch ~const =
  let program_bytes = 4 * Array.length program in
  let const_offset = round_up (text_offset + program_bytes) 16 in
  let text_size = round_up (const_offset + String.length const) page in
  let base = 0x1_0000_0000L in
  let at offset = Int64.add base (Int64.of_int offset) in
  let bind_off = text_size + page in
  let sig_off = round_up (bind_off + String.length bind_stream) 32 in
  let identity_bytes = identity ^ "\x00" in
  let slots_limit = sig_off in
  let slots = (slots_limit + page - 1) / page in
  let cd_length = 88 + String.length identity_bytes + (32 * slots) in
  let blob_length = 20 + cd_length in
  let total = sig_off + blob_length in
  let image = Bytes.make total '\000' in
  set_u32le image 0 0xfeedfacfl; set_u32le image 4 0x0100000cl;
  set_u32le image 12 2l; set_u32le image 16 11l; set_u32le image 20 752l;
  set_u32le image 24 0x00200085l;
  set_segment image 32 ~name:"__PAGEZERO" ~vmaddr:0L ~vmsize:0x1_0000_0000L ~fileoff:0L
    ~filesize:0L ~prot:0 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_segment image 104 ~name:"__TEXT" ~vmaddr:base ~vmsize:(Int64.of_int text_size)
    ~fileoff:0L ~filesize:(Int64.of_int text_size) ~prot:5 ~nsects:2 ~flags:0 ~cmdsize:232;
  set_section image 176 ~sect:"__text" ~seg:"__TEXT" ~addr:(at text_offset)
    ~size:(Int64.of_int program_bytes) ~fileoff:text_offset ~align:2 ~flags:0x80000400l;
  set_section image 256 ~sect:"__const" ~seg:"__TEXT" ~addr:(at const_offset)
    ~size:(Int64.of_int (String.length const)) ~fileoff:const_offset ~align:4 ~flags:0l;
  set_segment image 336 ~name:"__DATA_CONST" ~vmaddr:(at text_size) ~vmsize:(Int64.of_int page)
    ~fileoff:(Int64.of_int text_size) ~filesize:(Int64.of_int page) ~prot:3 ~nsects:1
    ~flags:0x10 ~cmdsize:152;
  set_section image 408 ~sect:"__got" ~seg:"__DATA_CONST" ~addr:(at text_size) ~size:24L
    ~fileoff:text_size ~align:3 ~flags:0l;
  set_segment image 488 ~name:"__LINKEDIT" ~vmaddr:(at (text_size + page))
    ~vmsize:(Int64.of_int page) ~fileoff:(Int64.of_int (text_size + page))
    ~filesize:(Int64.of_int (total - bind_off)) ~prot:1 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_u32le image 560 0x80000022l; set_u32le image 564 48l;
  set_u32le image 576 (Int32.of_int bind_off);
  set_u32le image 580 (Int32.of_int (String.length bind_stream));
  set_u32le image 608 0x0el; set_u32le image 612 32l; set_u32le image 616 12l;
  set_string image 620 "/usr/lib/dyld";
  set_u32le image 640 0x0cl; set_u32le image 644 56l; set_u32le image 648 24l;
  set_u32le image 652 2l; set_u32le image 656 0x054f0000l; set_u32le image 660 0x00010000l;
  set_string image 664 "/usr/lib/libSystem.B.dylib";
  set_u32le image 696 0x1bl; set_u32le image 700 24l;
  set_u32le image 720 0x32l; set_u32le image 724 24l; set_u32le image 728 1l;
  set_u32le image 732 0x001a0000l; set_u32le image 736 0x001b0000l;
  set_u32le image 744 0x80000028l; set_u32le image 748 24l;
  set_u64le image 752 (Int64.of_int text_offset);
  set_u32le image 768 0x1dl; set_u32le image 772 16l;
  set_u32le image 776 (Int32.of_int sig_off); set_u32le image 780 (Int32.of_int blob_length);
  (* program, with the page relative addresses of the table and the GOT patched in *)
  let page_of address = address / 4096 in
  let adrp rd target_page here_page =
    let delta = target_page - here_page in
    Int32.logor
      (Int32.logor 0x90000000l (Int32.of_int rd))
      (Int32.logor
         (Int32.shift_left (Int32.of_int (delta land 3)) 29)
         (Int32.shift_left (Int32.of_int ((delta asr 2) land 0x7ffff)) 5))
  in
  Array.iteri
    (fun index word ->
      let here = text_offset + (4 * index) in
      let word =
        if List.mem index got_adrps then adrp 16 (page_of text_size) (page_of here)
        else
          match table_patch with
          | Some (adrp_index, _) when index = adrp_index ->
              adrp 7 (page_of const_offset) (page_of here)
          | Some (_, add_index) when index = add_index ->
              Int32.logor 0x910000e7l (Int32.of_int ((const_offset land 0xfff) lsl 10))
          | _ -> word
      in
      set_u32le image here word)
    program;
  set_string image const_offset const;
  set_string image bind_off bind_stream;
  (* UUID binds the whole pre-signature header and body *)
  set_string image 704 (String.sub (Finite_input_sha256.digest (Bytes.sub_string image 0 slots_limit)) 0 16);
  let cd = sig_off + 20 in
  set_u32be image sig_off 0xfade0cc0l;
  set_u32be image (sig_off + 4) (Int32.of_int blob_length);
  set_u32be image (sig_off + 8) 1l;
  set_u32be image (sig_off + 16) 20l;
  set_u32be image cd 0xfade0c02l;
  set_u32be image (cd + 4) (Int32.of_int cd_length);
  set_u32be image (cd + 8) 0x00020400l;
  set_u32be image (cd + 12) 2l;
  set_u32be image (cd + 16) (Int32.of_int (88 + String.length identity_bytes));
  set_u32be image (cd + 20) 88l;
  set_u32be image (cd + 28) (Int32.of_int slots);
  set_u32be image (cd + 32) (Int32.of_int slots_limit);
  set_u8 image (cd + 36) 32; set_u8 image (cd + 37) 2; set_u8 image (cd + 39) 14;
  set_u64be image (cd + 56) (Int64.of_int slots_limit);
  set_u64be image (cd + 72) (Int64.of_int text_size);
  set_u64be image (cd + 80) 1L;
  set_string image (cd + 88) identity_bytes;
  let hashes = cd + 88 + String.length identity_bytes in
  for slot = 0 to slots - 1 do
    let start = slot * page in
    let length = min page (slots_limit - start) in
    set_string image (hashes + (32 * slot))
      (Finite_input_sha256.digest (Bytes.sub_string image start length))
  done;
  Bytes.unsafe_to_string image

let encode ~table ~object_sha ~fsm_digest =
  build ~identity ~program ~got_adrps ~table_patch:(Some (table_adrp, table_add))
    ~const:(table_bytes table ^ lineage ~object_sha ~fsm_digest)
