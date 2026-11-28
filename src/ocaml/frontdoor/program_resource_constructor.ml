let digest = Finite_input_sha256.digest
let zero32 = String.make 32 '\000'

module Incremental_sha256 = struct
  type t = { h : int32 array; block : bytes; mutable used : int; mutable total : int64 }

  let create () =
    { h = [|0x6a09e667l;0xbb67ae85l;0x3c6ef372l;0xa54ff53al;
           0x510e527fl;0x9b05688cl;0x1f83d9abl;0x5be0cd19l|];
      block = Bytes.make 64 '\000'; used = 0; total = 0L }

  let compress state =
    let w = Array.make 64 0l in
    for index = 0 to 15 do
      let offset = 4 * index in
      w.(index) <- Int32.logor
        (Int32.shift_left (Int32.of_int (Char.code (Bytes.get state.block offset))) 24)
        (Int32.logor
           (Int32.shift_left (Int32.of_int (Char.code (Bytes.get state.block (offset + 1)))) 16)
           (Int32.logor
              (Int32.shift_left (Int32.of_int (Char.code (Bytes.get state.block (offset + 2)))) 8)
              (Int32.of_int (Char.code (Bytes.get state.block (offset + 3))))))
    done;
    for index = 16 to 63 do
      w.(index) <- Int32.add (Finite_input_sha256.small1 w.(index - 2))
        (Int32.add w.(index - 7)
           (Int32.add (Finite_input_sha256.small0 w.(index - 15)) w.(index - 16)))
    done;
    let a = ref state.h.(0) and b = ref state.h.(1) and c = ref state.h.(2)
    and d = ref state.h.(3) and e = ref state.h.(4) and f = ref state.h.(5)
    and g = ref state.h.(6) and hh = ref state.h.(7) in
    for index = 0 to 63 do
      let t1 = Int32.add !hh
        (Int32.add (Finite_input_sha256.big1 !e)
           (Int32.add (Finite_input_sha256.ch !e !f !g)
              (Int32.add Finite_input_sha256.k.(index) w.(index)))) in
      let t2 = Int32.add (Finite_input_sha256.big0 !a)
        (Finite_input_sha256.maj !a !b !c) in
      hh := !g; g := !f; f := !e; e := Int32.add !d t1;
      d := !c; c := !b; b := !a; a := Int32.add t1 t2
    done;
    Array.iteri (fun index value -> state.h.(index) <- Int32.add state.h.(index) value)
      [|!a;!b;!c;!d;!e;!f;!g;!hh|];
    state.used <- 0

  let update_substring state value offset length =
    if offset < 0 || length < 0 || offset > String.length value - length then invalid_arg "sha slice";
    if Int64.compare state.total (Int64.sub Int64.max_int (Int64.of_int length)) > 0 then
      invalid_arg "sha length overflow";
    state.total <- Int64.add state.total (Int64.of_int length);
    for index = offset to offset + length - 1 do
      Bytes.set state.block state.used value.[index]; state.used <- state.used + 1;
      if state.used = 64 then compress state
    done

  let update state value = update_substring state value 0 (String.length value)

  let finalize state =
    let total = state.total in
    Bytes.set state.block state.used '\128'; state.used <- state.used + 1;
    if state.used > 56 then begin
      Bytes.fill state.block state.used (64 - state.used) '\000'; compress state
    end;
    Bytes.fill state.block state.used (56 - state.used) '\000';
    let bits = Int64.mul total 8L in
    for index = 0 to 7 do
      Bytes.set state.block (63 - index)
        (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical bits (8 * index)) 0xffL)))
    done;
    compress state;
    let out = Bytes.create 32 in
    Array.iteri (fun index value -> for byte = 0 to 3 do
      Bytes.set out (4 * index + byte)
        (Char.chr (Int32.to_int (Int32.logand
          (Int32.shift_right_logical value (24 - (8 * byte))) 0xffl)))
    done) state.h;
    Bytes.unsafe_to_string out
