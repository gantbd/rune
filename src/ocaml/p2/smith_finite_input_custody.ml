module Sexp = Sexplib0.Sexp

let authorized_law_sha256 = "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"
let max_law_bytes = 2 * 1024 * 1024
let max_ir_bytes = 4 * 1024 * 1024

let authorized_semantic_ir_ids =
  [ "66a213634320af1eba59ade6fc6466345bc91a19fb5f075a46bf8acb67fabe6c";
    "8e7a2968db6c157a2c9dcb3e9d3d9c28336a0a3647052c0ae01d4d9754ce68a8";
    "352710aa69d6e4e870b02c92311ce90f335d1499b571d98f9e6c89cb9910f713";
    "912523f97db4c2cd369da3d137374438759f6bd68c0fd0d57292e34484003768" ]

let fail reason =
  prerr_endline ("smith finite-input-custody: Refused " ^ reason);
  exit 2

let read_regular_bounded label limit path =
  try
    let before = Unix.lstat path in
    if before.Unix.st_kind <> Unix.S_REG then Error (label ^ " path is not a regular file")
    else
      let fd = Unix.openfile path [Unix.O_RDONLY; Unix.O_NONBLOCK] 0 in
      Fun.protect ~finally:(fun () -> Unix.close fd) (fun () ->
        let opened = Unix.fstat fd in
        if opened.Unix.st_kind <> Unix.S_REG
           || opened.Unix.st_dev <> before.Unix.st_dev
           || opened.Unix.st_ino <> before.Unix.st_ino then
          Error (label ^ " descriptor identity changed")
        else
          let buffer = Buffer.create 4096 and chunk = Bytes.create 4096 in
          let rec loop remaining =
            let requested = min (Bytes.length chunk) (remaining + 1) in
            match Unix.read fd chunk 0 requested with
            | 0 -> Ok (Buffer.contents buffer)
            | count when count > remaining -> Error (label ^ " exceeds bound")
            | count -> Buffer.add_subbytes buffer chunk 0 count; loop (remaining - count)
          in
          loop limit)
  with Unix.Unix_error (error, operation, _) ->
    Error (Printf.sprintf "%s %s: %s" label operation (Unix.error_message error))

let u16le n = String.init 2 (fun i -> Char.chr ((n lsr (8 * i)) land 0xff))
let u32le n =
  let n = Int64.of_int n in
  String.init 4 (fun i ->
    Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical n (8 * i)) 0xffL)))

let framed_id domain bytes =
  let framed = u16le (String.length domain) ^ domain ^ u16le 1 ^ "\001"
    ^ u32le (String.length bytes) ^ bytes in
  Finite_input_sha256.hex (Finite_input_sha256.digest framed)

let write_pair first_path first_bytes second_path second_bytes =
  let first = ref None and second = ref None in
  let first_created = ref false and second_created = ref false in
  let cleanup () =
    Option.iter close_out_noerr !second;
    Option.iter close_out_noerr !first;
    if !first_created then (try Sys.remove first_path with Sys_error _ -> ());
    if !second_created then (try Sys.remove second_path with Sys_error _ -> ())
  in
  try
    let a = open_out_gen [Open_wronly; Open_creat; Open_excl; Open_binary] 0o600 first_path in
    first := Some a; first_created := true;
    let b = open_out_gen [Open_wronly; Open_creat; Open_excl; Open_binary] 0o600 second_path in
    second := Some b; second_created := true;
    output_string a first_bytes; output_string b second_bytes;
    flush a; flush b; close_out a; first := None; close_out b; second := None;
    Ok ()
  with Sys_error message -> cleanup (); Error message

let report ~semantic_ir_id ~bytes =
  let raw = Finite_input_sha256.hex (Finite_input_sha256.digest bytes) in
  Printf.sprintf
    "{\n  \"schema\": \"smith-finite-input-custody-report-v1\",\n  \"operation\": \"recognize-roundtrip-hard-refuse\",\n  \"stage0LawDigest\": \"%s\",\n  \"semanticIrId\": \"%s\",\n  \"inputBytes\": %d,\n  \"inputRawSha256\": \"%s\",\n  \"roundtripBytes\": %d,\n  \"roundtripRawSha256\": \"%s\",\n  \"obligation\": \"finite-input-v1\",\n  \"projection\": {\n    \"kind\": \"Refused\",\n    \"reason\": \"UnsupportedSemantic\",\n    \"tag\": 16\n  }\n}\n"
    authorized_law_sha256 semantic_ir_id (String.length bytes) raw
    (String.length bytes) raw

