module Sexp = Sexplib0.Sexp

let max_bytes = 2 * 1024 * 1024
let profile_version = 1

exception Refused of string
exception Codec_fault of int * int * string option * string option
let refuse fmt = Printf.ksprintf (fun s -> raise (Refused s)) fmt
let codec_fault ?(ordinal=max_int) ?expected ?actual tag =
  raise (Codec_fault(tag,ordinal,expected,actual))

let digest = Finite_input_sha256.digest
let frame s =
  let n = String.length s in
  let b = Bytes.create (8 + n) in
  for i = 0 to 7 do
    Bytes.set b i (Char.chr ((n lsr (8 * (7 - i))) land 0xff))
  done;
  Bytes.blit_string s 0 b 8 n;
  Bytes.unsafe_to_string b

let d label fields = digest (String.concat "" (List.map frame (label :: fields)))
let classifier_identity =
  let hex="593194dc804fb547718b90ff1910a75d651df17b282c1e764a42ac67a893798f" in
  String.init 32 (fun i -> int_of_string ("0x" ^ String.sub hex (2*i) 2) |> Char.chr)

type classifier = { semantic:string list; nonsemantic:string list; refused:string list }
let split_comma s = String.split_on_char ',' s
let parse_classifier bytes =
  if digest bytes <> classifier_identity then
    refuse "profile classifier identity";
  match String.split_on_char '\n' bytes with
  | ["actor-execution-profile-classifier-v1"; semantic; nonsemantic; refused; ""] ->
      let strip prefix line =
        let n=String.length prefix in
        if String.length line<n || String.sub line 0 n<>prefix then refuse "profile classifier schema";
        split_comma (String.sub line n (String.length line-n)) in
      {semantic=strip "semantic=" semantic;nonsemantic=strip "nonsemantic=" nonsemantic;
       refused=strip "refused=" refused}
  | _ -> refuse "profile classifier schema"

let read_bounded_file label path =
  let ic=open_in_bin path and buffer=Buffer.create 4096 and chunk=Bytes.create 8192 in
  let rec loop total = match input ic chunk 0 (Bytes.length chunk) with
    | 0 -> ()
    | n -> if total+n>max_bytes then begin close_in_noerr ic;refuse "%s BoundExceeded" label end;
      Buffer.add_subbytes buffer chunk 0 n;loop(total+n) in
  (try loop 0;close_in ic;Buffer.contents buffer with e->close_in_noerr ic;raise e)

let load_classifier () =
  let path=Filename.concat (Filename.dirname Sys.executable_name) Actor_classifier.filename in
  parse_classifier (read_bounded_file "profile classifier" path)

let run_scry_captured executable source =
  (* Scry accepts regular files only. Hand it the exact captured bytes through a
     private 0700 directory and an exclusively created 0600 file, then remove both. *)
  Random.self_init ();
  let dir = Filename.concat (Filename.get_temp_dir_name ())
      (Printf.sprintf "rune-actor-%d-%08x" (Unix.getpid ()) (Random.bits ())) in
  (try Unix.mkdir dir 0o700 with Unix.Unix_error _ -> refuse "scry captured source custody");
  let path = Filename.concat dir "captured.rune" in
  let cleanup () =
    (try Sys.remove path with _ -> ());
    (try Unix.rmdir dir with _ -> ()) in
  Fun.protect ~finally:cleanup (fun () ->
    (try
       let fd = Unix.openfile path [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] 0o600 in
       let oc = Unix.out_channel_of_descr fd in
       set_binary_mode_out oc true;
       (try output_string oc source; flush oc; close_out oc
        with e -> close_out_noerr oc; raise e)
     with Unix.Unix_error _ | Sys_error _ -> refuse "scry captured source custody");
    let null = Unix.openfile "/dev/null" [Unix.O_RDONLY] 0 in
    let output_read,output_write=Unix.pipe() in
    Unix.set_close_on_exec output_read;
    let pid = try Unix.create_process executable [|executable;path|] null output_write Unix.stderr
      with e -> Unix.close null;Unix.close output_read;Unix.close output_write;raise e in
    Unix.close null;Unix.close output_write;
    let ic=Unix.in_channel_of_descr output_read and buffer=Buffer.create 4096 and chunk=Bytes.create 8192 in
    let rec read total = match input ic chunk 0 (Bytes.length chunk) with
      | 0 -> ()
      | n -> if total+n>max_bytes then refuse "typed IR BoundExceeded";
        Buffer.add_subbytes buffer chunk 0 n;read(total+n) in
    (try read 0 with e->close_in_noerr ic;(try Unix.kill pid Sys.sigkill with _->());
      ignore(Unix.waitpid [] pid);raise e);
    close_in ic;
    match snd(Unix.waitpid [] pid) with
    | Unix.WEXITED 0 -> Buffer.contents buffer
    | _ -> refuse "scry refused captured source")

