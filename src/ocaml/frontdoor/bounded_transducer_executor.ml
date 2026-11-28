let digest = Finite_input_sha256.digest

type refusal = { ordinal : int; detail : int; row : int; expected : int64; actual : int64 }
exception Refuse of refusal

let refuse ?(row = 0xffff) ?(expected = 0L) ?(actual = 0L) ordinal detail =
  raise (Refuse { ordinal; detail; row; expected; actual })

let u8 s o = Char.code s.[o]
let u16 s o = (u8 s o lsl 8) lor u8 s (o + 1)
let u32 s o =
  let v = ref 0L in
  for i = 0 to 3 do v := Int64.logor (Int64.shift_left !v 8) (Int64.of_int (u8 s (o + i))) done;
  !v
let u64 s o =
  let v = ref 0L in
  for i = 0 to 7 do v := Int64.logor (Int64.shift_left !v 8) (Int64.of_int (u8 s (o + i))) done;
  !v
let int32 s o = Int64.to_int (u32 s o)
let zeros s o n =
  let rec loop i = i = n || (s.[o + i] = '\000' && loop (i + 1)) in
  loop 0

type scalar = { typ : int; kind : int; left : int; right : int; literal : int64;
                minimum : int64; maximum : int64 }
type span = { kind : int; a : int; b : int; source_offset : int; length_row : int;
              constant_offset : int; exact_length : int; result_sha : string }
type hash_row = { id : int; source_kind : int; offset_row : int; length_row : int;
                  required : int; forbidden : int; result_id : int; zero_digest : string }
type write_row = { ordinal : int; destination_row : int; length_row : int;
                   source_kind : int; phase : int; source_id : int }
type verify_row = { ordinal : int; kind : int; dependency : int;
                    offset_row : int; length_row : int; certificate : string }
type object_v2 = { bytes : string; object_sha : string; constants : string;
                   scalars : scalar array; spans : span array; hashes : hash_row array;
                   writes : write_row array; verifies : verify_row array; artifact_length : int;
                   minimum_input : int; maximum_input : int }

let checked_range s o n = o >= 0 && n >= 0 && o <= String.length s - n
let sub s o n = if checked_range s o n then String.sub s o n else refuse 2 1

