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
  match Byte_chunk_materialize_v4.of_hex
    "11517200405f77726974650090405f6578697400900000000000000000000000fade0cc0000000e1000000010000000000000014fade0c02000000cd00020400000000020000006d000000580000000000000003000080202002000e00000000000000000000000000000000000000000000802000000000000000000000000000004000000000000000000172756e652e62636d342e6c69746572616c2e763100" with
  | Ok bytes when String.length bytes = 161 -> bytes
  | _ -> invalid_arg "RUNETP03 signature prefix authority"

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

let fixed_prefix_value = fixed_prefix ()
let signature_prefix_value = signature_prefix ()

module Chunk_sink = struct
  type t = {
    slots : bytes array;
    mutable offset : int;
    mutable chunk_index : int;
    mutable chunk_offset : int;
    mutable chunk_sha : Incremental_sha256.t;
    prefix_sha : Incremental_sha256.t;
    mutable chunk_digests : string list;
  }

  let create () = {
    slots = Array.init 10 (fun index -> Bytes.make (if index = 9 then 1786 else 4096) '\000');
    offset = 0; chunk_index = 0; chunk_offset = 0;
    chunk_sha = Incremental_sha256.create (); prefix_sha = Incremental_sha256.create ();
    chunk_digests = [];
  }

  let finish_chunk sink =
    let expected = Bytes.length sink.slots.(sink.chunk_index) in
    if sink.chunk_offset <> expected then invalid_arg "RUNETP03 chunk boundary";
    sink.chunk_digests <- Incremental_sha256.finalize sink.chunk_sha :: sink.chunk_digests;
    sink.chunk_index <- sink.chunk_index + 1;
    sink.chunk_offset <- 0;
    if sink.chunk_index < 10 then sink.chunk_sha <- Incremental_sha256.create ()

  let add_substring sink value source_offset length =
    if source_offset < 0 || length < 0 || source_offset > String.length value - length then
      invalid_arg "RUNETP03 source slice";
    let consumed = ref 0 in
    while !consumed < length do
      if sink.chunk_index >= 10 then invalid_arg "RUNETP03 overflow";
      let slot = sink.slots.(sink.chunk_index) in
      let count = min (length - !consumed) (Bytes.length slot - sink.chunk_offset) in
      Bytes.blit_string value (source_offset + !consumed) slot sink.chunk_offset count;
      Incremental_sha256.update_substring sink.chunk_sha value (source_offset + !consumed) count;
      if sink.offset < 38618 then begin
        let prefix_count = min count (38618 - sink.offset) in
        Incremental_sha256.update_substring sink.prefix_sha value (source_offset + !consumed) prefix_count
      end;
      sink.offset <- sink.offset + count;
      sink.chunk_offset <- sink.chunk_offset + count;
      consumed := !consumed + count;
      if sink.chunk_offset = Bytes.length slot then finish_chunk sink
    done

  let add_string sink value = add_substring sink value 0 (String.length value)
  let add_zeroes sink length =
    let block = String.make 64 '\000' in
    let remaining = ref length in
    while !remaining > 0 do
      let count = min !remaining 64 in
      add_substring sink block 0 count;
      remaining := !remaining - count
    done
  let add_u8 sink value = add_string sink (String.make 1 (Char.chr (value land 0xff)))
  let add_u16 sink value = add_u8 sink (value lsr 8); add_u8 sink value
  let add_u32 sink value =
    for shift = 3 downto 0 do add_u8 sink (value lsr (shift * 8)) done
  let add_u64 sink value =
    for shift = 7 downto 0 do
      add_u8 sink (Int64.to_int (Int64.logand (Int64.shift_right_logical value (shift * 8)) 0xffL))
    done

  let prefix_digest sink =
    if sink.offset <> 38618 then invalid_arg "RUNETP03 prefix boundary";
    Incremental_sha256.finalize sink.prefix_sha

  let finish sink =
    if sink.offset <> 38650 || sink.chunk_index <> 10 then invalid_arg "RUNETP03 final boundary";
    let digests = Array.of_list (List.rev sink.chunk_digests) in
    if Array.length digests <> 10 then invalid_arg "RUNETP03 chunk count";
    sink.slots, digests
end

let iter_static_constant f =
  let fixed = fixed_prefix_value in
  let signature = signature_prefix_value in
  List.iter (fun (offset, length) -> f (String.sub fixed offset length))
    [0,296; 300,404; 720,84; 808,12; 824,32; 864,20; 888,56];
  List.iter f
    ["RUNENR01"; "\000\001"; zero32; target_sha; "\000\001\000\001\000\002";
     "RUNENL01"; "\000\001"; zero32; target_sha; zero32; profile_sha; profile_sha; codec_source_sha];
  let zero = String.make 64 '\000' in
  for _ = 1 to 488 do f zero done;
  f (String.make 57 '\000'); f signature

let add_static_constant sink = iter_static_constant (Chunk_sink.add_string sink)