end

let add_u8 b value = Buffer.add_char b (Char.chr (value land 0xff))
let add_u16 b value = add_u8 b (value lsr 8); add_u8 b value
let add_u32 b value =
  for shift = 3 downto 0 do add_u8 b (value lsr (shift * 8)) done
let add_u64 b value =
  for shift = 7 downto 0 do
    add_u8 b
      (Int64.to_int
         (Int64.logand (Int64.shift_right_logical value (shift * 8)) 0xffL))
  done

let add_digest_hex b value =
  match Byte_chunk_materialize_v4.of_hex value with
  | Ok bytes when String.length bytes = 32 -> Buffer.add_string b bytes
  | _ -> invalid_arg "ProgramResourceConstructorV1 digest"

let digest_hex value =
  match Byte_chunk_materialize_v4.of_hex value with
  | Ok bytes when String.length bytes = 32 -> bytes
  | _ -> invalid_arg "ProgramResourceConstructorV1 authority"

let set_u8 bytes offset value = Bytes.set bytes offset (Char.chr (value land 0xff))
let set_u32le bytes offset value =
  for index = 0 to 3 do
    set_u8 bytes (offset + index)
      (Int32.to_int (Int32.logand (Int32.shift_right_logical value (index * 8)) 0xffl))
  done
let set_u64le bytes offset value =
  for index = 0 to 7 do
    set_u8 bytes (offset + index)
      (Int64.to_int (Int64.logand (Int64.shift_right_logical value (index * 8)) 0xffL))
  done
let set_u32be bytes offset value =
  for index = 0 to 3 do
    set_u8 bytes (offset + index)
      (Int32.to_int (Int32.logand (Int32.shift_right_logical value ((3 - index) * 8)) 0xffl))
  done
let set_string bytes offset value = Bytes.blit_string value 0 bytes offset (String.length value)
let set_name16 bytes offset value = set_string bytes offset value

let set_segment bytes offset ~name ~vmaddr ~vmsize ~fileoff ~filesize ~maxprot
    ~initprot ~nsects ~flags ~cmdsize =
  set_u32le bytes offset 0x19l; set_u32le bytes (offset + 4) (Int32.of_int cmdsize);
  set_name16 bytes (offset + 8) name; set_u64le bytes (offset + 24) vmaddr;
  set_u64le bytes (offset + 32) vmsize; set_u64le bytes (offset + 40) fileoff;
  set_u64le bytes (offset + 48) filesize;
  set_u32le bytes (offset + 56) (Int32.of_int maxprot);
  set_u32le bytes (offset + 60) (Int32.of_int initprot);
  set_u32le bytes (offset + 64) (Int32.of_int nsects);
  set_u32le bytes (offset + 68) (Int32.of_int flags)

let set_section bytes offset ~sect ~seg ~addr ~size ~fileoff ~align ~flags =
  set_name16 bytes offset sect; set_name16 bytes (offset + 16) seg;
  set_u64le bytes (offset + 32) addr; set_u64le bytes (offset + 40) size;
  set_u32le bytes (offset + 48) (Int32.of_int fileoff);
  set_u32le bytes (offset + 52) (Int32.of_int align);
  set_u32le bytes (offset + 64) flags