type transition = { ordinal:int; from_s:string; to_s:string; signal:string;
                    precondition:string option; invoke:string option;
                    guard_populated:bool; effects_populated:bool; unknown_fields:string list }
type actor = { name:string; states:string list; initial:string; events:string list;
               transitions:transition list; rungs:(string * string) list;
               postconditions:(string * string list) list }
type obligation_kind = Pre | Post
type obligation = { machine:string; from_s:string; to_s:string; signal:string;
                    kind:obligation_kind; expression:string; odigest:string }
type invocation = { imachine:string; ifrom:string; ito:string; isignal:string;
                    child:string; idigest:string }
type candidate = { edge:int; cfrom:string; cto:string; csignal:string; cdigest:string }
type verdict = Succeeded | ChildRefused | Unknown
type choice = Declined | Selected of int
type exchange = Eval of int * obligation * bool
              | Settle of int * invocation * verdict
              | Choose of int * string * candidate list * string * choice
type transcript = { classifier:string; source_id:string; ir_id:string; state:string;
                    exchanges:exchange array; bytes:string; tdigest:string }

let atom = function Sexp.Atom x -> x | _ -> refuse "expected atom"
let list = function Sexp.List xs -> xs | _ -> refuse "expected list"
let clause = function Sexp.List (Sexp.Atom h :: xs) -> h,xs | _ -> refuse "malformed clause"
let phrase = function Sexp.Atom x -> x | x -> Sexp.to_string x
let exactly_one what = function [x] -> x | _ -> refuse "%s cardinality" what
let required what = function Some x -> x | None -> refuse "missing %s" what

let parse_transition ordinal sx =
  let head, body = clause sx in
  if head <> "transition" then refuse "transitions: expected transition";
  let from_s = ref None and to_s = ref None and signal = ref None
  and precondition = ref None and invoke = ref None and guard_populated=ref false
  and effects_populated=ref false and unknown_fields=ref [] in
  List.iter (fun sub ->
    let k, vs = clause sub in
    match k with
    | "from" -> from_s := Some (atom (exactly_one "from" vs))
    | "to" -> to_s := Some (atom (exactly_one "to" vs))
    | "on" -> signal := Some (atom (exactly_one "on" vs))
    | "precondition" -> precondition := Some (phrase (exactly_one "precondition" vs))
    | "invoke" -> invoke := Some (atom (exactly_one "invoke" vs))
    | "when" -> guard_populated:=true
    | "do" -> effects_populated:=true
    | other -> unknown_fields:=other::!unknown_fields) body;
  { ordinal; from_s=required "transition.from" !from_s; to_s=required "transition.to" !to_s;
    signal=required "transition.on" !signal; precondition= !precondition; invoke= !invoke;
    guard_populated= !guard_populated;effects_populated= !effects_populated;
    unknown_fields= !unknown_fields }