let static_constant_digest =
  let state = Incremental_sha256.create () in
  iter_static_constant (Incremental_sha256.update state);
  Incremental_sha256.finalize state

let zero_ranges ranges =
  let b = Buffer.create 32 in Buffer.add_string b "RUNEZR01"; add_u16 b (List.length ranges);
  List.iter (fun (offset, length) -> add_u32 b offset; add_u32 b length) ranges;
  digest (Buffer.contents b)

let static_constant_slice_digest offset length =
  let state = Incremental_sha256.create () in
  let remaining_offset = ref offset and remaining = ref length in
  let feed_part value =
    if !remaining > 0 then begin
      let available = String.length value in
      if !remaining_offset >= available then remaining_offset := !remaining_offset - available
      else begin
        let count = min !remaining (available - !remaining_offset) in
        Incremental_sha256.update_substring state value !remaining_offset count;
        remaining := !remaining - count; remaining_offset := 0
      end
    end in
  iter_static_constant feed_part;
  if !remaining <> 0 then invalid_arg "RUNETP03 static slice";
  Incremental_sha256.finalize state

let emit_program () =
  let sink = Chunk_sink.create () in
  let hash_rows = [|
    (0,2,4,1,11,3,4,0,zero_ranges [704,16]); (1,2,4,1,12,4,5,1,zero_ranges []);
    (2,2,4,12,12,4,5,2,zero_ranges []); (3,2,4,7,10,4,5,3,zero_ranges [])
  |] in
  let writes = [|
    (0,1,2,2,1,9); (1,3,4,2,1,23); (2,5,6,2,1,27); (3,7,8,1,1,26);
    (4,2,41,3,1,0); (5,9,10,3,1,1); (6,48,10,3,1,2); (7,49,10,3,1,3)
  |] in
  let scalar_value id = let (_,_,_,_,_,literal,_,_) = scalars.(id) in literal in
  let coverage = Buffer.create 128 in Buffer.add_string coverage "RUNECV02"; add_u16 coverage 8;
  List.iter (fun index -> let (ordinal,destination,length,_,_,_) = writes.(index) in
    add_u16 coverage ordinal; add_u32 coverage (Int64.to_int (scalar_value destination));
    add_u32 coverage (Int64.to_int (scalar_value length))) [0;4;1;2;3;5;6;7];
  let coverage_sha = digest (Buffer.contents coverage) in
  Chunk_sink.add_string sink "RUNETP03"; Chunk_sink.add_u16 sink 3; Chunk_sink.add_u32 sink 38650;
  List.iter (Chunk_sink.add_string sink) [language_sha;profile_sha;codec_source_sha;codec_ir_sha;target_sha];
  Chunk_sink.add_u32 sink 33025; Chunk_sink.add_u32 sink 253; Chunk_sink.add_u32 sink 4412;
  Chunk_sink.add_u32 sink 32636; Chunk_sink.add_string sink static_constant_digest;
  add_static_constant sink;
  Chunk_sink.add_u16 sink 50;
  Array.iter (fun (id, typ, kind, left, right, literal, minimum, maximum) ->
    Chunk_sink.add_u16 sink id; Chunk_sink.add_u8 sink typ; Chunk_sink.add_u8 sink kind;
    Chunk_sink.add_u16 sink left; Chunk_sink.add_u16 sink right;
    Chunk_sink.add_u64 sink literal; Chunk_sink.add_u64 sink minimum; Chunk_sink.add_u64 sink maximum;
    Chunk_sink.add_zeroes sink 40) scalars;
  Chunk_sink.add_u16 sink 28;
  Array.iter (fun (id, kind, dependencies, a, c, source_offset, length_row, constant_offset, exact_length) ->
    let result_sha = if kind = 1 && id <> 25 then static_constant_slice_digest constant_offset exact_length else zero32 in
    let mode = if id = 25 || id = 27 then 2 else 1 in
    Chunk_sink.add_u16 sink id; Chunk_sink.add_u8 sink kind; Chunk_sink.add_u8 sink dependencies;
    Chunk_sink.add_u16 sink a; Chunk_sink.add_u16 sink c; Chunk_sink.add_u16 sink source_offset;
    Chunk_sink.add_u16 sink length_row; Chunk_sink.add_u32 sink constant_offset;
    Chunk_sink.add_u32 sink exact_length; Chunk_sink.add_string sink result_sha;
    Chunk_sink.add_u8 sink mode; Chunk_sink.add_zeroes sink 3) spans;
  Chunk_sink.add_u16 sink 4;
  Array.iter (fun (id, kind, count, offset_scalar, length_scalar, required, forbidden, result_id, zero_digest) ->
    Chunk_sink.add_u16 sink id; Chunk_sink.add_u8 sink kind; Chunk_sink.add_u8 sink count;
    Chunk_sink.add_u16 sink offset_scalar; Chunk_sink.add_u16 sink length_scalar;
    Chunk_sink.add_u16 sink required; Chunk_sink.add_u16 sink forbidden;
    Chunk_sink.add_u16 sink result_id; Chunk_sink.add_string sink zero_digest;
    Chunk_sink.add_u16 sink 0) hash_rows;
  Chunk_sink.add_u16 sink 8;
  Array.iter (fun (ordinal, destination, length, source_kind, phase, source_id) ->
    Chunk_sink.add_u16 sink ordinal; Chunk_sink.add_u16 sink destination;
    Chunk_sink.add_u16 sink length; Chunk_sink.add_u8 sink source_kind;
    Chunk_sink.add_u8 sink phase; Chunk_sink.add_u16 sink source_id;
    Chunk_sink.add_u16 sink 65535; Chunk_sink.add_u8 sink 0; Chunk_sink.add_u8 sink 1;
    Chunk_sink.add_zeroes sink 18) writes;
  Chunk_sink.add_u16 sink 2;
  let add_verify ordinal kind mode certificate =
    Chunk_sink.add_u16 sink ordinal; Chunk_sink.add_u8 sink kind;
    Chunk_sink.add_u16 sink 65535; Chunk_sink.add_u16 sink 65535; Chunk_sink.add_u16 sink 65535;
    Chunk_sink.add_u8 sink mode; Chunk_sink.add_string sink certificate; Chunk_sink.add_zeroes sink 6 in
  add_verify 0 5 1 coverage_sha; add_verify 1 6 2 zero32;
  Chunk_sink.add_u16 sink 3;
  List.iter (fun (offset, kind, occurrence) ->
    Chunk_sink.add_u32 sink offset; Chunk_sink.add_u16 sink 32; Chunk_sink.add_u8 sink kind;
    Chunk_sink.add_u8 sink occurrence; Chunk_sink.add_zeroes sink 4)
    [914,1,0; 994,1,1; 1058,2,0];
  let prefix_digest = Chunk_sink.prefix_digest sink in
  Chunk_sink.add_string sink prefix_digest;
  let slots, digests = Chunk_sink.finish sink in
  slots, digests, prefix_digest