let fixed_prefix () =
  let bytes = Bytes.make 944 '\000' in
  set_u32le bytes 0 0xfeedfacfl; set_u32le bytes 4 0x0100000cl;
  set_u32le bytes 12 2l; set_u32le bytes 16 11l; set_u32le bytes 20 752l;
  set_u32le bytes 24 0x00200085l;
  set_segment bytes 32 ~name:"__PAGEZERO" ~vmaddr:0L ~vmsize:0x1_0000_0000L
    ~fileoff:0L ~filesize:0L ~maxprot:0 ~initprot:0 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_segment bytes 104 ~name:"__TEXT" ~vmaddr:0x1_0000_0000L ~vmsize:0x4000L
    ~fileoff:0L ~filesize:0x4000L ~maxprot:5 ~initprot:5 ~nsects:2 ~flags:0 ~cmdsize:232;
  set_section bytes 176 ~sect:"__text" ~seg:"__TEXT" ~addr:0x1_0000_0310L
    ~size:152L ~fileoff:784 ~align:2 ~flags:0x80000400l;
  set_section bytes 256 ~sect:"__const" ~seg:"__TEXT" ~addr:0x1_0000_03b0L
    ~size:0L ~fileoff:944 ~align:4 ~flags:0l;
  set_segment bytes 336 ~name:"__DATA_CONST" ~vmaddr:0x1_0000_4000L ~vmsize:0x4000L
    ~fileoff:0x4000L ~filesize:0x4000L ~maxprot:3 ~initprot:3 ~nsects:1 ~flags:0x10 ~cmdsize:152;
  set_section bytes 408 ~sect:"__got" ~seg:"__DATA_CONST" ~addr:0x1_0000_4000L
    ~size:16L ~fileoff:0x4000 ~align:3 ~flags:0l;
  set_segment bytes 488 ~name:"__LINKEDIT" ~vmaddr:0x1_0000_8000L ~vmsize:0x4000L
    ~fileoff:0x8000L ~filesize:257L ~maxprot:1 ~initprot:1 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_u32le bytes 560 0x80000022l; set_u32le bytes 564 48l;
  set_u32le bytes 576 0x8000l; set_u32le bytes 580 22l;
  set_u32le bytes 608 0x0el; set_u32le bytes 612 32l; set_u32le bytes 616 12l;
  set_string bytes 620 "/usr/lib/dyld";
  set_u32le bytes 640 0x0cl; set_u32le bytes 644 56l; set_u32le bytes 648 24l;
  set_u32le bytes 652 2l; set_u32le bytes 656 0x054f0000l; set_u32le bytes 660 0x00010000l;
  set_string bytes 664 "/usr/lib/libSystem.B.dylib";
  set_u32le bytes 696 0x1bl; set_u32le bytes 700 24l;
  set_u32le bytes 720 0x32l; set_u32le bytes 724 24l; set_u32le bytes 728 1l;
  set_u32le bytes 732 0x001a0000l; set_u32le bytes 736 0x001b0000l;
  set_u32le bytes 744 0x80000028l; set_u32le bytes 748 24l; set_u64le bytes 752 784L;
  set_u32le bytes 768 0x1dl; set_u32le bytes 772 16l; set_u32le bytes 776 0x8020l;
  set_u32le bytes 780 225l;
  let words = [|0x7100041fl;0x54000221l;0x90000001l;0x910ec021l;0xd2800020l;0l;
    0x90000030l;0xf9400210l;0xd63f0200l;0l;0xeb03001fl;0x540002c1l;0xd2800000l;
    0x90000030l;0xf9400610l;0xd63f0200l;0xd4200000l;0xd4200000l;0l;0l;
    0xd2800040l;0xd2800a02l;0x90000030l;0xf9400210l;0xd63f0200l;0l;
    0xeb03001fl;0x540000c1l;0xd2800040l;0x90000030l;0xf9400610l;0xd63f0200l;
    0xd4200000l;0xd2800940l;0x90000030l;0xf9400610l;0xd63f0200l;0xd4200000l|] in
  Array.iteri (fun index word -> set_u32le bytes (784 + (4 * index)) word) words;
  Bytes.unsafe_to_string bytes

