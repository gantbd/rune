let digest = Finite_input_sha256.digest

let digest_of_hex value =
  match Byte_chunk_materialize_v4.of_hex value with
  | Ok bytes when String.length bytes = 32 -> bytes
  | _ -> invalid_arg "invalid frozen native digest"

let target_sha =
  digest_of_hex "faabbea310d9a005aedf592c58323fde53347879093be7c53aea3b1c5110df2e"

let target_codec_sha =
  digest_of_hex "b6a6a191a9bbcbfdbd78706fa807507f35bacc9b301b6d55ef05294db36cdded"

let plan_authority_sha =
  digest_of_hex "d54b9900442839cef734f959cd8023987e2ee0f11b0f7153120a954962ac12c0"

let codec_authority_sha = target_codec_sha
let artifact_execution_authority_sha =
  digest_of_hex "908c42dd9b71a33351d32bebdaf9feeb828a474f7622cf206ed1c8f79d71b488"
let maximum_image = 33_025

let add_u8 buffer value = Buffer.add_char buffer (Char.chr (value land 0xff))

let add_u16be buffer value =
  add_u8 buffer (value lsr 8);
  add_u8 buffer value

let add_u32be buffer value =
  for shift = 3 downto 0 do
    add_u8 buffer
      (Int32.to_int
         (Int32.logand (Int32.shift_right_logical value (shift * 8)) 0xffl))
  done

let add_u64be buffer value =
  for shift = 7 downto 0 do
    add_u8 buffer
      (Int64.to_int
         (Int64.logand (Int64.shift_right_logical value (shift * 8)) 0xffL))
  done

let set_u8 bytes offset value = Bytes.set bytes offset (Char.chr (value land 0xff))

let set_u32le bytes offset value =
  for index = 0 to 3 do
    set_u8 bytes (offset + index)
      (Int32.to_int
         (Int32.logand (Int32.shift_right_logical value (index * 8)) 0xffl))
  done

let set_u64le bytes offset value =
  for index = 0 to 7 do
    set_u8 bytes (offset + index)
      (Int64.to_int
         (Int64.logand (Int64.shift_right_logical value (index * 8)) 0xffL))
  done

let set_u32be bytes offset value =
  for index = 0 to 3 do
    set_u8 bytes (offset + index)
      (Int32.to_int
         (Int32.logand (Int32.shift_right_logical value ((3 - index) * 8)) 0xffl))
  done

let set_u64be bytes offset value =
  for index = 0 to 7 do
    set_u8 bytes (offset + index)
      (Int64.to_int
         (Int64.logand (Int64.shift_right_logical value ((7 - index) * 8)) 0xffL))
  done

let set_string bytes offset value = Bytes.blit_string value 0 bytes offset (String.length value)

let set_name16 bytes offset value =
  if String.length value > 16 then invalid_arg "native name";
  set_string bytes offset value

let u16be_at bytes offset =
  (Char.code bytes.[offset] lsl 8) lor Char.code bytes.[offset + 1]

let u32be_at bytes offset =
  let value = ref 0l in
  for index = 0 to 3 do
    value :=
      Int32.logor (Int32.shift_left !value 8)
        (Int32.of_int (Char.code bytes.[offset + index]))
  done;
  Int32.to_int !value

let set_segment bytes offset ~name ~vmaddr ~vmsize ~fileoff ~filesize
    ~maxprot ~initprot ~nsects ~flags ~cmdsize =
  set_u32le bytes offset 0x19l;
  set_u32le bytes (offset + 4) (Int32.of_int cmdsize);
  set_name16 bytes (offset + 8) name;
  set_u64le bytes (offset + 24) vmaddr;
  set_u64le bytes (offset + 32) vmsize;
  set_u64le bytes (offset + 40) fileoff;
  set_u64le bytes (offset + 48) filesize;
  set_u32le bytes (offset + 56) (Int32.of_int maxprot);
  set_u32le bytes (offset + 60) (Int32.of_int initprot);
  set_u32le bytes (offset + 64) (Int32.of_int nsects);
  set_u32le bytes (offset + 68) (Int32.of_int flags)

let set_section bytes offset ~sect ~seg ~addr ~size ~fileoff ~align ~flags =
  set_name16 bytes offset sect;
  set_name16 bytes (offset + 16) seg;
  set_u64le bytes (offset + 32) addr;
  set_u64le bytes (offset + 40) size;
  set_u32le bytes (offset + 48) (Int32.of_int fileoff);
  set_u32le bytes (offset + 52) (Int32.of_int align);
  set_u32le bytes (offset + 64) flags

