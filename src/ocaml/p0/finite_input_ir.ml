module Sexp = Sexplib0.Sexp

let ( let* ) = Result.bind
let error message = Error message

let canonical_uint max_value value =
  let canonical =
    String.length value > 0
    && String.for_all (function '0'..'9' -> true | _ -> false) value
    && (String.length value = 1 || value.[0] <> '0')
  in
  match canonical, int_of_string_opt value with
  | true, Some n when n >= 0 && n <= max_value -> Ok n
  | _ -> error "noncanonical or out-of-range integer"

let atom = function Sexp.Atom value -> Ok value | _ -> error "expected atom"

let unique values = List.length (List.sort_uniq String.compare values) = List.length values

let headed expected = function
  | Sexp.List (Sexp.Atom head :: body) when String.equal head expected -> Ok body
  | _ -> error ("expected " ^ expected ^ " section")

let parse_states section =
  let* body = headed "states" section in
  let rec loop acc = function
    | [] ->
      let states = List.rev acc in
      if states <> [] && unique states && List.length states <= 65535 then Ok states
      else error "states must be nonempty, unique, and bounded"
    | value :: rest -> let* value = atom value in loop (value :: acc) rest
  in
  loop [] body

let parse_initial states section =
  match section with
  | Sexp.List [Sexp.Atom "initial"; Sexp.Atom value] when List.mem value states -> Ok value
  | _ -> error "initial must resolve to one declared state"

type input = { symbol_type : string; width : int; max_count : int }

let parse_input section =
  match section with
  | Sexp.List
      [ Sexp.Atom "input";
        Sexp.List [Sexp.Atom "symbol"; Sexp.Atom symbol_type;
                   Sexp.List [Sexp.Atom "bytes"; Sexp.Atom width]];
        Sexp.List [Sexp.Atom "stream";
                   Sexp.List [Sexp.Atom "vector"; Sexp.Atom count; Sexp.Atom stream_type]];
        Sexp.List
          [ Sexp.Atom "cost";
            Sexp.List [Sexp.Atom "on-symbol"; Sexp.Atom on_symbol];
            Sexp.List [Sexp.Atom "on-end"; Sexp.Atom on_end];
            Sexp.List [Sexp.Atom "transition"; Sexp.Atom transition];
            Sexp.List [Sexp.Atom "emit"; Sexp.Atom emit] ] ] ->
    let* width = canonical_uint 32 width in
    let* max_count = canonical_uint 65535 count in
    let* on_symbol = canonical_uint 33 on_symbol in
    let* on_end = canonical_uint 1 on_end in
    let* transition = canonical_uint 1 transition in
    let* emit = canonical_uint 1 emit in
    if not (String.equal symbol_type stream_type) then error "stream symbol type mismatch"
    else if on_symbol <> 1 + width || on_end <> 1 || transition <> 1 || emit <> 1 then
      error "finite-input IR cost witnesses mismatch"
    else Ok { symbol_type; width; max_count }
  | Sexp.List (Sexp.Atom "input" :: fields) ->
    let heads = List.filter_map (function Sexp.List (Sexp.Atom h :: _) -> Some h | _ -> None) fields in
    if List.length (List.filter (String.equal "symbol") heads) > 1 then error "DuplicateDeclaration"
    else if not (List.mem "cost" heads) then error "MissingRequiredEntry"
    else error "CodecNoncanonical"
  | _ -> error "MissingRequiredEntry"

let parse_events section =
  let* body = headed "events" section in
  let rec loop acc = function
    | [] -> let values = List.rev acc in if unique values then Ok values else error "duplicate event"
    | Sexp.List [Sexp.Atom "event"; Sexp.Atom value] :: rest -> loop (value :: acc) rest
    | _ -> error "malformed event"
  in
  loop [] body

let validate_literal input literal =
  match String.index_opt literal ':' with
  | None -> error "symbol literal lacks length prefix"
  | Some colon ->
    let length_text = String.sub literal 0 colon in
    let hex = String.sub literal (colon + 1) (String.length literal - colon - 1) in
    let* length = canonical_uint 32 length_text in
    let lower_hex = String.for_all (function '0'..'9' | 'a'..'f' -> true | _ -> false) hex in
    if length > input.width || String.length hex <> 2 * length || not lower_hex then
      error "symbol literal is noncanonical or out of bounds"
    else Ok ()

let validate_transition states events input = function
  | Sexp.List
      [ Sexp.Atom "transition";
        Sexp.List [Sexp.Atom "from"; Sexp.Atom from_state];
        Sexp.List [Sexp.Atom "to"; Sexp.Atom to_state];
        input_label;
        Sexp.List (Sexp.Atom "emits" :: emits) ] ->
    if not (List.mem from_state states && List.mem to_state states) then
      error "transition state reference does not resolve"
    else
      let* () =
        match input_label with
        | Sexp.List [Sexp.Atom "input"; Sexp.Atom "end"] -> Ok ()
        | Sexp.List [Sexp.Atom "input";
                     Sexp.List [Sexp.Atom "symbol"; Sexp.Atom symbol_type; Sexp.Atom literal]] ->
          if not (String.equal symbol_type input.symbol_type) then error "transition symbol type mismatch"
          else validate_literal input literal
        | Sexp.List (Sexp.Atom "on" :: _) -> error "UnsupportedSemantic"
        | _ -> error "CodecNoncanonical"
      in
      let rec check_emits = function
        | [] -> Ok ()
        | Sexp.Atom value :: rest when List.mem value events -> check_emits rest
        | _ -> error "transition emit does not resolve"
      in
      check_emits emits
  | _ -> error "finite-input transition fields are missing, reordered, duplicated, or malformed"

let validate_middle sections =
  let ranks = ["compass",0; "narrative",1; "rune-source",2; "rungs",3; "postconditions",4] in
  let rec loop previous = function
    | [] -> Ok ()
    | Sexp.List (Sexp.Atom head :: _) :: rest ->
      (match List.assoc_opt head ranks with
       | Some rank when rank > previous -> loop rank rest
       | _ -> error "finite-input IR optional section is unknown, duplicated, or reordered")
    | _ -> error "malformed finite-input IR section"
  in
  loop (-1) sections

let validate = function
  | Sexp.List (Sexp.Atom "actor" :: Sexp.Atom _name :: states_section
               :: initial_section :: input_section :: events_section :: rest) ->
    let reversed = List.rev rest in
    (match reversed with
     | transitions_section :: reversed_middle ->
       let middle = List.rev reversed_middle in
       let* states = parse_states states_section in
       let* _initial = parse_initial states initial_section in
       let* input = parse_input input_section in
       let* events = parse_events events_section in
       let* () = validate_middle middle in
       let* transitions = headed "transitions" transitions_section in
       if List.length transitions > 65535 then error "too many finite-input transitions"
       else
         let rec loop = function
           | [] -> Ok ()
           | transition :: remaining ->
             let* () = validate_transition states events input transition in
             loop remaining
         in
         loop transitions
     | [] -> error "finite-input IR lacks transitions")
  | _ -> error "CodecNoncanonical"

let decode bytes =
  match Parsexp.Single.parse_string bytes with
  | Error _ -> Error "CodecMalformed"
  | Ok sexp ->
    match validate sexp with
    | Ok () ->
      let canonical = Sexp.to_string sexp ^ "\n" in
      if String.equal bytes canonical then Ok sexp else Error "CodecNoncanonical"
    | Error reason -> Error reason
