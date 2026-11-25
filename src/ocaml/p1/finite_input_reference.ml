module Sexp = Sexplib0.Sexp

let authorized_law_sha256 = "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"
let ( let* ) = Result.bind
let ( and* ) a b = match a,b with Ok x,Ok y->Ok(x,y)|Error e,_->Error e|_,Error e->Error e
let rec result_all = function
  | [] -> Ok []
  | x::xs -> let* x=x in let* xs=result_all xs in Ok(x::xs)

type refusal = NoTransition | AmbiguousTransition | ArithmeticOverflow | BoundExceeded
  | CostExceeded | CodecMalformed | RequestMismatch | UnsupportedSemantic
  | TypeMismatch | MissingRequiredEntry | UnexpectedEntry

let refusal_name = function
  | NoTransition -> "NoTransition" | AmbiguousTransition -> "AmbiguousTransition"
  | ArithmeticOverflow -> "ArithmeticOverflow" | BoundExceeded -> "BoundExceeded"
  | CostExceeded -> "CostExceeded" | CodecMalformed -> "CodecMalformed"
  | RequestMismatch -> "RequestMismatch" | UnsupportedSemantic -> "UnsupportedSemantic"
  | TypeMismatch -> "TypeMismatch" | MissingRequiredEntry -> "MissingRequiredEntry"
  | UnexpectedEntry -> "UnexpectedEntry"

let refusal_tag = function NoTransition->1 | AmbiguousTransition->2 | ArithmeticOverflow->6
  | BoundExceeded->7 | CostExceeded->8 | CodecMalformed->9 | RequestMismatch->14
  | UnsupportedSemantic->16 | TypeMismatch->21 | MissingRequiredEntry->23 | UnexpectedEntry->24

let refusal_of_tag = function 1->Some NoTransition | 2->Some AmbiguousTransition
  | 6->Some ArithmeticOverflow | 7->Some BoundExceeded | 8->Some CostExceeded
  | 9->Some CodecMalformed | 14->Some RequestMismatch | 16->Some UnsupportedSemantic
  | 21->Some TypeMismatch | 23->Some MissingRequiredEntry | 24->Some UnexpectedEntry | _->None

type phase = Running | Ended | Refused of refusal
type symbol = { symbol_type : string; payload : string }
type event = OnSymbol of symbol | OnEnd
type label = SymbolLabel of symbol | EndLabel
type transition = { ordinal:int; from_state:string; to_state:string; label:label; emits:string list }
type machine = { name:string; symbol_type:string; width:int; max_count:int; cs:int64; ce:int64;
  ct:int64; co:int64; states:string list; initial:string; signals:string list; transitions:transition list }
type snapshot = { state:string; phase:phase; cursor:int; stream:symbol array; outputs:string list;
  cost:int64; budget:int64 }
type step_kind = Continue | Accept | Refuse of refusal
type step_result = { kind:step_kind; snapshot:snapshot; selected_ordinal:int option; charged:int64 }
type decode_result = Decoded of symbol array * int64 | DecodeRefused of refusal * int64
type run_result = Advanced of snapshot * int64 * step_result list
  | RunRefused of refusal * snapshot * int64 * step_result list

let max_law_bytes = 2 * 1024 * 1024

let read_law path =
  try
    let path_stat = Unix.lstat path in
    if path_stat.Unix.st_kind <> Unix.S_REG then Error "RequestMismatch: Stage0 law path is not a regular file"
    else
      let fd = Unix.openfile path [Unix.O_RDONLY; Unix.O_NONBLOCK] 0 in
      Fun.protect ~finally:(fun () -> Unix.close fd) (fun () ->
        let opened = Unix.fstat fd in
        if opened.Unix.st_kind <> Unix.S_REG
           || opened.Unix.st_dev <> path_stat.Unix.st_dev
           || opened.Unix.st_ino <> path_stat.Unix.st_ino then
          Error "RequestMismatch: Stage0 law descriptor identity changed"
        else
          let buffer = Buffer.create 4096 and chunk = Bytes.create 4096 in
          let rec loop remaining =
            let requested = min (Bytes.length chunk) (remaining + 1) in
            match Unix.read fd chunk 0 requested with
            | 0 -> Ok (Buffer.contents buffer)
            | count when count > remaining -> Error "RequestMismatch: Stage0 law exceeds 2097152 bytes"
            | count -> Buffer.add_subbytes buffer chunk 0 count; loop (remaining - count)
          in
          loop max_law_bytes)
  with Unix.Unix_error (error, operation, _) ->
    Error (Printf.sprintf "RequestMismatch: %s: %s" operation (Unix.error_message error))

