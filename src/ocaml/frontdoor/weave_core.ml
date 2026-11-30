let object_magic = "RUNEFAB1"
let receipt_magic = "RUNEWR01"
let profile_id = "byte-chunk-materialize-v4"
let profile_version = 4
let profile_digest_hex =
  "a0613654478a9658b02fd1404dcb8b145949f1f49823e90d98e57f46e82cf720"
let lifecycle_digest_hex =
  "c91d42783c75884b668792f2b3be931617d1dd79d79c86bd3e96cc37a5d2c19d"
let max_input = 262144
let max_object = 262492
let max_path = 4096
let work_ceiling = 786781L
let memory_ceiling = 790876L

let digest = Finite_input_sha256.digest
let zero_digest = String.make 32 '\000'

let digest_of_hex value =
  match Byte_chunk_materialize_v4.of_hex value with
  | Ok bytes when String.length bytes = 32 -> bytes
  | _ -> invalid_arg "invalid frozen digest"

let empty_digest = digest ""
let profile_digest = digest_of_hex profile_digest_hex
let lifecycle_digest = digest_of_hex lifecycle_digest_hex

let add_u8 buffer value = Buffer.add_char buffer (Char.chr value)

let add_u16 buffer value =
  add_u8 buffer ((value lsr 8) land 0xff);
  add_u8 buffer (value land 0xff)

let add_u32 buffer value =
  for shift = 3 downto 0 do
    add_u8 buffer
      (Int32.to_int
         (Int32.logand (Int32.shift_right_logical value (8 * shift)) 0xffl))
  done

let add_u64 buffer value =
  for shift = 7 downto 0 do
    add_u8 buffer
      (Int64.to_int
         (Int64.logand (Int64.shift_right_logical value (8 * shift)) 0xffL))
  done

let get_u16 bytes offset =
  (Char.code bytes.[offset] lsl 8) lor Char.code bytes.[offset + 1]

let get_u32 bytes offset =
  let value = ref 0l in
  for index = 0 to 3 do
    value :=
      Int32.logor (Int32.shift_left !value 8)
        (Int32.of_int (Char.code bytes.[offset + index]))
  done;
  !value

let add_identifier buffer value =
  add_u16 buffer (String.length value);
  Buffer.add_string buffer value

let valid_identifier ?(entry = false) value =
  let length = String.length value in
  length >= 1 && length <= 64
  && String.for_all
       (function
         | 'a' .. 'z' | '0' .. '9' | '-' -> true
         | '_' when entry -> true
         | _ -> false)
       value