let signature_prefix () =
  let bytes = Bytes.make 161 '\000' in
  set_u32be bytes 32 0xfade0cc0l; set_u32be bytes 36 225l;
  set_u32be bytes 40 1l; set_u32be bytes 48 20l;
  let cd = 52 in
  set_u32be bytes cd 0xfade0c02l; set_u32be bytes (cd + 4) 205l;
  set_u32be bytes (cd + 8) 0x00020400l; set_u32be bytes (cd + 12) 2l;
  set_u32be bytes (cd + 16) 109l; set_u32be bytes (cd + 20) 88l;
  set_u32be bytes (cd + 28) 3l; set_u32be bytes (cd + 32) 32800l;
  set_u8 bytes (cd + 36) 32; set_u8 bytes (cd + 37) 2;
  set_u8 bytes (cd + 39) 14;
  (* The four following fields are big-endian U64; spell their bytes directly. *)
  set_string bytes (cd + 56) "\000\000\000\000\000\000\128\032";
  set_string bytes (cd + 64) (String.make 8 '\000');
  set_string bytes (cd + 72) "\000\000\000\000\000\000\064\000";
  set_string bytes (cd + 80) "\000\000\000\000\000\000\000\001";
  set_string bytes (cd + 88) "rune.bcm4.literal.v1";
  Bytes.unsafe_to_string bytes

let language_sha = digest_hex "c91d42783c75884b668792f2b3be931617d1dd79d79c86bd3e96cc37a5d2c19d"
let profile_sha = digest_hex "a0613654478a9658b02fd1404dcb8b145949f1f49823e90d98e57f46e82cf720"
let codec_source_sha = digest_hex "b6a6a191a9bbcbfdbd78706fa807507f35bacc9b301b6d55ef05294db36cdded"
let codec_ir_sha = digest_hex "c44cc1fd5eac97a10b3ce695aea48c8ae81c069d6ccea54aa85b8f04b696f2ba"
let target_sha = digest_hex "faabbea310d9a005aedf592c58323fde53347879093be7c53aea3b1c5110df2e"

type scalar = int * int * int * int * int * int64 * int64 * int64

let scalars : scalar array = [|
  (0,1,2,65535,65535,0L,253L,4412L); (1,1,1,65535,65535,0L,0L,0L);
  (2,1,1,65535,65535,704L,704L,704L); (3,1,1,65535,65535,720L,720L,720L);
  (4,1,1,65535,65535,224L,224L,224L); (5,1,1,65535,65535,944L,944L,944L);
  (6,1,1,65535,65535,31824L,31824L,31824L); (7,1,1,65535,65535,32768L,32768L,32768L);
  (8,1,1,65535,65535,161L,161L,161L); (9,1,1,65535,65535,32929L,32929L,32929L);
  (10,1,1,65535,65535,32L,32L,32L); (11,1,1,65535,65535,32800L,32800L,32800L);
  (12,1,1,65535,65535,16384L,16384L,16384L); (13,1,1,65535,65535,282L,282L,282L);
  (14,1,1,65535,65535,4096L,4096L,4096L); (15,1,1,65535,65535,29L,29L,29L);
  (16,1,1,65535,65535,10L,10L,10L);
  (17,2,1,65535,65535,3531603970L,3531603970L,3531603970L);
  (18,2,1,65535,65535,3531603971L,3531603971L,3531603971L);
  (19,2,1,65535,65535,3531606531L,3531606531L,3531606531L);
  (20,2,1,65535,65535,2415919105L,2415919105L,2415919105L);
  (21,2,1,65535,65535,2432696353L,2432696353L,2432696353L);
  (22,2,5,0,10,0L,8096L,141184L); (23,2,11,17,22,0L,3531603970L,4294967295L);
  (24,2,11,18,22,0L,3531603971L,4294967295L); (25,1,3,5,0,0L,1197L,5356L);
  (26,1,6,25,14,0L,0L,1L); (27,2,9,26,15,0L,0L,536870912L);
  (28,2,11,20,27,0L,2415919105L,4294967295L); (29,1,7,25,14,0L,0L,4095L);
  (30,2,9,29,16,0L,0L,4193280L); (31,2,11,21,30,0L,2432696353L,4294967295L);
  (32,2,3,0,13,0L,535L,4694L); (33,1,1,65535,65535,296L,296L,296L);
  (34,1,1,65535,65535,404L,404L,404L); (35,1,1,65535,65535,84L,84L,84L);
  (36,1,1,65535,65535,12L,12L,12L); (37,1,1,65535,65535,20L,20L,20L);
  (38,1,1,65535,65535,56L,56L,56L); (39,1,1,65535,65535,4L,4L,4L);
  (40,1,1,65535,65535,300L,300L,300L); (41,1,1,65535,65535,16L,16L,16L);
  (42,1,1,65535,65535,8L,8L,8L); (43,1,1,65535,65535,24L,24L,24L);
  (44,1,1,65535,65535,64L,64L,64L); (45,1,1,65535,65535,140L,140L,140L);
  (46,1,1,65535,65535,31571L,31571L,31571L); (47,1,1,65535,65535,35983L,35983L,35983L);
  (48,1,1,65535,65535,32961L,32961L,32961L); (49,1,1,65535,65535,32993L,32993L,32993L)
|]