let encode_plan ~object_sha ~ir4_sha ~entry ~observation =
  let payload = Buffer.create (36 + String.length observation) in
  add_u32be payload (Int32.of_int (String.length observation));
  Buffer.add_string payload (digest observation);
  Buffer.add_string payload observation;
  let payload = Buffer.contents payload in
  let plan = Buffer.create (241 + String.length entry + String.length payload) in
  Buffer.add_string plan "RUNEBNP2";
  add_u16be plan 2;
  add_u8 plan 0;
  Buffer.add_string plan object_sha;
  Buffer.add_string plan Weave_core.profile_digest;
  Buffer.add_string plan ir4_sha;
  Buffer.add_string plan Weave_core.profile_digest;
  Buffer.add_string plan target_sha;
  Buffer.add_string plan target_codec_sha;
  add_u16be plan (String.length entry);
  Buffer.add_string plan entry;
  add_u32be plan (Int32.of_int (String.length payload));
  Buffer.add_string plan (digest payload);
  Buffer.add_string plan payload;
  Buffer.contents plan

let encode_runtime_refusal ~plan_sha =
  let buffer = Buffer.create 80 in
  Buffer.add_string buffer "RUNENR01";
  add_u16be buffer 1;
  Buffer.add_string buffer plan_sha;
  Buffer.add_string buffer target_sha;
  add_u16be buffer 1;
  add_u16be buffer 1;
  add_u16be buffer 2;
  let bytes = Buffer.contents buffer in
  if String.length bytes <> 80 then invalid_arg "native refusal size";
  bytes

let encode_lineage ~plan_sha ~object_sha =
  let buffer = Buffer.create 202 in
  Buffer.add_string buffer "RUNENL01";
  add_u16be buffer 1;
  Buffer.add_string buffer plan_sha;
  Buffer.add_string buffer target_sha;
  Buffer.add_string buffer object_sha;
  Buffer.add_string buffer Weave_core.profile_digest;
  Buffer.add_string buffer Weave_core.profile_digest;
  Buffer.add_string buffer target_codec_sha;
  let bytes = Buffer.contents buffer in
  if String.length bytes <> 202 then invalid_arg "native lineage size";
  bytes

let observation_of_plan ~object_sha plan =
  let length = String.length plan in
  if length < 531 || length > 4_753 then invalid_arg "native plan bound";
  if String.sub plan 0 8 <> "RUNEBNP2" || u16be_at plan 8 <> 2
     || Char.code plan.[10] <> 0
  then invalid_arg "native plan header";
  if String.sub plan 11 32 <> object_sha
     || String.sub plan 43 32 <> Weave_core.profile_digest
     || String.sub plan 107 32 <> Weave_core.profile_digest
     || String.sub plan 139 32 <> target_sha
     || String.sub plan 171 32 <> target_codec_sha
  then invalid_arg "native plan authority";
  let entry_length = u16be_at plan 203 in
  if entry_length < 1 || entry_length > 64 then invalid_arg "native plan entry";
  let payload_length_offset = 205 + entry_length in
  if payload_length_offset + 36 > length then invalid_arg "native plan framing";
  let payload_length = u32be_at plan payload_length_offset in
  let payload_digest_offset = payload_length_offset + 4 in
  let payload_offset = payload_digest_offset + 32 in
  if payload_length < 289 || payload_length > 4_448
     || payload_offset + payload_length <> length
  then invalid_arg "native plan payload bound";
  let payload = String.sub plan payload_offset payload_length in
  if digest payload <> String.sub plan payload_digest_offset 32 then
    invalid_arg "native plan payload digest";
  let observation_length = u32be_at payload 0 in
  if observation_length < 253 || observation_length > 4_412
     || observation_length + 36 <> payload_length
  then invalid_arg "native plan observation bound";
  let observation = String.sub payload 36 observation_length in
  if digest observation <> String.sub payload 4 32 then
    invalid_arg "native plan observation digest";
  observation

let variable_word base value shift =
  Int32.logor base (Int32.shift_left (Int32.of_int value) shift)

