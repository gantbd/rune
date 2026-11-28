let digest = Finite_input_sha256.digest
let hex bytes =
  let alphabet = "0123456789abcdef" in
  String.init (2 * String.length bytes) (fun index ->
    let value = Char.code bytes.[index / 2] in
    alphabet.[if index mod 2 = 0 then value lsr 4 else value land 15])

let run observation =
  let object_sha = digest "neutral-object" and ir4_sha = digest "typed-ir" in
  let plan =
    Native_literal_core.encode_plan ~object_sha ~ir4_sha ~entry:"literal"
      ~observation
  in
  let plan_sha = digest plan in
  let transducer = Native_transducer_object.build ~plan_sha ~object_sha ~observation in
  let transducer_again = Native_transducer_object.build ~plan_sha ~object_sha ~observation in
  if transducer <> transducer_again then failwith "n+1/n+2 object mismatch";
  if String.length transducer > 43_353 || String.sub transducer 0 8 <> "RUNETX02" then
    failwith "object framing";
  let byte offset = Char.code transducer.[offset] in
  let u16 offset = (byte offset lsl 8) lor byte (offset + 1) in
  let u32 offset =
    (((byte offset lsl 8 lor byte (offset + 1)) lsl 8 lor byte (offset + 2)) lsl 8)
    lor byte (offset + 3)
  in
  let constants_length = u32 186 in
  Printf.eprintf "RUNETX02 bytes=%d constants=%d scalars=%d\n%!"
    (String.length transducer) constants_length (u16 (222 + constants_length));
  let scalar_count = u16 (222 + constants_length) in
  if scalar_count <> 50 then failwith "canonical scalar count";
  let actual =
    try Bounded_transducer_executor.execute transducer observation with
    | Bounded_transducer_executor.Refuse r ->
        failwith
          (Printf.sprintf "executor refusal %d.%d row=%d expected=%Ld actual=%Ld"
             r.ordinal r.detail r.row r.expected r.actual)
  in
  let u32le bytes offset =
    Int32.logor (Int32.of_int (Char.code bytes.[offset]))
      (Int32.logor (Int32.shift_left (Int32.of_int (Char.code bytes.[offset + 1])) 8)
         (Int32.logor (Int32.shift_left (Int32.of_int (Char.code bytes.[offset + 2])) 16)
            (Int32.shift_left (Int32.of_int (Char.code bytes.[offset + 3])) 24)))
  in
  let s = String.length observation in
  let d = (944 + s) / 4096 and r = (944 + s) mod 4096 in
  let variable base value shift = Int32.logor base (Int32.shift_left (Int32.of_int value) shift) in
  let words = [|0x7100041fl;0x54000221l;0x90000001l;0x910ec021l;0xd2800020l;
    variable 0xd2800002l s 5;0x90000030l;0xf9400210l;0xd63f0200l;
    variable 0xd2800003l s 5;0xeb03001fl;0x540002c1l;0xd2800000l;
    0x90000030l;0xf9400610l;0xd63f0200l;0xd4200000l;0xd4200000l;
    Int32.logor 0x90000001l (Int32.shift_left (Int32.of_int d) 29);
    variable 0x91000021l r 10;0xd2800040l;0xd2800a02l;0x90000030l;
    0xf9400210l;0xd63f0200l;0xd2800a03l;0xeb03001fl;0x540000c1l;
    0xd2800040l;0x90000030l;0xf9400610l;0xd63f0200l;0xd4200000l;
    0xd2800940l;0x90000030l;0xf9400610l;0xd63f0200l;0xd4200000l|] in
  Array.iteri (fun index word ->
    if u32le actual (784 + (4 * index)) <> word then
      failwith (Printf.sprintf "word%d mismatch" index)) words;
  let expected_artifact_sha =
    if s = 253 then "e24601fa0049f58f413b7696ed182401ef10d2f9beb0a9c040b2e7cdea93c3f3"
    else if s = 4_412 then "1c3f32e45d0a6c6804258c024ef958a4d38f45df0dd74eb3847b3893846ef11b"
    else failwith "unbound artifact fixture"
  in
  if String.length actual <> 33_025 || hex (digest actual) <> expected_artifact_sha then
    failwith "artifact identity mismatch";
  Printf.printf "PASS S=%d object=%d/%s artifact=%s\n%!" s
    (String.length transducer) (hex (digest transducer)) (hex (digest actual))

let () =
  run (String.make 253 '\x41');
  run (String.make 4_412 '\x42');
  print_endline "PASS RUNETX02 canonical object and executor equality"