let parse_actor classifier bytes =
  if String.length bytes > max_bytes then refuse "typed IR BoundExceeded";
  let root = match Parsexp.Single.parse_string bytes with
    | Ok x -> x | Error e -> refuse "typed IR malformed: %s" (Parsexp.Parse_error.message e) in
  let head, body = clause root in
  if head <> "actor" then refuse "expected actor IR";
  let name, sections = match body with Sexp.Atom n :: xs -> n,xs | _ -> refuse "actor name" in
  let states = ref None and initial = ref None and events = ref None
  and transitions = ref None and rungs = ref [] and postconditions = ref [] in
  let populated_refused = ref [] and unknown = ref [] in
  List.iter (fun section ->
    let k, xs = clause section in
    match k with
    | "states" -> states := Some (List.map atom xs)
    | "initial" -> initial := Some (atom (exactly_one "initial" xs))
    | "events" -> events := Some (List.map (fun e -> let h,v=clause e in
        if h<>"event" then refuse "events: expected event"; atom (exactly_one "event" v)) xs)
    | "transitions" -> transitions := Some (List.mapi parse_transition xs)
    | "rungs" -> rungs := List.map (fun r -> match clause r with
        | "rung", [Sexp.Atom s; Sexp.Atom v] -> s,v | _ -> refuse "malformed rung") xs
    | "postconditions" -> postconditions := List.map (fun p -> match clause p with
        | "postcondition", [st; text] ->
            let sk,sv=clause st in if sk<>"state" then refuse "postcondition state";
            let state=atom (exactly_one "postcondition state" sv) in
            state,List.map phrase (list text)
        | _ -> refuse "malformed postcondition") xs
    | "compass" | "narrative" | "rune-source" -> ()
    | "guards" when xs <> [] -> populated_refused := "guards" :: !populated_refused
    | "effects" when xs <> [] -> populated_refused := "effect_decls" :: !populated_refused
    | "permits" when xs <> [] -> populated_refused := "permits" :: !populated_refused
    | "gates" when xs <> [] -> populated_refused := "gates" :: !populated_refused
    | "criteria" when xs <> [] -> populated_refused := "criteria" :: !populated_refused
    | "conditions" when xs <> [] -> populated_refused := "conditions" :: !populated_refused
    | "relations" when xs <> [] -> populated_refused := "relations" :: !populated_refused
    | "ambient" when xs <> [] -> populated_refused := "ambient" :: !populated_refused
    | "guards" | "effects" | "permits" | "gates" | "criteria" | "conditions" | "relations" | "ambient" -> ()
    | other -> unknown := other :: !unknown) sections;
  let actor = { name; states=required "states" !states; initial=required "initial" !initial;
    events=required "events" !events; transitions=required "transitions" !transitions;
    rungs= !rungs; postconditions= !postconditions } in
  if List.exists (fun t->t.guard_populated) actor.transitions then
    populated_refused:="transitions.guard"::!populated_refused;
  if List.exists (fun t->t.effects_populated) actor.transitions then
    populated_refused:="transitions.effects"::!populated_refused;
  List.iter (fun t->unknown:=List.rev_append t.unknown_fields !unknown) actor.transitions;
  let ordered = List.filter (fun field -> List.mem field !populated_refused) classifier.refused in
  let unknown = List.sort_uniq String.compare !unknown in
  if ordered<>[] || unknown<>[] then refuse "unsupported populated fields: %s"
      (String.concat "," (ordered @ List.map (fun x -> "unknown:"^x) unknown));
  let outgoing s = List.exists (fun (t:transition) -> t.from_s=s) actor.transitions in
  List.iter (fun (s,v) ->
    if not (List.mem s actor.states) || not (v="compelled" || v="choose") then refuse "rung-totality";
    if List.length (List.filter (fun (x,_) -> x=s) actor.rungs) <> 1 then refuse "rung-totality") actor.rungs;
  List.iter (fun s ->
    let n=List.length (List.filter (fun (x,_) -> x=s) actor.rungs) in
    if (outgoing s && n<>1) || ((not (outgoing s)) && n<>0) then refuse "rung-totality") actor.states;
  actor

let obligation_digest o =
  digest (String.concat "" (List.map frame [o.machine;o.from_s;o.to_s;o.signal;
    (match o.kind with Pre->"precondition"|Post->"postcondition");o.expression]))
let invocation_digest i = digest (String.concat "" (List.map frame
  [i.imachine;i.ifrom;i.ito;i.isignal;"invoke";i.child]))

type decoder = { s:string; mutable p:int; mutable ordinal:int option }
let decoder_ordinal d = Option.value ~default:max_int d.ordinal
let take d n = if n<0 || d.p > String.length d.s - n then codec_fault ~ordinal:(decoder_ordinal d) 6;
  let x=String.sub d.s d.p n in d.p<-d.p+n; x
let u8 d = Char.code (take d 1).[0]
let u32 d = let x=take d 4 in
  ((Char.code x.[0]) lsl 24) lor ((Char.code x.[1]) lsl 16) lor
  ((Char.code x.[2]) lsl 8) lor Char.code x.[3]