let gate stage0_law =
  let* bytes = read_law stage0_law in
  if String.equal (Finite_input_sha256.hex (Finite_input_sha256.digest bytes)) authorized_law_sha256
  then Ok () else Error "RequestMismatch: Stage0 law digest mismatch"

let verify_stage0_law ~stage0_law = gate stage0_law

module U64 = struct
  type t = int64
  let compare = Int64.unsigned_compare
  let max = Int64.minus_one
  let add a b = let c=Int64.add a b in if compare c a < 0 then None else Some c
  let mul a b = if b=0L then Some 0L else if compare a (Int64.unsigned_div max b)>0 then None else Some (Int64.mul a b)
  let sub a b = if compare a b<0 then None else Some (Int64.sub a b)
  let to_string x =
    if x=0L then "0" else let rec loop n acc = if n=0L then acc else
      let q=Int64.unsigned_div n 10L and r=Int64.unsigned_rem n 10L in
      loop q (Char.escaped (Char.chr (48+Int64.to_int r)) ^ acc) in loop x ""
  let of_string s =
    if s="" || String.exists (function '0'..'9'->false|_->true) s then None else
    let rec loop i acc = if i=String.length s then Some acc else
      match mul acc 10L with None->None | Some x ->
        (match add x (Int64.of_int (Char.code s.[i]-48)) with None->None|Some y->loop(i+1)y)
    in loop 0 0L
end

let parse_int s = match int_of_string_opt s with Some n->Ok n | None->Error "CodecMalformed"
let atom = function Sexp.Atom s->Ok s | _->Error "CodecMalformed"
let headed h = function Sexp.List (Sexp.Atom x::xs) when x=h->Ok xs | _->Error "CodecMalformed"

let decode_hex text =
  let digit = function '0'..'9' as c->Some(Char.code c-48)|'a'..'f' as c->Some(Char.code c-87)|_->None in
  if String.length text mod 2 <> 0 then Error "CodecMalformed" else
  let out=Bytes.create (String.length text/2) in
  let rec loop i = if i=Bytes.length out then Ok(Bytes.unsafe_to_string out) else
    match digit text.[2*i],digit text.[2*i+1] with Some a,Some b->Bytes.set out i (Char.chr(a*16+b));loop(i+1)|_->Error "CodecMalformed" in loop 0

let literal input_type width text =
  match String.index_opt text ':' with None->Error "CodecMalformed" | Some i ->
    let* n=parse_int(String.sub text 0 i) in let* payload=decode_hex(String.sub text (i+1) (String.length text-i-1)) in
    if n<>String.length payload || n>width then Error "BoundExceeded" else Ok {symbol_type=input_type;payload}

let u16le n =
  String.init 2 (fun i -> Char.chr ((n lsr (8 * i)) land 0xff))

let u32le n =
  let n = Int64.of_int n in
  String.init 4 (fun i ->
    Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical n (8 * i)) 0xffL)))

let semantic_ir_id bytes =
  let domain = "rune-semantic-ir-v1" in
  let framed =
    u16le (String.length domain) ^ domain ^ u16le 1 ^ String.make 1 (Char.chr 1)
    ^ u32le (String.length bytes) ^ bytes
  in
  Finite_input_sha256.hex (Finite_input_sha256.digest framed)

