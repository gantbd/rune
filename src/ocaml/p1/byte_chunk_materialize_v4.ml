module Sexp = Sexplib0.Sexp

let typed_ir_tag = 0x42434d34l
let request_magic = "RBCMRQ04"
let binding_magic = "RBCMBI04"
let receipt_magic = "RBCMRC04"
let ir_magic = "RBCMIR04"
let version = 4
let zero32 = String.make 32 '\000'
let max_chunk = 4096L

type source =
  | Literal of string
  | Resource_slice of {
      slice_digest : string;
      resource_length : int64;
      offset : int64;
      requested_n : int64;
    }

type typed_ir = ByteChunkMaterializeV4 of source
type channel = Success | Identity | Range | Refusal

type metrics = {
  structural_phase_steps : int;
  payload_work : int64;
  output_memory : int;
  phase_remaining : int;
  payload_remaining : int64;
  result_field_remaining : int;
  terminal_count : int;
}

type result = {
  receipt : string;
  channel : channel;
  code : int;
  fact0 : int64;
  fact1 : int64;
  output : string;
  metrics : metrics;
}

let hex bytes =
  let digits = "0123456789abcdef" in
  String.init (2 * String.length bytes) (fun index ->
      let byte = Char.code bytes.[index / 2] in
      digits.[if index mod 2 = 0 then byte lsr 4 else byte land 15])

let of_hex text =
  let digit = function
    | '0' .. '9' as c -> Some (Char.code c - Char.code '0')
    | 'a' .. 'f' as c -> Some (Char.code c - Char.code 'a' + 10)
    | _ -> None
  in
  if String.length text mod 2 <> 0 then Error "hex must have even length"
  else
    let output = Bytes.create (String.length text / 2) in
    let rec loop index =
      if index = Bytes.length output then Ok (Bytes.unsafe_to_string output)
      else
        match (digit text.[2 * index], digit text.[(2 * index) + 1]) with
        | Some high, Some low ->
            Bytes.set output index (Char.chr ((high lsl 4) lor low));
            loop (index + 1)
        | _ -> Error "hex must be lowercase hexadecimal"
    in
    loop 0

let canonical_u64 text =
  let maximum = "18446744073709551615" in
  let length = String.length text in
  if length = 0 || (length > 1 && text.[0] = '0')
     || not (String.for_all (function '0' .. '9' -> true | _ -> false) text)
     || length > String.length maximum
     || (length = String.length maximum && String.compare text maximum > 0)
  then None
  else
    Some
      (String.fold_left
         (fun value digit ->
           Int64.add (Int64.mul value 10L)
             (Int64.of_int (Char.code digit - Char.code '0')))
         0L text)

let parse text =
  let atom = function Sexp.Atom value -> Some value | _ -> None in
  match Parsexp.Single.parse_string text with
  | Error error -> Error (Parsexp.Parse_error.message error)
  | Ok
      (Sexp.List
        [ Sexp.Atom "byte-chunk-materialize-v4";
          Sexp.List [ Sexp.Atom "literal"; Sexp.List [ Sexp.Atom "hex"; value ] ] ]) ->
      (match atom value with
      | None -> Error "literal hex must be an atom"
      | Some encoded ->
          (match of_hex encoded with
          | Error message -> Error message
          | Ok bytes when String.length bytes > 4097 ->
              Error "literal exceeds the admitted 4097-byte request ceiling"
          | Ok bytes -> Ok (ByteChunkMaterializeV4 (Literal bytes))))
  | Ok
      (Sexp.List
        [ Sexp.Atom "byte-chunk-materialize-v4";
          Sexp.List
            [ Sexp.Atom "resource-slice";
              Sexp.List
                [ Sexp.Atom "identity";
                  Sexp.List [ Sexp.Atom "sha256"; digest ] ];
              Sexp.List [ Sexp.Atom "resource-length"; Sexp.List [ Sexp.Atom "u64"; resource_length ] ];
              Sexp.List [ Sexp.Atom "offset"; Sexp.List [ Sexp.Atom "u64"; offset ] ];
              Sexp.List [ Sexp.Atom "length"; Sexp.List [ Sexp.Atom "u64"; requested_n ] ] ] ]) ->
      (match (atom digest, atom resource_length, atom offset, atom requested_n) with
      | Some digest, Some resource_length, Some offset, Some requested_n ->
          (match of_hex digest with
          | Error message -> Error message
          | Ok digest when String.length digest <> 32 ->
              Error "sha256 identity must contain exactly 32 bytes"
          | Ok digest ->
              (match
                 (canonical_u64 resource_length, canonical_u64 offset,
                  canonical_u64 requested_n)
               with
              | Some resource_length, Some offset, Some requested_n ->
                  Ok
                    (ByteChunkMaterializeV4
                       (Resource_slice
                          { slice_digest = digest; resource_length; offset;
                            requested_n }))
              | _ -> Error "u64 fields must be canonical unsigned decimal"))
      | _ -> Error "resource-slice fields must be atoms")
  | Ok _ -> Error "expected exactly one byte-chunk-materialize-v4 form"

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

