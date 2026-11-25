module Sexp = Sexplib0.Sexp

let law_digest = "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"
let law_source_id = "5da6527ab2714c0c79240aa5baabd16f563d1f066e2d56a9bbe060c10d514261"
let max_file = 16_777_216
let max_ir = 4 * 1024 * 1024
let authorized_subjects =
  [ ("5da6527ab2714c0c79240aa5baabd16f563d1f066e2d56a9bbe060c10d514261",
     "66a213634320af1eba59ade6fc6466345bc91a19fb5f075a46bf8acb67fabe6c");
    ("c9ccb14c1bca52ec1bfe693f9f89abb6f2a75c35ec531b68fd09d9fc2f2b3571",
     "8e7a2968db6c157a2c9dcb3e9d3d9c28336a0a3647052c0ae01d4d9754ce68a8");
    ("32eae325aba70e474a9cb31d6b9a318d1a0129cdba60f39a2fa12c72f3600fa0",
     "352710aa69d6e4e870b02c92311ce90f335d1499b571d98f9e6c89cb9910f713") ]
let ( let* ) = Result.bind
let error reason = Error reason

let fail reason =
  prerr_endline ("smith finite-input-table: Refused " ^ reason);
  exit 2

let read_regular_bounded _label limit path =
  try
    let before = Unix.lstat path in
    if before.Unix.st_kind <> Unix.S_REG then error "RequestMismatch"
    else
      let fd = Unix.openfile path [Unix.O_RDONLY; Unix.O_NONBLOCK] 0 in
      Fun.protect ~finally:(fun () -> Unix.close fd) (fun () ->
        let opened = Unix.fstat fd in
        if opened.Unix.st_kind <> Unix.S_REG || opened.Unix.st_dev <> before.Unix.st_dev
           || opened.Unix.st_ino <> before.Unix.st_ino then error "RequestMismatch"
        else
          let buffer = Buffer.create (min 4096 limit) and chunk = Bytes.create 4096 in
          let rec loop remaining =
            let requested = min (Bytes.length chunk) (remaining + 1) in
            match Unix.read fd chunk 0 requested with
            | 0 -> Ok (Buffer.contents buffer)
            | count when count > remaining -> error "BoundExceeded"
            | count -> Buffer.add_subbytes buffer chunk 0 count; loop (remaining - count)
          in loop limit)
  with Unix.Unix_error _ | Sys_error _ -> error "RequestMismatch"

let u8 n = String.make 1 (Char.chr n)
let u16 n = String.init 2 (fun i -> Char.chr ((n lsr (8 * i)) land 0xff))
let u32 n =
  let n = Int64.of_int n in
  String.init 4 (fun i -> Char.chr (Int64.to_int
    (Int64.logand (Int64.shift_right_logical n (8 * i)) 0xffL)))
let u64 n = String.init 8 (fun i -> Char.chr (Int64.to_int
  (Int64.logand (Int64.shift_right_logical n (8 * i)) 0xffL)))

let framed_id domain bytes =
  let preimage = u16 (String.length domain) ^ domain ^ u16 1 ^ u8 1
    ^ u32 (String.length bytes) ^ bytes in
  Finite_input_sha256.hex (Finite_input_sha256.digest preimage)

let hex_bytes text =
  let digit = function
    | '0'..'9' as c -> Some (Char.code c - 48)
    | 'a'..'f' as c -> Some (Char.code c - 87)
    | _ -> None in
  if String.length text mod 2 <> 0 then error "CodecMalformed" else
  let bytes = Bytes.create (String.length text / 2) in
  let rec loop i =
    if i = Bytes.length bytes then Ok (Bytes.unsafe_to_string bytes) else
    match digit text.[2*i], digit text.[2*i+1] with
    | Some a, Some b -> Bytes.set bytes i (Char.chr (a * 16 + b)); loop (i + 1)
    | _ -> error "CodecMalformed" in
  loop 0

let parse_uint limit text =
  let canonical = String.length text > 0
    && String.for_all (function '0'..'9' -> true | _ -> false) text
    && (String.length text = 1 || text.[0] <> '0') in
  match canonical, int_of_string_opt text with
  | true, Some value when value >= 0 && value <= limit -> Ok value
  | _ -> error "ArithmeticOverflow"

let parse_u64 text =
  match Finite_input_reference.U64.of_string text with
  | Some value -> Ok value | None -> error "ArithmeticOverflow"

let atom = function Sexp.Atom value -> Ok value | _ -> error "CodecMalformed"
let headed name = function
  | Sexp.List (Sexp.Atom actual :: body) when String.equal actual name -> Ok body
  | _ -> error "CodecMalformed"

