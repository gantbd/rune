(* machine-kernel-v1 (fsm/rune-weave-machine-kernel-v1): the neutral RUNEFAB1 profile
   for canonical machine IR.

   The object holds a closed execution table and nothing else. Admission is closed:
   every populated semantic field Scry emits is either carried identity-bound or
   refused; none is dropped. Preconditions and destination postconditions are
   semantic: the kernel advances only when each present obligation is supplied as
   true. The kernel never judges truth; evaluation is a Maybe port outside Rune and
   only its Boolean consequence is inside. Refusals reuse the frozen RUNEWR01
   ordinals of the neutral route. *)

module Sexp = Sexplib0.Sexp

let profile_id = "machine-kernel-v1"
let profile_version = 1
let payload_kind = "machine-table"
let max_states = 4095
let max_edges = 4095
let max_object = 1_048_576
let max_identifier = 64

(* Frozen RUNEWR01 ordinals used by this profile. *)
let ord_object = 2
let ord_profile = 4
let ord_kind = 5
let ord_ir = 6
let ord_entry = 7
let ord_identity = 8
let ord_profile_digest = 9
let ord_bound = 10
let ord_digest = 14

let digest = Weave_core.digest

exception Refuse of int

let refuse ordinal = raise (Refuse ordinal)

(* ---- table --------------------------------------------------------------- *)

type rung = No_rung | Compelled | Choose

type edge = { source : int; destination : int; event : int; pre : string option }

type table = {
  name : string;
  states : string array;
  initial : int;
  events : string array;
  rungs : rung array;
  posts : string option array;
  edges : edge array;
}

type step_refusal =
  | Invalid_state
  | Invalid_edge
  | Edge_not_from_state
  | Precondition_false
  | Postcondition_false

let step_refusal_name = function
  | Invalid_state -> "InvalidState"
  | Invalid_edge -> "InvalidEdge"
  | Edge_not_from_state -> "EdgeNotFromState"
  | Precondition_false -> "PreconditionFalse"
  | Postcondition_false -> "PostconditionFalse"

(* The sole kernel function. The order of decision is fixed and the result is
   total: no other input, no effect, and every refusal leaves the state unchanged. *)
let step table ~state ~edge ~pre ~post =
  if state < 0 || state >= Array.length table.states then Error Invalid_state
  else if edge < 0 || edge >= Array.length table.edges then Error Invalid_edge
  else
    let e = table.edges.(edge) in
    if e.source <> state then Error Edge_not_from_state
    else if e.pre <> None && not pre then Error Precondition_false
    else if table.posts.(e.destination) <> None && not post then Error Postcondition_false
    else Ok e.destination

(* ---- admission ----------------------------------------------------------- *)

let is_letter c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')

let legal_identifier text =
  let length = String.length text in
  length >= 1 && length <= max_identifier && is_letter text.[0]
  && String.for_all
       (fun c -> is_letter c || (c >= '0' && c <= '9') || c = '-' || c = '_')
       text

let top_level = [ "states"; "initial"; "events"; "compass"; "narrative"; "rune-source";
                  "postconditions"; "rungs"; "transitions" ]
let transition_clauses = [ "from"; "to"; "on"; "precondition" ]

let no_duplicates items =
  List.length (List.sort_uniq String.compare items) = List.length items

let head_of = function
  | Sexp.List (Sexp.Atom head :: _) -> head
  | _ -> refuse ord_ir

(* Every clause head must be admitted and must occur at most once: a repeated clause
   would otherwise hide a populated field behind the first. *)
let check_closed ~allowed items =
  let heads = List.map head_of items in
  List.iter (fun head -> if not (List.mem head allowed) then refuse ord_kind) heads;
  if not (no_duplicates heads) then refuse ord_ir

let clause name items =
  List.find_map
    (function
      | Sexp.List (Sexp.Atom head :: rest) when String.equal head name -> Some rest
      | _ -> None)
    items

let required name items = match clause name items with Some r -> r | None -> refuse ord_ir

let single_atom = function [ Sexp.Atom value ] -> value | _ -> refuse ord_ir

let atoms items =
  List.map (function Sexp.Atom value -> value | Sexp.List _ -> refuse ord_ir) items

let index_of names name =
  let rec find i = function
    | [] -> refuse ord_ir
    | head :: rest -> if String.equal head name then i else find (i + 1) rest
  in
  find 0 names