let encode_image ~plan ~plan_sha ~object_sha =
  if digest plan <> plan_sha then invalid_arg "native plan identity";
  let observation = observation_of_plan ~object_sha plan in
  let s = String.length observation in
  if s < 253 || s > 4_412 then invalid_arg "native observation bound";
  let refusal = encode_runtime_refusal ~plan_sha in
  let lineage = encode_lineage ~plan_sha ~object_sha in
  let image = Bytes.make maximum_image '\000' in
  set_u32le image 0 0xfeedfacfl;
  set_u32le image 4 0x0100000cl;
  set_u32le image 8 0l;
  set_u32le image 12 2l;
  set_u32le image 16 11l;
  set_u32le image 20 752l;
  set_u32le image 24 0x00200085l;
  set_u32le image 28 0l;
  set_segment image 32 ~name:"__PAGEZERO" ~vmaddr:0L ~vmsize:0x1_0000_0000L
    ~fileoff:0L ~filesize:0L ~maxprot:0 ~initprot:0 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_segment image 104 ~name:"__TEXT" ~vmaddr:0x1_0000_0000L ~vmsize:0x4000L
    ~fileoff:0L ~filesize:0x4000L ~maxprot:5 ~initprot:5 ~nsects:2 ~flags:0 ~cmdsize:232;
  set_section image 176 ~sect:"__text" ~seg:"__TEXT" ~addr:0x1_0000_0310L
    ~size:152L ~fileoff:784 ~align:2 ~flags:0x80000400l;
  set_section image 256 ~sect:"__const" ~seg:"__TEXT" ~addr:0x1_0000_03b0L
    ~size:(Int64.of_int (s + 282)) ~fileoff:944 ~align:4 ~flags:0l;
  set_segment image 336 ~name:"__DATA_CONST" ~vmaddr:0x1_0000_4000L ~vmsize:0x4000L
    ~fileoff:0x4000L ~filesize:0x4000L ~maxprot:3 ~initprot:3 ~nsects:1 ~flags:0x10 ~cmdsize:152;
  set_section image 408 ~sect:"__got" ~seg:"__DATA_CONST" ~addr:0x1_0000_4000L
    ~size:16L ~fileoff:0x4000 ~align:3 ~flags:0l;
  set_segment image 488 ~name:"__LINKEDIT" ~vmaddr:0x1_0000_8000L ~vmsize:0x4000L
    ~fileoff:0x8000L ~filesize:257L ~maxprot:1 ~initprot:1 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_u32le image 560 0x80000022l; set_u32le image 564 48l;
  set_u32le image 568 0l; set_u32le image 572 0l;
  set_u32le image 576 0x8000l; set_u32le image 580 22l;
  set_u32le image 584 0l; set_u32le image 588 0l;
  set_u32le image 592 0l; set_u32le image 596 0l;
  set_u32le image 600 0l; set_u32le image 604 0l;
  set_u32le image 608 0x0el; set_u32le image 612 32l; set_u32le image 616 12l;
  set_string image 620 "/usr/lib/dyld";
  set_u32le image 640 0x0cl; set_u32le image 644 56l; set_u32le image 648 24l;
  set_u32le image 652 2l; set_u32le image 656 0x054f0000l; set_u32le image 660 0x00010000l;
  set_string image 664 "/usr/lib/libSystem.B.dylib";
  set_u32le image 696 0x1bl; set_u32le image 700 24l;
  set_u32le image 720 0x32l; set_u32le image 724 24l; set_u32le image 728 1l;
  set_u32le image 732 0x001a0000l; set_u32le image 736 0x001b0000l; set_u32le image 740 0l;
  set_u32le image 744 0x80000028l; set_u32le image 748 24l;
  set_u64le image 752 784L; set_u64le image 760 0L;
  set_u32le image 768 0x1dl; set_u32le image 772 16l;
  set_u32le image 776 0x8020l; set_u32le image 780 225l;
  let d = (944 + s) / 4096 and r = (944 + s) mod 4096 in
  let words =
    [| 0x7100041fl; 0x54000221l; 0x90000001l; 0x910ec021l; 0xd2800020l;
       variable_word 0xd2800002l s 5; 0x90000030l; 0xf9400210l; 0xd63f0200l;
       variable_word 0xd2800003l s 5; 0xeb03001fl; 0x540002c1l; 0xd2800000l;
       0x90000030l; 0xf9400610l; 0xd63f0200l; 0xd4200000l; 0xd4200000l;
       Int32.logor 0x90000001l
         (Int32.logor (Int32.shift_left (Int32.of_int (d land 3)) 29)
            (Int32.shift_left (Int32.of_int ((d lsr 2) land 0x7ffff)) 5));
       variable_word 0x91000021l r 10; 0xd2800040l; 0xd2800a02l; 0x90000030l;
       0xf9400210l; 0xd63f0200l; 0xd2800a03l; 0xeb03001fl; 0x540000c1l;
       0xd2800040l; 0x90000030l; 0xf9400610l; 0xd63f0200l; 0xd4200000l;
       0xd2800940l; 0x90000030l; 0xf9400610l; 0xd63f0200l; 0xd4200000l |]
  in
  Array.iteri (fun index word -> set_u32le image (784 + (4 * index)) word) words;
  set_string image 944 observation;
  set_string image (944 + s) refusal;
  set_string image (1024 + s) lineage;
  set_string image 0x8000
    "\x11\x51\x72\x00\x40\x5f\x77\x72\x69\x74\x65\x00\x90\x40\x5f\x65\x78\x69\x74\x00\x90\x00";
  let uuid = String.sub (digest (Bytes.sub_string image 0 0x8020)) 0 16 in
  set_string image 704 uuid;
  let cd = 0x8020 + 20 in
  set_u32be image 0x8020 0xfade0cc0l;
  set_u32be image 0x8024 225l;
  set_u32be image 0x8028 1l;
  set_u32be image 0x802c 0l;
  set_u32be image 0x8030 20l;
  set_u32be image cd 0xfade0c02l;
  set_u32be image (cd + 4) 205l;
  set_u32be image (cd + 8) 0x00020400l;
  set_u32be image (cd + 12) 2l;
  set_u32be image (cd + 16) 109l;
  set_u32be image (cd + 20) 88l;
  set_u32be image (cd + 24) 0l;
  set_u32be image (cd + 28) 3l;
  set_u32be image (cd + 32) 32800l;
  set_u8 image (cd + 36) 32; set_u8 image (cd + 37) 2;
  set_u8 image (cd + 38) 0; set_u8 image (cd + 39) 14;
  set_u32be image (cd + 40) 0l; set_u32be image (cd + 44) 0l;
  set_u32be image (cd + 48) 0l; set_u32be image (cd + 52) 0l;
  set_u64be image (cd + 56) 32800L;
  set_u64be image (cd + 64) 0L;
  set_u64be image (cd + 72) 16384L;
  set_u64be image (cd + 80) 1L;
  set_string image (cd + 88) "rune.bcm4.literal.v1";
  let page_hash offset length = digest (Bytes.sub_string image offset length) in
  set_string image (cd + 109) (page_hash 0 0x4000);
  set_string image (cd + 141) (page_hash 0x4000 0x4000);
  set_string image (cd + 173) (page_hash 0x8000 0x20);
  Bytes.unsafe_to_string image