let encode_scalar (id, typ, kind, left, right, literal, minimum, maximum) =
  let b = Buffer.create 72 in
  add_u16 b id; add_u8 b typ; add_u8 b kind; add_u16 b left; add_u16 b right;
  add_u64 b literal; add_u64 b minimum; add_u64 b maximum;
  Buffer.add_string b (String.make 40 '\000'); Buffer.contents b

type span = int * int * int * int * int * int * int * int * int
let spans : span array = [|
  (0,1,0,65535,65535,65535,33,0,296); (1,1,0,65535,65535,65535,34,296,404);
  (2,1,0,65535,65535,65535,35,700,84); (3,1,0,65535,65535,65535,36,784,12);
  (4,1,0,65535,65535,65535,10,796,32); (5,1,0,65535,65535,65535,37,828,20);
  (6,1,0,65535,65535,65535,38,848,56); (7,3,1,32,65535,65535,39,0,4);
  (8,5,2,0,7,65535,40,0,300); (9,5,2,8,1,65535,1,0,704);
  (10,3,1,23,65535,65535,39,0,4); (11,3,1,24,65535,65535,39,0,4);
  (12,3,1,28,65535,65535,39,0,4); (13,3,1,31,65535,65535,39,0,4);
  (14,3,1,19,65535,65535,39,0,4); (15,5,2,10,3,65535,41,0,16);
  (16,5,2,15,11,65535,37,0,20); (17,5,2,12,13,65535,42,0,8);
  (18,5,2,5,14,65535,43,0,24); (19,5,2,17,18,65535,10,0,32);
  (20,5,2,4,19,65535,44,0,64); (21,5,2,16,20,65535,35,0,84);
  (22,5,2,21,6,65535,45,0,140); (23,5,2,2,22,65535,3,0,224);
  (24,2,0,65535,65535,1,0,0,4412); (25,1,0,65535,65535,65535,46,904,31571);
  (26,1,0,65535,65535,65535,8,32475,161); (27,5,2,24,25,65535,47,0,35983)
|]

let build_constant () =
  let fixed = fixed_prefix () in
  let signature = signature_prefix () in
  let static = String.sub fixed 0 296 ^ String.sub fixed 300 404 ^
    String.sub fixed 720 84 ^ String.sub fixed 808 12 ^ String.sub fixed 824 32 ^
    String.sub fixed 864 20 ^ String.sub fixed 888 56 in
  let tail = Buffer.create 282 in
  Buffer.add_string tail "RUNENR01"; add_u16 tail 1; Buffer.add_string tail zero32;
  Buffer.add_string tail target_sha; add_u16 tail 1; add_u16 tail 1; add_u16 tail 2;
  Buffer.add_string tail "RUNENL01"; add_u16 tail 1; Buffer.add_string tail zero32;
  Buffer.add_string tail target_sha; Buffer.add_string tail zero32;
  Buffer.add_string tail profile_sha; Buffer.add_string tail profile_sha;
  Buffer.add_string tail codec_source_sha;
  let value = static ^ Buffer.contents tail ^ String.make 31289 '\000' ^ signature in
  if String.length value <> 32636 then invalid_arg "RUNETP03 constant"; value