type label = Symbol of string | End
type transition = { ordinal:int; from_index:int; to_index:int; label:label; emits:int list }
type table = {
  source_id:string; ir_id:string; symbol_type:string; width:int; bound:int;
  cs:int64; ce:int64; ct:int64; co:int64; states:string list; initial:int;
  signals:string list; transitions:transition list
}

let index_of value values =
  let rec loop i = function
    | [] -> None | x :: _ when String.equal x value -> Some i | _ :: xs -> loop (i + 1) xs
  in loop 0 values

let result_all values =
  let rec loop acc = function
    | [] -> Ok (List.rev acc)
    | value :: rest -> let* value = value in loop (value :: acc) rest
  in loop [] values

let table_of_ir ~source_id ~ir_id ir =
  let* sexp = Finite_input_ir.decode ir in
  match sexp with
  | Sexp.List (Sexp.Atom "actor" :: Sexp.Atom _ :: states_s :: initial_s :: input_s :: events_s :: rest) ->
    let* state_nodes = headed "states" states_s in
    let* states = result_all (List.map atom state_nodes) in
    let* initial_name = match initial_s with
      | Sexp.List [Sexp.Atom "initial"; Sexp.Atom name] -> Ok name
      | _ -> error "CodecMalformed" in
    let* initial = match index_of initial_name states with
      | Some index -> Ok index | None -> error "UnresolvedReference" in
    let* symbol_type,width,bound,cs,ce,ct,co = match input_s with
      | Sexp.List [Sexp.Atom "input";
          Sexp.List [Sexp.Atom "symbol"; Sexp.Atom typ; Sexp.List [Sexp.Atom "bytes"; Sexp.Atom width]];
          Sexp.List [Sexp.Atom "stream"; Sexp.List [Sexp.Atom "vector"; Sexp.Atom bound; Sexp.Atom stream_typ]];
          Sexp.List [Sexp.Atom "cost"; Sexp.List [Sexp.Atom "on-symbol"; Sexp.Atom cs];
            Sexp.List [Sexp.Atom "on-end"; Sexp.Atom ce]; Sexp.List [Sexp.Atom "transition"; Sexp.Atom ct];
            Sexp.List [Sexp.Atom "emit"; Sexp.Atom co]]] ->
        if not (String.equal typ stream_typ) then error "TypeMismatch" else
        let* width = parse_uint 32 width in let* bound = parse_uint 65535 bound in
        let* cs = parse_u64 cs in let* ce = parse_u64 ce in
        let* ct = parse_u64 ct in let* co = parse_u64 co in
        Ok (typ,width,bound,cs,ce,ct,co)
      | _ -> error "CodecMalformed" in
    if cs <> Int64.of_int (1 + width) || ce <> 1L || ct <> 1L || co <> 1L
    then error "ArithmeticOverflow" else
    let* event_nodes = headed "events" events_s in
    let parse_event = function
      | Sexp.List [Sexp.Atom "event"; Sexp.Atom name] -> Ok name
      | _ -> error "CodecMalformed" in
    let* signals = result_all (List.map parse_event event_nodes) in
    let transition_section = List.find_opt (function
      | Sexp.List (Sexp.Atom "transitions" :: _) -> true | _ -> false) rest in
    let* transition_nodes = match transition_section with
      | Some section -> headed "transitions" section | None -> error "CodecMalformed" in
    let parse_transition ordinal = function
      | Sexp.List [Sexp.Atom "transition"; Sexp.List [Sexp.Atom "from"; Sexp.Atom from_name];
          Sexp.List [Sexp.Atom "to"; Sexp.Atom to_name]; label; Sexp.List (Sexp.Atom "emits" :: emits)] ->
        let* from_index = match index_of from_name states with Some x -> Ok x | None -> error "UnresolvedReference" in
        let* to_index = match index_of to_name states with Some x -> Ok x | None -> error "UnresolvedReference" in
        let* label = match label with
          | Sexp.List [Sexp.Atom "input"; Sexp.Atom "end"] -> Ok End
          | Sexp.List [Sexp.Atom "input"; Sexp.List [Sexp.Atom "symbol"; Sexp.Atom typ; Sexp.Atom literal]] ->
            if not (String.equal typ symbol_type) then error "TypeMismatch" else
            (match String.index_opt literal ':' with
             | None -> error "CodecMalformed"
             | Some colon -> let* count = parse_uint 32 (String.sub literal 0 colon) in
               let* bytes = hex_bytes (String.sub literal (colon+1) (String.length literal-colon-1)) in
               if count <> String.length bytes then error "CodecMalformed"
               else if count > width then error "BoundExceeded" else Ok (Symbol bytes))
          | _ -> error "UnsupportedSemantic" in
        let* emit_names = result_all (List.map atom emits) in
        let* emits = result_all (List.map (fun name -> match index_of name signals with
          | Some x -> Ok x | None -> error "UnresolvedReference") emit_names) in
        Ok {ordinal;from_index;to_index;label;emits}
      | _ -> error "CodecMalformed" in
    let* transitions = result_all (List.mapi parse_transition transition_nodes) in
    Ok {source_id;ir_id;symbol_type;width;bound;cs;ce;ct;co;states;initial;signals;transitions}
  | _ -> error "CodecMalformed"

