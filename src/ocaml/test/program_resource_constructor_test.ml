let hex bytes =
  let alphabet = "0123456789abcdef" in
  String.init (2 * String.length bytes) (fun index ->
    let value = Char.code bytes.[index / 2] in
    alphabet.[if index mod 2 = 0 then value lsr 4 else value land 15])

let require label actual expected =
  if actual <> expected then failwith (label ^ ": " ^ actual ^ " <> " ^ expected)

let () =
  Program_resource_constructor.For_test.check_incremental_sha256 ();
  let admit = function
    | Program_resource_constructor.Admitted value -> value
    | Program_resource_constructor.Refused _ -> failwith "constructor refused canonical source"
    | Program_resource_constructor.Evidence_unavailable -> failwith "constructor evidence unavailable" in
  let first = admit (Program_resource_constructor.construct ()) in
  let second = admit (Program_resource_constructor.construct ()) in
  let collect value =
    let buffer = Buffer.create 38650 in
    for index = 0 to 9 do
      Buffer.add_string buffer (Program_resource_constructor.For_test.chunk_bytes value index)
    done;
    Buffer.contents buffer in
  let first_program = collect first and second_program = collect second in
  if first_program <> second_program then failwith "nondeterministic RUNETP03";
  if Program_resource_constructor.receipt first <> Program_resource_constructor.receipt second then
    failwith "nondeterministic RUNEPCR1";
  require "length" (string_of_int (String.length first_program)) "38650";
  require "program" (hex (Finite_input_sha256.digest first_program))
    "13846b0ae68bc74160c0feeda3ad9a7f9211a5deee37ad0af5520dc12cd063a8";
  require "prefix" (hex (Finite_input_sha256.digest (String.sub first_program 0 38618)))
    "8c486490de689e06e2fb3910546a561bc24eeb1884560a5ce3d2c65d0bc11a1e";
  let expected = [|
    "b77c1bd200e925746c4a9ab184bb1696055f9a1105119fabc7a80b4d7c85497a";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "7d92e011db49c1e873ad945731ba05ef73c68dc5ef2798594e91462cecb1af7e";
    "e8cc6a80620f9eca67e2ea39b560e10ef4393388ac34cf9482ea6004bc82ad67";
    "e11e7823e0b9ce93a916d0b2114e3dd1212cd5c455ba2d2efe3f9a57d711370b" |] in
  let observed = Array.init 10 (fun index ->
    String.sub first_program (index * 4096) (if index = 9 then 1786 else 4096)) in
  Array.iteri (fun index chunk ->
    require ("chunk" ^ string_of_int index) (hex (Finite_input_sha256.digest chunk)) expected.(index)) observed;
  let receipt = Program_resource_constructor.receipt first in
  if String.length receipt <> 171 || String.sub receipt 0 8 <> "RUNEPCR1" then
    failwith "RUNEPCR1 framing";
  require "receipt program" (hex (String.sub receipt 27 32))
    "13846b0ae68bc74160c0feeda3ad9a7f9211a5deee37ad0af5520dc12cd063a8";
  require "receipt table" (hex (String.sub receipt 59 32))
    "d6bc2b79210015eb389b17876c5ba70013a35abb771a1e03b82ca3744ca83fdc";
  require "receipt authority" (hex (String.sub receipt 91 32))
    "a69553c9eac8701b6f3405d8c9d2ee360ab89b81d2405cd9584c88682c5c42a9";
  require "receipt digest" (hex (String.sub receipt 139 32))
    (hex (Finite_input_sha256.digest (String.sub receipt 0 139)));
  let read_u64 offset =
    let value = ref 0L in
    for index = 0 to 7 do
      value := Int64.logor (Int64.shift_left !value 8) (Int64.of_int (Char.code receipt.[offset+index]))
    done; !value in
  if read_u64 123 <> 38842L || read_u64 131 <> 928L then failwith "receipt W/M";
  let ordinal receipt =
    if String.length receipt <> 171 then failwith "refusal receipt length";
    (Char.code receipt.[11] lsl 8) lor Char.code receipt.[12] in
  let expect_refusal mutation expected expected_detail =
    match Program_resource_constructor.For_test.construct_with_mutation mutation with
    | Program_resource_constructor.Refused receipt when ordinal receipt = expected ->
      let detail = (Char.code receipt.[13] lsl 8) lor Char.code receipt.[14] in
      if detail <> expected_detail then failwith ("wrong refusal detail " ^ string_of_int detail ^
        " expected " ^ string_of_int expected ^ "." ^ string_of_int expected_detail);
      receipt
    | Program_resource_constructor.Refused receipt ->
      failwith ("wrong refusal ordinal " ^ string_of_int (ordinal receipt))
    | Program_resource_constructor.Admitted _ -> failwith "refusal mutant admitted"
    | Program_resource_constructor.Evidence_unavailable -> failwith "unexpected evidence unavailable" in
  let open Program_resource_constructor.For_test in
  let zero = String.make 32 '\000' in
  let cases =
    [Authority_missing,1,1,0,0L,0L; Authority_mismatch,1,2,0,0L,0L;
     Bad_framing,2,1,0,0L,16L; Bad_version,2,2,0,0L,16L; Trailing,2,3,0,0L,16L;
     Too_few,3,1,9,0L,32L; Too_many,3,2,11,0L,32L;
     Missing_index,4,1,0,0L,32L; Duplicate_index,4,2,0,0L,32L;
     Reorder,4,3,0,0L,32L; Bad_index,4,4,0,0L,32L;
     Short_chunk,5,1,9,36864L,37056L; Literal_refusal,5,2,0,0L,48L;
     Bad_total,6,1,10,38650L,38842L; Total_overflow,6,2,10,38650L,38842L;
     Total_ceiling,6,3,10,38650L,38842L;
     Bad_chunk_digest,7,1,0,4096L,4144L; Bad_chunk_byte,7,1,0,4096L,4144L;
     Program_magic,8,1,10,38650L,38842L; Program_version,8,2,10,38650L,38842L;
     Program_length,8,3,10,38650L,38842L; Program_section,8,4,10,38650L,38842L;
     Program_reserved,8,5,10,38650L,38842L; Program_count,8,6,10,38650L,38842L;
     Bad_program_digest,9,1,10,38650L,38842L;
     Work_exceeded,10,1,10,38650L,38842L; Memory_exceeded,11,1,10,38650L,38842L] in
  List.iter (fun (mutation, expected_ordinal, expected_detail, expected_count, expected_total, expected_work) ->
      let row = expect_refusal mutation expected_ordinal expected_detail in
      let read_u16 offset = (Char.code row.[offset] lsl 8) lor Char.code row.[offset+1] in
      let read_u64_at offset =
        let value = ref 0L in
        for index = 0 to 7 do value := Int64.logor (Int64.shift_left !value 8)
          (Int64.of_int (Char.code row.[offset+index])) done; !value in
      if read_u16 17 <> expected_count || read_u64_at 19 <> expected_total
         || read_u64_at 123 <> expected_work || read_u64_at 131 <> 928L then
        failwith (Printf.sprintf "refusal counter disposition %d.%d got count%d total%Ld work%Ld"
          expected_ordinal expected_detail (read_u16 17) (read_u64_at 19) (read_u64_at 123));
      if String.sub row 139 32 <> Finite_input_sha256.digest (String.sub row 0 139) then
        failwith "refusal receipt seal";
      let program = String.sub row 27 32 and table = String.sub row 59 32
      and authority = String.sub row 91 32 in
      if expected_ordinal = 1 && (program <> zero || table <> zero || authority <> zero) then
        failwith "ordinal1 identity disposition";
      if expected_ordinal >= 2 && authority = zero then failwith "authority sentinel";
      if expected_ordinal >= 2 && expected_ordinal <= 7 && (program <> zero || table <> zero) then
        failwith "early identity disposition";
      if expected_ordinal = 8 &&
         (hex program <> "13846b0ae68bc74160c0feeda3ad9a7f9211a5deee37ad0af5520dc12cd063a8" ||
          hex table <> "d6bc2b79210015eb389b17876c5ba70013a35abb771a1e03b82ca3744ca83fdc") then
        failwith "ordinal8 identity disposition";
      if expected_ordinal = 9 && (program = zero || table = zero) then
        failwith "ordinal9 identity disposition") cases;
  List.iter (fun mutation ->
    match Program_resource_constructor.For_test.construct_with_mutation mutation with
    | Program_resource_constructor.Evidence_unavailable -> ()
    | _ -> failwith "pre-seal EvidenceUnavailable emitted bytes")
    [Evidence_substrate; Evidence_seal];
  (match Program_resource_constructor.For_test.construct_with_delivery_failure () with
   | Delivery_failed preserved when preserved = Program_resource_constructor.receipt first -> ()
   | Delivery_failed _ -> failwith "delivery failure changed sealed receipt"
   | Delivered _ -> failwith "delivery failure was reported delivered");
  print_endline "PASS RUNETP03 row encoder and ProgramResourceConstructorV1"