let authorized_semantic_ir_ids =
  [ "66a213634320af1eba59ade6fc6466345bc91a19fb5f075a46bf8acb67fabe6c";
    "8e7a2968db6c157a2c9dcb3e9d3d9c28336a0a3647052c0ae01d4d9754ce68a8";
    "352710aa69d6e4e870b02c92311ce90f335d1499b571d98f9e6c89cb9910f713";
    "912523f97db4c2cd369da3d137374438759f6bd68c0fd0d57292e34484003768";
    "873a617418ce873c6c98a45a9a9c436f930417d37e67f826baace3b715735072";
    "78f3497421a757d740f4c36bba39e756ecb54c12681ee20d0f9d77fb06b14196" ]

let machine_of_ir ~stage0_law bytes =
  let* ()=gate stage0_law in
  let ir_id = semantic_ir_id bytes in
  let* () =
    if List.exists (String.equal ir_id) authorized_semantic_ir_ids then Ok ()
    else Error "RequestMismatch: SemanticIrId is outside the frozen P0 allowlist"
  in
  let* sexp = Finite_input_ir.decode bytes in
  match sexp with
  | Sexp.List (Sexp.Atom "actor"::Sexp.Atom name::states_s::initial_s::input_s::events_s::rest) ->
    let* states_b=headed "states" states_s in let* states=result_all(List.map atom states_b) in
    let* initial=match initial_s with Sexp.List[Sexp.Atom"initial";Sexp.Atom s]->Ok s|_->Error"CodecMalformed" in
    let* symbol_type,width,max_count,cs,ce,ct,co = match input_s with
      | Sexp.List[Sexp.Atom"input";Sexp.List[Sexp.Atom"symbol";Sexp.Atom t;Sexp.List[Sexp.Atom"bytes";Sexp.Atom w]];
        Sexp.List[Sexp.Atom"stream";Sexp.List[Sexp.Atom"vector";Sexp.Atom n;Sexp.Atom _]];
        Sexp.List[Sexp.Atom"cost";Sexp.List[Sexp.Atom"on-symbol";Sexp.Atom a];Sexp.List[Sexp.Atom"on-end";Sexp.Atom b];
          Sexp.List[Sexp.Atom"transition";Sexp.Atom c];Sexp.List[Sexp.Atom"emit";Sexp.Atom d]]]->
        let* w=parse_int w and* n=parse_int n in
        (match U64.of_string a,U64.of_string b,U64.of_string c,U64.of_string d with Some a,Some b,Some c,Some d->Ok(t,w,n,a,b,c,d)|_->Error"CodecMalformed")
      | _->Error"CodecMalformed" in
    let* ev=headed "events" events_s in
    let* signals=result_all(List.map(function Sexp.List[Sexp.Atom"event";Sexp.Atom s]->Ok s|_->Error"CodecMalformed") ev) in
    let transitions_s=List.find_opt(function Sexp.List(Sexp.Atom"transitions"::_)->true|_->false) rest in
    let* transitions_b=match transitions_s with Some s->headed"transitions"s|None->Error"CodecMalformed" in
    let parse_transition ordinal = function
      | Sexp.List[Sexp.Atom"transition";Sexp.List[Sexp.Atom"from";Sexp.Atom f];Sexp.List[Sexp.Atom"to";Sexp.Atom t];lab;Sexp.List(Sexp.Atom"emits"::es)]->
        let* label=match lab with Sexp.List[Sexp.Atom"input";Sexp.Atom"end"]->Ok EndLabel
          | Sexp.List[Sexp.Atom"input";Sexp.List[Sexp.Atom"symbol";Sexp.Atom typ;Sexp.Atom lit]]->let* x=literal typ width lit in Ok(SymbolLabel x)
          | _->Error"CodecMalformed" in let* emits=result_all(List.map atom es) in Ok{ordinal;from_state=f;to_state=t;label;emits}
      | _->Error"CodecMalformed" in
    let* transitions=result_all(List.mapi parse_transition transitions_b) in
    Ok{name;symbol_type;width;max_count;cs;ce;ct;co;states;initial;signals;transitions}
  | _->Error"CodecMalformed"

let machine_symbol_type machine = machine.symbol_type

let u32_at bytes pos =
  if pos+4>String.length bytes then None else Some(Char.code bytes.[pos] lor (Char.code bytes.[pos+1] lsl 8)
    lor (Char.code bytes.[pos+2] lsl 16) lor (Char.code bytes.[pos+3] lsl 24))