let chunk_table_digest metadata =
  if Array.length metadata <> 10 then invalid_arg "RUNEPCT1 count";
  let state = Incremental_sha256.create () in
  let feed_u16 value =
    Incremental_sha256.update state
      (String.init 2 (fun index -> Char.chr ((value lsr ((1-index)*8)) land 0xff))) in
  let feed_u32 value =
    Incremental_sha256.update state
      (String.init 4 (fun index -> Char.chr ((value lsr ((3-index)*8)) land 0xff))) in
  Incremental_sha256.update state "RUNEPCT1"; feed_u16 1; feed_u16 10;
  Array.iteri (fun index (length, chunk_sha) -> feed_u16 index; feed_u32 length;
    Incremental_sha256.update state chunk_sha) metadata;
  Incremental_sha256.finalize state

let constructor_authority =
  digest_hex "8f37b7f48719cae125dd3cc37cc34af096f4662f62d3bd77b0fd97cf45c95c00"

type admitted = { slots : bytes array; program_sha : string; receipt_bytes : string }
type instantiated = { object_bytes : string; constructor_receipt : string }
type outcome = Admitted of admitted | Refused of string | Evidence_unavailable

type chunk_source = { index : int; bytes : bytes; declared_sha : string; literal_ok : bool }
type source = {
  authority : string;
  version : int;
  framing_ok : bool;
  trailing : bool;
  declared_total : int64;
  total_overflow : bool;
  total_ceiling : int64;
  forced_order_detail : int option;
  declared_program_sha : string;
  chunks : chunk_source array;
}

let expected_program_sha = digest_hex "c55066e48239f1726dde74f88e305df05c358ff4705675219e3869606a523170"
let expected_table_sha = digest_hex "0831948e5541c1dc1dfd8cf27d111ece8570fb2098cdb7221e27a023dc40f7df"

let read_slot slots offset =
  let chunk = offset / 4096 and within = offset mod 4096 in
  if chunk >= Array.length slots || within >= Bytes.length slots.(chunk) then invalid_arg "RUNETP03 framing";
  Char.code (Bytes.get slots.(chunk) within)

let read_string slots offset length = String.init length (fun index -> Char.chr (read_slot slots (offset + index)))
let read_u16 slots offset = (read_slot slots offset lsl 8) lor read_slot slots (offset + 1)
let read_u32 slots offset =
  let value = ref 0 in for index = 0 to 3 do value := (!value lsl 8) lor read_slot slots (offset + index) done; !value

let all_zero slots offset length =
  let result = ref true in
  for index = 0 to length - 1 do if read_slot slots (offset + index) <> 0 then result := false done;
  !result