let u64_bytes value =
  let buffer = Buffer.create 8 in
  add_u64 buffer value;
  Buffer.contents buffer

let encode_request (ByteChunkMaterializeV4 source) =
  let buffer = Buffer.create 80 in
  Buffer.add_string buffer request_magic;
  add_u16 buffer version;
  (match source with
  | Literal bytes ->
      add_u8 buffer 0;
      add_u32 buffer (Int32.of_int (String.length bytes));
      Buffer.add_string buffer bytes
  | Resource_slice { slice_digest; resource_length; offset; requested_n } ->
      add_u8 buffer 1;
      Buffer.add_string buffer slice_digest;
      add_u64 buffer resource_length;
      add_u64 buffer offset;
      add_u64 buffer requested_n);
  Buffer.contents buffer

let encode_ir4 (ByteChunkMaterializeV4 source) =
  let buffer = Buffer.create 84 in
  Buffer.add_string buffer ir_magic;
  add_u16 buffer version;
  add_u32 buffer typed_ir_tag;
  (match source with
  | Literal bytes ->
      add_u8 buffer 0;
      add_u32 buffer (Int32.of_int (String.length bytes));
      Buffer.add_string buffer bytes
  | Resource_slice { slice_digest; resource_length; offset; requested_n } ->
      add_u8 buffer 1;
      Buffer.add_string buffer slice_digest;
      add_u64 buffer resource_length;
      add_u64 buffer offset;
      add_u64 buffer requested_n);
  Buffer.contents buffer

let encode_binding ~slice_digest ~resource_length ~offset ~requested_n
    ~observed_slice =
  let buffer = Buffer.create (70 + String.length observed_slice) in
  Buffer.add_string buffer binding_magic;
  add_u16 buffer version;
  Buffer.add_string buffer slice_digest;
  add_u64 buffer resource_length;
  add_u64 buffer offset;
  add_u64 buffer requested_n;
  add_u32 buffer (Int32.of_int (String.length observed_slice));
  Buffer.add_string buffer observed_slice;
  Buffer.contents buffer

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

let get_u64 bytes offset =
  let value = ref 0L in
  for index = 0 to 7 do
    value :=
      Int64.logor (Int64.shift_left !value 8)
        (Int64.of_int (Char.code bytes.[offset + index]))
  done;
  !value