let encode_receipt ~magic ~authority_sha ~input_sha ~output_sha ~work ~memory =
  let buffer = Buffer.create 129 in
  Buffer.add_string buffer magic;
  add_u16be buffer 1;
  add_u8 buffer 0;
  add_u16be buffer 0;
  add_u16be buffer 0;
  add_u16be buffer 0;
  Buffer.add_string buffer authority_sha;
  Buffer.add_string buffer input_sha;
  Buffer.add_string buffer output_sha;
  add_u64be buffer work;
  add_u64be buffer memory;
  let value = Buffer.contents buffer in
  if String.length value <> 129 then invalid_arg "native receipt size";
  value

let residual_receipt ~object_sha ~observation ~plan ~work ~memory =
  let buffer = Buffer.create 161 in
  Buffer.add_string buffer "RUNERP01";
  add_u16be buffer 1; add_u8 buffer 0; add_u16be buffer 0; add_u16be buffer 0;
  add_u16be buffer 0;
  Buffer.add_string buffer plan_authority_sha;
  Buffer.add_string buffer object_sha;
  Buffer.add_string buffer (digest observation);
  Buffer.add_string buffer (digest plan);
  add_u64be buffer work; add_u64be buffer memory;
  let value = Buffer.contents buffer in
  if String.length value <> 161 then invalid_arg "residual receipt size";
  value

let codec_receipt ~plan ~image =
  encode_receipt ~magic:"RUNETC01" ~authority_sha:codec_authority_sha
    ~input_sha:(digest plan) ~output_sha:(digest image)
    ~work:103_069L ~memory:41_533L

