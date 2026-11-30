(* The transcript adapter of the machine kernel: it turns one complete ordered Actor
   Profile v1 transcript into the Boolean answers the kernel consults, and turns the
   kernel's outcome back into the profile's result. It judges nothing: every Evaluate and
   Choose answer is a Maybe-port response that is only validated against the exact
   descriptor the kernel's fixed order asks for. A fault is sticky: after the first one
   every later answer is false or Declined, the scan completes, and the fault is the
   result. The kernel is the single step law; this adapter owns only transcript custody. *)

module K = Machine_kernel

let digest = Weave_core.digest
let frame = K.frame
let d label fields = digest (String.concat "" (List.map frame (label :: fields)))

let u32 n =
  String.init 4 (fun i -> Char.chr ((n lsr (8 * (3 - i))) land 0xff))

(* The v1 classifier identity: the closed field disposition the profile binds. *)
let classifier_identity =
  let hex = "593194dc804fb547718b90ff1910a75d651df17b282c1e764a42ac67a893798f" in
  String.init 32 (fun i -> Char.chr (int_of_string ("0x" ^ String.sub hex (2 * i) 2)))

type candidate = { edge : int; cfrom : string; cto : string; csignal : string; cdigest : string }

type exchange =
  | Eval of { digest : string; answer : bool }
  | Settle of { digest : string; verdict : K.verdict }
  | Choose of { state : string; candidates : candidate list; set : string; choice : K.choice }

type transcript = {
  classifier : string;
  source_id : string;
  ir_id : string;
  state : string;
  exchanges : exchange array;
}

type fault = int * int * string option * string option

type result =
  | Outcome of K.outcome
  | Transcript_refused of fault

type counters = {
  inspected : int;
  evaluated : int;
  children : int;
  eligible : int;
  chooser : int;
  consumed : int;
}

let candidate_digest ~source_id ~ir_id ~edge ~from_state ~to_state ~signal =
  d "actor-candidate-v1" [ classifier_identity; source_id; ir_id; u32 edge; from_state; to_state; signal ]

let frame_text s = u32 (String.length s) ^ s
let candidate_bytes c = u32 c.edge ^ frame_text c.cfrom ^ frame_text c.cto ^ frame_text c.csignal ^ c.cdigest

let candidate_set_digest ~source_id ~ir_id ~state candidates =
  d "actor-candidate-set-v1"
    (classifier_identity :: source_id :: ir_id :: state :: List.map candidate_bytes candidates)

(* [source_id] and [ir_id] are the identities the caller expects; the transcript must
   bind exactly them. *)
let execute (table : K.table) ~source_id ~ir_id tr =
  let cursor = ref 0 and consumed = ref 0 and fault = ref None in
  let set_fault f = if !fault = None then fault := Some f in
  let state_index =
    let rec find i = if i >= Array.length table.states then None
      else if String.equal table.states.(i) tr.state then Some i else find (i + 1) in
    find 0
  in
  if tr.classifier <> classifier_identity then
    set_fault (4, max_int, Some classifier_identity, Some tr.classifier)
  else if tr.source_id <> source_id then
    set_fault (9, max_int, Some source_id, Some tr.source_id)
  else if tr.ir_id <> ir_id then set_fault (9, max_int, Some ir_id, Some tr.ir_id)
  else if state_index = None then set_fault (9, max_int, None, None);
  let consume () = incr consumed; if !fault = None then incr cursor in
  let next () =
    if !cursor >= Array.length tr.exchanges then (set_fault (0, !cursor, None, None); None)
    else Some tr.exchanges.(!cursor)
  in
  let candidates_of edges =
    List.map
      (fun edge ->
        let e = table.edges.(edge) in
        let from_state = table.states.(e.source) and to_state = table.states.(e.destination) in
        let signal = table.events.(e.event) in
        { edge; cfrom = from_state; cto = to_state; csignal = signal;
          cdigest = candidate_digest ~source_id ~ir_id ~edge ~from_state ~to_state ~signal })
      edges
  in
  let evaluate expected =
    if !fault <> None then false
    else
      match next () with
      | None -> false
      | Some (Eval { digest; answer }) when String.equal digest expected -> consume (); answer
      | Some (Eval { digest; _ }) -> set_fault (10, !cursor, Some expected, Some digest); false
      | Some _ -> set_fault (12, !cursor, None, None); false
  in
  let oracle =
    { K.evaluate = (fun ~edge:_ ~post:_ ~digest -> evaluate digest);
      literal = (fun ~digest -> evaluate digest);
      settle =
        (fun ~edge:_ ~digest:expected ->
          if !fault <> None then K.Settled_unknown
          else
            match next () with
            | None -> K.Settled_unknown
            | Some (Settle { digest; verdict }) when String.equal digest expected -> consume (); verdict
            | Some (Settle { digest; _ }) -> set_fault (10, !cursor, Some expected, Some digest); K.Settled_unknown
            | Some _ -> set_fault (12, !cursor, None, None); K.Settled_unknown);
      choose =
        (fun ~edges ->
          if !fault <> None then K.Declined
          else
            let cs = candidates_of edges in
            let current = tr.state in
            let expected = candidate_set_digest ~source_id ~ir_id ~state:current cs in
            match next () with
            | None -> K.Declined
            | Some (Choose { state; candidates; set; choice })
              when String.equal state current && candidates = cs && String.equal set expected ->
                consume (); choice
            | Some (Choose { set; _ }) -> set_fault (11, !cursor, Some expected, Some set); K.Declined
            | Some _ -> set_fault (12, !cursor, None, None); K.Declined) }
  in
  let outcome, counters =
    match state_index with
    | Some state -> K.attempt table ~state ~oracle
    | None -> (K.Refused K.No_eligible, { K.inspected = 0; evaluated = 0; children = 0; eligible = 0; chooser = 0 })
  in
  let result =
    match !fault with
    | Some f -> Transcript_refused f
    | None when !cursor <> Array.length tr.exchanges -> Transcript_refused (1, !cursor, None, None)
    | None -> Outcome outcome
  in
  ( result,
    { inspected = counters.K.inspected; evaluated = counters.K.evaluated; children = counters.K.children;
      eligible = counters.K.eligible; chooser = counters.K.chooser; consumed = !consumed } )
