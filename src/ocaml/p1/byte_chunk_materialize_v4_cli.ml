module B = Byte_chunk_materialize_v4

let fail message =
  prerr_endline ("byte_chunk_materialize_v4: " ^ message);
  exit 2

let request = ref None
let binding = ref None

let () =
  Arg.parse
    [ ("--request-hex", Arg.String (fun value -> request := Some value), "RQ4 bytes");
      ("--binding-hex", Arg.String (fun value -> binding := Some value), "optional BI4 bytes") ]
    (fun _ -> fail "unexpected positional argument")
    "byte_chunk_materialize_v4 --request-hex HEX [--binding-hex HEX]";
  let decode label value =
    match B.of_hex value with
    | Ok bytes -> bytes
    | Error message -> fail (label ^ ": " ^ message)
  in
  let request =
    match !request with Some value -> decode "request" value | None -> fail "--request-hex is required"
  in
  let binding = Option.map (decode "binding") !binding in
  let result = B.invoke ~request ~binding in
  print_endline (B.hex result.receipt)