let decode bytes =
  try
    if String.length bytes < 264 || sub bytes 0 8 <> "RUNETX02" then refuse 2 1;
    if u16 bytes 8 <> 2 then refuse 3 1;
    let total = int32 bytes 10 in
    if total <> String.length bytes || total > 43_353 then refuse 2 2;
    if digest (sub bytes 0 (total - 32)) <> sub bytes (total - 32) 32 then refuse 2 3;
    let artifact_length = int32 bytes 174
    and minimum_input = int32 bytes 178 and maximum_input = int32 bytes 182
    and c = int32 bytes 186 in
    if artifact_length <> 33_025 || minimum_input <> 253 || maximum_input <> 4_412
       || c < 0 || c > 33_025 then refuse 5 2;
    if digest (sub bytes 222 c) <> sub bytes 190 32 then refuse 2 3;
    let cursor = ref (222 + c) in
    let count cap =
      if not (checked_range bytes !cursor 2) then refuse 2 1;
      let n = u16 bytes !cursor in cursor := !cursor + 2;
      if n < 1 || n > cap then refuse 5 1;
      n
    in
    let ns = count 50 in
    if ns <> 50 then refuse 5 1;
    let scalars = Array.init ns (fun id ->
      let o = !cursor in cursor := o + 72;
      if not (checked_range bytes o 72) || u16 bytes o <> id || not (zeros bytes (o + 32) 40)
      then refuse ~row:id 5 4;
      { typ = u8 bytes (o + 2); kind = u8 bytes (o + 3); left = u16 bytes (o + 4);
        right = u16 bytes (o + 6); literal = u64 bytes (o + 8);
        minimum = u64 bytes (o + 16); maximum = u64 bytes (o + 24) }) in
    let np = count 48 in
    let spans = Array.init np (fun id ->
      let o = !cursor in cursor := o + 56;
      if not (checked_range bytes o 56) || u16 bytes o <> id || not (zeros bytes (o + 52) 4)
      then refuse ~row:id 5 4;
      { kind = u8 bytes (o + 2); a = u16 bytes (o + 4); b = u16 bytes (o + 6);
        source_offset = u16 bytes (o + 8); length_row = u16 bytes (o + 10);
        constant_offset = int32 bytes (o + 12); exact_length = int32 bytes (o + 16);
        result_sha = sub bytes (o + 20) 32 }) in
    let nh = count 4 in
    if nh <> 4 then refuse 5 1;
    let hashes = Array.init nh (fun id ->
      let o = !cursor in cursor := o + 48;
      if not (checked_range bytes o 48) || u16 bytes o <> id || u16 bytes (o + 12) <> id
         || u16 bytes (o + 46) <> 0 then refuse ~row:id 5 4;
      { id; source_kind = u8 bytes (o + 2); offset_row = u16 bytes (o + 4);
        length_row = u16 bytes (o + 6); required = u16 bytes (o + 8);
        forbidden = u16 bytes (o + 10); result_id = u16 bytes (o + 12);
        zero_digest = sub bytes (o + 14) 32 }) in
    let nw = count 64 in
    let writes = Array.init nw (fun id ->
      let o = !cursor in cursor := o + 32;
      if not (checked_range bytes o 32) || u16 bytes o <> id || u16 bytes (o + 10) <> 0xffff
         || u8 bytes (o + 12) <> 0 || u8 bytes (o + 13) <> 1 || u16 bytes (o + 30) <> 0
      then refuse ~row:id 5 4;
      { ordinal = id; destination_row = u16 bytes (o + 2); length_row = u16 bytes (o + 4);
        source_kind = u8 bytes (o + 6); phase = u8 bytes (o + 7);
        source_id = u16 bytes (o + 8) }) in
    let nv = count 32 in
    let verifies = Array.init nv (fun id ->
      let o = !cursor in cursor := o + 48;
      if not (checked_range bytes o 48) || u16 bytes o <> id || not (zeros bytes (o + 41) 7)
      then refuse ~row:id 5 4;
      { ordinal = id; kind = u8 bytes (o + 2); dependency = u16 bytes (o + 3);
        offset_row = u16 bytes (o + 5); length_row = u16 bytes (o + 7);
        certificate = sub bytes (o + 9) 32 }) in
    if !cursor + 32 <> total then refuse 2 2;
    { bytes; object_sha = sub bytes !cursor 32; constants = sub bytes 222 c;
      scalars; spans; hashes; writes; verifies; artifact_length; minimum_input; maximum_input }
  with Invalid_argument _ | Failure _ -> refuse 2 1

let width = function 1 -> 64 | 2 -> 32 | 3 -> 16 | 4 -> 8 | _ -> refuse 5 2
let max_for_width = function 64 -> Int64.minus_one | n -> Int64.sub (Int64.shift_left 1L n) 1L
let checked_add a b = if Int64.compare a (Int64.sub Int64.max_int b) > 0 then refuse 6 2 else Int64.add a b
let checked_mul a b =
  if a <> 0L && Int64.compare b (Int64.div Int64.max_int a) > 0 then refuse 6 2 else Int64.mul a b