let valid_utf8 value =
  let n=String.length value in
  let continuation i=i<n && let c=Char.code value.[i] in c>=0x80 && c<=0xbf in
  let rec loop i = if i=n then true else let c=Char.code value.[i] in
    if c<=0x7f then loop(i+1)
    else if c>=0xc2 && c<=0xdf then continuation(i+1) && loop(i+2)
    else if c=0xe0 then i+2<n && Char.code value.[i+1]>=0xa0 && Char.code value.[i+1]<=0xbf && continuation(i+2) && loop(i+3)
    else if (c>=0xe1 && c<=0xec)||(c>=0xee && c<=0xef) then continuation(i+1)&&continuation(i+2)&&loop(i+3)
    else if c=0xed then i+2<n && Char.code value.[i+1]>=0x80 && Char.code value.[i+1]<=0x9f && continuation(i+2)&&loop(i+3)
    else if c=0xf0 then i+3<n && Char.code value.[i+1]>=0x90 && Char.code value.[i+1]<=0xbf && continuation(i+2)&&continuation(i+3)&&loop(i+4)
    else if c>=0xf1 && c<=0xf3 then continuation(i+1)&&continuation(i+2)&&continuation(i+3)&&loop(i+4)
    else if c=0xf4 then i+3<n && Char.code value.[i+1]>=0x80 && Char.code value.[i+1]<=0x8f && continuation(i+2)&&continuation(i+3)&&loop(i+4)
    else false in loop 0

let valid_atom value =
  let n = String.length value in n > 0 && n <= 128
  && String.for_all (function 'A'..'Z'|'a'..'z'|'0'..'9'|'.'|'_'|'-' -> true | _ -> false) value

let append_atom buffer value =
  if String.length value > 128 then error "BoundExceeded"
  else if not (valid_atom value) then error "CodecNoncanonical"
  else (Buffer.add_string buffer (u16 (String.length value)); Buffer.add_string buffer value; Ok ())

let encode table =
  let* source_id = hex_bytes table.source_id in let* ir_id = hex_bytes table.ir_id in
  if String.length source_id <> 32 || String.length ir_id <> 32 then error "RequestMismatch" else
  let* law_source = hex_bytes law_source_id in let* law = hex_bytes law_digest in
  let buffer = Buffer.create 4096 in
  let add = Buffer.add_string buffer in
  add "RFTB"; add (u16 1); add source_id; add law_source; add law; add ir_id;
  let* () = append_atom buffer table.symbol_type in
  add (u8 table.width); add (u16 table.bound);
  List.iter (fun value -> add (u64 value)) [table.cs;table.ce;table.ct;table.co];
  add (u32 (List.length table.states));
  let* () = result_all (List.map (append_atom buffer) table.states) |> Result.map (fun _ -> ()) in
  add (u32 table.initial); add (u32 (List.length table.signals));
  let* () = result_all (List.map (append_atom buffer) table.signals) |> Result.map (fun _ -> ()) in
  add (u32 (List.length table.transitions));
  List.iter (fun row ->
    add (u32 row.ordinal); add (u32 row.from_index); add (u32 row.to_index);
    (match row.label with Symbol bytes -> add (u8 1); add (u8 (String.length bytes)); add bytes | End -> add (u8 2));
    add (u16 (List.length row.emits)); List.iter (fun index -> add (u32 index)) row.emits
  ) table.transitions;
  let bytes = Buffer.contents buffer in
  if String.length bytes > max_file then error "BoundExceeded" else Ok bytes

type cursor = { bytes:string; mutable pos:int }
let take cursor count =
  if count < 0 || cursor.pos > String.length cursor.bytes - count then error "CodecMalformed" else
  let value = String.sub cursor.bytes cursor.pos count in cursor.pos <- cursor.pos + count; Ok value