let validate_reserved slots =
  let result = ref true in
  for row = 0 to 49 do if not (all_zero slots (32860 + row*72 + 32) 40) then result := false done;
  for row = 0 to 27 do if not (all_zero slots (36462 + row*56 + 53) 3) then result := false done;
  for row = 0 to 3 do if not (all_zero slots (38032 + row*48 + 46) 2) then result := false done;
  for row = 0 to 7 do
    let offset = 38226 + row*32 in
    if read_slot slots (offset+12) <> 0 || not (all_zero slots (offset+14) 18) then result := false
  done;
  for row = 0 to 1 do if not (all_zero slots (38484 + row*48 + 42) 6) then result := false done;
  for row = 0 to 2 do if not (all_zero slots (38582 + row*12 + 8) 4) then result := false done;
  !result

let sealed_receipt ~result ~ordinal ~detail ~count ~total ~program_sha ~table_sha
    ~authority_sha ~work ~memory =
  let bytes = Bytes.make 171 '\000' in
  let put_string offset value = Bytes.blit_string value 0 bytes offset (String.length value) in
  let put_u16 offset value = set_u8 bytes offset (value lsr 8); set_u8 bytes (offset + 1) value in
  let put_u64 offset value = for index = 0 to 7 do set_u8 bytes (offset + index)
    (Int64.to_int (Int64.logand (Int64.shift_right_logical value ((7-index)*8)) 0xffL)) done in
  put_string 0 "RUNEPCR1"; put_u16 8 1; set_u8 bytes 10 result;
  put_u16 11 ordinal; put_u16 13 detail; put_u16 15 (if result = 0 then 0 else 2);
  put_u16 17 count; put_u64 19 total; put_string 27 program_sha; put_string 59 table_sha;
  put_string 91 authority_sha; put_u64 123 work; put_u64 131 memory;
  let prefix = Bytes.sub_string bytes 0 139 in put_string 139 (digest prefix);
  Bytes.unsafe_to_string bytes

type validation =
  | Valid of string * string * int64 * int64
  | Invalid of int * int * int * int64 * string * string * int64 * int64

let invalid ordinal detail count total program table work =
  Invalid (ordinal, detail, count, total, program, table, work, 928L)

let valid_refusal_detail ordinal detail = match ordinal, detail with
  | 1, (1|2) | 2, (1|2|3) | 3, (1|2) | 4, (1|2|3|4)
  | 5, (1|2) | 6, (1|2|3) | 7, 1 | 8, (1|2|3|4|5|6)
  | 9, 1 | 10, 1 | 11, 1 | 12, (1|2|3) -> true
  | _ -> false

let refusal_receipt ~ordinal ~detail ~count ~total ~reached_program ~work ~memory =
  if not (valid_refusal_detail ordinal detail) then invalid_arg "RUNEPCR1 refusal row";
  let program_sha, table_sha, authority_sha =
    if ordinal = 1 then zero32, zero32, zero32
    else if ordinal <= 7 then zero32, zero32, constructor_authority
    else if ordinal = 8 then expected_program_sha, expected_table_sha, constructor_authority
    else if ordinal = 9 then reached_program, expected_table_sha, constructor_authority
    else expected_program_sha, expected_table_sha, constructor_authority
  in
  sealed_receipt ~result:1 ~ordinal ~detail ~count ~total ~program_sha ~table_sha
    ~authority_sha ~work ~memory

let validate_program slots prefix_sha constant_sha =
  if read_string slots 0 8 <> "RUNETP03" then Some (8,1)
  else if read_u16 slots 8 <> 3 then Some (8,2)
  else if read_u32 slots 10 <> 38650 then Some (8,3)
  else if read_string slots 14 32 <> language_sha
       || read_string slots 46 32 <> profile_sha
       || read_string slots 78 32 <> codec_source_sha
       || read_string slots 110 32 <> codec_ir_sha
       || read_string slots 142 32 <> target_sha
       || read_u32 slots 174 <> 33025 || read_u32 slots 178 <> 253
       || read_u32 slots 182 <> 4412 || read_u32 slots 186 <> 32636
       || read_string slots 190 32 <> constant_sha
       || read_string slots 38618 32 <> prefix_sha then Some (8,4)
  else if not (validate_reserved slots) then Some (8,5)
  else if read_u16 slots 32858 <> 50 || read_u16 slots 36460 <> 28
       || read_u16 slots 38030 <> 4 || read_u16 slots 38224 <> 8
       || read_u16 slots 38482 <> 2 || read_u16 slots 38580 <> 3 then Some (8,6)
  else None

