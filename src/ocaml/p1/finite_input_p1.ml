module P = Finite_input_reference
module J = Yojson.Safe

let fail message = prerr_endline ("finite_input_p1: " ^ message); exit 2
let assoc = function `Assoc xs->xs|_->fail "request must be a JSON object"
let field name j = match List.assoc_opt name (assoc j) with Some x->x|None->fail("missing field "^name)
let string = function `String x->x|_->fail"expected string"
let int = function `Int x->x|`Intlit x->(match int_of_string_opt x with Some n->n|None->fail"integer out of range")|_->fail"expected integer"
let u64 = function `Int x when x>=0->Int64.of_int x|`Intlit x|`String x->(match P.U64.of_string x with Some n->n|None->fail"invalid u64")|_->fail"expected u64"
let strings = function `List xs->List.map string xs|_->fail"expected string list"
let intlit x = `Intlit(P.U64.to_string x)
let hex bytes = Finite_input_sha256.hex bytes
let decode_hex text =
  let digit = function
    | '0' .. '9' as c -> Some (Char.code c - 48)
    | 'a' .. 'f' as c -> Some (Char.code c - 87)
    | _ -> None
  in
  if String.length text mod 2<>0 then fail"CodecMalformed";
  let out=Bytes.create(String.length text/2)in
  for i=0 to Bytes.length out-1 do match digit text.[2*i],digit text.[2*i+1]with
    |Some a,Some b->Bytes.set out i(Char.chr(a*16+b))|_->fail"CodecMalformed" done;
  Bytes.unsafe_to_string out
let bytes j = decode_hex (string j)

let refusal_of_name = function
  |"NoTransition"->P.NoTransition|"AmbiguousTransition"->P.AmbiguousTransition|"ArithmeticOverflow"->P.ArithmeticOverflow
  |"BoundExceeded"->P.BoundExceeded|"CostExceeded"->P.CostExceeded|"CodecMalformed"->P.CodecMalformed
  |"RequestMismatch"->P.RequestMismatch|"UnsupportedSemantic"->P.UnsupportedSemantic|"TypeMismatch"->P.TypeMismatch
  |"MissingRequiredEntry"->P.MissingRequiredEntry|"UnexpectedEntry"->P.UnexpectedEntry|x->fail("unknown refusal "^x)

let phase_of_json j = match string(field"phase"j) with
  |"Running"->P.Running|"Ended"->P.Ended|"Refused"->P.Refused(refusal_of_name(string(field"refusal"j)))|x->fail("unknown phase "^x)

let event_of_json j = match string(field"kind"j)with
  |"OnEnd"->P.OnEnd
  |"OnSymbol"->P.OnSymbol{P.symbol_type=string(field"type"j);payload=bytes(field"payloadHex"j)}
  |x->fail("unknown event "^x)

let phase_json = function P.Running->("Running",`Null)|P.Ended->("Ended",`Null)|P.Refused r->("Refused",`String(P.refusal_name r))
let phase_hex = function P.Running->"01"|P.Ended->"02"|P.Refused r->Printf.sprintf"03%02x"(P.refusal_tag r)
let step_json r = let kind,reason=match r.P.kind with P.Continue->"Continue",`Null|P.Accept->"Accept",`Null|P.Refuse x->"Refuse",`String(P.refusal_name x) in
  let s=r.P.snapshot and phase,_=phase_json r.snapshot.phase in
  `Assoc["kind",`String kind;"reason",reason;"state",`String s.state;"phase",`String phase;
    "phaseBytesHex",`String(phase_hex s.phase);"cursor",`Int s.cursor;"outputs",`List(List.map(fun x->`String x)s.outputs);
    "cost",intlit s.cost;"remainingBudget",intlit s.budget;
    "charged",intlit r.charged;"selectedOrdinal",(match r.selected_ordinal with None->`Null|Some n->`Int n)]

let result_class_hex = function None->"400b"|Some r->Printf.sprintf"430c78%02x"(P.refusal_tag r)

let max_request_bytes = 2 * 1024 * 1024
let max_ir_bytes = 4 * 1024 * 1024

let read_fd_bounded label limit fd =
  let buffer = Buffer.create 4096 and chunk = Bytes.create 4096 in
  let rec loop remaining =
    let requested = min (Bytes.length chunk) (remaining + 1) in
    match Unix.read fd chunk 0 requested with
    | 0 -> Buffer.contents buffer
    | count when count > remaining ->
      fail (Printf.sprintf "RequestMismatch: %s exceeds %d bytes" label limit)
    | count -> Buffer.add_subbytes buffer chunk 0 count; loop (remaining - count)
  in
  try loop limit with
  | Unix.Unix_error (error, operation, _) ->
    fail (Printf.sprintf "RequestMismatch: %s %s: %s" label operation (Unix.error_message error))

let read_all () = read_fd_bounded "request" max_request_bytes Unix.stdin

let read_file path =
  try
    let path_stat = Unix.lstat path in
    if path_stat.Unix.st_kind <> Unix.S_REG then fail "RequestMismatch: IR path is not a regular file";
    let fd = Unix.openfile path [Unix.O_RDONLY; Unix.O_NONBLOCK] 0 in
    Fun.protect ~finally:(fun () -> Unix.close fd) (fun () ->
      let opened = Unix.fstat fd in
      if opened.Unix.st_kind <> Unix.S_REG
         || opened.Unix.st_dev <> path_stat.Unix.st_dev
         || opened.Unix.st_ino <> path_stat.Unix.st_ino then
        fail "RequestMismatch: IR descriptor identity changed";
      read_fd_bounded "IR" max_ir_bytes fd)
  with Unix.Unix_error (error, operation, _) ->
    fail (Printf.sprintf "RequestMismatch: IR %s: %s" operation (Unix.error_message error))

let mode=ref None and law=ref None and ir=ref None
let () =
  let specs=["--stage0-law",Arg.String(fun x->law:=Some x),"exact authorized G1 law";
             "--ir",Arg.String(fun x->ir:=Some x),"canonical P0 semantic IR"] in
  Arg.parse specs (fun x->match !mode with None->mode:=Some x|Some _->fail"one mode required")
    "finite_input_p1.exe MODE --stage0-law PATH [--ir PATH] < request.json";
  let mode=Option.value !mode~default:"" and law=match !law with Some x->x|None->fail"--stage0-law is required" in
  (match P.verify_stage0_law ~stage0_law:law with Ok () -> () | Error e -> fail e);
  let machine () = match !ir with None->fail"--ir is required"|Some p->
    (match P.machine_of_ir~stage0_law:law(read_file p)with Ok x->x|Error e->fail e) in
  let process request = match mode with
    |"decode"->let width=int(field"width"request)and bound=int(field"bound"request)and wire=bytes(field"inputBytesHex"request)in
      (match P.decode_stream~stage0_law:law~symbol_type:"symbol"~width~max_count:bound wire with
       |P.Decoded(xs,c)->`Assoc["reason",`Null;"decodeSteps",intlit c;
          "symbolsHex",`List(Array.to_list(Array.map(fun s->`String(hex s.P.payload))xs))]
       |P.DecodeRefused(r,c)->`Assoc["reason",`String(P.refusal_name r);"decodeSteps",intlit c;"symbolsHex",`Null])
    |"run-word"->let m=machine()and wire=bytes(field"inputBytesHex"request)and budget=u64(field"initialBudget"request)in
      (match P.run_word~stage0_law:law m~budget wire with Error e->fail e
       |Ok(P.Advanced(s,dc,trace))->`Assoc["kind",`String"Advanced";"reason",`Null;"state",`String s.state;"phase",`String"Ended";
          "phaseBytesHex",`String"02";"cursor",`Int s.cursor;
          "outputs",`List(List.map(fun x->`String x)s.outputs);"decodeCost",intlit dc;"semanticCost",intlit s.cost;
          "resultClassBytesHex",`String(result_class_hex None);"trace",`List(List.map step_json trace)]
       |Ok(P.RunRefused(r,s,dc,trace))->`Assoc["kind",`String"Refused";"reason",`String(P.refusal_name r);"state",`String s.state;
          "phase",`String"Refused";"phaseBytesHex",`String(phase_hex s.phase);"cursor",`Int s.cursor;
          "outputs",`List(List.map(fun x->`String x)s.outputs);"decodeCost",intlit dc;"semanticCost",intlit s.cost;
          "resultClassBytesHex",`String(result_class_hex(Some r));"trace",`List(List.map step_json trace)])
    |"step"->let m=machine()and sj=field"snapshot"request in
      let stream=List.map(fun x->{P.symbol_type=P.machine_symbol_type m;payload=bytes(`String x)}) (strings(field"streamHex"sj))|>Array.of_list in
      let s={P.state=string(field"state"sj);phase=phase_of_json sj;cursor=int(field"cursor"sj);stream;
        outputs=strings(field"outputs"sj);cost=u64(field"cost"sj);budget=u64(field"budget"sj)} in
      (match P.step~stage0_law:law m s(event_of_json(field"event"request))with Ok r->step_json r|Error e->fail e)
    |"decode-result-class"->(match P.decode_result_class~stage0_law:law(bytes(field"bytesHex"request))with
       Ok`Advanced->`Assoc["kind",`String"Advanced";"reason",`Null]
      |Ok(`Refused r)->`Assoc["kind",`String"Refused";"reason",`String(P.refusal_name r)]
      |Error e->`Assoc["kind",`String"Refused";"reason",`String e])
    |"decode-phase"->(match P.decode_phase~stage0_law:law(bytes(field"bytesHex"request))with
       Ok p->let phase,reason=phase_json p in `Assoc["phase",`String phase;"reason",reason]
      |Error e->`Assoc["phase",`Null;"reason",`String e])
    |_->fail"mode must be decode, run-word, step, decode-result-class, or decode-phase"
  in
  let input=try J.from_string(read_all())with Yojson.Json_error e->fail("invalid JSON: "^e)in
  let output=match input with `List xs->`List(List.map process xs)|x->process x in
  J.pretty_to_channel stdout output; output_char stdout '\n'