let valid_utf8 s =
  let decoder=Uutf.decoder ~encoding:`UTF_8 (`String s) in
  let rec loop () = match Uutf.decode decoder with
    | `Uchar _ -> loop () | `End -> true | `Malformed _ -> false | `Await -> assert false in
  loop ()
let text d = let n=u32 d in if n>max_bytes then codec_fault ~ordinal:(decoder_ordinal d) 8;
  let s=take d n in if not(valid_utf8 s) then codec_fault ~ordinal:(decoder_ordinal d) 5;s
let raw_digest d = take d 32
let put_u8 b n = Buffer.add_char b (Char.chr n)
let put_u32 b n = for i=3 downto 0 do put_u8 b ((n lsr (8*i)) land 0xff) done
let put_u64 b n = for i=7 downto 0 do
  put_u8 b Int64.(to_int (logand (shift_right_logical n (8*i)) 0xffL)) done
let put_text b s = put_u32 b (String.length s); Buffer.add_string b s
let candidate_bytes c = let b=Buffer.create 80 in put_u32 b c.edge; put_text b c.cfrom;
  put_text b c.cto; put_text b c.csignal; Buffer.add_string b c.cdigest; Buffer.contents b
let candidate_digest classifier source ir edge from_s to_s signal =
  let e=Bytes.create 4 in for i=0 to 3 do Bytes.set e i (Char.chr ((edge lsr (8*(3-i))) land 0xff)) done;
  d "actor-candidate-v1" [classifier;source;ir;Bytes.unsafe_to_string e;from_s;to_s;signal]
let candidate_set_digest classifier source ir state cs =
  d "actor-candidate-set-v1" (classifier::source::ir::state::List.map candidate_bytes cs)

let decode_transcript bytes =
  if String.length bytes > max_bytes then codec_fault 8;
  let x={s=bytes;p=0;ordinal=None} in if take x 4<>"RAET" || u8 x<>profile_version then codec_fault 5;
  let classifier=raw_digest x and source_id=raw_digest x and ir_id=raw_digest x and state=text x in
  let count=u32 x in if count > (String.length bytes-x.p)/5 then codec_fault 8;
  let exchanges=Array.init count (fun expected ->
    x.ordinal<-None;
    let ordinal=u32 x in if ordinal<>expected then codec_fault ~ordinal (if ordinal<expected then 2 else 3);
    x.ordinal<-Some ordinal;
    match u8 x with
    | 0 -> let machine=text x and from_s=text x and to_s=text x and signal=text x in
      let kind=match text x with "precondition"->Pre|"postcondition"->Post|_->codec_fault ~ordinal 5 in
      let expression=text x and claimed=raw_digest x in
      let o={machine;from_s;to_s;signal;kind;expression;odigest=claimed} in
      let actual=obligation_digest o in
      if actual<>claimed then codec_fault ~ordinal ~expected:actual ~actual:claimed 10;
      let answer=match u8 x with 0->false|1->true|_->codec_fault ~ordinal 5 in Eval(ordinal,o,answer)
    | 1 -> let imachine=text x and ifrom=text x and ito=text x and isignal=text x and child=text x in
      let claimed=raw_digest x in let i={imachine;ifrom;ito;isignal;child;idigest=claimed} in
      let actual=invocation_digest i in
      if actual<>claimed then codec_fault ~ordinal ~expected:actual ~actual:claimed 10;
      let v=match u8 x with 0->Succeeded|1->ChildRefused|2->Unknown|_->codec_fault ~ordinal 5 in Settle(ordinal,i,v)
    | 2 -> let st=text x in let n=u32 x in if n>(String.length bytes-x.p)/48 then codec_fault ~ordinal 8;
      let cs=List.init n (fun _ -> let edge=u32 x and cfrom=text x and cto=text x and csignal=text x in
        let claimed=raw_digest x in let actual=candidate_digest classifier source_id ir_id edge cfrom cto csignal in
        if actual<>claimed then codec_fault ~ordinal ~expected:actual ~actual:claimed 11; {edge;cfrom;cto;csignal;cdigest=claimed}) in
      let claimed=raw_digest x in let actual=candidate_set_digest classifier source_id ir_id st cs in
      if actual<>claimed then codec_fault ~ordinal ~expected:actual ~actual:claimed 11;
      let c=match u8 x with 0->Declined|1->Selected(u32 x)|_->codec_fault ~ordinal 5 in Choose(ordinal,st,cs,claimed,c)
    | _ -> codec_fault ~ordinal 12) in
  x.ordinal<-None;
  if x.p<>String.length bytes then codec_fault 7;
  {classifier;source_id;ir_id;state;exchanges;bytes;tdigest=d "actor-transcript-v1" [bytes]}