let valid_utf8 bytes =
  let n = String.length bytes in
  let continuation i = i < n && let c = Char.code bytes.[i] in c >= 0x80 && c <= 0xbf in
  let rec loop i =
    if i = n then true
    else
      let c = Char.code bytes.[i] in
      if c <= 0x7f then loop (i + 1)
      else if c >= 0xc2 && c <= 0xdf then continuation (i + 1) && loop (i + 2)
      else if c = 0xe0 then i + 2 < n && Char.code bytes.[i + 1] >= 0xa0
        && Char.code bytes.[i + 1] <= 0xbf && continuation (i + 2) && loop (i + 3)
      else if (c >= 0xe1 && c <= 0xec) || (c >= 0xee && c <= 0xef) then
        continuation (i + 1) && continuation (i + 2) && loop (i + 3)
      else if c = 0xed then i + 2 < n && Char.code bytes.[i + 1] >= 0x80
        && Char.code bytes.[i + 1] <= 0x9f && continuation (i + 2) && loop (i + 3)
      else if c = 0xf0 then i + 3 < n && Char.code bytes.[i + 1] >= 0x90
        && Char.code bytes.[i + 1] <= 0xbf && continuation (i + 2) && continuation (i + 3) && loop (i + 4)
      else if c >= 0xf1 && c <= 0xf3 then continuation (i + 1) && continuation (i + 2)
        && continuation (i + 3) && loop (i + 4)
      else if c = 0xf4 then i + 3 < n && Char.code bytes.[i + 1] >= 0x80
        && Char.code bytes.[i + 1] <= 0x8f && continuation (i + 2) && continuation (i + 3) && loop (i + 4)
      else false
  in
  loop 0

let valid_symbol_type atom =
  let n = String.length atom in
  n > 0 && n <= 128 && valid_utf8 atom
  && String.for_all (fun c ->
    let byte = Char.code c in
    byte > 0x20 && c <> '(' && c <> ')' && c <> '"' && c <> ';' && byte <> 0x7f) atom

let decode_stream ~stage0_law ~symbol_type ~width ~max_count bytes =
  match gate stage0_law with Error _->DecodeRefused(RequestMismatch,0L)|Ok () ->
  if not (valid_symbol_type symbol_type) then DecodeRefused(TypeMismatch,0L)
  else if width < 0 || width > 32 || max_count < 0 || max_count > 65535 then
    DecodeRefused(BoundExceeded,0L)
  else
  let n=String.length bytes and pos=ref 0 in
  let consume ()=if !pos<n then let c=bytes.[!pos] in incr pos;Some c else None in
  match consume() with
  | Some '\008' -> (match u32_at bytes !pos with
      | None->pos:=n;DecodeRefused(CodecMalformed,Int64.of_int !pos)
      | Some count->pos:=!pos+4;if count>max_count then DecodeRefused(BoundExceeded,Int64.of_int !pos) else
        let rec symbols i acc = if i=count then
          if !pos=n then Decoded(Array.of_list(List.rev acc),Int64.of_int !pos)
          else (incr pos;DecodeRefused(CodecMalformed,Int64.of_int !pos))
        else match consume() with
          | Some '\006' -> (match u32_at bytes !pos with None->pos:=n;DecodeRefused(CodecMalformed,Int64.of_int !pos)
              | Some len->pos:=!pos+4;if len>width then DecodeRefused(BoundExceeded,Int64.of_int !pos)
                else if !pos+len>n then (pos:=n;DecodeRefused(CodecMalformed,Int64.of_int !pos))
                else let payload=String.sub bytes !pos len in pos:=!pos+len;symbols(i+1)({symbol_type;payload}::acc))
          | Some _->DecodeRefused(CodecMalformed,Int64.of_int !pos)
          | None->DecodeRefused(CodecMalformed,Int64.of_int !pos)
        in symbols 0 [])
  | Some _->DecodeRefused(CodecMalformed,1L)
  | None->DecodeRefused(CodecMalformed,0L)