let read_u8 cursor = let* s = take cursor 1 in Ok (Char.code s.[0])
let read_u16 cursor = let* s = take cursor 2 in Ok (Char.code s.[0] lor (Char.code s.[1] lsl 8))
let read_u32 cursor = let* s = take cursor 4 in
  let value = Int64.logor (Int64.of_int (Char.code s.[0]))
    (Int64.logor (Int64.shift_left (Int64.of_int (Char.code s.[1])) 8)
      (Int64.logor (Int64.shift_left (Int64.of_int (Char.code s.[2])) 16)
        (Int64.shift_left (Int64.of_int (Char.code s.[3])) 24))) in
  if Int64.compare value (Int64.of_int max_int) > 0 then error "BoundExceeded" else Ok (Int64.to_int value)
let read_u64 cursor = let* s = take cursor 8 in
  let value = ref 0L in for i=0 to 7 do value := Int64.logor !value (Int64.shift_left (Int64.of_int (Char.code s.[i])) (8*i)) done; Ok !value
let read_atom cursor = let* n = read_u16 cursor in
  if n>128 then error "BoundExceeded" else if n=0 then error "CodecNoncanonical" else
  let* value = take cursor n in
  if not(valid_utf8 value) then error "CodecMalformed"
  else if valid_atom value then Ok value else error "CodecNoncanonical"

let decode bytes =
  if String.length bytes > max_file then error "BoundExceeded" else
  let c={bytes;pos=0} in let* magic=take c 4 in if magic<>"RFTB" then error"CodecMalformed" else
  let* version=read_u16 c in if version<>1 then error"UnsupportedSemantic" else
  let* source=take c 32 in
  let* law_source=take c 32 in
  let* law=take c 32 in
  let* ir=take c 32 in
  if Finite_input_sha256.hex law_source<>law_source_id || Finite_input_sha256.hex law<>law_digest then error"RequestMismatch" else
  let* symbol_type=read_atom c in let* width=read_u8 c in let* bound=read_u16 c in
  let* cs=read_u64 c in let* ce=read_u64 c in let* ct=read_u64 c in let* co=read_u64 c in
  if width>32 || cs<>Int64.of_int(1+width) || ce<>1L || ct<>1L || co<>1L then error"ArithmeticOverflow" else
  let* state_count=read_u32 c in if state_count>65535 || state_count=0 then error"BoundExceeded" else
  let rec atoms n acc = if n=0 then Ok(List.rev acc) else let* x=read_atom c in atoms(n-1)(x::acc) in
  let* states=atoms state_count [] in if List.length(List.sort_uniq String.compare states)<>state_count then error"CodecNoncanonical" else
  let* initial=read_u32 c in if initial>=state_count then error"UnresolvedReference" else
  let* signal_count=read_u32 c in if signal_count>65535 then error"BoundExceeded" else
  let* signals=atoms signal_count [] in if List.length(List.sort_uniq String.compare signals)<>signal_count then error"CodecNoncanonical" else
  let* transition_count=read_u32 c in if transition_count>65535 then error"BoundExceeded" else
  let rec transitions ordinal acc = if ordinal=transition_count then Ok(List.rev acc) else
    let* actual=read_u32 c in if actual<>ordinal then error"CodecNoncanonical" else
    let* from_index=read_u32 c in let* to_index=read_u32 c in
    if from_index>=state_count || to_index>=state_count then error"UnresolvedReference" else
    let* tag=read_u8 c in let* label=match tag with
      |1->let* n=read_u8 c in if n>width then error"BoundExceeded" else let* x=take c n in Ok(Symbol x)
      |2->Ok End |_->error"CodecMalformed" in
    let* emit_count=read_u16 c in
    let rec indices n xs=if n=0 then Ok(List.rev xs) else let* x=read_u32 c in
      if x>=signal_count then error"UnresolvedReference" else indices(n-1)(x::xs) in
    let* emits=indices emit_count [] in transitions(ordinal+1)({ordinal;from_index;to_index;label;emits}::acc) in
  let* transitions=transitions 0 [] in
  if c.pos<>String.length bytes then error"CodecMalformed" else
  Ok {source_id=Finite_input_sha256.hex source;ir_id=Finite_input_sha256.hex ir;symbol_type;width;bound;cs;ce;ct;co;states;initial;signals;transitions}

let equal_table a b = a = b