type options = {
  law : string option;
  claimed_law : string option;
  claimed_ir : string option;
  ir : string option;
  roundtrip : string option;
  report : string option;
  hostile : bool;
}

let empty = { law=None; claimed_law=None; claimed_ir=None; ir=None;
              roundtrip=None; report=None; hostile=false }

let parse_options () =
  let argv = Sys.argv and count = Array.length Sys.argv in
  let rec loop i options =
    if i = count then options else
    let value () = if i + 1 >= count then fail "RequestMismatch" else argv.(i + 1) in
    match argv.(i) with
    | "--stage0-law" -> loop (i+2) { options with law=Some(value()) }
    | "--stage0-law-digest" -> loop (i+2) { options with claimed_law=Some(value()) }
    | "--semantic-ir-id" -> loop (i+2) { options with claimed_ir=Some(value()) }
    | "--ir" -> loop (i+2) { options with ir=Some(value()) }
    | "--roundtrip-output" -> loop (i+2) { options with roundtrip=Some(value()) }
    | "--report-output" -> loop (i+2) { options with report=Some(value()) }
    | "--projection-allowed" -> loop (i+1) { options with hostile=true }
    | "--expected-report" -> ignore(value()); loop (i+2) { options with hostile=true }
    | _ -> fail "RequestMismatch"
  in loop 1 empty

let map_codec_reason = function
  | "MissingRequiredEntry" -> "MissingRequiredEntry"
  | "CodecNoncanonical" -> "CodecNoncanonical"
  | "DuplicateDeclaration" -> "DuplicateDeclaration 19"
  | "UnsupportedSemantic" -> "UnsupportedSemantic 16"
  | "stream symbol type mismatch" | "transition symbol type mismatch" -> "TypeMismatch"
  | "noncanonical or out-of-range integer" -> "ArithmeticOverflow"
  | "finite-input IR cost witnesses mismatch" -> "ArithmeticOverflow"
  | _ -> "CodecMalformed"

let () =
  let options = parse_options () in
  let law_path, claimed_law, claimed_ir, ir_path, roundtrip_path, report_path =
    match options.law, options.claimed_law, options.claimed_ir, options.ir,
          options.roundtrip, options.report with
    | Some a,Some b,Some c,Some d,Some e,Some f -> a,b,c,d,e,f
    | _ -> fail "RequestMismatch"
  in
  let law = match read_regular_bounded "Stage0 law" max_law_bytes law_path with
    | Ok bytes -> bytes | Error _ -> fail "RequestMismatch" in
  let law_digest = Finite_input_sha256.hex (Finite_input_sha256.digest law) in
  if not (String.equal law_digest authorized_law_sha256
          && String.equal claimed_law authorized_law_sha256) then fail "RequestMismatch";
  if options.hostile then fail "UnsupportedSemantic 16";
  let ir = match read_regular_bounded "IR" max_ir_bytes ir_path with
    | Ok bytes -> bytes
    | Error message when String.equal message "IR exceeds bound" -> fail "BoundExceeded"
    | Error _ -> fail "RequestMismatch" in
  let semantic_ir_id = framed_id "rune-semantic-ir-v1" ir in
  let sexp = match Finite_input_ir.decode ir with
    | Ok value -> value | Error reason -> fail (map_codec_reason reason) in
  if not (String.equal claimed_ir semantic_ir_id
          && List.exists (String.equal semantic_ir_id) authorized_semantic_ir_ids) then
    fail "RequestMismatch";
  let roundtrip = Sexp.to_string sexp ^ "\n" in
  if not (String.equal ir roundtrip
          && String.equal semantic_ir_id (framed_id "rune-semantic-ir-v1" roundtrip)) then
    fail "CodecNoncanonical";
  let report_bytes = report ~semantic_ir_id ~bytes:roundtrip in
  (match write_pair roundtrip_path roundtrip report_path report_bytes with
   | Ok () -> () | Error _ -> fail "RequestMismatch");
  prerr_endline "smith finite-input-custody: Refused UnsupportedSemantic 16";
  exit 16
