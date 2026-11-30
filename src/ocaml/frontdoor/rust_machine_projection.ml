(* rust-machine-v1: pure projection of one typed actor IR to one Rust module.

   No I/O, clock, environment, or external generator. The same IR bytes always
   yield the same module and receipt bytes. Custody of the output directory and
   the closed request grammar belong to the front door; this module only maps
   exact IR bytes to exact output bytes or a typed refusal. *)

module Sexp = Sexplib0.Sexp

type refusal =
  | Ir_invalid
  | Bound_exceeded
  | Unsupported_ir_head
  | Name_invalid
  | Name_collision
  | Unsupported_construct
  | Type_mismatch
  | Recursive_call
  | Subject_mismatch

let refusal_code = function
  | Ir_invalid -> ("IrInvalid", "provide-canonical-actor-or-domain-ir")
  | Bound_exceeded -> ("BoundExceeded", "reduce-machine-size")
  | Unsupported_ir_head -> ("UnsupportedIrHead", "rust-target-projects-machines-only")
  | Name_invalid -> ("NameInvalid", "use-legal-state-event-and-machine-names")
  | Name_collision -> ("NameCollision", "use-distinct-names")
  | Unsupported_construct -> ("UnsupportedConstruct", "construct-is-outside-the-rust-projection-use-the-neutral-route-or-a-later-profile")
  | Type_mismatch -> ("TypeMismatch", "fix-the-body-type")
  | Recursive_call -> ("RecursiveCall", "remove-recursion")
  | Subject_mismatch -> ("SubjectDigestMismatch", "update-the-subject-digest-or-restore-the-subject")

type projection = {
  module_name : string;
  module_file : string;
  receipt_file : string;
  module_bytes : string;
  receipt_bytes : string;
}

let target_id = "rust-machine-v1"
let receipt_magic = "rune-projection-receipt-v1"
let max_states = 256
let max_events = 1024
let max_transitions = 4096
let max_identifier = 64
let max_module_bytes = 1_048_576

exception Refuse of refusal

let refuse reason = raise (Refuse reason)
let sha256_hex bytes = Finite_input_sha256.hex (Finite_input_sha256.digest bytes)

(* The head atom of a typed IR S-expression, used to select the projection. *)
let head_of ir =
  match Parsexp.Single.parse_string ir with
  | Ok (Sexp.List (Sexp.Atom head :: _)) -> Some head
  | _ -> None

(* Shared by every rust projection: bind target, exact IR, and exact output. *)
let build ?(extra = []) ~target ~ir_sha ~module_name ~module_bytes () =
  let module_file = module_name ^ ".rs" in
  let receipt_bytes =
    String.concat "\n"
      ([ receipt_magic; "target " ^ target; "source-ir-sha256 " ^ ir_sha ] @ extra
       @ [ "output " ^ module_file; "output-sha256 " ^ sha256_hex module_bytes; "" ])
  in
  { module_name; module_file; receipt_file = module_name ^ ".projection.receipt";
    module_bytes; receipt_bytes }

let is_letter c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
let is_digit c = c >= '0' && c <= '9'

let legal_identifier text =
  let length = String.length text in
  length >= 1 && length <= max_identifier && is_letter text.[0]
  && String.for_all (fun c -> is_letter c || is_digit c || c = '-' || c = '_') text

let rust_keywords =
  [ "as"; "async"; "await"; "break"; "const"; "continue"; "crate"; "dyn"; "else";
    "enum"; "extern"; "false"; "fn"; "for"; "if"; "impl"; "in"; "let"; "loop";
    "match"; "mod"; "move"; "mut"; "pub"; "ref"; "return"; "self"; "static";
    "struct"; "super"; "trait"; "true"; "type"; "unsafe"; "use"; "where"; "while";
    "abstract"; "become"; "box"; "do"; "final"; "macro"; "override"; "priv";
    "try"; "typeof"; "unsized"; "virtual"; "yield" ]

(* PascalCase by splitting on hyphen and underscore: closed__open -> ClosedOpen. *)
let variant_name identifier =
  let parts = String.split_on_char '-' identifier
              |> List.concat_map (String.split_on_char '_')
              |> List.filter (fun part -> part <> "") in
  let name = String.concat "" (List.map String.capitalize_ascii parts) in
  if name = "" || name = "Self" || not (is_letter name.[0]) then refuse Name_invalid;
  name

let module_of identifier =
  let name = String.lowercase_ascii (String.map (fun c -> if c = '-' then '_' else c) identifier) in
  if List.mem name rust_keywords || name = "" || not (is_letter name.[0]) then
    refuse Name_invalid;
  name

let atoms items =
  List.map (function Sexp.Atom value -> value | Sexp.List _ -> refuse Ir_invalid) items

let clause name items =
  List.find_map
    (function Sexp.List (Sexp.Atom head :: rest) when String.equal head name -> Some rest | _ -> None)
    items

let required name items =
  match clause name items with Some rest -> rest | None -> refuse Ir_invalid

let no_duplicates items =
  let sorted = List.sort_uniq String.compare items in
  List.length sorted = List.length items