let with_charge snap charge =
  match U64.sub snap.budget charge,U64.add snap.cost charge with
  | None,_->Error CostExceeded | _,None->Error ArithmeticOverflow
  | Some budget,Some cost->Ok {snap with budget;cost}

let refuse snap reason charged selected = {kind=Refuse reason;snapshot={snap with phase=Refused reason};selected_ordinal=selected;charged}

let output_capacity machine =
  let max_emits =
    List.fold_left (fun maximum transition -> max maximum (List.length transition.emits)) 0
      machine.transitions
  in
  match U64.add (Int64.of_int machine.max_count) 1L with
  | None -> Error ArithmeticOverflow
  | Some steps ->
    (match U64.mul steps (Int64.of_int max_emits) with
    | None -> Error ArithmeticOverflow
    | Some capacity when U64.compare capacity (Int64.of_int max_int) > 0 -> Error BoundExceeded
    | Some capacity -> Ok (Int64.to_int capacity))

let bounded_list_length maximum values =
  let rec loop count = function
    | [] -> Some count
    | _ when count = maximum -> None
    | _ :: rest -> loop (count + 1) rest
  in
  loop 0 values

let validate_snapshot_structure machine snap =
  if Array.length snap.stream > machine.max_count then Some BoundExceeded
  else if snap.cursor < 0 || snap.cursor > Array.length snap.stream then Some UnexpectedEntry
  else if not (List.exists (String.equal snap.state) machine.states) then Some UnexpectedEntry
  else if Array.exists (fun (symbol : symbol) -> not (String.equal symbol.symbol_type machine.symbol_type)) snap.stream
  then Some TypeMismatch
  else if Array.exists (fun (symbol : symbol) -> String.length symbol.payload > machine.width) snap.stream
  then Some BoundExceeded
  else
    match output_capacity machine with
    | Error reason -> Some reason
    | Ok capacity ->
      (match bounded_list_length capacity snap.outputs with
      | None -> Some BoundExceeded
      | Some _ when not (List.for_all (fun output -> List.exists (String.equal output) machine.signals) snap.outputs) ->
        Some TypeMismatch
      | Some _ -> None)

let step_unsafe machine snap event =
  match validate_snapshot_structure machine snap with
  | Some reason -> refuse snap reason 0L None
  | None -> match snap.phase with
  | Refused reason->{kind=Refuse reason;snapshot=snap;selected_ordinal=None;charged=0L}
  | Ended -> let charge=match event with OnSymbol _->machine.cs|OnEnd->machine.ce in
    (match with_charge snap charge with Ok s->refuse s UnexpectedEntry charge None|Error r->refuse snap r 0L None)
  | Running ->
    let outgoing=List.filter(fun t->t.from_state=snap.state)machine.transitions in
    let select candidates event_match event_cost zero_reason =
      let k=List.length candidates in let comparisons=if k=0 then 1 else k in
      match U64.mul (Int64.of_int comparisons) event_cost with None->refuse snap ArithmeticOverflow 0L None|Some charge->
      (match with_charge snap charge with Error r->refuse snap r 0L None|Ok charged_snap->
        let hits=List.filter event_match candidates in
        match hits with
        | []->refuse charged_snap zero_reason charge None
        | _::_::_->refuse charged_snap AmbiguousTransition charge None
        | [selected]->
          (match output_capacity machine with
          | Error reason -> refuse charged_snap reason charge None
          | Ok capacity ->
            (match bounded_list_length capacity charged_snap.outputs with
            | None -> refuse charged_snap BoundExceeded charge None
            | Some output_count when List.length selected.emits > capacity - output_count ->
              refuse charged_snap BoundExceeded charge None
            | Some _ ->
          (match U64.mul (Int64.of_int(List.length selected.emits)) machine.co with None->refuse charged_snap ArithmeticOverflow charge None
          | Some emit_cost->match U64.add machine.ct emit_cost with None->refuse charged_snap ArithmeticOverflow charge None
            | Some finish->match with_charge charged_snap finish with Error r->refuse charged_snap r charge None
              | Ok final->
                let outputs=final.outputs@selected.emits in let phase=match event with OnEnd->Ended|_->Running in
                let cursor=match event with OnSymbol _->final.cursor+1|OnEnd->final.cursor in
                let kind=match event with OnEnd->Accept|_->Continue in
                {kind;snapshot={final with state=selected.to_state;phase;cursor;outputs};selected_ordinal=Some selected.ordinal;
                 charged=Int64.add charge finish}))))
    in
    match event with
    | OnSymbol sym when sym.symbol_type<>machine.symbol_type->refuse snap TypeMismatch 0L None
    | OnSymbol sym when String.length sym.payload>machine.width->refuse snap BoundExceeded 0L None
    | OnSymbol _ when snap.cursor<0 || snap.cursor>=Array.length snap.stream->refuse snap UnexpectedEntry 0L None
    | OnSymbol sym when snap.stream.(snap.cursor)<>sym ->
      (match with_charge snap machine.cs with Ok s->refuse s RequestMismatch machine.cs None|Error r->refuse snap r 0L None)
    | OnSymbol sym -> let candidates=List.filter(function{label=SymbolLabel _;_}->true|_->false)outgoing in
      let zero=if List.exists(function{label=EndLabel;_}->true|_->false)outgoing then UnexpectedEntry else NoTransition in
      select candidates (function{label=SymbolLabel x;_}->x=sym|_->false) machine.cs zero
    | OnEnd when snap.cursor<>Array.length snap.stream ->
      (match with_charge snap machine.ce with Ok s->refuse s MissingRequiredEntry machine.ce None|Error r->refuse snap r 0L None)
    | OnEnd -> let candidates=List.filter(function{label=EndLabel;_}->true|_->false)outgoing in
      select candidates (fun _->true) machine.ce MissingRequiredEntry