let validate source =
  if source.authority = zero32 then invalid 1 1 0 0L zero32 zero32 0L
  else if source.authority <> constructor_authority then invalid 1 2 0 0L zero32 zero32 0L
  else if not source.framing_ok then invalid 2 1 0 0L zero32 zero32 16L
  else if source.version <> 1 then invalid 2 2 0 0L zero32 zero32 16L
  else if source.trailing then invalid 2 3 0 0L zero32 zero32 16L
  else
    let count = Array.length source.chunks in
    if count <> 10 then invalid 3 (if count < 10 then 1 else 2) count 0L zero32 zero32 32L
    else
      let expected_lengths = [|4096;4096;4096;4096;4096;4096;4096;4096;4096;1786|] in
      let total = ref 0L and work = ref 32L and reached = ref 0 and failure = ref None in
      let aggregate = Incremental_sha256.create () in
      let prefix = Incremental_sha256.create () and constant = Incremental_sha256.create () in
      let seen = Array.make 10 false and order_failure = ref None in
      (match source.forced_order_detail with
       | Some detail -> order_failure := Some (4,detail)
       | None -> ());
      Array.iteri (fun position chunk ->
        if !order_failure = None then
          if chunk.index < 0 || chunk.index >= 10 then order_failure := Some (4,4)
          else if seen.(chunk.index) then order_failure := Some (4,2)
          else begin
            seen.(chunk.index) <- true;
            if chunk.index <> position then order_failure := Some (4,3)
          end) source.chunks;
      (match !order_failure with Some value -> failure := Some value | None -> ());
      Array.iteri (fun expected chunk ->
        if !failure = None then begin
          work := Int64.add !work 16L;
          if chunk.index <> expected then failure := Some (4, if chunk.index < expected then 2 else 1)
          else if Bytes.length chunk.bytes <> expected_lengths.(expected) then failure := Some (5,1)
          else if not chunk.literal_ok then failure := Some (5,2)
          else begin
            let length = Bytes.length chunk.bytes in
            total := Int64.add !total (Int64.of_int length);
            work := Int64.add !work (Int64.of_int length);
            let value = Bytes.unsafe_to_string chunk.bytes in
            let chunk_state = Incremental_sha256.create () in
            Incremental_sha256.update chunk_state value;
            Incremental_sha256.update aggregate value;
            let global = expected * 4096 in
            if global < 38618 then
              Incremental_sha256.update_substring prefix value 0 (min length (38618-global));
            let first = max 222 global and last = min 32858 (global+length) in
            if first < last then
              Incremental_sha256.update_substring constant value (first-global) (last-first);
            if Incremental_sha256.finalize chunk_state <> chunk.declared_sha then
              failure := Some (7,1)
            else reached := expected + 1
          end
        end) source.chunks;
      match !failure with
      | Some (ordinal, detail) -> invalid ordinal detail !reached !total zero32 zero32 !work
      | None ->
        if source.total_overflow then invalid 6 2 !reached !total zero32 zero32 !work
        else if Int64.compare source.declared_total source.total_ceiling > 0 then
          invalid 6 3 !reached !total zero32 zero32 !work
        else if !total <> source.declared_total || !total <> 38650L then
          invalid 6 1 !reached !total zero32 zero32 !work
        else
          let table = chunk_table_digest
            (Array.map (fun chunk -> Bytes.length chunk.bytes, chunk.declared_sha) source.chunks) in
          let slots = Array.map (fun chunk -> chunk.bytes) source.chunks in
          let prefix_sha = Incremental_sha256.finalize prefix
          and constant_sha = Incremental_sha256.finalize constant in
          (match validate_program slots prefix_sha constant_sha with
           | Some (ordinal,detail) -> invalid ordinal detail !reached !total zero32 table !work
           | None when table <> expected_table_sha -> invalid 7 1 !reached !total zero32 zero32 !work
           | None ->
             let program_sha = Incremental_sha256.finalize aggregate in
             if program_sha <> source.declared_program_sha || program_sha <> expected_program_sha then
               invalid 9 1 !reached !total program_sha table !work
             else Valid (program_sha, table, !work, 928L))

let source_of_emission slots chunk_digests = {
  authority = constructor_authority; version = 1; framing_ok = true; trailing = false;
  declared_total = 38650L; total_overflow = false; total_ceiling = 40960L;
  forced_order_detail = None; declared_program_sha = expected_program_sha;
  chunks = Array.mapi (fun index bytes ->
    { index; bytes; declared_sha = chunk_digests.(index); literal_ok = true }) slots;
}

type evidence_mode = Evidence_ready | Evidence_substrate_unavailable | Evidence_seal_unavailable

let construct_source ~evidence_mode ~work_ceiling ~memory_ceiling source =
  if evidence_mode = Evidence_substrate_unavailable then Evidence_unavailable
  else
    try
      match validate source with
      | _ when evidence_mode = Evidence_seal_unavailable -> Evidence_unavailable
      | Valid (program_sha, table_sha, work, memory) ->
        if Int64.compare work work_ceiling > 0 then
          Refused (refusal_receipt ~ordinal:10 ~detail:1 ~count:10 ~total:38650L
            ~reached_program:program_sha ~work ~memory)
        else if Int64.compare memory memory_ceiling > 0 then
          Refused (refusal_receipt ~ordinal:11 ~detail:1 ~count:10 ~total:38650L
            ~reached_program:program_sha ~work ~memory)
        else
          let receipt = sealed_receipt ~result:0 ~ordinal:0 ~detail:0 ~count:10 ~total:38650L
            ~program_sha ~table_sha ~authority_sha:constructor_authority ~work ~memory in
          Admitted { slots = Array.map (fun chunk -> chunk.bytes) source.chunks;
            program_sha; receipt_bytes = receipt }
      | Invalid (ordinal,detail,count,total,program_sha,_table_sha,work,memory) ->
        Refused (refusal_receipt ~ordinal ~detail ~count ~total ~reached_program:program_sha
          ~work ~memory)
    with Out_of_memory -> Evidence_unavailable