(* An obligation is identified by the sha256 of its prose: the text itself never
   enters the object. A postcondition is the state's outcomes, length prefixed. *)
let obligation_digest texts =
  let buffer = Buffer.create 128 in
  List.iter
    (fun text ->
      Weave_core.add_u32 buffer (Int32.of_int (String.length text));
      Buffer.add_string buffer text)
    texts;
  digest (Buffer.contents buffer)

let admit ~entry ir =
  let sexp =
    match Parsexp.Single.parse_string ir with Ok value -> value | Error _ -> refuse ord_ir
  in
  let name, items =
    match sexp with
    | Sexp.List (Sexp.Atom "actor" :: Sexp.Atom name :: items) -> (name, items)
    | Sexp.List (Sexp.Atom _ :: _) -> refuse ord_kind
    | _ -> refuse ord_ir
  in
  check_closed ~allowed:top_level items;
  if not (String.equal entry name) then refuse ord_entry;
  if not (legal_identifier name) then refuse ord_identity;
  let state_ids = atoms (required "states" items) in
  let event_ids =
    List.map
      (function
        | Sexp.List [ Sexp.Atom "event"; Sexp.Atom event ] -> event
        | _ -> refuse ord_ir)
      (required "events" items)
  in
  let initial_id = single_atom (required "initial" items) in
  let transition_items = required "transitions" items in
  if List.length state_ids > max_states || List.length transition_items > max_edges then
    refuse ord_bound;
  if state_ids = [] then refuse ord_ir;
  List.iter (fun id -> if not (legal_identifier id) then refuse ord_identity)
    (state_ids @ event_ids);
  if not (no_duplicates state_ids && no_duplicates event_ids) then refuse ord_ir;
  let initial = index_of state_ids initial_id in
  let edges =
    List.map
      (function
        | Sexp.List (Sexp.Atom "transition" :: parts) ->
            check_closed ~allowed:transition_clauses parts;
            let pre =
              match clause "precondition" parts with
              | None -> None
              | Some [ Sexp.Atom text ] -> Some (obligation_digest [ text ])
              | Some _ -> refuse ord_ir
            in
            { source = index_of state_ids (single_atom (required "from" parts));
              destination = index_of state_ids (single_atom (required "to" parts));
              event = index_of event_ids (single_atom (required "on" parts));
              pre }
        | _ -> refuse ord_ir)
      transition_items
  in
  (* Parallel edges with the same source and event are carried: the caller selects an
     edge by index, so they are distinct authored edges, not an ambiguity. *)
  let count = List.length state_ids in
  let posts = Array.make count None in
  (match clause "postconditions" items with
  | None -> ()
  | Some entries ->
      List.iter
        (function
          | Sexp.List [ Sexp.Atom "postcondition"; Sexp.List [ Sexp.Atom "state"; Sexp.Atom state ];
                        Sexp.List outcomes ] ->
              let index = index_of state_ids state in
              if posts.(index) <> None then refuse ord_ir;
              (* An empty outcome list is no obligation. *)
              posts.(index) <-
                (if outcomes = [] then Some "" else Some (obligation_digest (atoms outcomes)))
          | _ -> refuse ord_ir)
        entries;
      (* "" marks a seen-but-empty entry; normalize it to absent. *)
      Array.iteri (fun i value -> if value = Some "" then posts.(i) <- None) posts);
  let rungs = Array.make count No_rung in
  (match clause "rungs" items with
  | None -> ()
  | Some entries ->
      List.iter
        (function
          | Sexp.List [ Sexp.Atom "rung"; Sexp.Atom state; Sexp.Atom value ] ->
              let index = index_of state_ids state in
              if rungs.(index) <> No_rung then refuse ord_ir;
              rungs.(index) <-
                (match value with
                | "compelled" -> Compelled
                | "choose" -> Choose
                | _ -> refuse ord_ir)
          | _ -> refuse ord_ir)
        entries);
  { name; states = Array.of_list state_ids; initial; events = Array.of_list event_ids;
    rungs; posts; edges = Array.of_list edges }

(* ---- encoding ------------------------------------------------------------ *)

let rung_code = function No_rung -> 0 | Compelled -> 1 | Choose -> 2

let encode_payload table =
  let b = Buffer.create 1024 in
  Weave_core.add_u16 b (Array.length table.states);
  Weave_core.add_u16 b table.initial;
  Weave_core.add_u16 b (Array.length table.events);
  Weave_core.add_u16 b (Array.length table.edges);
  Array.iteri
    (fun i state ->
      Weave_core.add_identifier b state;
      Weave_core.add_u8 b (rung_code table.rungs.(i));
      match table.posts.(i) with
      | None -> Weave_core.add_u8 b 0
      | Some d -> Weave_core.add_u8 b 1; Buffer.add_string b d)
    table.states;
  Array.iter (Weave_core.add_identifier b) table.events;
  Array.iter
    (fun e ->
      Weave_core.add_u16 b e.source;
      Weave_core.add_u16 b e.destination;
      Weave_core.add_u16 b e.event;
      match e.pre with
      | None -> Weave_core.add_u8 b 0
      | Some d -> Weave_core.add_u8 b 1; Buffer.add_string b d)
    table.edges;
  Buffer.contents b

let encode_object ~profile_digest ~source_sha ~table =
  let payload = encode_payload table in
  let b = Buffer.create (256 + String.length payload) in
  Buffer.add_string b Weave_core.object_magic;
  Weave_core.add_u16 b 1;
  Weave_core.add_identifier b "rune";
  Weave_core.add_u16 b 1;
  Weave_core.add_identifier b profile_id;
  Weave_core.add_u16 b profile_version;
  Buffer.add_string b profile_digest;
  Weave_core.add_identifier b payload_kind;
  Weave_core.add_u16 b 1;
  Weave_core.add_identifier b table.name;
  Buffer.add_string b source_sha;
  Weave_core.add_u32 b (Int32.of_int (String.length payload));
  Buffer.add_string b (digest payload);
  Buffer.add_string b payload;
  Buffer.contents b

(* ---- inspection ---------------------------------------------------------- *)

exception Malformed

let decode_payload ~name payload =
  let length = String.length payload in
  let pos = ref 0 in
  let need n = if !pos + n > length then raise Malformed in
  let u8 () = need 1; let v = Char.code payload.[!pos] in incr pos; v in
  let u16 () = need 2; let v = Weave_core.get_u16 payload !pos in pos := !pos + 2; v in
  let raw n = need n; let v = String.sub payload !pos n in pos := !pos + n; v in
  let identifier () =
    let n = u16 () in
    if n < 1 || n > max_identifier then raise Malformed;
    let v = raw n in
    if not (legal_identifier v) then raise Malformed;
    v
  in
  let flagged () = match u8 () with 0 -> None | 1 -> Some (raw 32) | _ -> raise Malformed in
  let state_count = u16 () in
  let initial = u16 () in
  let event_count = u16 () in
  let edge_count = u16 () in
  if state_count < 1 || state_count > max_states || edge_count > max_edges
     || event_count > max_edges || initial >= state_count
  then raise Malformed;
  let rungs = Array.make state_count No_rung in
  let posts = Array.make state_count None in
  let states =
    Array.init state_count (fun i ->
        let state = identifier () in
        rungs.(i) <- (match u8 () with 0 -> No_rung | 1 -> Compelled | 2 -> Choose
                                       | _ -> raise Malformed);
        posts.(i) <- flagged ();
        state)
  in
  let events = Array.init event_count (fun _ -> identifier ()) in
  let edges =
    Array.init edge_count (fun _ ->
        let source = u16 () in
        let destination = u16 () in
        let event = u16 () in
        if source >= state_count || destination >= state_count || event >= event_count then
          raise Malformed;
        { source; destination; event; pre = flagged () })
  in
  if !pos <> length then raise Malformed;
  if not (no_duplicates (Array.to_list states) && no_duplicates (Array.to_list events))
  then raise Malformed;
  let table = { name; states; initial; events; rungs; posts; edges } in
  (* Canonical: the decoded table must re-encode to exactly these bytes. *)
  if not (String.equal (encode_payload table) payload) then raise Malformed;
  table

let inspect_object ~profile_digest bytes =
  let length = String.length bytes in
  let ( let* ) result f = match result with Ok v -> f v | Error o -> Error o in
  (* The kernel's identifier alphabet, not Weave's lowercase-only BCM4 entry rule. *)
  let identifier offset =
    if offset + 2 > length then Error ()
    else
      let size = Weave_core.get_u16 bytes offset in
      if size < 1 || size > max_identifier || offset + 2 + size > length then Error ()
      else
        let value = String.sub bytes (offset + 2) size in
        if legal_identifier value then Ok (value, offset + 2 + size) else Error ()
  in
  if length > max_object || length < 10 then Error ord_object
  else if String.sub bytes 0 8 <> Weave_core.object_magic || Weave_core.get_u16 bytes 8 <> 1
  then Error ord_object
  else
    let* language, offset = Result.map_error (fun () -> 3) (identifier 10) in
    if language <> "rune" || offset + 2 > length || Weave_core.get_u16 bytes offset <> 1
    then Error 3
    else
      let* profile, offset = Result.map_error (fun () -> ord_profile) (identifier (offset + 2)) in
      if profile <> profile_id || offset + 34 > length
         || Weave_core.get_u16 bytes offset <> profile_version
      then Error ord_profile
      else if String.sub bytes (offset + 2) 32 <> profile_digest then Error ord_profile_digest
      else
        let* kind, offset = Result.map_error (fun () -> ord_kind) (identifier (offset + 34)) in
        if kind <> payload_kind || offset + 2 > length || Weave_core.get_u16 bytes offset <> 1
        then Error ord_kind
        else
          let* name, offset =
            Result.map_error (fun () -> ord_identity) (identifier (offset + 2))
          in
          if not (legal_identifier name) then Error ord_identity
          else if offset + 32 + 4 + 32 > length then Error ord_digest
          else
            let source_sha = String.sub bytes offset 32 in
            let payload_length =
              Int64.to_int
                (Int64.logand (Int64.of_int32 (Weave_core.get_u32 bytes (offset + 32))) 0xffffffffL)
            in
            let payload_offset = offset + 32 + 4 + 32 in
            if payload_length > max_object then Error ord_bound
            else if payload_offset + payload_length <> length then Error ord_digest
            else
              let payload = String.sub bytes payload_offset payload_length in
              if String.sub bytes (offset + 36) 32 <> digest payload then Error ord_digest
              else
                (match decode_payload ~name payload with
                | table -> Ok (table, source_sha)
                | exception Malformed -> Error ord_kind)

(* ---- the Weave route ----------------------------------------------------- *)

(* Digest of fsm/rune-weave-machine-kernel-v1.machine.rune; tests recompute it. *)
let profile_digest_hex =
  "207ab50555bff68f36732c068398be38bc1663a4e3f0767f5301183e53c685ae"

let profile_digest = Weave_core.digest_of_hex profile_digest_hex

let parse_kernel_command = function
  | [ "--profile"; profile; "--entry"; entry; "-o"; path; typed_ir ] ->
      if profile <> profile_id then Error ord_profile
      else if path = "" || path = "-" || String.length path > Weave_core.max_path then Error 1
      else Ok (entry, typed_ir, path)
  | _ -> Error 1

let execute arguments =
  try
    let tool = Weave_core.tool_context (Weave_core.executable_digest ()) in
    let context =
      ref
        (match tool with
        | Ok c | Error (c, _) -> { c with Weave_core.profile = profile_digest })
    in
    let refuse ordinal = Weave_core.settle !context ~result:1 ~ordinal ~status:2 ~stdout_bytes:"" in
    (match tool with Ok _ -> () | Error (_, ordinal) -> refuse ordinal);
    match parse_kernel_command arguments with
    | Error ordinal -> refuse ordinal
    | Ok (entry, typed_ir_path, destination) ->
        Observation.advance "profile-resolved";
        if Weave_core.preflight_destination destination <> Ok () then refuse 1;
        if not (legal_identifier entry) then refuse ord_identity;
        let typed_ir =
          match Weave_core.read_file ~maximum:Weave_core.max_input typed_ir_path with
          | Ok bytes -> bytes
          | Error `Bound -> refuse ord_bound
          | exception _ -> refuse 1
        in
        if Weave_core.canonical_typed_ir typed_ir <> Ok () then refuse ord_ir;
        let source_sha = digest typed_ir in
        context := { !context with Weave_core.typed_ir = source_sha };
        Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
        let table = try admit ~entry typed_ir with Refuse ordinal -> refuse ordinal in
        Observation.advance "machine-admitted";
        Observation.use ~name:"states" ~used:(Array.length table.states) ~maximum:max_states;
        Observation.use ~name:"edges" ~used:(Array.length table.edges) ~maximum:max_edges;
        let payload = encode_payload table in
        context := { !context with Weave_core.payload = digest payload };
        Observation.advance "table-built";
        let object_bytes = encode_object ~profile_digest ~source_sha ~table in
        if String.length object_bytes > max_object then refuse ord_bound;
        (match inspect_object ~profile_digest object_bytes with
        | Ok _ -> ()
        | Error ordinal -> refuse ordinal);
        let work, memory =
          match
            Weave_core.classify_resources
              ~typed_ir_length:(Int64.of_int (String.length typed_ir))
              ~payload_length:(Int64.of_int (String.length payload))
              ~object_length:(Int64.of_int (String.length object_bytes))
          with
          | Ok values -> values
          | Error ordinal -> refuse ordinal
        in
        context :=
          { !context with Weave_core.fabric = digest object_bytes; work_used = work; memory_used = memory };
        Observation.advance "object-emitted";
        (try Weave_core.atomic_publish destination object_bytes with _ -> refuse 1);
        Observation.advance "object-settled";
        Weave_core.settle !context ~result:0 ~ordinal:0 ~status:0 ~stdout_bytes:""
  with Weave_core.Settled result -> result
