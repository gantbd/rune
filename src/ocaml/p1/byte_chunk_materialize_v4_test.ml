module B = Byte_chunk_materialize_v4

let fail message = prerr_endline ("FAIL: " ^ message); exit 1
let check condition message = if not condition then fail message

let get_u64 bytes offset =
  let value = ref 0L in
  for index = 0 to 7 do
    value :=
      Int64.logor (Int64.shift_left !value 8)
        (Int64.of_int (Char.code bytes.[offset + index]))
  done;
  !value

let check_result label result channel code fact0 fact1 length =
  check (result.B.channel = channel) (label ^ ": channel");
  check (result.code = code) (label ^ ": code");
  check (result.fact0 = fact0) (label ^ ": fact0");
  check (result.fact1 = fact1) (label ^ ": fact1");
  check (String.length result.receipt = length) (label ^ ": receipt length");
  check (String.sub result.receipt 0 8 = "RBCMRC04") (label ^ ": RC4 magic");
  check (String.sub result.receipt 8 2 = "\000\004") (label ^ ": RC4 version");
  check (Char.code result.receipt.[74] =
    (match channel with B.Success -> 0 | B.Identity -> 1 | B.Range -> 2 | B.Refusal -> 3))
    (label ^ ": serialized channel");
  check (Char.code result.receipt.[75] = code) (label ^ ": serialized code");
  check (get_u64 result.receipt 76 = fact0) (label ^ ": serialized fact0");
  check (get_u64 result.receipt 84 = fact1) (label ^ ": serialized fact1");
  check (get_u64 result.receipt 92 = Int64.of_int (String.length result.output))
    (label ^ ": output length");
  check (String.sub result.receipt 100 (String.length result.output) = result.output)
    (label ^ ": output begins at byte 100");
  check (result.metrics.structural_phase_steps <= 16) (label ^ ": phase ceiling");
  check (result.metrics.output_memory = length) (label ^ ": memory accounting");
  check (result.metrics.phase_remaining = 0
         && result.metrics.payload_remaining = 0L
         && result.metrics.result_field_remaining = 0
         && result.metrics.terminal_count = 1)
    (label ^ ": halting measure")

let check_digests label result request binding =
  check
    (String.sub result.B.receipt 10 32 = Finite_input_sha256.digest request)
    (label ^ ": request digest");
  let expected_binding =
    match binding with
    | None -> String.make 32 '\000'
    | Some bytes -> Finite_input_sha256.digest bytes
  in
  check (String.sub result.receipt 42 32 = expected_binding)
    (label ^ ": binding digest")

let literal bytes = B.encode_request (B.ByteChunkMaterializeV4 (B.Literal bytes))

let resource ~digest ~resource_length ~offset ~requested_n =
  B.encode_request
    (B.ByteChunkMaterializeV4
       (B.Resource_slice { slice_digest = digest; resource_length; offset; requested_n }))

let set_byte bytes offset value =
  let copy = Bytes.of_string bytes in
  Bytes.set copy offset (Char.chr value);
  Bytes.unsafe_to_string copy