let decode_ir4 bytes =
  if String.length bytes < 15 then Error "IR4 truncated"
  else if String.sub bytes 0 8 <> ir_magic then Error "IR4 bad magic"
  else if get_u16 bytes 8 <> version then Error "IR4 unsupported version"
  else if get_u32 bytes 10 <> typed_ir_tag then Error "IR4 wrong typed tag"
  else
    match Char.code bytes.[14] with
    | 0 ->
        if String.length bytes < 19 then Error "IR4 literal length truncated"
        else
          let length =
            Int64.logand (Int64.of_int32 (get_u32 bytes 15)) 0xffffffffL
          in
          if Int64.compare length 4097L > 0 then Error "IR4 literal exceeds 4097 bytes"
          else
            let length = Int64.to_int length in
            if String.length bytes <> 19 + length then
              Error "IR4 literal length or trailing bytes"
            else
              Ok
                (ByteChunkMaterializeV4
                   (Literal (String.sub bytes 19 length)))
    | 1 ->
        if String.length bytes <> 71 then Error "IR4 resource length or trailing bytes"
        else
          Ok
            (ByteChunkMaterializeV4
               (Resource_slice
                  { slice_digest = String.sub bytes 15 32;
                    resource_length = get_u64 bytes 47;
                    offset = get_u64 bytes 55;
                    requested_n = get_u64 bytes 63 }))
    | _ -> Error "IR4 unknown source tag"

let node_identity_v4 ir4 = Finite_input_sha256.digest ir4

let embedded_ir4 ir4 =
  let buffer = Buffer.create (4 + String.length ir4) in
  add_u32 buffer (Int32.of_int (String.length ir4));
  Buffer.add_string buffer ir4;
  Buffer.contents buffer

let request_of_ir4 ir4 =
  match decode_ir4 ir4 with
  | Error _ as error -> error
  | Ok _ ->
      let buffer = Buffer.create (String.length ir4 - 3) in
      Buffer.add_string buffer request_magic;
      add_u16 buffer version;
      Buffer.add_substring buffer ir4 14 (String.length ir4 - 14);
      Ok (Buffer.contents buffer)

let ir4_of_lowered_domain_ir ~entry text =
  let open Sexp in
  let lowered =
    match Parsexp.Single.parse_string text with
    | Error error -> Error ("typed domain IR malformed: " ^ Parsexp.Parse_error.message error)
    | Ok (List (Atom "domain" :: Atom _ :: clauses)) ->
        let functions =
          List.filter_map
            (function List (Atom "functions" :: functions) -> Some functions | _ -> None)
            clauses
          |> List.concat
        in
        let matches =
          List.filter
            (function
              | List
                  [ Atom "function"; Atom name; List [ Atom "args" ];
                    List [ Atom "returns"; Atom "ByteChunkMaterializeResultV4" ];
                    List
                      [ Atom "body";
                        List
                          [ Atom "domain-expr"; Atom "ByteChunkMaterializeV4";
                            List [ Atom "static-type"; Atom "ByteChunkMaterializeResultV4" ];
                            List [ Atom "embedded-ir4"; List [ Atom "hex"; Atom _ ] ];
                            List [ Atom "node-identity-v4"; List [ Atom "sha256"; Atom _ ] ] ] ] ] ->
                  name = entry
              | _ -> false)
            functions
        in
        (match matches with
        | [ List
              [ _; _; _; _;
                List
                  [ _;
                    List
                      [ _; _; _;
                        List [ _; List [ _; Atom embedded_hex ] ];
                        List [ _; List [ _; Atom identity_hex ] ] ] ] ] ] ->
            (match (of_hex embedded_hex, of_hex identity_hex) with
            | Ok embedded, Ok identity when String.length embedded >= 4 ->
                let declared =
                  Int64.logand (Int64.of_int32 (get_u32 embedded 0)) 0xffffffffL
                in
                let ir4 = String.sub embedded 4 (String.length embedded - 4) in
                if declared <> Int64.of_int (String.length ir4) then
                  Error "typed domain IR4 embedded length mismatch"
                else if identity <> node_identity_v4 ir4 then
                  Error "typed domain NodeIdentityV4 mismatch"
                else
                  (match decode_ir4 ir4 with
                  | Error _ as error -> error
                  | Ok _ -> Ok ir4)
            | _ -> Error "typed domain IR4 hex fields malformed")
        | [] -> Error "entry is absent, nonzero-argument, wrongly typed, or not BCM4"
        | _ -> Error "entry is not unique")
    | Ok _ -> Error "typed domain IR must contain one domain"
  in
  lowered