let encode_artifact_execution_receipt ~result ~ordinal ~detail ~process_status
    ~artifact_sha ~observation_sha ~captured_status ~stdout ~stderr ~work ~memory =
  let buffer = Buffer.create 211 in
  Buffer.add_string buffer "RUNEAE01";
  add_u16be buffer 1;
  add_u8 buffer result;
  add_u16be buffer ordinal;
  add_u16be buffer detail;
  add_u16be buffer process_status;
  Buffer.add_string buffer artifact_execution_authority_sha;
  Buffer.add_string buffer artifact_sha;
  Buffer.add_string buffer observation_sha;
  add_u16be buffer captured_status;
  add_u64be buffer (Int64.of_int (String.length stdout));
  Buffer.add_string buffer (digest stdout);
  add_u64be buffer (Int64.of_int (String.length stderr));
  Buffer.add_string buffer (digest stderr);
  add_u64be buffer work;
  add_u64be buffer memory;
  let receipt = Buffer.contents buffer in
  if String.length receipt <> 211 then invalid_arg "artifact execution receipt size";
  receipt

let read_capture fd maximum =
  let before = Unix.fstat fd in
  if before.Unix.st_kind <> Unix.S_REG || before.Unix.st_size > maximum then
    invalid_arg "artifact capture bound";
  ignore (Unix.lseek fd 0 Unix.SEEK_SET);
  let bytes = Bytes.create before.Unix.st_size in
  let rec read_all offset =
    if offset = Bytes.length bytes then ()
    else
      let count = Unix.read fd bytes offset (Bytes.length bytes - offset) in
      if count = 0 then invalid_arg "artifact capture truncated"
      else read_all (offset + count)
  in
  read_all 0;
  let after = Unix.fstat fd in
  if before.Unix.st_dev <> after.Unix.st_dev
     || before.Unix.st_ino <> after.Unix.st_ino
     || before.Unix.st_size <> after.Unix.st_size
  then invalid_arg "artifact capture changed";
  Bytes.unsafe_to_string bytes

let seal_artifact_execution_receipt receipt =
  let fd = Custody.anonymous_temp () in
  Fun.protect
    ~finally:(fun () -> try Unix.close fd with _ -> ())
    (fun () ->
      if not (Custody.write_once_at_zero fd (Bytes.of_string receipt) 211) then
        invalid_arg "artifact receipt seal";
      let sealed = read_capture fd 211 in
      if sealed <> receipt then invalid_arg "artifact receipt identity";
      sealed)

let qualify_artifact ~artifact ~artifact_sha ~expected_observation =
  let stdout_fd = Custody.anonymous_temp () in
  let stderr_fd = Custody.anonymous_temp () in
  let cleanup () =
    (try Unix.close stdout_fd with _ -> ());
    (try Unix.close stderr_fd with _ -> ())
  in
  Fun.protect ~finally:cleanup (fun () ->
      let stat = Unix.lstat artifact in
      if stat.Unix.st_kind <> Unix.S_REG || stat.Unix.st_size <> maximum_image
         || stat.Unix.st_perm land 0o100 = 0
      then invalid_arg "artifact unavailable";
      let bytes = Custody.read_regular artifact maximum_image in
      if String.length bytes <> maximum_image || digest bytes <> artifact_sha then
        invalid_arg "artifact changed";
      let pid =
        Unix.create_process artifact [| artifact |] Unix.stdin stdout_fd stderr_fd
      in
      let _, waited = Unix.waitpid [] pid in
      let captured_status =
        match waited with Unix.WEXITED value -> value | Unix.WSIGNALED _ | Unix.WSTOPPED _ -> 255
      in
      let stdout = read_capture stdout_fd 4_412 in
      let stderr = read_capture stderr_fd 80 in
      let work = Int64.of_int (maximum_image + String.length stdout + String.length expected_observation + 5) in
      let memory = Int64.of_int (maximum_image + String.length expected_observation + 4096) in
      let success =
        captured_status = 0 && stdout = expected_observation && stderr = ""
      in
      let receipt =
        encode_artifact_execution_receipt
          ~result:(if success then 0 else 1)
          ~ordinal:(if success then 0 else 6)
          ~detail:(if success then 0 else 1)
          ~process_status:(if success then 0 else 2)
          ~artifact_sha
          ~observation_sha:(if success then digest expected_observation else String.make 32 '\000')
          ~captured_status ~stdout ~stderr ~work ~memory
      in
      seal_artifact_execution_receipt receipt)