type counters = { mutable inspected:int64; mutable evaluated:int64; mutable children:int64;
                  mutable eligible:int64; mutable chooser:int64; mutable consumed:int64 }
type refusal = NoEligible | PreDenied of string | ChildDenied of string | ChildUnknown of string |
               PostDenied of string | Compelled of int | ChoiceDeclined | ChoiceRange of int*int | InvalidEdge
type outcome = Advanced of string*string | MachineRefused of refusal |
               TranscriptRefused of int*int*string option*string option

let execute actor source_id ir_id tr =
  let current=tr.state in
  let cursor=ref 0 and fault=ref None in
  let counters={inspected=0L;evaluated=0L;children=0L;eligible=0L;chooser=0L;consumed=0L} in
  let set_fault x = if !fault=None then fault:=Some x in
  if tr.classifier<>classifier_identity then
    set_fault(4,max_int,Some classifier_identity,Some tr.classifier)
  else if tr.source_id<>source_id then
    set_fault(9,max_int,Some source_id,Some tr.source_id)
  else if tr.ir_id<>ir_id then
    set_fault(9,max_int,Some ir_id,Some tr.ir_id)
  else if not (List.mem tr.state actor.states) then set_fault(9,max_int,None,None);
  let inc get set = if get()=Int64.max_int then set_fault(13,!cursor,None,None)
    else set (Int64.succ (get())) in
  let consume () =
    inc (fun()->counters.consumed) (fun x->counters.consumed<-x);
    if !fault=None then if !cursor=max_int then set_fault(13,!cursor,None,None) else incr cursor in
  let next () = if !cursor>=Array.length tr.exchanges then (set_fault(0,!cursor,None,None); None)
    else Some tr.exchanges.(!cursor) in
  let eval expected =
    inc (fun()->counters.evaluated) (fun x->counters.evaluated<-x);
    if !fault<>None then false else match next() with
    | None -> false
    | Some(Eval(ord,o,a)) when ord= !cursor && o=expected -> consume();a
    | Some(Eval(ord,o,_)) -> set_fault(10,ord,Some expected.odigest,Some o.odigest);false
    | Some _ -> set_fault(12,!cursor,None,None);false in
  let settle expected =
    inc (fun()->counters.children) (fun x->counters.children<-x);
    if !fault<>None then Unknown else match next() with
    | None -> Unknown
    | Some(Settle(ord,i,v)) when ord= !cursor && i=expected -> consume();v
    | Some(Settle(ord,i,_)) -> set_fault(10,ord,Some expected.idigest,Some i.idigest);Unknown
    | Some _ -> set_fault(12,!cursor,None,None);Unknown in
  let first=ref None and eligible=ref [] in
  List.iter (fun (t:transition) -> if t.from_s=current then begin
    inc (fun()->counters.inspected) (fun x->counters.inspected<-x);
    let ok=match t.precondition with None->true|Some expression ->
      let o0={machine=actor.name;from_s=t.from_s;to_s=t.to_s;signal=t.signal;kind=Pre;expression;odigest=""} in
      let o={o0 with odigest=obligation_digest o0} in let yes=eval o in if not yes && !first=None then first:=Some(PreDenied o.odigest);yes in
    let ok=if ok then match t.invoke with None->true|Some child ->
      let i0={imachine=actor.name;ifrom=t.from_s;ito=t.to_s;isignal=t.signal;child;idigest=""} in
      let i={i0 with idigest=invocation_digest i0} in match settle i with Succeeded->true|ChildRefused->if !first=None then first:=Some(ChildDenied i.idigest);false|Unknown->if !first=None then first:=Some(ChildUnknown i.idigest);false else false in
    if ok then begin inc (fun()->counters.eligible) (fun x->counters.eligible<-x);
      let cdigest=candidate_digest classifier_identity source_id ir_id t.ordinal t.from_s t.to_s t.signal in
      eligible:=(t,{edge=t.ordinal;cfrom=t.from_s;cto=t.to_s;csignal=t.signal;cdigest})::!eligible end
  end) actor.transitions;
  let eligible=List.rev !eligible in
  let provisional = match eligible with
    | [] -> MachineRefused (Option.value ~default:NoEligible !first)
    | [t,_] -> Advanced(t.to_s,t.signal)
    | many -> let rung=required "current-state rung" (List.assoc_opt current actor.rungs) in
      if rung="compelled" then MachineRefused(Compelled(List.length many)) else begin
        inc (fun()->counters.chooser) (fun x->counters.chooser<-x);
        let cs=List.map snd many in
        if !fault<>None then MachineRefused ChoiceDeclined else match next() with
        | None -> MachineRefused ChoiceDeclined
        | Some(Choose(ord,st,actual,set,c)) when ord= !cursor && st=current && actual=cs && set=candidate_set_digest classifier_identity source_id ir_id st cs ->
          consume(); (match c with Declined->MachineRefused ChoiceDeclined|Selected i when i<List.length many->let t,_=List.nth many i in Advanced(t.to_s,t.signal)|Selected i->MachineRefused(ChoiceRange(i,List.length many)))
        | Some(Choose(ord,_,_,set,_))->set_fault(11,ord,Some(candidate_set_digest classifier_identity source_id ir_id current cs),Some set);MachineRefused ChoiceDeclined
        | Some _->set_fault(12,!cursor,None,None);MachineRefused ChoiceDeclined end in
  let provisional = match provisional with Advanced(to_s,signal) ->
      let posts=Option.value ~default:[] (List.assoc_opt to_s actor.postconditions) in
      let denied=List.find_map (fun expression -> let o0={machine=actor.name;from_s=current;to_s;signal;kind=Post;expression;odigest=""} in let o={o0 with odigest=obligation_digest o0} in if eval o then None else Some o.odigest) posts in
      (match denied with None->provisional|Some x->MachineRefused(PostDenied x))
    | _ -> provisional in
  let outcome =
    match !fault with
    | Some(tag,ord,expected,actual) -> TranscriptRefused(tag,ord,expected,actual)
    | None when !cursor<>Array.length tr.exchanges -> TranscriptRefused(1,!cursor,None,None)
    | None -> provisional
  in outcome, counters