let request_of_lowered_domain_ir ~entry text =
  match ir4_of_lowered_domain_ir ~entry text with
  | Error _ as error -> error
  | Ok ir4 ->
      (match decode_ir4 ir4 with
      | Error _ as error -> error
      | Ok (ByteChunkMaterializeV4 source) ->
          (match request_of_ir4 ir4 with
          | Error _ as error -> error
          | Ok request ->
              Ok
                (request,
                 match source with Literal _ -> `Literal | Resource_slice _ -> `Resource)))

let unsigned_compare left right =
  Int64.compare (Int64.logxor left Int64.min_int)
    (Int64.logxor right Int64.min_int)

type decoded_request =
  | Decoded_literal of string * int64
  | Decoded_resource of string * int64 * int64 * int64

type early = {
  code : int;
  fact0 : int64;
  fact1 : int64;
  steps : int;
  work : int64;
}

let early ?(work = 1L) code fact0 fact1 steps =
  Error { code; fact0; fact1; steps; work }

let first_magic_mismatch expected presented =
  let rec loop index =
    if index = String.length expected then None
    else if index >= String.length presented then Some (index, 256)
    else if presented.[index] <> expected.[index] then
      Some (index, Char.code presented.[index])
    else loop (index + 1)
  in
  loop 0

let decode_request bytes =
  match first_magic_mismatch request_magic bytes with
  | Some (index, observed) ->
      early 2 (Int64.of_int index) (Int64.of_int observed) 1
  | None ->
      let available_version = min 2 (max 0 (String.length bytes - 8)) in
      let observed_version =
        match available_version with
        | 0 -> 0
        | 1 -> Char.code bytes.[8] lsl 8
        | _ -> get_u16 bytes 8
      in
      if available_version <> 2 || observed_version <> version then
        early 3 (Int64.of_int observed_version) (Int64.of_int available_version) 2
      else if String.length bytes < 11 then
        early 4 256L 0L 3
      else
        match Char.code bytes.[10] with
        | 0 ->
            let available = String.length bytes - 11 in
            if available < 4 then
              early 5 4L (Int64.of_int available) 4
            else
              let requested =
                Int64.logand (Int64.of_int32 (get_u32 bytes 11)) 0xffffffffL
              in
              let payload_available = available - 4 in
              if Int64.compare requested 4097L > 0
                 || Int64.compare (Int64.of_int payload_available) requested < 0
              then
                early ~work:(Int64.add (Int64.of_int payload_available) 1L)
                  6 requested (Int64.of_int payload_available) 5
              else
                let count = Int64.to_int requested in
                if payload_available > count then
                  early ~work:(Int64.add requested 1L) 7
                    (Int64.add 15L requested)
                    (Int64.of_int (String.length bytes)) 6
                else Ok (Decoded_literal (String.sub bytes 15 count, requested), 6)
        | 1 ->
            let available = String.length bytes - 11 in
            if available < 56 then
              early 5 56L (Int64.of_int available) 4
            else if available > 56 then
              early 7 67L (Int64.of_int (String.length bytes)) 5
            else
              Ok
                ( Decoded_resource
                    (String.sub bytes 11 32, get_u64 bytes 43, get_u64 bytes 51,
                     get_u64 bytes 59),
                  5 )
        | observed ->
            early 4 (Int64.of_int observed) 0L 3

let first_field_difference ~presented ~offset ~expected =
  let rec loop index =
    if index = String.length expected then None
    else if offset + index >= String.length presented then Some index
    else if presented.[offset + index] <> expected.[index] then Some index
    else loop (index + 1)
  in
  loop 0

let descriptor_mismatch binding digest resource_length offset requested_n =
  let fields =
    [ (1, 0, binding_magic); (2, 8, "\000\004"); (3, 10, digest);
      (4, 42, u64_bytes resource_length); (5, 50, u64_bytes offset);
      (6, 58, u64_bytes requested_n) ]
  in
  let rec check = function
    | [] ->
        if String.length binding < 70 then Some (7, max 0 (String.length binding - 66))
        else None
    | (ordinal, field_offset, expected) :: rest ->
        (match first_field_difference ~presented:binding ~offset:field_offset ~expected with
        | Some index -> Some (ordinal, index)
        | None -> check rest)
  in
  check fields