let write_pair a_path a_bytes b_path b_bytes =
  let a = ref None and b = ref None and ac = ref false and bc = ref false in
  let cleanup () = Option.iter close_out_noerr !b; Option.iter close_out_noerr !a;
    if !ac then (try Sys.remove a_path with _->()); if !bc then (try Sys.remove b_path with _->()) in
  try
    let x=open_out_gen[Open_wronly;Open_creat;Open_excl;Open_binary]0o600 a_path in a:=Some x;ac:=true;
    let y=open_out_gen[Open_wronly;Open_creat;Open_excl;Open_binary]0o600 b_path in b:=Some y;bc:=true;
    output_string x a_bytes;output_string y b_bytes;flush x;flush y;close_out x;a:=None;close_out y;b:=None;Ok()
  with Sys_error _ -> cleanup();error"RequestMismatch"

type options={law:string option;claim_law:string option;source:string option;claim_source:string option;
  ir:string option;claim_ir:string option;artifact_out:string option;artifact_id_out:string option;
  verify:string option;claim_artifact:string option;reencoded:string option}
let empty={law=None;claim_law=None;source=None;claim_source=None;ir=None;claim_ir=None;artifact_out=None;
  artifact_id_out=None;verify=None;claim_artifact=None;reencoded=None}
let parse_options () = let rec loop i o = if i=Array.length Sys.argv then o else
  let value()=if i+1>=Array.length Sys.argv then fail"RequestMismatch"else Sys.argv.(i+1) in
  match Sys.argv.(i) with
  |"--stage0-law"->loop(i+2){o with law=Some(value())}|"--stage0-law-digest"->loop(i+2){o with claim_law=Some(value())}
  |"--source"->loop(i+2){o with source=Some(value())}|"--source-bytes-id"->loop(i+2){o with claim_source=Some(value())}
  |"--semantic-ir"->loop(i+2){o with ir=Some(value())}|"--semantic-ir-id"->loop(i+2){o with claim_ir=Some(value())}
  |"--artifact-output"->loop(i+2){o with artifact_out=Some(value())}|"--artifact-id-output"->loop(i+2){o with artifact_id_out=Some(value())}
  |"--verify-artifact"->loop(i+2){o with verify=Some(value())}|"--claimed-artifact-id"->loop(i+2){o with claim_artifact=Some(value())}
  |"--reencoded-output"->loop(i+2){o with reencoded=Some(value())}|_->fail"RequestMismatch" in loop 1 empty

let () =
  let o=parse_options() in
  let law_path,claim_law,source_path,claim_source,ir_path,claim_ir,id_out=match
    o.law,o.claim_law,o.source,o.claim_source,o.ir,o.claim_ir,o.artifact_id_out with
    |Some a,Some b,Some c,Some d,Some e,Some f,Some g->a,b,c,d,e,f,g|_->fail"RequestMismatch" in
  let law=match read_regular_bounded "Law" (2*1024*1024) law_path with Ok x->x|Error e->fail e in
  if Finite_input_sha256.hex(Finite_input_sha256.digest law)<>law_digest || claim_law<>law_digest then fail"RequestMismatch";
  let source=match read_regular_bounded "Source" max_file source_path with Ok x->x|Error e->fail e in
  let source_id=framed_id "rune-source-bytes-v1" source in if source_id<>claim_source then fail"RequestMismatch";
  let ir=match read_regular_bounded "IR" max_ir ir_path with Ok x->x|Error e->fail e in
  let ir_id=framed_id "rune-semantic-ir-v1" ir in if ir_id<>claim_ir then fail"RequestMismatch";
  if not (List.exists (fun (source,semantic) -> source_id=source && ir_id=semantic) authorized_subjects)
  then fail"RequestMismatch";
  let expected=match table_of_ir ~source_id ~ir_id ir with Ok x->x|Error e->fail e in
  match o.verify,o.claim_artifact,o.reencoded,o.artifact_out with
  |None,None,None,Some output->
    let bytes=match encode expected with Ok x->x|Error e->fail e in
    let identity=framed_id "rune-finite-input-table-artifact-v1" bytes^"\n" in
    (match write_pair output bytes id_out identity with Ok()->()|Error e->fail e)
  |Some input,Some claimed,Some output,None->
    let bytes=match read_regular_bounded "Artifact" max_file input with Ok x->x|Error e->fail e in
    let decoded=match decode bytes with Ok x->x|Error e->fail e in
    let reencoded=match encode decoded with Ok x->x|Error e->fail e in
    let identity=framed_id "rune-finite-input-table-artifact-v1" bytes in
    if bytes<>reencoded || not(equal_table decoded expected) || identity<>claimed then fail"RequestMismatch";
    (match write_pair output reencoded id_out (identity^"\n") with Ok()->()|Error e->fail e)
  |_->fail"RequestMismatch"