let evaluate_scalars object_ input_length =
  let values = Array.make (Array.length object_.scalars) 0L in
  Array.iteri (fun id (row : scalar) ->
    let prior index = if index < 0 || index >= id then refuse ~row:id 5 1 else values.(index) in
    let binary f = if row.left = 0xffff || row.right = 0xffff || row.literal <> 0L then refuse ~row:id 5 4;
      f (prior row.left) (prior row.right) in
    let value = match row.kind with
      | 1 -> if row.left <> 0xffff || row.right <> 0xffff then refuse ~row:id 5 4; row.literal
      | 2 -> if row.left <> 0xffff || row.right <> 0xffff || row.literal <> 0L then refuse ~row:id 5 4; Int64.of_int input_length
      | 3 -> binary checked_add
      | 4 -> binary (fun a b -> if Int64.compare a b < 0 then refuse ~row:id 6 1 else Int64.sub a b)
      | 5 -> binary checked_mul
      | 6 -> binary (fun a b -> if b = 0L then refuse ~row:id 6 3 else Int64.div a b)
      | 7 -> binary (fun a b -> if b = 0L then refuse ~row:id 6 4 else Int64.rem a b)
      | 8 -> binary Int64.logand
      | 9 -> binary (fun a b -> let w = width row.typ and n = Int64.to_int b in
          if n < 0 || n >= w then refuse ~row:id 6 5; Int64.shift_left a n)
      | 10 -> binary (fun a b -> let w = width row.typ and n = Int64.to_int b in
          if n < 0 || n >= w then refuse ~row:id 6 5; Int64.shift_right_logical a n)
      | 11 -> binary Int64.logor
      | _ -> refuse ~row:id 5 2
    in
    let w = width row.typ in
    if w < 64 && Int64.compare value (max_for_width w) > 0 then refuse ~row:id 6 2;
    if Int64.compare value row.minimum < 0 || Int64.compare value row.maximum > 0 then refuse ~row:id 6 2;
    values.(id) <- value) object_.scalars;
  values

let int_of_scalar values id =
  if id < 0 || id >= Array.length values then refuse 5 1;
  let v = values.(id) in
  if v < 0L || Int64.compare v (Int64.of_int max_int) > 0 then refuse 6 2;
  Int64.to_int v

let encode_scalar typ little value =
  let n = width typ / 8 in
  let bytes = Bytes.create n in
  for i = 0 to n - 1 do
    let shift = if little then i * 8 else (n - 1 - i) * 8 in
    Bytes.set bytes i (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical value shift) 0xffL)))
  done;
  Bytes.unsafe_to_string bytes