let construct () =
  try
    let slots, chunk_digests, _prefix_digest = emit_program () in
    construct_source ~evidence_mode:Evidence_ready ~work_ceiling:41152L ~memory_ceiling:928L
      (source_of_emission slots chunk_digests)
  with Out_of_memory -> Evidence_unavailable

let program_sha256 admitted = admitted.program_sha
let receipt admitted = admitted.receipt_bytes
let program_length _ = 38650
let chunk_count _ = 10

let admitted_byte admitted offset =
  if offset < 0 || offset >= 38650 then invalid_arg "RUNETP03 admitted offset";
  let chunk = offset / 4096 and within = offset mod 4096 in
  Char.code (Bytes.get admitted.slots.(chunk) within)

let admitted_u16 admitted offset =
  (admitted_byte admitted offset lsl 8) lor admitted_byte admitted (offset + 1)

let admitted_u32 admitted offset =
  let value = ref 0 in
  for index = 0 to 3 do
    value := (!value lsl 8) lor admitted_byte admitted (offset + index)
  done;
  !value

let copy_admitted admitted destination length =
  for offset = 0 to length - 1 do
    Bytes.set destination offset (Char.chr (admitted_byte admitted offset))
  done

let put_u16_be bytes offset value =
  set_u8 bytes offset (value lsr 8); set_u8 bytes (offset + 1) value

let put_u32_be bytes offset value =
  for index = 0 to 3 do
    set_u8 bytes (offset + index) (value lsr (8 * (3 - index)))
  done

let execution_receipt ~plan ~object_sha ~observation ~entry ~object_bytes =
  let buffer = Buffer.create 274 in
  Buffer.add_string buffer "RUNEXC01";
  add_u16 buffer 1;
  add_u32 buffer (String.length plan);
  Buffer.add_string buffer (digest plan);
  Buffer.add_string buffer object_sha;
  add_u32 buffer (String.length observation);
  Buffer.add_string buffer (digest observation);
  Buffer.add_string buffer (digest entry);
  Buffer.add_string buffer target_sha;
  Buffer.add_string buffer profile_sha;
  Buffer.add_string buffer (digest object_bytes);
  let prefix = Buffer.contents buffer in
  if String.length prefix <> 242 then invalid_arg "RUNEXC01 prefix";
  Buffer.add_string buffer (digest prefix);
  let receipt = Buffer.contents buffer in
  if String.length receipt <> 274 then invalid_arg "RUNEXC01 length";
  receipt