let zero_ranges ranges =
  let b = Buffer.create 32 in Buffer.add_string b "RUNEZR01"; add_u16 b (List.length ranges);
  List.iter (fun (offset, length) -> add_u32 b offset; add_u32 b length) ranges;
  digest (Buffer.contents b)

let build_program () =
  let constant = build_constant () in
  let span_rows = Buffer.create (28 * 56) in
  Array.iter (fun (id, kind, dependencies, a, c, source_offset, length_row, constant_offset, exact_length) ->
    let result_sha = if kind = 1 && id <> 25 then digest (String.sub constant constant_offset exact_length) else zero32 in
    let mode = if id = 25 || id = 27 then 2 else 1 in
    add_u16 span_rows id; add_u8 span_rows kind; add_u8 span_rows dependencies;
    add_u16 span_rows a; add_u16 span_rows c; add_u16 span_rows source_offset;
    add_u16 span_rows length_row; add_u32 span_rows constant_offset; add_u32 span_rows exact_length;
    Buffer.add_string span_rows result_sha; add_u8 span_rows mode;
    Buffer.add_string span_rows (String.make 3 '\000')) spans;
  let hash_rows = [|
    (0,2,4,1,11,3,4,0,zero_ranges [704,16]); (1,2,4,1,12,4,5,1,zero_ranges []);
    (2,2,4,12,12,4,5,2,zero_ranges []); (3,2,4,6,10,4,5,3,zero_ranges [])
  |] in
  let hash_bytes = Buffer.create 192 in
  Array.iter (fun (id, kind, count, offset_scalar, length_scalar, required, forbidden, result_id, zero_digest) ->
    add_u16 hash_bytes id; add_u8 hash_bytes kind; add_u8 hash_bytes count;
    add_u16 hash_bytes offset_scalar; add_u16 hash_bytes length_scalar;
    add_u16 hash_bytes required; add_u16 hash_bytes forbidden; add_u16 hash_bytes result_id;
    Buffer.add_string hash_bytes zero_digest; add_u16 hash_bytes 0) hash_rows;
  let writes = [|
    (0,1,1,2,1,9); (1,2,3,2,1,23); (2,4,5,2,1,27); (3,6,7,1,1,26);
    (4,1,41,3,1,0); (5,8,10,3,1,1); (6,48,10,3,1,2); (7,49,10,3,1,3)
  |] in
  let write_bytes = Buffer.create 256 in
  Array.iter (fun (ordinal, destination, length, source_kind, phase, source_id) ->
    add_u16 write_bytes ordinal; add_u16 write_bytes destination; add_u16 write_bytes length;
    add_u8 write_bytes source_kind; add_u8 write_bytes phase; add_u16 write_bytes source_id;
    add_u16 write_bytes 65535; add_u8 write_bytes 0; add_u8 write_bytes 1;
    Buffer.add_string write_bytes (String.make 18 '\000')) writes;
  let scalar_value id = let (_,_,_,_,_,literal,_,_) = scalars.(id) in literal in
  let coverage = Buffer.create 128 in Buffer.add_string coverage "RUNECV02"; add_u16 coverage 8;
  List.iter (fun index -> let (ordinal,destination,length,_,_,_) = writes.(index) in
    add_u16 coverage ordinal; add_u32 coverage (Int64.to_int (scalar_value destination));
    add_u32 coverage (Int64.to_int (scalar_value length))) [0;4;1;2;3;5;6;7];
  let coverage_sha = digest (Buffer.contents coverage) in
  let verify = Buffer.create 96 in
  let add_verify ordinal kind mode certificate =
    add_u16 verify ordinal; add_u8 verify kind; add_u16 verify 65535; add_u16 verify 65535;
    add_u16 verify 65535; add_u8 verify mode; Buffer.add_string verify certificate;
    Buffer.add_string verify (String.make 6 '\000') in
  add_verify 0 5 1 coverage_sha; add_verify 1 6 2 zero32;
  let holes = Buffer.create 36 in
  List.iter (fun (offset, kind, occurrence) -> add_u32 holes offset; add_u16 holes 32;
    add_u8 holes kind; add_u8 holes occurrence; Buffer.add_string holes (String.make 4 '\000'))
    [914,1,0; 994,1,1; 1058,2,0];
  let prefix = Buffer.create 38618 in
  Buffer.add_string prefix "RUNETP03"; add_u16 prefix 3; add_u32 prefix 38650;
  List.iter (Buffer.add_string prefix) [language_sha;profile_sha;codec_source_sha;codec_ir_sha;target_sha];
  add_u32 prefix 33025; add_u32 prefix 253; add_u32 prefix 4412; add_u32 prefix 32636;
  Buffer.add_string prefix (digest constant); Buffer.add_string prefix constant;
  add_u16 prefix 50; Array.iter (fun row -> Buffer.add_string prefix (encode_scalar row)) scalars;
  add_u16 prefix 28; Buffer.add_buffer prefix span_rows;
  add_u16 prefix 4; Buffer.add_buffer prefix hash_bytes;
  add_u16 prefix 8; Buffer.add_buffer prefix write_bytes;
  add_u16 prefix 2; Buffer.add_buffer prefix verify;
  add_u16 prefix 3; Buffer.add_buffer prefix holes;
  let prefix = Buffer.contents prefix in
  if String.length prefix <> 38618 then invalid_arg "RUNETP03 prefix";
  prefix ^ digest prefix

