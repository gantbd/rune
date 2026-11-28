let read path maximum =
  match Weave_core.read_file ~maximum path with
  | Ok bytes -> bytes
  | Error `Bound -> invalid_arg "qualification input bound"

let () =
  if Array.length Sys.argv <> 3 then invalid_arg "artifact observation";
  let artifact = Sys.argv.(1) in
  let observation = read Sys.argv.(2) 4_412 in
  let artifact_bytes = Custody.read_regular artifact Native_literal_core.maximum_image in
  let receipt =
    Native_literal_core.qualify_artifact ~artifact
      ~artifact_sha:(Finite_input_sha256.digest artifact_bytes)
      ~expected_observation:observation
  in
  output_string stdout receipt