let channel_number = function Success -> 0 | Identity -> 1 | Range -> 2 | Refusal -> 3

let make_result ~request ~binding ~channel ~code ~fact0 ~fact1 ~output ~steps
    ~payload_work =
  let request_digest = Finite_input_sha256.digest request in
  let binding_digest =
    match binding with None -> zero32 | Some bytes -> Finite_input_sha256.digest bytes
  in
  let output_length = String.length output in
  let buffer = Buffer.create (100 + output_length) in
  Buffer.add_string buffer receipt_magic;
  add_u16 buffer version;
  Buffer.add_string buffer request_digest;
  Buffer.add_string buffer binding_digest;
  add_u8 buffer (channel_number channel);
  add_u8 buffer code;
  add_u64 buffer fact0;
  add_u64 buffer fact1;
  add_u64 buffer (Int64.of_int output_length);
  Buffer.add_string buffer output;
  let receipt = Buffer.contents buffer in
  { receipt; channel; code; fact0; fact1; output;
    metrics =
      { structural_phase_steps = steps; payload_work;
        output_memory = String.length receipt; phase_remaining = 0;
        payload_remaining = 0L; result_field_remaining = 0; terminal_count = 1 } }

let invoke ~request ~binding =
  let finish ?(work = 1L) channel code fact0 fact1 output steps =
    make_result ~request ~binding ~channel ~code ~fact0 ~fact1 ~output ~steps
      ~payload_work:work
  in
  match decode_request request with
  | Error refusal ->
      finish ~work:refusal.work Refusal refusal.code refusal.fact0 refusal.fact1 ""
        refusal.steps
  | Ok (Decoded_literal (bytes, requested_n), steps) ->
      if unsigned_compare requested_n max_chunk > 0 then
        finish ~work:(Int64.add requested_n 1L) Refusal 1 requested_n max_chunk
          "" (steps + 1)
      else
        finish ~work:(Int64.add requested_n 1L) Success 0 requested_n max_chunk
          bytes (steps + 2)
  | Ok
      (Decoded_resource (slice_digest, resource_length, offset, requested_n), steps) ->
      (match binding with
      | None -> finish Identity 1 requested_n 0L "" (steps + 1)
      | Some binding_bytes ->
          (match
             descriptor_mismatch binding_bytes slice_digest resource_length offset
               requested_n
           with
          | Some (ordinal, index) ->
              finish Identity 2 (Int64.of_int ordinal) (Int64.of_int index) ""
                (steps + 2)
          | None ->
              let encoded_length =
                Int64.logand
                  (Int64.of_int32 (get_u32 binding_bytes 66)) 0xffffffffL
              in
              let observed = String.sub binding_bytes 70 (String.length binding_bytes - 70) in
              let actual_length = Int64.of_int (String.length observed) in
              if encoded_length <> actual_length then
                finish Identity 3 encoded_length actual_length "" (steps + 3)
              else if actual_length <> requested_n then
                finish Identity 3 actual_length requested_n "" (steps + 3)
              else if Finite_input_sha256.digest observed <> slice_digest then
                finish ~work:(Int64.add actual_length 1L) Identity 4 requested_n 0L ""
                  (steps + 4)
              else
                let checked_end = Int64.add offset requested_n in
                if unsigned_compare checked_end offset < 0 then
                  finish ~work:(Int64.add actual_length 1L) Range 1 offset requested_n ""
                    (steps + 5)
                else if unsigned_compare checked_end resource_length > 0 then
                  finish ~work:(Int64.add actual_length 1L) Range 2 checked_end
                    resource_length "" (steps + 6)
                else if unsigned_compare requested_n max_chunk > 0 then
                  finish ~work:(Int64.add actual_length 1L) Refusal 1 requested_n
                    max_chunk "" (steps + 7)
                else
                  finish ~work:(Int64.add requested_n 1L) Success 0 requested_n
                    max_chunk observed (steps + 8)))
