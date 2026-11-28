let read path maximum =
  match Weave_core.read_file ~maximum path with
  | Ok bytes -> bytes
  | Error `Bound -> invalid_arg "qualification input bound"

let () =
  if Array.length Sys.argv < 3 then invalid_arg "artifact observation";
  let artifact = Sys.argv.(1) in
  let observation = read Sys.argv.(2) 4_412 in
  let explicit_sha, runtime_args, force_receipt_failure,
      force_persistent_receipt_failure =
    match Array.to_list Sys.argv |> List.tl |> List.tl |> List.tl with
    | [] -> (None, [], false, false)
    | [ "--artifact-sha"; encoded ] ->
        (match Byte_chunk_materialize_v4.of_hex encoded with
        | Ok bytes when String.length bytes = 32 -> (Some bytes, [], false, false)
        | _ -> invalid_arg "artifact sha")
    | [ "--runtime-arg"; value ] -> (None, [ value ], false, false)
    | [ "--force-receipt-failure" ] -> (None, [], true, false)
    | [ "--force-persistent-receipt-failure" ] -> (None, [], true, true)
    | _ -> invalid_arg "qualification options"
  in
  let artifact_sha =
    match explicit_sha with
    | Some value -> value
    | None ->
        (try
           Custody.read_regular artifact Native_literal_core.maximum_image
           |> Finite_input_sha256.digest
         with _ -> String.make 32 '\000')
  in
  let receipt =
    Native_literal_core.qualify_artifact ~runtime_args ~force_receipt_failure
      ~force_persistent_receipt_failure
      ~artifact ~artifact_sha ~expected_observation:observation ()
  in
  match receipt with
  | Native_literal_core.Sealed bytes -> output_string stdout bytes
  | Native_literal_core.EvidenceUnavailable -> exit 2