(* A transition carries (from F) (to T) (on E) and may carry a precondition.
   KNOWN FIDELITY GAP: this projection does not yet enforce preconditions or
   postconditions (see req/self-hosting-migration.md); it must be superseded by a
   successor that takes their evaluations as inputs. Every other clause (guards,
   invocation, effects, input) refuses rather than being ignored. *)
let transition_clauses = [ "from"; "to"; "on"; "precondition" ]

let ir_top_level = [ "states"; "initial"; "events"; "compass"; "narrative";
                     "rune-source"; "postconditions"; "rungs"; "transitions" ]

let check_closed ~allowed items =
  List.iter
    (function
      | Sexp.List (Sexp.Atom head :: _) when List.mem head allowed -> ()
      | _ -> refuse Unsupported_construct)
    items

let transition = function
  | Sexp.List (Sexp.Atom "transition" :: items) ->
      check_closed ~allowed:transition_clauses items;
      let single name =
        match clause name items with
        | Some [ Sexp.Atom value ] -> value
        | _ -> refuse Ir_invalid
      in
      (single "from", single "to", single "on")
  | _ -> refuse Ir_invalid

let name_table identifiers =
  let pairs = List.map (fun identifier -> (identifier, variant_name identifier)) identifiers in
  if not (no_duplicates (List.map snd pairs)) then refuse Name_collision;
  pairs

let render ~ir_sha ~module_name ~states ~events ~initial ~transitions =
  let b = Buffer.create 4096 in
  let line fmt = Printf.ksprintf (fun s -> Buffer.add_string b s; Buffer.add_char b '\n') fmt in
  let derives = "#[derive(Clone, Copy, Debug, PartialEq, Eq)]" in
  line "// @generated by rune weave %s; do not edit." target_id;
  line "// source-ir-sha256: %s" ir_sha;
  line "pub mod %s {" module_name;
  line "    #![forbid(unsafe_code)]";
  line "";
  line "    %s" derives;
  line "    pub enum State {";
  List.iter (fun (_, v) -> line "        %s," v) states;
  line "    }";
  line "";
  line "    %s" derives;
  line "    pub enum Event {";
  List.iter (fun (_, v) -> line "        %s," v) events;
  line "    }";
  line "";
  line "    pub const INITIAL: State = State::%s;" (List.assoc initial states);
  line "";
  line "    pub const fn step(state: State, event: Event) -> Option<State> {";
  line "        match (state, event) {";
  List.iter
    (fun (from_state, to_state, event) ->
      line "            (State::%s, Event::%s) => Some(State::%s),"
        (List.assoc from_state states) (List.assoc event events) (List.assoc to_state states))
    transitions;
  line "            _ => None,";
  line "        }";
  line "    }";
  line "}";
  Buffer.contents b

let project ~ir =
  try
    let sexp =
      match Parsexp.Single.parse_string ir with Ok value -> value | Error _ -> refuse Ir_invalid
    in
    let actor, items =
      match sexp with
      | Sexp.List (Sexp.Atom "actor" :: Sexp.Atom name :: items) -> (name, items)
      | Sexp.List (Sexp.Atom _ :: _) -> refuse Unsupported_ir_head
      | _ -> refuse Ir_invalid
    in
    check_closed ~allowed:ir_top_level items;
    let state_ids = atoms (required "states" items) in
    let event_ids =
      List.map
        (function Sexp.List [ Sexp.Atom "event"; Sexp.Atom name ] -> name | _ -> refuse Ir_invalid)
        (required "events" items)
    in
    let initial = match required "initial" items with [ Sexp.Atom value ] -> value | _ -> refuse Ir_invalid in
    let transitions = List.map transition (required "transitions" items) in
    if List.length state_ids > max_states || List.length event_ids > max_events
       || List.length transitions > max_transitions
    then refuse Bound_exceeded;
    if state_ids = [] then refuse Ir_invalid;
    List.iter (fun id -> if not (legal_identifier id) then refuse Name_invalid)
      (actor :: (state_ids @ event_ids));
    if not (no_duplicates state_ids && no_duplicates event_ids) then refuse Ir_invalid;
    if not (List.mem initial state_ids) then refuse Ir_invalid;
    List.iter
      (fun (from_state, to_state, event) ->
        if not (List.mem from_state state_ids && List.mem to_state state_ids
                && List.mem event event_ids)
        then refuse Ir_invalid)
      transitions;
    if not (no_duplicates (List.map (fun (f, _, e) -> f ^ "\000" ^ e) transitions)) then
      refuse Ir_invalid;
    let states = name_table state_ids and events = name_table event_ids in
    let module_name = module_of actor in
    let ir_sha = sha256_hex ir in
    let module_bytes =
      render ~ir_sha ~module_name ~states ~events ~initial ~transitions
    in
    if String.length module_bytes > max_module_bytes then refuse Bound_exceeded;
    Ok (build ~target:target_id ~ir_sha ~module_name ~module_bytes ())
  with Refuse reason -> Error reason
