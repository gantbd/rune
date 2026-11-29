let digest = Finite_input_sha256.digest

let hex bytes =
  let alphabet = "0123456789abcdef" in
  String.init (2 * String.length bytes) (fun index ->
    let value = Char.code bytes.[index / 2] in
    alphabet.[if index mod 2 = 0 then value lsr 4 else value land 15])

let admitted_program () =
  match Program_resource_constructor.construct () with
  | Program_resource_constructor.Admitted value -> value
  | Program_resource_constructor.Refused _ -> failwith "program resource refused"
  | Program_resource_constructor.Evidence_unavailable ->
      failwith "program resource evidence unavailable"

let run observation =
  let object_sha = digest "neutral-object" and ir4_sha = digest "typed-ir" in
  let plan =
    Native_literal_core.encode_plan ~object_sha ~ir4_sha ~entry:"literal"
      ~observation
  in
  let program = admitted_program () in
  let capability =
    Program_resource_constructor.instantiate program ~plan ~object_sha ~observation
      ~entry:"literal"
  in
  let capability_again =
    Program_resource_constructor.instantiate program ~plan ~object_sha ~observation
      ~entry:"literal"
  in
  let object_bytes = Program_resource_constructor.For_test.instantiated_bytes capability
  and object_again =
    Program_resource_constructor.For_test.instantiated_bytes capability_again in
  if object_bytes <> object_again then failwith "nondeterministic admitted object";
  if String.length object_bytes <> 38_612
     || String.sub object_bytes 0 8 <> "RUNETX02" then
    failwith "admitted object framing";
  if String.sub object_bytes 38_580 32
     <> digest (String.sub object_bytes 0 38_580) then
    failwith "admitted object self digest";
  if String.sub object_bytes (36_462 + 20) 32 <> digest (String.sub object_bytes 222 296) then
    failwith (Printf.sprintf "span0 digest mismatch have=%s want=%s"
      (hex (String.sub object_bytes (36_462 + 20) 32))
      (hex (digest (String.sub object_bytes 222 296))));
  match
    Bounded_transducer_executor.execute_authorized ~plan
      ~program_capability:capability ~input:observation
  with
  | Bounded_transducer_executor.Authorized_refusal failure ->
      failwith
        (Printf.sprintf "authorized refusal %d.%d row=%d"
           failure.refusal.ordinal failure.refusal.detail failure.refusal.row)
  | Bounded_transducer_executor.Authorized_success result ->
      let size = String.length observation in
      let expected_artifact_sha =
        if size = 253 then
          "e24601fa0049f58f413b7696ed182401ef10d2f9beb0a9c040b2e7cdea93c3f3"
        else if size = 4_412 then
          "1c3f32e45d0a6c6804258c024ef958a4d38f45df0dd74eb3847b3893846ef11b"
        else failwith "unbound artifact fixture"
      in
      if String.length result.image <> 33_025
         || hex (digest result.image) <> expected_artifact_sha then
        failwith "artifact identity mismatch";
      if String.length result.runexe <> 224
         || String.sub result.runexe 0 8 <> "RUNEXE01"
         || String.sub result.runexe 192 32
            <> digest (String.sub result.runexe 0 192) then
        failwith "RUNEXE01 framing";
      if String.length result.runetc <> 129
         || String.sub result.runetc 0 8 <> "RUNETC02" then
        failwith "RUNETC02 framing";
      let expected_admission = Int64.of_int (118_216 + (3 * size))
      and expected_execution = Int64.of_int (98_657 + size)
      and expected_memory = Int64.of_int (33_025 + size + 4_096) in
      if result.admission_work <> expected_admission
         || result.execution_work <> expected_execution
         || result.semantic_memory <> expected_memory then
        failwith "authorized resource counters";
      let malformed =
        Program_resource_constructor.For_test.mutate_instantiated_byte capability
          ~plan ~object_sha ~observation ~entry:"literal" ~offset:(38_226 + 14)
      in
      (match
         Bounded_transducer_executor.execute_authorized ~plan
           ~program_capability:malformed ~input:observation
       with
       | Bounded_transducer_executor.Authorized_success _ ->
           failwith "altered canonical family admitted"
       | Bounded_transducer_executor.Authorized_refusal failure ->
           if failure.refusal.ordinal <> 5 || failure.refusal.detail <> 4 then
             failwith (Printf.sprintf "canonical family refusal row %d.%d"
               failure.refusal.ordinal failure.refusal.detail);
           (match failure.runexe, failure.runetc with
            | Some internal, Some public ->
                if String.length internal <> 224
                   || String.sub internal 0 8 <> "RUNEXE01"
                   || String.sub internal 192 32 <> digest (String.sub internal 0 192)
                   || String.length public <> 129
                   || String.sub public 0 8 <> "RUNETC02"
                   || Char.code public.[10] <> 1
                   || ((Char.code public.[11] lsl 8) lor Char.code public.[12]) <> 2
                   || ((Char.code public.[13] lsl 8) lor Char.code public.[14]) <> 12
                then failwith "total refusal evidence mapping"
            | _ -> failwith "missing refusal evidence"));
      let changed_plan = Bytes.of_string plan in
      Bytes.set changed_plan (Bytes.length changed_plan - 1)
        (Char.chr
           (Char.code (Bytes.get changed_plan (Bytes.length changed_plan - 1)) lxor 1));
      (match
         Bounded_transducer_executor.execute_authorized
           ~plan:(Bytes.unsafe_to_string changed_plan)
           ~program_capability:capability ~input:observation
       with
       | Bounded_transducer_executor.Authorized_success _ ->
           failwith "runtime tuple substitution admitted"
       | Bounded_transducer_executor.Authorized_refusal failure ->
           if failure.refusal.ordinal <> 1 then
             failwith "runtime tuple refusal precedence");
      Printf.printf "PASS S=%d object=%d/%s artifact=%s\n%!" size
        (String.length object_bytes) (hex (digest object_bytes))
        (hex (digest result.image))

let () =
  run (String.make 253 '\x41');
  run (String.make 4_412 '\x42');
  print_endline "PASS opaque RUNETP03 capability and executor equality"