let encode_result source_id ir_id tr initial (outcome,c) =
  let b=Buffer.create 256 in Buffer.add_string b "RAER"; put_u8 b 1; Buffer.add_string b classifier_identity;
  Buffer.add_string b source_id;Buffer.add_string b ir_id;Buffer.add_string b tr.tdigest;put_text b initial;
  List.iter (put_u64 b) [c.inspected;c.evaluated;c.children;c.eligible;c.chooser;c.consumed];
  (match outcome with
  | Advanced(st,signal)->put_u8 b 0;put_text b st;put_text b signal
  | MachineRefused r->put_u8 b 1;(match r with
    | NoEligible->put_u8 b 0|PreDenied d->put_u8 b 1;Buffer.add_string b d|ChildDenied d->put_u8 b 2;Buffer.add_string b d
    | ChildUnknown d->put_u8 b 3;Buffer.add_string b d|PostDenied d->put_u8 b 4;Buffer.add_string b d
    | Compelled n->put_u8 b 5;put_u64 b (Int64.of_int n)|ChoiceDeclined->put_u8 b 6
    | ChoiceRange(i,n)->put_u8 b 7;put_u64 b (Int64.of_int i);put_u64 b (Int64.of_int n)|InvalidEdge->put_u8 b 8)
  | TranscriptRefused(tag,ord,expected,actual)->put_u8 b 2;put_u8 b tag;put_u32 b ord;
      (match expected with None->put_u8 b 0|Some d->put_u8 b 1;Buffer.add_string b d);
      (match actual with None->put_u8 b 0|Some d->put_u8 b 1;Buffer.add_string b d));
  let out=Buffer.contents b in if String.length out>max_bytes then refuse "result BoundExceeded";out

