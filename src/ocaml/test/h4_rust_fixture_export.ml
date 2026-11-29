let digest = Finite_input_sha256.digest

let write path bytes =
  let channel = open_out_bin path in
  output_string channel bytes;
  close_out channel

let export directory size byte =
  let observation = String.make size byte in
  let object_sha = digest "neutral-object" and ir4_sha = digest "typed-ir" in
  let plan =
    Native_literal_core.encode_plan ~object_sha ~ir4_sha ~entry:"literal"
      ~observation
  in
  let program =
    match Program_resource_constructor.construct () with
    | Program_resource_constructor.Admitted value -> value
    | Program_resource_constructor.Refused _ -> failwith "program resource refused"
    | Program_resource_constructor.Evidence_unavailable ->
        failwith "program resource evidence unavailable"
  in
  let capability =
    Program_resource_constructor.instantiate program ~plan ~object_sha ~observation
      ~entry:"literal"
  in
  let object_bytes =
    Program_resource_constructor.For_test.instantiated_bytes capability
  in
  match
    Bounded_transducer_executor.execute_authorized ~plan
      ~program_capability:capability ~input:observation
  with
  | Bounded_transducer_executor.Authorized_refusal _ -> failwith "fixture refused"
  | Bounded_transducer_executor.Authorized_success result ->
      let stem = Filename.concat directory (string_of_int size) in
      write (stem ^ ".plan") plan;
      write (stem ^ ".object") object_bytes;
      write (stem ^ ".receipt")
        (Program_resource_constructor.Internal.constructor_receipt capability);
      write (stem ^ ".input") observation;
      write (stem ^ ".artifact") result.image;
      write (stem ^ ".runexe") result.runexe;
      write (stem ^ ".runetc") result.runetc

let () =
  if Array.length Sys.argv <> 2 then failwith "usage: h4_rust_fixture_export DIR";
  export Sys.argv.(1) 253 '\x41';
  export Sys.argv.(1) 4_412 '\x42'