let () =
  check (B.typed_ir_tag = 0x42434d34l) "BCM4 typed IR tag";
  let literal_one_node = B.ByteChunkMaterializeV4 (B.Literal "\001") in
  let literal_one_ir4 = B.encode_ir4 literal_one_node in
  check
    (B.hex literal_one_ir4 = "5242434d49523034000442434d34000000000101")
    "literal one canonical IR4";
  check
    (B.hex (B.embedded_ir4 literal_one_ir4) =
       "000000145242434d49523034000442434d34000000000101")
    "literal one embedded IR4 length";
  check
    (B.hex (B.node_identity_v4 literal_one_ir4) =
       "9a0e35dad85524cd807b8b647aec1c2a228d36dcdde05c62446ccbc53c236370")
    "literal one NodeIdentityV4";
  (match B.request_of_ir4 literal_one_ir4 with
  | Ok request ->
      check (B.hex request = "5242434d525130340004000000000101")
        "IR4-derived RQ4"
  | Error message -> fail ("IR4-derived RQ4: " ^ message));
  check (Result.is_error (B.decode_ir4 (literal_one_ir4 ^ "\000")))
    "IR4 complete-input refusal";
  (match B.parse "(byte-chunk-materialize-v4 (literal (hex 00ff)))" with
  | Ok (B.ByteChunkMaterializeV4 (B.Literal "\000\255")) -> ()
  | _ -> fail "literal parser");
  check
    (Result.is_error (B.parse "(byte-chunk-materialize-v4 (literal (hex AA)))"))
    "uppercase literal refused";
  check
    (Result.is_error
       (B.parse
          "(byte-chunk-materialize-v4 (resource-slice (identity (sha256 00)) \
           (resource-length (u64 00)) (offset (u64 0)) (length (u64 0))))"))
    "noncanonical resource fields refused";

  let zero_request = literal "" in
  let zero = B.invoke ~request:zero_request ~binding:None in
  check_result "literal zero" zero B.Success 0 0L 4096L 100;
  check_digests "literal zero" zero zero_request None;
  let one = B.invoke ~request:(literal "x") ~binding:None in
  check_result "literal one" one B.Success 0 1L 4096L 101;
  check (one.output = "x" && one.metrics.payload_work = 2L) "literal one output/work";
  let max_bytes = String.make 4096 'm' in
  let maximum = B.invoke ~request:(literal max_bytes) ~binding:None in
  check_result "literal maximum" maximum B.Success 0 4096L 4096L 4196;
  check (maximum.metrics.payload_work = 4097L) "literal maximum work";
  let plus_one = B.invoke ~request:(literal (String.make 4097 'p')) ~binding:None in
  check_result "literal plus one" plus_one B.Refusal 1 4097L 4096L 100;

  let bad_magic = set_byte (literal "") 0 (Char.code 'X') in
  check_result "bad magic" (B.invoke ~request:bad_magic ~binding:None)
    B.Refusal 2 0L (Int64.of_int (Char.code 'X')) 100;
  check_result "partial version"
    (B.invoke ~request:("RBCMRQ04" ^ "\004") ~binding:None)
    B.Refusal 3 0x0400L 1L 100;
  check_result "missing tag"
    (B.invoke ~request:("RBCMRQ04" ^ "\000\004") ~binding:None)
    B.Refusal 4 256L 0L 100;
  check_result "short literal prefix"
    (B.invoke ~request:("RBCMRQ04" ^ "\000\004\000\000") ~binding:None)
    B.Refusal 5 4L 1L 100;
  check_result "forged literal ceiling"
    (B.invoke ~request:(literal (String.make 4098 'f')) ~binding:None)
    B.Refusal 6 4098L 4098L 100;
  let unsigned_u32 =
    literal "" |> fun request -> set_byte request 11 255
    |> fun request -> set_byte request 12 255
    |> fun request -> set_byte request 13 255
    |> fun request -> set_byte request 14 255
  in
  check_result "unsigned u32 requested length"
    (B.invoke ~request:unsigned_u32 ~binding:None)
    B.Refusal 6 0xffffffffL 0L 100;
  let literal_one = literal "t" in
  check_result "literal trailing"
    (B.invoke ~request:(literal_one ^ "z") ~binding:None)
    B.Refusal 7 16L 17L 100;

  let observed = "r" in
  let digest = Finite_input_sha256.digest observed in
  let rq = resource ~digest ~resource_length:1L ~offset:0L ~requested_n:1L in
  check_result "missing binding" (B.invoke ~request:rq ~binding:None)
    B.Identity 1 1L 0L 100;
  let bi =
    B.encode_binding ~slice_digest:digest ~resource_length:1L ~offset:0L
      ~requested_n:1L ~observed_slice:observed
  in
  let resource_success = B.invoke ~request:rq ~binding:(Some bi) in
  check_result "resource success" resource_success B.Success 0 1L 4096L 101;
  check_digests "resource success" resource_success rq (Some bi);
  check (resource_success.output = observed) "resource output";
  let bad_bi_magic = set_byte bi 7 (Char.code 'X') in
  check_result "descriptor magic witness"
    (B.invoke ~request:rq ~binding:(Some bad_bi_magic))
    B.Identity 2 1L 7L 100;
  let short_encoded_length = String.sub bi 0 68 in
  check_result "encoded length truncation witness"
    (B.invoke ~request:rq ~binding:(Some short_encoded_length))
    B.Identity 2 7L 2L 100;
  let no_observed = String.sub bi 0 70 in
  check_result "encoded versus observed length"
    (B.invoke ~request:rq ~binding:(Some no_observed))
    B.Identity 3 1L 0L 100;

  let rq_two = resource ~digest ~resource_length:2L ~offset:0L ~requested_n:2L in
  let bi_one_for_two =
    B.encode_binding ~slice_digest:digest ~resource_length:2L ~offset:0L
      ~requested_n:2L ~observed_slice:observed
  in
  check_result "observed versus requested length"
    (B.invoke ~request:rq_two ~binding:(Some bi_one_for_two))
    B.Identity 3 1L 2L 100;

  let other_digest = Finite_input_sha256.digest "q" in
  let digest_rq = resource ~digest:other_digest ~resource_length:1L ~offset:0L ~requested_n:1L in
  let digest_bi =
    B.encode_binding ~slice_digest:other_digest ~resource_length:1L ~offset:0L
      ~requested_n:1L ~observed_slice:observed
  in
  check_result "digest mismatch"
    (B.invoke ~request:digest_rq ~binding:(Some digest_bi))
    B.Identity 4 1L 0L 100;

  let maximum_u64 = Int64.minus_one in
  let overflow_rq =
    resource ~digest ~resource_length:maximum_u64 ~offset:maximum_u64 ~requested_n:1L
  in
  let overflow_bi =
    B.encode_binding ~slice_digest:digest ~resource_length:maximum_u64
      ~offset:maximum_u64 ~requested_n:1L ~observed_slice:observed
  in
  check_result "range overflow"
    (B.invoke ~request:overflow_rq ~binding:(Some overflow_bi))
    B.Range 1 maximum_u64 1L 100;
  let oob_rq = resource ~digest ~resource_length:0L ~offset:0L ~requested_n:1L in
  let oob_bi =
    B.encode_binding ~slice_digest:digest ~resource_length:0L ~offset:0L
      ~requested_n:1L ~observed_slice:observed
  in
  check_result "range out of bounds"
    (B.invoke ~request:oob_rq ~binding:(Some oob_bi))
    B.Range 2 1L 0L 100;

  let large_observed = String.make 4097 'b' in
  let large_digest = Finite_input_sha256.digest large_observed in
  let large_rq =
    resource ~digest:large_digest ~resource_length:4097L ~offset:0L ~requested_n:4097L
  in
  let large_bi =
    B.encode_binding ~slice_digest:large_digest ~resource_length:4097L ~offset:0L
      ~requested_n:4097L ~observed_slice:large_observed
  in
  check_result "resource bound exceeded"
    (B.invoke ~request:large_rq ~binding:(Some large_bi))
    B.Refusal 1 4097L 4096L 100;
  print_endline "byte-chunk-materialize-v4 OCaml reference: PASS"