let read_file ?maximum path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () ->
      let length = in_channel_length channel in
      (match maximum with
      | Some bound when length > bound -> Error `Bound
      | _ -> Ok (really_input_string channel length)))

let executable_digest () =
  let path = Unix.realpath Sys.executable_name in
  match read_file path with
  | Ok bytes -> Ok (digest bytes)
  | Error `Bound -> assert false
  | exception _ -> Error ()

type command = {
  entry : string;
  typed_ir : string;
  destination : string;
}

let parse_command = function
  | [ "--profile"; profile; "--entry"; entry; "-o"; path; typed_ir ] ->
      if profile <> profile_id then Error 4
      else if path = "" || path = "-" || String.length path > max_path then Error 1
      else Ok { entry; typed_ir; destination = path }
  | _ -> Error 1

let preflight_destination path =
  let directory = Filename.dirname path in
  if
    Sys.file_exists path || not (Sys.file_exists directory)
    || not (Sys.is_directory directory)
  then Error ()
  else Ok ()

let canonical_typed_ir bytes =
  match Parsexp.Single.parse_string bytes with
  | Error _ -> Error ()
  | Ok value ->
      let canonical = Sexplib0.Sexp.to_string_hum value ^ "\n" in
      if String.equal bytes canonical then Ok () else Error ()

let encode_object ~entry ~payload =
  let buffer = Buffer.create (256 + String.length payload) in
  Buffer.add_string buffer object_magic;
  add_u16 buffer 1;
  add_identifier buffer "rune";
  add_u16 buffer 1;
  add_identifier buffer profile_id;
  add_u16 buffer profile_version;
  Buffer.add_string buffer profile_digest;
  add_identifier buffer "bcm4-ir";
  add_u16 buffer 4;
  add_identifier buffer entry;
  add_u32 buffer (Int32.of_int (String.length payload));
  Buffer.add_string buffer (digest payload);
  Buffer.add_string buffer payload;
  Buffer.contents buffer

let decode_identifier ?(entry = false) bytes offset =
  if offset + 2 > String.length bytes then Error ()
  else
    let length = get_u16 bytes offset in
    if length < 1 || length > 64 || offset + 2 + length > String.length bytes then
      Error ()
    else
      let value = String.sub bytes (offset + 2) length in
      if not (valid_identifier ~entry value) then Error ()
      else Ok (value, offset + 2 + length)

let inspect_object bytes =
  let ( let* ) result f = match result with Ok value -> f value | Error ordinal -> Error ordinal in
  if String.length bytes > max_object || String.length bytes < 8 + 2 then Error 2
  else if String.sub bytes 0 8 <> object_magic || get_u16 bytes 8 <> 1 then Error 2
  else
    let* language, offset =
      match decode_identifier bytes 10 with Ok value -> Ok value | Error () -> Error 3
    in
    if language <> "rune" || offset + 2 > String.length bytes
       || get_u16 bytes offset <> 1
    then Error 3
    else
      let* profile, offset =
        match decode_identifier bytes (offset + 2) with
        | Ok value -> Ok value
        | Error () -> Error 4
      in
      if profile <> profile_id || offset + 2 + 32 > String.length bytes
         || get_u16 bytes offset <> profile_version
      then Error 4
      else if String.sub bytes (offset + 2) 32 <> profile_digest then Error 9
      else
        let* kind, offset =
          match decode_identifier bytes (offset + 34) with
          | Ok value -> Ok value
          | Error () -> Error 5
        in
        if kind <> "bcm4-ir" || offset + 2 > String.length bytes
           || get_u16 bytes offset <> 4
        then Error 5
        else
          let* decoded_entry, offset =
            match decode_identifier ~entry:true bytes (offset + 2) with
            | Ok value -> Ok value
            | Error () -> Error 8
          in
          if offset + 4 + 32 > String.length bytes then Error 14
          else
            let length =
              Int64.logand (Int64.of_int32 (get_u32 bytes offset)) 0xffffffffL
            in
            let payload_offset = offset + 4 + 32 in
            if Int64.compare length (Int64.of_int max_input) > 0 then Error 10
            else
              let length = Int64.to_int length in
              if payload_offset + length <> String.length bytes then Error 14
              else
                let payload = String.sub bytes payload_offset length in
                if String.sub bytes (offset + 4) 32 <> digest payload then Error 14
                else
                  (match Byte_chunk_materialize_v4.decode_ir4 payload with
                  | Ok typed_ir -> Ok (decoded_entry, payload, typed_ir)
                  | Error _ -> Error 5)

let validate_object ~entry ~payload bytes =
  match inspect_object bytes with
  | Error ordinal -> Error ordinal
  | Ok (decoded_entry, _, _) when decoded_entry <> entry -> Error 8
  | Ok (_, decoded_payload, _) when decoded_payload <> payload -> Error 14
  | Ok _ -> Ok ()

let checked_add left right =
  if Int64.compare left 0L < 0 || Int64.compare right 0L < 0
     || Int64.compare left (Int64.sub Int64.max_int right) > 0
  then Error 11
  else Ok (Int64.add left right)

let classify_resource_totals ~work ~memory =
  if Int64.compare work work_ceiling > 0 then Error 12
  else if Int64.compare memory memory_ceiling > 0 then Error 13
  else Ok (work, memory)

let classify_resources ~typed_ir_length ~payload_length ~object_length =
  let ( let* ) result f = match result with Ok value -> f value | Error ordinal -> Error ordinal in
  let* work = checked_add typed_ir_length payload_length in
  let* work = checked_add work object_length in
  let* work = checked_add work 1L in
  let* memory = checked_add typed_ir_length payload_length in
  let* memory = checked_add memory object_length in
  let* memory = checked_add memory 4096L in
  classify_resource_totals ~work ~memory

let atomic_publish path bytes =
  let directory = Filename.dirname path in
  let temporary = Filename.temp_file ~temp_dir:directory ".rune-weave-" ".tmp" in
  let cleanup () = try Sys.remove temporary with _ -> () in
  Fun.protect ~finally:cleanup (fun () ->
      let fd = Unix.openfile temporary [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
      let rec write offset =
        if offset < String.length bytes then
          let count = Unix.write_substring fd bytes offset (String.length bytes - offset) in
          if count = 0 then raise End_of_file else write (offset + count)
      in
      (try
         write 0;
         Unix.fsync fd;
         Unix.close fd
       with error ->
         Unix.close fd;
         raise error);
      Unix.link temporary path)

type receipt_context = {
  tool : string;
  profile : string;
  source : string;
  typed_ir : string;
  payload : string;
  fabric : string;
  work_used : int64;
  memory_used : int64;
}

let initial_context tool =
  { tool; profile = profile_digest; source = empty_digest; typed_ir = empty_digest; payload = empty_digest;
    fabric = empty_digest; work_used = 0L; memory_used = 0L }

let tool_context = function
  | Ok tool -> Ok (initial_context tool)
  | Error () -> Error (initial_context zero_digest, 1)

let encode_receipt context ~result ~ordinal ~status ~stdout_bytes =
  let buffer = Buffer.create 407 in
  Buffer.add_string buffer receipt_magic;
  add_u16 buffer 1;
  List.iter (Buffer.add_string buffer)
    [ context.tool; empty_digest; empty_digest; context.source; context.typed_ir;
      lifecycle_digest; context.profile; context.payload; context.fabric ];
  add_u64 buffer work_ceiling;
  add_u64 buffer context.work_used;
  add_u64 buffer memory_ceiling;
  add_u64 buffer context.memory_used;
  add_u8 buffer result;
  add_u16 buffer ordinal;
  add_u16 buffer status;
  add_u32 buffer (Int32.of_int (String.length stdout_bytes));
  Buffer.add_string buffer (digest stdout_bytes);
  add_u32 buffer 0l;
  Buffer.add_string buffer empty_digest;
  let receipt = Buffer.contents buffer in
  assert (String.length receipt = 407);
  receipt

type settlement = { status : int; stdout_bytes : string; stderr_bytes : string }
exception Settled of settlement

let settle context ~result ~ordinal ~status ~stdout_bytes =
  raise
    (Settled
       { status; stdout_bytes;
         stderr_bytes =
           encode_receipt context ~result ~ordinal ~status ~stdout_bytes })

let execute arguments =
  try
    let tool = tool_context (executable_digest ()) in
    let context =
      ref (match tool with Ok context | Error (context, _) -> context)
    in
    let refuse ordinal = settle !context ~result:1 ~ordinal ~status:2 ~stdout_bytes:"" in
    (match tool with Ok _ -> () | Error (_, ordinal) -> refuse ordinal);
    match parse_command arguments with
  | Error ordinal -> refuse ordinal
  | Ok command ->
      if preflight_destination command.destination <> Ok () then refuse 1;
      if not (valid_identifier ~entry:true command.entry) then refuse 8;
      let typed_ir =
        match read_file ~maximum:max_input command.typed_ir with
        | Ok bytes -> bytes
        | Error `Bound -> refuse 10
        | exception _ -> refuse 1
      in
      if canonical_typed_ir typed_ir <> Ok () then refuse 6;
      context := { !context with typed_ir = digest typed_ir };
      let payload =
        match Byte_chunk_materialize_v4.ir4_of_lowered_domain_ir
                ~entry:command.entry typed_ir with
        | Ok bytes -> bytes
        | Error message when String.length message >= 5
                             && String.sub message 0 5 = "entry" -> refuse 7
        | Error message when String.length message >= 25
                             && String.sub message 0 25 = "typed domain IR malformed" ->
            refuse 6
        | Error ("IR4 bad magic" | "IR4 unsupported version"
                | "IR4 wrong typed tag" | "IR4 unknown source tag") ->
            refuse 5
        | Error _ -> refuse 8
      in
      if String.length payload > max_input then refuse 10;
      context := { !context with payload = digest payload };
      let object_bytes = encode_object ~entry:command.entry ~payload in
      if String.length object_bytes > max_object then refuse 10;
      (match validate_object ~entry:command.entry ~payload object_bytes with
      | Ok () -> ()
      | Error ordinal -> refuse ordinal);
      let work, memory =
        match
          classify_resources
            ~typed_ir_length:(Int64.of_int (String.length typed_ir))
            ~payload_length:(Int64.of_int (String.length payload))
            ~object_length:(Int64.of_int (String.length object_bytes))
        with
        | Ok values -> values
        | Error ordinal -> refuse ordinal
      in
      context :=
        { !context with fabric = digest object_bytes; work_used = work;
          memory_used = memory };
      (try atomic_publish command.destination object_bytes with _ -> refuse 1);
      settle !context ~result:0 ~ordinal:0 ~status:0 ~stdout_bytes:""
  with Settled result -> result

let run arguments =
  let result = execute arguments in
  output_string stdout result.stdout_bytes;
  output_string stderr result.stderr_bytes;
  flush stdout;
  flush stderr;
  exit result.status