let execute object_bytes input =
  let object_ = decode object_bytes in
  let s = String.length input in
  if s < object_.minimum_input then refuse ~expected:(Int64.of_int object_.minimum_input) ~actual:(Int64.of_int s) 4 1;
  if s > object_.maximum_input then refuse ~expected:(Int64.of_int object_.maximum_input) ~actual:(Int64.of_int s) 4 2;
  let scalars = evaluate_scalars object_ s in
  let span_lengths = Array.make (Array.length object_.spans) 0 in
  Array.iteri (fun id (row : span) ->
    let declared = int_of_scalar scalars row.length_row in
    let length =
      if row.kind = 5 then begin
        if row.a >= id || row.b >= id then refuse ~row:id 5 1;
        let left = span_lengths.(row.a) and right = span_lengths.(row.b) in
        if left > max_int - right then refuse ~row:id 6 2;
        left + right
      end else declared
    in
    if length < 0 || length > row.exact_length then refuse ~row:id 9 4;
    span_lengths.(id) <- length) object_.spans;
  let span_length id =
    if id < 0 || id >= Array.length span_lengths then refuse 5 3;
    span_lengths.(id)
  in
  let blit_span id requested output destination =
    let ids = Array.make 48 0 and offsets = Array.make 48 0 and lengths = Array.make 48 0 in
    let depth = ref 1 and cursor = ref destination in
    ids.(0) <- id; offsets.(0) <- 0; lengths.(0) <- requested;
    while !depth > 0 do
      decr depth;
      let current = ids.(!depth) and source_offset = offsets.(!depth)
      and count = lengths.(!depth) in
      if current < 0 || current >= Array.length object_.spans then refuse 5 3;
      let row = object_.spans.(current) and total = span_length current in
      if source_offset < 0 || count < 0 || source_offset > total - count then refuse ~row:current 9 4;
      begin match row.kind with
      | 1 ->
          if row.constant_offset > String.length object_.constants - total then refuse ~row:current 9 2;
          Bytes.blit_string object_.constants (row.constant_offset + source_offset) output !cursor count;
          cursor := !cursor + count
      | 2 ->
          let base = int_of_scalar scalars row.source_offset in
          if base > String.length input - total then refuse ~row:current 9 1;
          Bytes.blit_string input (base + source_offset) output !cursor count;
          cursor := !cursor + count
      | 3 | 4 ->
          if row.a >= Array.length scalars then refuse ~row:current 5 1;
          let encoded = encode_scalar object_.scalars.(row.a).typ (row.kind = 3) scalars.(row.a) in
          if String.length encoded <> total then refuse ~row:current 9 3;
          Bytes.blit_string encoded source_offset output !cursor count;
          cursor := !cursor + count
      | 5 ->
          if row.a >= current || row.b >= current then refuse ~row:current 5 1;
          let left = span_length row.a in
          let left_count = max 0 (min count (left - source_offset)) in
          let right_offset = max 0 (source_offset - left) in
          let right_count = count - left_count in
          if !depth + (if left_count > 0 && right_count > 0 then 2 else 1) > 48 then refuse ~row:current 9 5;
          if right_count > 0 then begin
            ids.(!depth) <- row.b; offsets.(!depth) <- right_offset; lengths.(!depth) <- right_count; incr depth
          end;
          if left_count > 0 then begin
            ids.(!depth) <- row.a; offsets.(!depth) <- source_offset; lengths.(!depth) <- left_count; incr depth
          end
      | _ -> refuse ~row:current 5 2
      end
    done;
    if !cursor <> destination + requested then refuse ~row:id 9 5
  in
  let output = Bytes.make object_.artifact_length '\000' in
  let authored = Bytes.make object_.artifact_length '\000' in
  let hash_results = Array.make 4 None in
  let hashes_done = Array.make 4 false in
  let check_range offset length = if offset < 0 || length < 0 || offset > object_.artifact_length - length then refuse 9 1 in
  let run_hash (row : hash_row) =
    let offset = int_of_scalar scalars row.offset_row and length = int_of_scalar scalars row.length_row in
    let preimage = match row.source_kind with
      | 1 -> sub input offset length
      | 2 -> check_range offset length; Bytes.sub_string output offset length
      | _ -> refuse ~row:row.id 5 2
    in
    hash_results.(row.result_id) <- Some (digest preimage); hashes_done.(row.id) <- true
  in
  Array.iter (fun (write : write_row) ->
    Array.iter (fun (row : hash_row) -> if not hashes_done.(row.id) && row.forbidden = write.ordinal then run_hash row) object_.hashes;
    let offset = int_of_scalar scalars write.destination_row and length = int_of_scalar scalars write.length_row in
    check_range offset length;
    for i = 0 to length - 1 do if Bytes.get authored (offset + i) <> '\000' then refuse ~row:write.ordinal 11 1 done;
    (match write.source_kind with
    | 1 | 2 -> blit_span write.source_id length output offset
    | 3 ->
        let source = match hash_results.(write.source_id) with Some v -> v | None -> refuse ~row:write.ordinal 10 3 in
        if length > String.length source then refuse ~row:write.ordinal 9 4;
        Bytes.blit_string source 0 output offset length
    | _ -> refuse ~row:write.ordinal 5 3);
    Bytes.fill authored offset length '\001') object_.writes;
  Array.iter (fun (row : hash_row) -> if not hashes_done.(row.id) then run_hash row) object_.hashes;
  for i = 0 to Bytes.length authored - 1 do if Bytes.get authored i = '\000' then refuse ~row:i 11 2 done;
  Bytes.unsafe_to_string output