let instantiate admitted ~plan ~object_sha ~observation ~entry =
  if admitted.program_sha <> expected_program_sha then
    invalid_arg "RUNETP03 unadmitted identity";
  if String.length object_sha <> 32 || String.length entry < 1
     || String.length entry > 64 then invalid_arg "RUNETP03 runtime tuple";
  if admitted_u16 admitted 38580 <> 3 then invalid_arg "RUNETP03 holes";
  let object_bytes = Bytes.make 38612 '\000' in
  copy_admitted admitted object_bytes 38580;
  Bytes.blit_string "RUNETX02" 0 object_bytes 0 8;
  put_u16_be object_bytes 8 2;
  put_u32_be object_bytes 10 38612;
  let plan_sha = digest plan in
  let seen_plan = ref 0 and seen_object = ref 0 in
  for row = 0 to 2 do
    let base = 38582 + (12 * row) in
    let offset = admitted_u32 admitted base
    and length = admitted_u16 admitted (base + 4)
    and kind = admitted_byte admitted (base + 6)
    and occurrence = admitted_byte admitted (base + 7) in
    if length <> 32 || offset < 0 || offset > 32636 - 32 then
      invalid_arg "RUNETP03 hole range";
    let value =
      match kind, occurrence with
      | 1, 0 -> incr seen_plan; plan_sha
      | 1, 1 -> incr seen_plan; plan_sha
      | 2, 0 -> incr seen_object; object_sha
      | _ -> invalid_arg "RUNETP03 hole kind"
    in
    Bytes.blit_string value 0 object_bytes (222 + offset) 32;
    for reserved = 8 to 11 do
      if admitted_byte admitted (base + reserved) <> 0 then
        invalid_arg "RUNETP03 hole reserved"
    done
  done;
  if !seen_plan <> 2 || !seen_object <> 1 then invalid_arg "RUNETP03 hole coverage";
  (* Lower the two profile-specific V3 certificate annotations back to the
     exact V2 object codec consumed by the bounded executor. *)
  for row = 0 to 27 do
    let base = 36462 + (56 * row) in
    let mode = Char.code (Bytes.get object_bytes (base + 52)) in
    if mode = 2 && Char.code (Bytes.get object_bytes (base + 2)) = 1 then begin
      let constant_offset =
        let value = ref 0 in
        for index = 0 to 3 do
          value := (!value lsl 8) lor Char.code (Bytes.get object_bytes (base + 12 + index))
        done;
        !value
      and exact_length =
        let value = ref 0 in
        for index = 0 to 3 do
          value := (!value lsl 8) lor Char.code (Bytes.get object_bytes (base + 16 + index))
        done;
        !value
      in
      Bytes.blit_string
        (digest (Bytes.sub_string object_bytes (222 + constant_offset) exact_length))
        0 object_bytes (base + 20) 32
    end;
    Bytes.set object_bytes (base + 52) '\000'
  done;
  for row = 0 to 1 do
    let base = 38484 + (48 * row) in
    Bytes.blit object_bytes (base + 10) object_bytes (base + 9) 32;
    Bytes.fill object_bytes (base + 41) 7 '\000'
  done;
  let section_digest offset length =
    digest (Bytes.sub_string object_bytes offset length) in
  let constant_digest = section_digest 222 32636 in
  Bytes.blit_string constant_digest 0 object_bytes 190 32;
  let scalar_digest = section_digest 32860 (50 * 72)
  and span_digest = section_digest 36462 (28 * 56)
  and hash_digest = section_digest 38032 (4 * 48)
  and write_digest = section_digest 38226 (8 * 32)
  and coverage_digest = Bytes.sub_string object_bytes (38484 + 9) 32 in
  let final_identity = Buffer.create 364 in
  Buffer.add_string final_identity "RUNEFI02";
  Buffer.add_subbytes final_identity object_bytes 14 160;
  Buffer.add_subbytes final_identity object_bytes 174 4;
  List.iter (Buffer.add_string final_identity)
    [ constant_digest; scalar_digest; span_digest; hash_digest; write_digest;
      coverage_digest ];
  let final_identity = Buffer.contents final_identity in
  if String.length final_identity <> 364 then invalid_arg "RUNEFI02 preimage";
  Bytes.blit_string (digest final_identity) 0 object_bytes (38484 + 48 + 9) 32;
  let prefix = Bytes.sub_string object_bytes 0 38580 in
  Bytes.blit_string (digest prefix) 0 object_bytes 38580 32;
  let object_bytes = Bytes.unsafe_to_string object_bytes in
  { object_bytes;
    constructor_receipt =
      execution_receipt ~plan ~object_sha ~observation ~entry ~object_bytes }

module Internal = struct
  let object_bytes value = value.object_bytes
  let constructor_receipt value = value.constructor_receipt
end

