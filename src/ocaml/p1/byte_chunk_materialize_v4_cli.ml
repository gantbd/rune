module B = Byte_chunk_materialize_v4

let fail message =
  prerr_endline ("byte_chunk_materialize_v4: " ^ message);
  exit 2

let request = ref None
let binding = ref None
let source = ref None
let entry = ref None

let read_all channel =
  let buffer = Buffer.create 4096 in
  (try while true do Buffer.add_channel buffer channel 4096 done with End_of_file -> ());
  Buffer.contents buffer

let scry_source path =
  let executable = Unix.realpath Sys.executable_name in
  let scry = Filename.concat (Filename.dirname executable) "../scry.exe" in
  if not (Sys.file_exists scry) then fail "qualified sibling scry.exe is absent";
  let channel = Unix.open_process_args_in scry [| scry; path |] in
  let output = read_all channel in
  match Unix.close_process_in channel with
  | Unix.WEXITED 0 -> output
  | _ -> fail "Scry refused source"

let () =
  Arg.parse
    [ ("--request-hex", Arg.String (fun value -> request := Some value), "RQ4 bytes");
      ("--source", Arg.String (fun value -> source := Some value), "Rune domain source");
      ("--entry", Arg.String (fun value -> entry := Some value), "zero-argument BCM4 entry");
      ("--binding-hex", Arg.String (fun value -> binding := Some value), "optional BI4 bytes") ]
    (fun _ -> fail "unexpected positional argument")
    "byte_chunk_materialize_v4 (--request-hex HEX | --source RUNE --entry NAME) [--binding-hex HEX]";
  let decode label value =
    match B.of_hex value with
    | Ok bytes -> bytes
    | Error message -> fail (label ^ ": " ^ message)
  in
  let binding = Option.map (decode "binding") !binding in
  let request =
    match (!request, !source, !entry) with
    | Some value, None, None -> decode "request" value
    | None, Some path, Some entry ->
        let typed_domain_ir = scry_source path in
        (match B.request_of_lowered_domain_ir ~entry typed_domain_ir with
        | Error message -> fail message
        | Ok (request, `Literal) ->
            if Option.is_some binding then fail "literal entry refuses surplus binding";
            request
        | Ok (request, `Resource) ->
            if Option.is_none binding then fail "resource entry requires one binding";
            request)
    | Some _, Some _, _ -> fail "--source and --request-hex are mutually exclusive"
    | None, Some _, None -> fail "--entry is required with --source"
    | None, None, Some _ -> fail "--entry is valid only with --source"
    | Some _, None, Some _ -> fail "--entry is valid only with --source"
    | None, None, None -> fail "one of --source or --request-hex is required"
  in
  let result = B.invoke ~request ~binding in
  print_endline (B.hex result.receipt)