let step ~stage0_law machine snap event = match gate stage0_law with Ok()->Ok(step_unsafe machine snap event)|Error e->Error e

let run_word ~stage0_law machine ~budget bytes =
  let* ()=gate stage0_law in
  match decode_stream ~stage0_law ~symbol_type:machine.symbol_type ~width:machine.width ~max_count:machine.max_count bytes with
  | DecodeRefused(reason,cost)->Ok(RunRefused(reason,{state=machine.initial;phase=Refused reason;cursor=0;stream=[||];outputs=[];cost=0L;budget},cost,[]))
  | Decoded(stream,decode_cost)->
    let rec loop trace snap = if snap.cursor=Array.length stream then
      let r=step_unsafe machine snap OnEnd in let trace=List.rev(r::trace) in
      match r.kind with Accept->Advanced(r.snapshot,decode_cost,trace)|Refuse x->RunRefused(x,r.snapshot,decode_cost,trace)|Continue->RunRefused(UnsupportedSemantic,r.snapshot,decode_cost,trace)
    else let r=step_unsafe machine snap (OnSymbol stream.(snap.cursor)) in match r.kind with
      Continue->loop (r::trace) r.snapshot|Refuse x->RunRefused(x,r.snapshot,decode_cost,List.rev(r::trace))
      |Accept->RunRefused(UnsupportedSemantic,r.snapshot,decode_cost,List.rev(r::trace))
    in Ok(loop [] {state=machine.initial;phase=Running;cursor=0;stream;outputs=[];cost=0L;budget})

let decode_result_class ~stage0_law bytes =
  let* ()=gate stage0_law in
  if bytes="\x40\x0b" then Ok(`Advanced)
  else if String.length bytes=4 && String.sub bytes 0 3="\x43\x0c\x78" then
    match refusal_of_tag(Char.code bytes.[3])with Some r->Ok(`Refused r)|None->Error"CodecMalformed"
  else Error"CodecMalformed"

let decode_phase ~stage0_law bytes =
  let* ()=gate stage0_law in
  if bytes="\x01" then Ok Running else if bytes="\x02" then Ok Ended
  else if String.length bytes=2 && bytes.[0]='\x03' then match refusal_of_tag(Char.code bytes.[1])with Some r->Ok(Refused r)|None->Error"CodecMalformed"
  else Error"CodecMalformed"