module For_test = struct
  type mutation =
    | Authority_missing | Authority_mismatch | Bad_framing | Bad_version | Trailing
    | Too_few | Too_many | Missing_index | Duplicate_index | Reorder | Bad_index
    | Short_chunk | Literal_refusal | Bad_total | Total_overflow | Total_ceiling
    | Bad_chunk_digest | Bad_chunk_byte
    | Program_magic | Program_version | Program_length | Program_section
    | Program_reserved | Program_count | Bad_program_digest
    | Work_exceeded | Memory_exceeded | Evidence_substrate | Evidence_seal

  type delivery = Delivered of string | Delivery_failed of string

  let check_incremental_sha256 () =
    List.iter (fun length ->
      let value = String.init length (fun index -> Char.chr ((index * 37 + 11) land 255)) in
      let state = Incremental_sha256.create () in
      let split = length / 3 in
      Incremental_sha256.update_substring state value 0 split;
      Incremental_sha256.update_substring state value split (length - split);
      if Incremental_sha256.finalize state <> digest value then failwith "incremental SHA differential")
      [0;1;63;64;65;4096;38650]

  let construct_with_mutation mutation =
    let slots, chunk_digests, _prefix_digest = emit_program () in
    let source = source_of_emission slots chunk_digests in
    let evidence_mode =
      if mutation = Evidence_substrate then Evidence_substrate_unavailable
      else if mutation = Evidence_seal then Evidence_seal_unavailable
      else Evidence_ready in
    let work_ceiling = if mutation = Work_exceeded then 38841L else 41152L in
    let memory_ceiling = if mutation = Memory_exceeded then 927L else 928L in
    let mutate_program source offset =
      let chunks = Array.copy source.chunks and index = offset / 4096 in
      let bytes = Bytes.copy chunks.(index).bytes in
      let within = offset mod 4096 in
      Bytes.set bytes within (Char.chr (Char.code (Bytes.get bytes within) lxor 1));
      chunks.(index) <- { chunks.(index) with bytes; declared_sha = digest (Bytes.unsafe_to_string bytes) };
      { source with chunks } in
    let reseal_prefix source =
      let state = Incremental_sha256.create () in
      Array.iteri (fun index chunk ->
        let global = index * 4096 in
        if global < 38618 then
          Incremental_sha256.update_substring state (Bytes.unsafe_to_string chunk.bytes) 0
            (min (Bytes.length chunk.bytes) (38618-global))) source.chunks;
      let prefix_sha = Incremental_sha256.finalize state in
      let chunks = Array.copy source.chunks and index = 38618 / 4096 in
      let bytes = Bytes.copy chunks.(index).bytes in
      Bytes.blit_string prefix_sha 0 bytes (38618 mod 4096) 32;
      chunks.(index) <- { chunks.(index) with bytes; declared_sha = digest (Bytes.unsafe_to_string bytes) };
      { source with chunks } in
    let source = match mutation with
      | Authority_missing -> { source with authority = zero32 }
      | Authority_mismatch -> { source with authority = digest "wrong-constructor-authority" }
      | Bad_framing -> { source with framing_ok = false }
      | Bad_version -> { source with version = 2 }
      | Trailing -> { source with trailing = true }
      | Too_few -> { source with chunks = Array.sub source.chunks 0 9 }
      | Too_many -> { source with chunks = Array.append source.chunks [|source.chunks.(9)|] }
      | Missing_index -> { source with forced_order_detail = Some 1 }
      | Duplicate_index ->
        let chunks = Array.copy source.chunks in
        chunks.(1) <- { chunks.(1) with index = 0 }; { source with chunks }
      | Reorder ->
        let chunks = Array.copy source.chunks in let saved = chunks.(0) in
        chunks.(0) <- chunks.(1); chunks.(1) <- saved; { source with chunks }
      | Bad_index ->
        let chunks = Array.copy source.chunks in chunks.(0) <- { chunks.(0) with index = 10 };
        { source with chunks }
      | Short_chunk ->
        let chunks = Array.copy source.chunks in
        chunks.(9) <- { chunks.(9) with bytes = Bytes.sub chunks.(9).bytes 0 1785 };
        { source with chunks }
      | Literal_refusal ->
        let chunks = Array.copy source.chunks in chunks.(0) <- { chunks.(0) with literal_ok = false };
        { source with chunks }
      | Bad_total -> { source with declared_total = 38649L }
      | Total_overflow -> { source with total_overflow = true }
      | Total_ceiling -> { source with declared_total = 40961L }
      | Bad_chunk_digest ->
        let chunks = Array.copy source.chunks in chunks.(0) <- { chunks.(0) with declared_sha = zero32 };
        { source with chunks }
      | Bad_chunk_byte ->
        let chunks = Array.copy source.chunks in let bytes = Bytes.copy chunks.(0).bytes in
        Bytes.set bytes 100 (Char.chr (Char.code (Bytes.get bytes 100) lxor 1));
        chunks.(0) <- { chunks.(0) with bytes }; { source with chunks }
      | Program_magic -> mutate_program source 0
      | Program_version -> mutate_program source 8
      | Program_length -> mutate_program source 10
      | Program_section -> mutate_program source 14
      | Program_reserved -> reseal_prefix (mutate_program source 32892)
      | Program_count -> reseal_prefix (mutate_program source 32858)
      | Bad_program_digest -> { source with declared_program_sha = zero32 }
      | Work_exceeded | Memory_exceeded | Evidence_substrate | Evidence_seal -> source
    in
    construct_source ~evidence_mode ~work_ceiling ~memory_ceiling source

  let deliver ~fail outcome =
    let sealed = match outcome with
      | Admitted value -> value.receipt_bytes
      | Refused receipt -> receipt
      | Evidence_unavailable -> invalid_arg "no sealed evidence to deliver" in
    if fail then Delivery_failed sealed else Delivered sealed

  let construct_with_delivery_failure () = deliver ~fail:true (construct ())

  let chunk_bytes admitted index =
    if index < 0 || index >= Array.length admitted.slots then invalid_arg "test chunk index";
    Bytes.to_string admitted.slots.(index)

  let instantiated_bytes value = value.object_bytes

  let mutate_instantiated_byte value ~plan ~object_sha ~observation ~entry ~offset =
    if offset < 0 || offset >= 38580 then invalid_arg "test mutation offset";
    let bytes = Bytes.of_string value.object_bytes in
    Bytes.set bytes offset (Char.chr (Char.code (Bytes.get bytes offset) lxor 1));
    Bytes.blit_string (digest (Bytes.sub_string bytes 0 38580)) 0 bytes 38580 32;
    let object_bytes = Bytes.unsafe_to_string bytes in
    { object_bytes;
      constructor_receipt =
        execution_receipt ~plan ~object_sha ~observation ~entry ~object_bytes }
end
