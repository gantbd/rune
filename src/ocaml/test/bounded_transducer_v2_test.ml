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
  let authorized_transducer, constructor_receipt =
    Native_transducer_object.build_authorized ~plan ~object_sha ~observation
      ~entry:"literal"
  in
  if authorized_transducer <> transducer then failwith "authorized object mismatch";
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
  (match
     Bounded_transducer_executor.execute_authorized ~plan ~constructor_receipt
       ~object_bytes:transducer ~input:observation
   with
  | Bounded_transducer_executor.Authorized_success result ->
      if result.image <> actual then failwith "authorized image mismatch";
      if String.length result.runexe <> 224
         || String.sub result.runexe 0 8 <> "RUNEXE01"
         || String.sub result.runexe 192 32
            <> digest (String.sub result.runexe 0 192)
      then failwith "RUNEXE01 framing";
      if String.length result.runetc <> 129
         || String.sub result.runetc 0 8 <> "RUNETC02"
      then failwith "RUNETC02 framing";
      let expected_admission = Int64.of_int (118_216 + (3 * s))
      and expected_execution = Int64.of_int (98_657 + s)
      and expected_memory = Int64.of_int (33_025 + s + 4_096) in
      if result.admission_work <> expected_admission
         || result.execution_work <> expected_execution
         || result.semantic_memory <> expected_memory
      then failwith "authorized resource counters"
  | Bounded_transducer_executor.Authorized_refusal failure ->
      failwith
        (Printf.sprintf "authorized refusal %d.%d row=%d"
           failure.refusal.ordinal failure.refusal.detail failure.refusal.row));
  let forged_receipt = Bytes.of_string constructor_receipt in
  Bytes.set forged_receipt 120
    (Char.chr (Char.code (Bytes.get forged_receipt 120) lxor 1));
  (match
     Bounded_transducer_executor.execute_authorized ~plan
       ~constructor_receipt:(Bytes.unsafe_to_string forged_receipt)
       ~object_bytes:transducer ~input:observation
   with
  | Bounded_transducer_executor.Authorized_success _ ->
      failwith "forged constructor receipt admitted"
  | Bounded_transducer_executor.Authorized_refusal failure ->
      if failure.refusal.ordinal <> 1 || failure.refusal.detail <> 2 then
        failwith "forged constructor refusal precedence";
      (match failure.runexe with
      | Some receipt
        when String.length receipt = 224
             && String.sub receipt 0 8 = "RUNEXE01" -> ()
      | _ -> failwith "forged constructor RUNEXE01"));
  let mutated_object = Bytes.of_string transducer in
  let scalar_base = 224 + constants_length in
  let span_count_offset = scalar_base + (72 * scalar_count) in
  let span_count = u16 span_count_offset in
  let span_base = span_count_offset + 2 in
  let hash_count_offset = span_count_offset + 2 + (56 * span_count) in
  let hash_count = u16 hash_count_offset in
  let hash_base = hash_count_offset + 2 in
  let write_count_offset = hash_count_offset + 2 + (48 * hash_count) in
  let write_count = u16 write_count_offset in
  let write_base = write_count_offset + 2 in
  let verify_count_offset = write_base + (32 * write_count) in
  let verify_base = verify_count_offset + 2 in
  Bytes.set mutated_object (write_base + 14) '\001';
  let object_prefix_length = Bytes.length mutated_object - 32 in
  Bytes.blit_string
    (digest (Bytes.sub_string mutated_object 0 object_prefix_length)) 0
    mutated_object object_prefix_length 32;
  let mutated_object = Bytes.unsafe_to_string mutated_object in
  let mutated_receipt =
    Native_transducer_object.constructor_receipt ~plan ~object_sha
      ~observation ~entry:"literal" ~transducer:mutated_object
  in
  (match
     Bounded_transducer_executor.execute_authorized ~plan
       ~constructor_receipt:mutated_receipt ~object_bytes:mutated_object
       ~input:observation
   with
  | Bounded_transducer_executor.Authorized_success _ ->
      failwith "nonzero write reserved field admitted"
  | Bounded_transducer_executor.Authorized_refusal failure ->
      if failure.refusal.ordinal <> 5 || failure.refusal.detail <> 4 then
        failwith "write reserved refusal precedence");
  (* A self-digested semantic mutation must not become its own authority. *)
  let semantic_mutant = Bytes.of_string transducer in
  Bytes.set semantic_mutant 222
    (Char.chr (Char.code (Bytes.get semantic_mutant 222) lxor 1));
  let set_digest offset value = Bytes.blit_string value 0 semantic_mutant offset 32 in
  set_digest 190 (digest (Bytes.sub_string semantic_mutant 222 constants_length));
  let scalar_digest =
    digest (Bytes.sub_string semantic_mutant scalar_base (72 * scalar_count))
  and span_digest =
    digest (Bytes.sub_string semantic_mutant span_base (56 * span_count))
  and hash_digest =
    digest (Bytes.sub_string semantic_mutant hash_base (48 * hash_count))
  and write_digest =
    digest (Bytes.sub_string semantic_mutant write_base (32 * write_count)) in
  let final_preimage = Buffer.create 364 in
  Buffer.add_string final_preimage "RUNEFI02";
  Buffer.add_subbytes final_preimage semantic_mutant 14 160;
  Buffer.add_subbytes final_preimage semantic_mutant 174 4;
  Buffer.add_subbytes final_preimage semantic_mutant 190 32;
  List.iter (Buffer.add_string final_preimage)
    [ scalar_digest; span_digest; hash_digest; write_digest ];
  Buffer.add_subbytes final_preimage semantic_mutant (verify_base + 9) 32;
  set_digest (verify_base + 48 + 9) (digest (Buffer.contents final_preimage));
  let mutant_prefix = Bytes.length semantic_mutant - 32 in
  set_digest mutant_prefix (digest (Bytes.sub_string semantic_mutant 0 mutant_prefix));
  let semantic_mutant = Bytes.unsafe_to_string semantic_mutant in
  if semantic_mutant = transducer then failwith "semantic mutant unchanged";
  if Native_transducer_object.build ~plan_sha ~object_sha ~observation = semantic_mutant
  then failwith "canonical reconstruction accepted semantic mutant";
  let semantic_receipt =
    Native_transducer_object.constructor_receipt ~plan ~object_sha
      ~observation ~entry:"literal" ~transducer:semantic_mutant in
  (match Bounded_transducer_executor.execute_authorized ~plan
      ~constructor_receipt:semantic_receipt ~object_bytes:semantic_mutant
      ~input:observation with
  | Bounded_transducer_executor.Authorized_success _ ->
      failwith "self-digested semantic mutation admitted"
  | Bounded_transducer_executor.Authorized_refusal failure ->
      if failure.refusal.ordinal <> 5 || failure.refusal.detail <> 5 then
        failwith (Printf.sprintf "canonical family mismatch precedence %d.%d row=%d"
          failure.refusal.ordinal failure.refusal.detail failure.refusal.row);
      (match failure.runexe with
      |Some receipt when String.sub receipt 16 32 = digest semantic_mutant ->()
      |_ ->failwith "complete semantic mutant lost observed object identity"));
  (* Length equality alone is not an observed object identity: complete
     framing and a valid self digest are both required. *)
  let bad_digest = Bytes.of_string transducer in
  Bytes.set bad_digest 222
    (Char.chr(Char.code(Bytes.get bad_digest 222)lxor 1));
  let bad_digest=Bytes.unsafe_to_string bad_digest in
  let bad_digest_receipt=Native_transducer_object.constructor_receipt ~plan
    ~object_sha ~observation ~entry:"literal" ~transducer:bad_digest in
  (match Bounded_transducer_executor.execute_authorized ~plan
      ~constructor_receipt:bad_digest_receipt ~object_bytes:bad_digest
      ~input:observation with
  |Bounded_transducer_executor.Authorized_success _->
    failwith "bad object digest admitted"
  |Bounded_transducer_executor.Authorized_refusal failure->
    if failure.refusal.ordinal<>2||failure.refusal.detail<>3 then
      failwith "bad object digest precedence";
    (match failure.runexe with
    |Some receipt when String.sub receipt 16 32=String.make 32 '\000'->()
    |_ ->failwith "bad object digest exposed observed identity"));
  Printf.printf "PASS S=%d object=%d/%s artifact=%s\n%!" s
    (String.length transducer) (hex (digest transducer)) (hex (digest actual))

let () =
  run (String.make 253 '\x41');
  run (String.make 4_412 '\x42');
  print_endline "PASS RUNETX02 canonical object and executor equality"
