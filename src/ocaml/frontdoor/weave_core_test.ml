let require condition message = if not condition then failwith message

let byte text offset = Char.code text.[offset]

let u16 text offset =
  (byte text offset lsl 8) lor byte text (offset + 1)

let mutate text offset value =
  let bytes = Bytes.of_string text in
  Bytes.set bytes offset (Char.chr value);
  Bytes.unsafe_to_string bytes

let () =
  (match Weave_core.tool_context (Error ()) with
  | Error (context, 1) ->
      require (context.Weave_core.tool = String.make 32 '\000') "missing tool sentinel";
      require (context.Weave_core.tool <> Weave_core.empty_digest)
        "missing tool is not SHA empty"
  | _ -> failwith "missing tool refusal");
  let context = Weave_core.initial_context (String.make 32 '\001') in
  for ordinal = 1 to 14 do
    let receipt =
      Weave_core.encode_receipt context ~result:1 ~ordinal ~status:2
        ~stdout_bytes:""
    in
    require (String.length receipt = 407) "receipt size";
    require (String.sub receipt 0 8 = "RUNEWR01") "receipt magic";
    require (byte receipt 330 = 1) "receipt refusal tag";
    require (u16 receipt 331 = ordinal) "receipt ordinal";
    require (u16 receipt 333 = 2) "receipt status"
  done;
  let payload =
    match Byte_chunk_materialize_v4.parse
            "(byte-chunk-materialize-v4 (literal (hex 01)))" with
    | Ok value -> Byte_chunk_materialize_v4.encode_ir4 value
    | Error message -> failwith message
  in
  let object_bytes = Weave_core.encode_object ~entry:"literal_one" ~payload in
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload object_bytes = Ok ())
    "valid object";
  for length = 0 to String.length object_bytes - 1 do
    require
      (Weave_core.validate_object ~entry:"literal_one" ~payload
         (String.sub object_bytes 0 length) <> Ok ())
      (Printf.sprintf "truncation accepted at byte %d" length)
  done;
  for trailing = 1 to 16 do
    require
      (Weave_core.validate_object ~entry:"literal_one" ~payload
         (object_bytes ^ String.make trailing '\000') = Error 14)
      (Printf.sprintf "trailing bytes accepted at length %d" trailing)
  done;
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload
       (mutate object_bytes 8 1) = Error 2)
    "object version ordinal";
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload
       (mutate object_bytes 12 (Char.code 'X')) = Error 3)
    "language ordinal";
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload
       (mutate object_bytes 20 (Char.code 'X')) = Error 4)
    "profile ordinal";
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload
       (mutate object_bytes 47 0) = Error 9)
    "profile digest ordinal";
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload
       (mutate object_bytes 81 (Char.code 'X')) = Error 5)
    "payload kind ordinal";
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload
       (mutate object_bytes 92 (Char.code 'X')) = Error 8)
    "entry ordinal";
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload
       (mutate object_bytes 103 1) = Error 10)
    "payload bound ordinal";
  require
    (Weave_core.validate_object ~entry:"literal_one" ~payload
       (object_bytes ^ "x") = Error 14)
    "trailing ordinal";
  require
    (Weave_core.classify_resources ~typed_ir_length:Int64.max_int
       ~payload_length:1L ~object_length:1L = Error 11)
    "arithmetic ordinal";
  require
    (Weave_core.classify_resources ~typed_ir_length:786781L
       ~payload_length:0L ~object_length:0L = Error 12)
    "work ordinal";
  require
    (Weave_core.classify_resource_totals ~work:0L ~memory:790877L = Error 13)
    "memory ordinal";
  print_endline "BCM4 Weave internal codec/refusal mutation matrix: PASS"
