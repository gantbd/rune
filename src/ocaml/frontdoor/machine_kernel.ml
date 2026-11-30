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
let max_literals = 64
let max_gates = 64
let max_clauses = 8
let max_clause_literals = 8
let max_effects = 64
let max_edge_effects = 8
let effect_verbs = [ "reads"; "writes"; "creates"; "destroys" ]
let max_object = 1_048_576
let max_identifier = 256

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

(* [pre] and [posts] are Actor Profile v1 descriptor digests: the identity of each
   obligation exactly as the v1 Evaluate exchange binds it. [posts] are the selected
   destination's outcomes for this edge, in authored order. *)
(* The epistemic tier of a gate literal: who must answer it. A Boolean literal is a fact
   of the environment, a Maybe literal is an agent's claim, a Mu literal is a human's
   approval. The kernel treats every answer as a Boolean and never judges it; the tier is
   identity-bound so the question plan names the authority each answer needs. *)
type tier = Tier_bool | Tier_maybe | Tier_mu

(* One question a gate can put to a port: a predicate of the closed criteria vocabulary or
   a declared world condition, applied to atoms. Asked at most once per attempt. *)
type literal = {
  predicate : string;
  args : string list;
  tier : tier;
  ldigest : string;                    (* literal identity *)
}

(* A gate is Scry's proven DNF: a disjunction of clauses, each a conjunction of literals
   (literal number, negated). No clause is false; one empty clause is true. *)
type gate = { gname : string; clauses : (int * bool) list list }

(* A declared effect: a verb of the closed lattice on a domain. The kernel never performs
   one; the edge that bears it names it, so the reply that names the edge names its effects,
   and the whole set is known before any attempt. Permits are a Scry guarantee: the IR
   exists only if every edge's effects were within the effective permits. *)
type effect_decl = { ename : string; verb : string; domain : string; edigest : string }

type edge = {
  source : int;
  destination : int;
  event : int;
  pre : string option;
  gate : (int * string) option;        (* gate number, edge-bound gate identity *)
  bears : int list;                    (* effect numbers, in authored order *)
  invoke : (string * string) option;   (* child machine, invocation identity *)
  posts : string list;
}

type table = {
  name : string;
  states : string array;
  initial : int;
  events : string array;
  rungs : rung array;
  literals : literal array;
  gates : gate array;
  effects : effect_decl array;
  edges : edge array;
}

(* ---- the Actor Profile v1 attempt law ---------------------------------- *)

(* One atomic attempt from [state], exactly as Actor Profile v1 defines it. Judgments
   are never made here: the oracle supplies each Maybe answer and the kernel consults it
   in the fixed order of the law. Outgoing edges are scanned in authored order; an edge
   with a precondition consults it once. The eligible set is then settled by the rung,
   and only a selected edge's destination outcomes are consulted, one at a time, stopping
   at the first false. *)

type choice = Declined | Selected of int

type verdict = Settled_ok | Settled_refused | Settled_unknown

type oracle = {
  evaluate : edge:int -> post:bool -> digest:string -> bool;
  literal : digest:string -> bool;
  settle : edge:int -> digest:string -> verdict;
  choose : edges:int list -> choice;
}

type refusal =
  | No_eligible
  | Pre_denied of int * string          (* edge, obligation identity *)
  | Gate_denied of int * string         (* edge, gate identity *)
  | Child_denied of int * string        (* edge, invocation identity *)
  | Child_unknown of int * string
  | Post_denied of int * int * string   (* edge, outcome index, obligation identity *)
  | Compelled of int
  | Choice_declined
  | Choice_range of int * int

type outcome = Advanced of int | Refused of refusal

type counters = {
  mutable inspected : int;
  mutable evaluated : int;
  mutable children : int;
  mutable eligible : int;
  mutable chooser : int;
}

let attempt table ~state ~oracle =
  let counters = { inspected = 0; evaluated = 0; children = 0; eligible = 0; chooser = 0 } in
  let first = ref None in
  let memo = Array.make (Array.length table.literals) None in
  let eligible = ref [] in
  Array.iteri
    (fun index e ->
      if e.source = state then begin
        counters.inspected <- counters.inspected + 1;
        let ok =
          match e.pre with
          | None -> true
          | Some digest ->
              counters.evaluated <- counters.evaluated + 1;
              let yes = oracle.evaluate ~edge:index ~post:false ~digest in
              if (not yes) && !first = None then first := Some (Pre_denied (index, digest));
              yes
        in
        let ok =
          if not ok then false
          else
            match e.gate with
            | None -> true
            | Some (g, digest) ->
                let answer id =
                  match memo.(id) with
                  | Some v -> v
                  | None ->
                      counters.evaluated <- counters.evaluated + 1;
                      let v = oracle.literal ~digest:table.literals.(id).ldigest in
                      memo.(id) <- Some v;
                      v
                in
                let holds =
                  List.exists
                    (fun clause ->
                      List.for_all (fun (id, negated) -> if negated then not (answer id) else answer id) clause)
                    table.gates.(g).clauses
                in
                if (not holds) && !first = None then first := Some (Gate_denied (index, digest));
                holds
        in
        let ok =
          if not ok then false
          else
            match e.invoke with
            | None -> true
            | Some (_, digest) ->
                counters.children <- counters.children + 1;
                (match oracle.settle ~edge:index ~digest with
                 | Settled_ok -> true
                 | Settled_refused ->
                     if !first = None then first := Some (Child_denied (index, digest));
                     false
                 | Settled_unknown ->
                     if !first = None then first := Some (Child_unknown (index, digest));
                     false)
        in
        if ok then begin
          counters.eligible <- counters.eligible + 1;
          eligible := index :: !eligible
        end
      end)
    table.edges;
  let eligible = List.rev !eligible in
  let provisional =
    match eligible with
    | [] -> Refused (Option.value ~default:No_eligible !first)
    | [ edge ] -> Advanced edge
    | many ->
        (match table.rungs.(state) with
         | Compelled -> Refused (Compelled (List.length many))
         | _ ->
             counters.chooser <- counters.chooser + 1;
             (match oracle.choose ~edges:many with
              | Declined -> Refused Choice_declined
              | Selected i when i < List.length many -> Advanced (List.nth many i)
              | Selected i -> Refused (Choice_range (i, List.length many))))
  in
  let outcome =
    match provisional with
    | Advanced edge ->
        let denied =
          List.find_mapi
            (fun i digest ->
              counters.evaluated <- counters.evaluated + 1;
              if oracle.evaluate ~edge ~post:true ~digest then None else Some (i, digest))
            table.edges.(edge).posts
        in
        (match denied with
         | None -> provisional
         | Some (i, digest) -> Refused (Post_denied (edge, i, digest)))
    | refused -> refused
  in
  (outcome, counters)

(* ---- admission ----------------------------------------------------------- *)

let is_letter c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')

let legal_identifier text =
  let length = String.length text in
  length >= 1 && length <= max_identifier && is_letter text.[0]
  && String.for_all
       (fun c -> is_letter c || (c >= '0' && c <= '9') || c = '-' || c = '_')
       text

(* The closed criteria vocabulary of Scry (predicate, arity, tier). Relation predicates are
   not in it: their reach is not pre-known, so a machine using one is refused. *)
let vocabulary =
  [ ("human", (0, Tier_bool)); ("agent", (0, Tier_bool)); ("service", (0, Tier_bool));
    ("may", (1, Tier_bool)); ("authenticated", (0, Tier_bool)); ("distinct", (0, Tier_bool));
    ("claim", (2, Tier_maybe)); ("approved", (0, Tier_mu)) ]

let top_level = [ "states"; "initial"; "events"; "compass"; "narrative"; "rune-source";
                  "postconditions"; "rungs"; "transitions"; "guards"; "criteria"; "conditions"; "effects" ]
let transition_clauses = [ "from"; "to"; "on"; "precondition"; "invoke"; "when"; "bears" ]

let no_duplicates items =
  List.length (List.sort_uniq String.compare items) = List.length items

let head_of = function
  | Sexp.List (Sexp.Atom head :: _) -> head
  | _ -> refuse ord_ir

(* Every clause head must be admitted and must occur at most once: a repeated clause
   would otherwise hide a populated field behind the first. *)
let check_closed ?(repeatable = []) ~allowed items =
  let heads = List.map head_of items in
  List.iter (fun head -> if not (List.mem head allowed) then refuse ord_kind) heads;
  if not (no_duplicates (List.filter (fun h -> not (List.mem h repeatable)) heads)) then refuse ord_ir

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

(* An obligation is identified exactly as Actor Profile v1 binds it in an Evaluate
   exchange: the sha256 of the 8 byte length framed machine, source, destination,
   signal, kind, and expression. The prose itself never enters the object. The
   definition is duplicated from the independent reference, so a test compares the two. *)
let frame text =
  let n = String.length text in
  let b = Bytes.create (8 + n) in
  for i = 0 to 7 do Bytes.set b i (Char.chr ((n lsr (8 * (7 - i))) land 0xff)) done;
  Bytes.blit_string text 0 b 8 n;
  Bytes.unsafe_to_string b

let obligation_digest ~machine ~from_state ~to_state ~signal ~post ~expression =
  digest
    (String.concat ""
       (List.map frame
          [ machine; from_state; to_state; signal;
            (if post then "postcondition" else "precondition"); expression ]))

(* The identity of an invocation exactly as Actor Profile v1 binds it in a SettleInvocation
   exchange. *)
let invocation_digest ~machine ~from_state ~to_state ~signal ~child =
  digest
    (String.concat ""
       (List.map frame [ machine; from_state; to_state; signal; "invoke"; child ]))

let effect_digest ~machine ~name ~verb ~domain =
  digest (String.concat "" (List.map frame [ machine; "effect"; name; verb; domain ]))

let tier_name = function Tier_bool -> "bool" | Tier_maybe -> "maybe" | Tier_mu -> "mu"
let tier_code = function Tier_bool -> 0 | Tier_maybe -> 1 | Tier_mu -> 2
let tier_join a b = if tier_code a >= tier_code b then a else b

(* A gate literal is identified by the machine, its tier, its predicate, and its atoms. *)
let literal_digest ~machine ~tier ~predicate ~args =
  digest (String.concat "" (List.map frame ([ machine; "literal"; tier_name tier; predicate ] @ args)))

(* A gate refusal is edge-bound like every other obligation. *)
let gate_digest ~machine ~from_state ~to_state ~signal ~gate =
  digest (String.concat "" (List.map frame [ machine; from_state; to_state; signal; "gate"; gate ]))

let phrase = function Sexp.Atom x -> x | x -> Sexp.to_string x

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
  (* destination outcomes, in authored order; an empty list is no obligation *)
  let count = List.length state_ids in
  let outcomes = Array.make count [] in
  (match clause "postconditions" items with
  | None -> ()
  | Some entries ->
      let seen = Array.make count false in
      List.iter
        (function
          | Sexp.List [ Sexp.Atom "postcondition"; Sexp.List [ Sexp.Atom "state"; Sexp.Atom state ];
                        Sexp.List texts ] ->
              let index = index_of state_ids state in
              if seen.(index) then refuse ord_ir;
              seen.(index) <- true;
              outcomes.(index) <- List.map phrase texts
          | _ -> refuse ord_ir)
        entries);
  (* guards: the declared gates, with Scry's proven DNF *)
  let declared_conditions =
    match clause "conditions" items with
    | None -> []
    | Some entries ->
        List.map
          (function
            | Sexp.List [ Sexp.Atom "condition"; Sexp.Atom c ] ->
                if not (legal_identifier c) || List.mem_assoc c vocabulary then refuse ord_ir;
                c
            | _ -> refuse ord_ir)
          entries
  in
  if not (no_duplicates declared_conditions) then refuse ord_ir;
  let guard_names =
    match clause "guards" items with
    | None -> []
    | Some entries ->
        List.map
          (function
            | Sexp.List [ Sexp.Atom "guard"; Sexp.Atom g ] ->
                if not (legal_identifier g) then refuse ord_identity;
                g
            | _ -> refuse ord_ir)
          entries
  in
  if not (no_duplicates guard_names) then refuse ord_ir;
  let literal_table = ref [] in   (* reversed (predicate, args) in first-use order *)
  let literal_id predicate args =
    let rec find i = function
      | [] -> None
      | x :: rest -> if x = (predicate, args) then Some i else find (i + 1) rest
    in
    match find 0 (List.rev !literal_table) with
    | Some i -> i
    | None ->
        literal_table := (predicate, args) :: !literal_table;
        List.length !literal_table - 1
  in
  let tier_of predicate args =
    match List.assoc_opt predicate vocabulary with
    | Some (arity, tier) ->
        if List.length args <> arity then refuse ord_ir;
        tier
    | None ->
        if List.mem predicate declared_conditions && args = [] then Tier_bool else refuse ord_kind
  in
  let parse_literal = function
    | Sexp.List (Sexp.Atom "pred" :: Sexp.Atom predicate :: args) ->
        let args = atoms args in
        let tier = tier_of predicate args in
        (literal_id predicate args, false, tier)
    | Sexp.List [ Sexp.Atom "not"; Sexp.List (Sexp.Atom "pred" :: Sexp.Atom predicate :: args) ] ->
        let args = atoms args in
        let tier = tier_of predicate args in
        (literal_id predicate args, true, tier)
    | _ -> refuse ord_ir
  in
  let parse_clause = function
    | Sexp.List (Sexp.Atom "clause" :: Sexp.List [ Sexp.Atom "tier"; Sexp.Atom declared ] :: lits) ->
        if List.length lits > max_clause_literals then refuse ord_bound;
        let parsed = List.map parse_literal lits in
        let joined = List.fold_left (fun t (_, _, lt) -> tier_join t lt) Tier_bool parsed in
        if not (String.equal declared (tier_name joined)) then refuse ord_ir;
        List.map (fun (id, negated, _) -> (id, negated)) parsed
    | _ -> refuse ord_ir
  in
  let criteria =
    match clause "criteria" items with
    | None -> []
    | Some entries ->
        List.map
          (function
            | Sexp.List (Sexp.Atom "gate" :: Sexp.Atom g :: clauses) ->
                if List.length clauses > max_clauses then refuse ord_bound;
                (g, List.map parse_clause clauses)
            | _ -> refuse ord_ir)
          entries
  in
  List.iter (fun (g, _) -> if not (List.mem g guard_names) then refuse ord_ir) criteria;
  if not (no_duplicates (List.map fst criteria)) then refuse ord_ir;
  if List.length guard_names > max_gates || List.length !literal_table > max_literals then refuse ord_bound;
  (* a guard without criteria is always true: one empty clause *)
  let gates =
    List.map
      (fun g -> { gname = g; clauses = (match List.assoc_opt g criteria with Some cs -> cs | None -> [ [] ]) })
      guard_names
  in
  let effects =
    match clause "effects" items with
    | None -> []
    | Some entries ->
        List.map
          (function
            | Sexp.List [ Sexp.Atom "effect"; Sexp.Atom ename; Sexp.List [ Sexp.Atom verb; Sexp.Atom domain ] ] ->
                if not (legal_identifier ename) then refuse ord_identity;
                if not (List.mem verb effect_verbs) then refuse ord_kind;
                if domain = "" || String.length domain > max_identifier then refuse ord_ir;
                { ename; verb; domain; edigest = effect_digest ~machine:name ~name:ename ~verb ~domain }
            | _ -> refuse ord_ir)
          entries
  in
  if List.length effects > max_effects then refuse ord_bound;
  if not (no_duplicates (List.map (fun e -> e.ename) effects)) then refuse ord_ir;
  let effect_index n =
    let rec find i = function
      | [] -> refuse ord_ir
      | e :: rest -> if String.equal e.ename n then i else find (i + 1) rest
    in
    find 0 effects
  in
  let edges =
    List.map
      (function
        | Sexp.List (Sexp.Atom "transition" :: parts) ->
            check_closed ~repeatable:[ "bears" ] ~allowed:transition_clauses parts;
            let source = index_of state_ids (single_atom (required "from" parts)) in
            let destination = index_of state_ids (single_atom (required "to" parts)) in
            let event = index_of event_ids (single_atom (required "on" parts)) in
            let from_state = List.nth state_ids source and to_state = List.nth state_ids destination in
            let signal = List.nth event_ids event in
            let pre =
              match clause "precondition" parts with
              | None -> None
              | Some [ text ] ->
                  Some (obligation_digest ~machine:name ~from_state ~to_state ~signal ~post:false
                          ~expression:(phrase text))
              | Some _ -> refuse ord_ir
            in
            (* check_closed refuses a repeated clause head, so bears is read as every occurrence *)
            let bears =
              List.filter_map
                (function
                  | Sexp.List [ Sexp.Atom "bears"; Sexp.Atom n ] -> Some (effect_index n)
                  | Sexp.List (Sexp.Atom "bears" :: _) -> refuse ord_ir
                  | _ -> None)
                parts
            in
            if List.length bears > max_edge_effects then refuse ord_bound;
            if not (no_duplicates (List.map string_of_int bears)) then refuse ord_ir;
            let gate =
              match clause "when" parts with
              | None -> None
              | Some [ Sexp.Atom g ] ->
                  (match List.find_opt (fun (_, x) -> String.equal x g) (List.mapi (fun i x -> (i, x)) guard_names) with
                   | Some (i, _) -> Some (i, gate_digest ~machine:name ~from_state ~to_state ~signal ~gate:g)
                   | None -> refuse ord_ir)
              | Some _ -> refuse ord_ir
            in
            let invoke =
              match clause "invoke" parts with
              | None -> None
              | Some [ Sexp.Atom child ] ->
                  if not (legal_identifier child) then refuse ord_identity;
                  Some (child, invocation_digest ~machine:name ~from_state ~to_state ~signal ~child)
              | Some _ -> refuse ord_ir
            in
            let posts =
              List.map
                (fun expression ->
                  obligation_digest ~machine:name ~from_state ~to_state ~signal ~post:true ~expression)
                outcomes.(destination)
            in
            { source; destination; event; pre; gate; bears; invoke; posts }
        | _ -> refuse ord_ir)
      transition_items
  in
  (* Parallel edges with the same source and event are carried: the caller selects an
     edge by index, so they are distinct authored edges, not an ambiguity. *)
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
  (* Actor Profile v1 rung totality: exactly the states with outgoing edges carry a rung. *)
  List.iteri
    (fun i _ ->
      let outgoing = List.exists (fun e -> e.source = i) edges in
      if outgoing && rungs.(i) = No_rung then refuse ord_ir;
      if (not outgoing) && rungs.(i) <> No_rung then refuse ord_ir)
    state_ids;
  let literals =
    Array.of_list
      (List.rev_map
         (fun (predicate, args) ->
           let tier = tier_of predicate args in
           { predicate; args; tier; ldigest = literal_digest ~machine:name ~tier ~predicate ~args })
         !literal_table)
  in
  { name; states = Array.of_list state_ids; initial; events = Array.of_list event_ids;
    rungs; literals; gates = Array.of_list gates; effects = Array.of_list effects;
    edges = Array.of_list edges }

(* ---- encoding ------------------------------------------------------------ *)

let rung_code = function No_rung -> 0 | Compelled -> 1 | Choose -> 2

(* ---- the question plan and the step certificate -------------------------- *)

let hex_of s = String.concat "" (List.init (String.length s) (fun i -> Printf.sprintf "%02x" (Char.code s.[i])))

(* Everything below is a pure function of the table: what the machine can ask a port, what
   it can request, and the most it can do in one attempt. It is computed by Weave, sealed
   into the object by digest, and recomputed by every inspector, so an object that
   misstates it is never a valid object. *)

let out_edges table state =
  let acc = ref [] in
  Array.iteri (fun i e -> if e.source = state then acc := i :: !acc) table.edges;
  List.rev !acc

let gate_literals table g =
  List.sort_uniq compare (List.concat_map (List.map fst) table.gates.(g).clauses)

let gate_uses table g = List.fold_left (fun a c -> a + List.length c) 0 table.gates.(g).clauses

(* the worst case of one attempt from [state], by the law's own consultation order *)
let state_bounds table state =
  let edges = out_edges table state in
  let count f = List.fold_left (fun a i -> a + f table.edges.(i)) 0 edges in
  let literals =
    List.length
      (List.sort_uniq compare
         (List.concat_map (fun i -> match table.edges.(i).gate with Some (g, _) -> gate_literals table g | None -> []) edges))
  in
  let uses = count (fun e -> match e.gate with Some (g, _) -> gate_uses table g | None -> 0) in
  let pres = count (fun e -> if e.pre = None then 0 else 1) in
  let settles = count (fun e -> if e.invoke = None then 0 else 1) in
  let chooser = if List.length edges >= 2 && table.rungs.(state) = Choose then 1 else 0 in
  let posts = List.fold_left (fun a i -> max a (List.length table.edges.(i).posts)) 0 edges in
  (* exchanges: one answer each; the chooser answer is two bytes on the compact stream *)
  let evals = pres + literals + posts in
  let exchanges = evals + settles + chooser in
  let answer_bytes = evals + settles + (2 * chooser) in
  let work = List.length edges + exchanges + uses in
  (exchanges, answer_bytes, work, List.length edges)

type certificate = {
  c_states : int; c_edges : int; c_literals : int; c_gates : int; c_effects : int;
  c_max_exchanges : int; c_max_answer_bytes : int; c_max_work : int; c_max_out_edges : int;
  c_max_effects_per_step : int; c_children : string list;
}

let certificate table =
  let bounds = List.init (Array.length table.states) (state_bounds table) in
  let mx f = List.fold_left (fun a b -> max a (f b)) 0 bounds in
  { c_states = Array.length table.states; c_edges = Array.length table.edges;
    c_literals = Array.length table.literals; c_gates = Array.length table.gates;
    c_effects = Array.length table.effects;
    c_max_exchanges = mx (fun (e, _, _, _) -> e); c_max_answer_bytes = mx (fun (_, b, _, _) -> b);
    c_max_work = mx (fun (_, _, w, _) -> w); c_max_out_edges = mx (fun (_, _, _, o) -> o);
    c_max_effects_per_step = Array.fold_left (fun a e -> max a (List.length e.bears)) 0 table.edges;
    c_children =
      List.sort_uniq compare
        (List.filter_map (fun e -> Option.map fst e.invoke) (Array.to_list table.edges)) }

(* Canonical text: the certificate, the closed effect set, then, per edge in authored
   order, the exact questions in the order the law can ask them, then the chooser sets. *)
let plan_text table =
  let b = Buffer.create 1024 in
  let line fmt = Printf.ksprintf (fun s -> Buffer.add_string b s; Buffer.add_char b '\n') fmt in
  let c = certificate table in
  line "machine %s" table.name;
  line "certificate states=%d edges=%d literals=%d gates=%d effects=%d" c.c_states c.c_edges c.c_literals c.c_gates c.c_effects;
  line "bound exchanges=%d answer-bytes=%d work=%d out-edges=%d effects-per-step=%d"
    c.c_max_exchanges c.c_max_answer_bytes c.c_max_work c.c_max_out_edges c.c_max_effects_per_step;
  line "children %s" (String.concat "," c.c_children);
  Array.iter (fun e -> line "effect %s %s %s %s" e.ename e.verb e.domain (hex_of e.edigest)) table.effects;
  Array.iteri
    (fun i e ->
      line "edge %d %s -> %s on %s rung=%s" i table.states.(e.source) table.states.(e.destination)
        table.events.(e.event)
        (match table.rungs.(e.source) with No_rung -> "none" | Compelled -> "compelled" | Choose -> "choose");
      (match e.pre with Some d -> line "  ask precondition %s" (hex_of d) | None -> ());
      (match e.gate with
       | Some (g, d) ->
           line "  ask gate %s %s" table.gates.(g).gname (hex_of d);
           List.iteri
             (fun ci clause ->
               line "    clause %d: %s" ci
                 (String.concat " "
                    (List.map
                       (fun (id, neg) ->
                         let l = table.literals.(id) in
                         Printf.sprintf "%s%s(%s)[%s] %s" (if neg then "not " else "") l.predicate
                           (String.concat "," l.args) (tier_name l.tier) (hex_of l.ldigest))
                       clause)))
             table.gates.(g).clauses
       | None -> ());
      (match e.invoke with Some (child, d) -> line "  ask settlement %s %s" child (hex_of d) | None -> ());
      List.iteri (fun k d -> line "  ask outcome %d %s" k (hex_of d)) e.posts;
      List.iter (fun k -> let x = table.effects.(k) in line "  bears %s" x.ename) e.bears)
    table.edges;
  Array.iteri
    (fun s _ ->
      let es = out_edges table s in
      if List.length es >= 2 && table.rungs.(s) = Choose then
        line "choose %s among %s" table.states.(s) (String.concat "," (List.map string_of_int es)))
    table.states;
  Buffer.contents b

let plan_digest table = digest (plan_text table)

let encode_payload ?seal table =
  let b = Buffer.create 1024 in
  Weave_core.add_u16 b (Array.length table.states);
  Weave_core.add_u16 b table.initial;
  Weave_core.add_u16 b (Array.length table.events);
  Weave_core.add_u16 b (Array.length table.edges);
  Weave_core.add_u16 b (Array.length table.literals);
  Weave_core.add_u16 b (Array.length table.gates);
  Weave_core.add_u16 b (Array.length table.effects);
  Array.iteri
    (fun i state ->
      Weave_core.add_identifier b state;
      Weave_core.add_u8 b (rung_code table.rungs.(i)))
    table.states;
  Array.iter (Weave_core.add_identifier b) table.events;
  Array.iter
    (fun l ->
      Weave_core.add_identifier b l.predicate;
      Weave_core.add_u8 b (tier_code l.tier);
      Weave_core.add_u8 b (List.length l.args);
      List.iter (fun a -> Weave_core.add_u16 b (String.length a); Buffer.add_string b a) l.args;
      Buffer.add_string b l.ldigest)
    table.literals;
  Array.iter
    (fun x ->
      Weave_core.add_identifier b x.ename;
      Weave_core.add_u8 b (match x.verb with "reads" -> 0 | "writes" -> 1 | "creates" -> 2 | _ -> 3);
      Weave_core.add_u16 b (String.length x.domain);
      Buffer.add_string b x.domain;
      Buffer.add_string b x.edigest)
    table.effects;
  Array.iter
    (fun g ->
      Weave_core.add_identifier b g.gname;
      Weave_core.add_u8 b (List.length g.clauses);
      List.iter
        (fun clause ->
          Weave_core.add_u8 b (List.length clause);
          List.iter (fun (id, negated) -> Weave_core.add_u8 b (id lor (if negated then 0x80 else 0))) clause)
        g.clauses)
    table.gates;
  Array.iter
    (fun e ->
      Weave_core.add_u16 b e.source;
      Weave_core.add_u16 b e.destination;
      Weave_core.add_u16 b e.event;
      (match e.pre with
       | None -> Weave_core.add_u8 b 0
       | Some d -> Weave_core.add_u8 b 1; Buffer.add_string b d);
      (match e.gate with
       | None -> Weave_core.add_u16 b 0xFFFF
       | Some (g, d) -> Weave_core.add_u16 b g; Buffer.add_string b d);
      Weave_core.add_u8 b (List.length e.bears);
      List.iter (Weave_core.add_u8 b) e.bears;
      (match e.invoke with
       | None -> Weave_core.add_u8 b 0
       | Some (child, d) -> Weave_core.add_u8 b 1; Weave_core.add_identifier b child; Buffer.add_string b d);
      Weave_core.add_u8 b (List.length e.posts);
      List.iter (Buffer.add_string b) e.posts)
    table.edges;
  (* the sealed plan: derived, so any inspector recomputes it and refuses a mismatch *)
  Buffer.add_string b (match seal with Some d -> d | None -> plan_digest table);
  Buffer.contents b

let encode_object ?seal ~profile_digest ~source_sha ~table () =
  let payload = encode_payload ?seal table in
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
  let literal_count = u16 () in
  let gate_count = u16 () in
  let effect_count = u16 () in
  if literal_count > max_literals || gate_count > max_gates || effect_count > max_effects then raise Malformed;
  if state_count < 1 || state_count > max_states || edge_count > max_edges
     || event_count > max_edges || initial >= state_count
  then raise Malformed;
  let rungs = Array.make state_count No_rung in
  let states =
    Array.init state_count (fun i ->
        let state = identifier () in
        rungs.(i) <- (match u8 () with 0 -> No_rung | 1 -> Compelled | 2 -> Choose
                                       | _ -> raise Malformed);
        state)
  in
  let events = Array.init event_count (fun _ -> identifier ()) in
  let literals =
    Array.init literal_count (fun _ ->
        let predicate = identifier () in
        let tier = match u8 () with 0 -> Tier_bool | 1 -> Tier_maybe | 2 -> Tier_mu | _ -> raise Malformed in
        let argc = u8 () in
        let args =
          List.init argc (fun _ ->
              let n = u16 () in
              if n < 1 || n > max_identifier then raise Malformed;
              raw n)
        in
        let ldigest = raw 32 in
        (* the identity is derivable from the fields, so it is enforced *)
        if not (String.equal ldigest (literal_digest ~machine:name ~tier ~predicate ~args)) then raise Malformed;
        { predicate; args; tier; ldigest })
  in
  let effects =
    Array.init effect_count (fun _ ->
        let ename = identifier () in
        let verb = match u8 () with 0 -> "reads" | 1 -> "writes" | 2 -> "creates" | 3 -> "destroys" | _ -> raise Malformed in
        let n = u16 () in
        if n < 1 || n > max_identifier then raise Malformed;
        let domain = raw n in
        let edigest = raw 32 in
        if not (String.equal edigest (effect_digest ~machine:name ~name:ename ~verb ~domain)) then raise Malformed;
        { ename; verb; domain; edigest })
  in
  let gates =
    Array.init gate_count (fun _ ->
        let gname = identifier () in
        let clause_count = u8 () in
        if clause_count > max_clauses then raise Malformed;
        let clauses =
          List.init clause_count (fun _ ->
              let n = u8 () in
              if n > max_clause_literals then raise Malformed;
              List.init n (fun _ ->
                  let v = u8 () in
                  let id = v land 0x7f in
                  if id >= literal_count then raise Malformed;
                  (id, v land 0x80 <> 0)))
        in
        { gname; clauses })
  in
  let edges =
    Array.init edge_count (fun _ ->
        let source = u16 () in
        let destination = u16 () in
        let event = u16 () in
        if source >= state_count || destination >= state_count || event >= event_count then
          raise Malformed;
        let pre = flagged () in
        let gate_number = u16 () in
        let gate =
          if gate_number = 0xFFFF then None
          else begin
            if gate_number >= gate_count then raise Malformed;
            let d = raw 32 in
            let from_state = states.(source) and to_state = states.(destination) in
            let signal = events.(event) in
            if not (String.equal d (gate_digest ~machine:name ~from_state ~to_state ~signal ~gate:gates.(gate_number).gname))
            then raise Malformed;
            Some (gate_number, d)
          end
        in
        let bear_count = u8 () in
        if bear_count > max_edge_effects then raise Malformed;
        let bears = List.init bear_count (fun _ -> let k = u8 () in if k >= effect_count then raise Malformed; k) in
        let invoke = match u8 () with
          | 0 -> None
          | 1 -> let child = identifier () in Some (child, raw 32)
          | _ -> raise Malformed in
        let count = u8 () in
        { source; destination; event; pre; gate; bears; invoke; posts = List.init count (fun _ -> raw 32) })
  in
  let sealed = raw 32 in
  if !pos <> length then raise Malformed;
  if not (no_duplicates (Array.to_list states) && no_duplicates (Array.to_list events))
  then raise Malformed;
  let table = { name; states; initial; events; rungs; literals; gates; effects; edges } in
  if not (String.equal sealed (plan_digest table)) then raise Malformed;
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
  "1c3cdc5a6755a59c27e14fb442f4a3868dbf14b4b47a9d9c51c323a1c33e25fa"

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
        let object_bytes = encode_object ~profile_digest ~source_sha ~table () in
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