let chunks program =
  if String.length program <> 38650 then invalid_arg "RUNETP03 length";
  Array.init 10 (fun index ->
    let offset = index * 4096 in
    let length = if index = 9 then 1786 else 4096 in
    String.sub program offset length)

let chunk_table_digest chunks =
  if Array.length chunks <> 10 then invalid_arg "RUNEPCT1 count";
  let b = Buffer.create 392 in Buffer.add_string b "RUNEPCT1"; add_u16 b 1; add_u16 b 10;
  Array.iteri (fun index chunk -> add_u16 b index; add_u32 b (String.length chunk);
    Buffer.add_string b (digest chunk)) chunks;
  let bytes = Buffer.contents b in if String.length bytes <> 392 then invalid_arg "RUNEPCT1";
  digest bytes

let constructor_authority =
  digest_hex "a69553c9eac8701b6f3405d8c9d2ee360ab89b81d2405cd9584c88682c5c42a9"

type admitted = { program : string; chunks : string array; receipt : string }

let construct () =
  let program = build_program () in
  let pieces = chunks program in
  let table = chunk_table_digest pieces in
  let receipt = Buffer.create 171 in
  Buffer.add_string receipt "RUNEPCR1"; add_u16 receipt 1; add_u8 receipt 0;
  add_u16 receipt 0; add_u16 receipt 0; add_u16 receipt 0; add_u16 receipt 10;
  add_u64 receipt 38650L; Buffer.add_string receipt (digest program);
  Buffer.add_string receipt table; Buffer.add_string receipt constructor_authority;
  add_u64 receipt 38842L; add_u64 receipt 928L;
  let prefix = Buffer.contents receipt in
  if String.length prefix <> 139 then invalid_arg "RUNEPCR1 prefix";
  Buffer.add_string receipt (digest prefix);
  let receipt = Buffer.contents receipt in
  if String.length receipt <> 171 then invalid_arg "RUNEPCR1";
  { program; chunks = pieces; receipt }
