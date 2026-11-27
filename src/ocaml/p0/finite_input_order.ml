module Sexp = Sexplib0.Sexp

let head = function
  | Sexp.List (Sexp.Atom value :: _) -> Some value
  | _ -> None

let selected_heads selected clauses =
  List.filter_map
    (fun clause ->
      match head clause with
      | Some value when List.mem value selected -> Some value
      | _ -> None)
    clauses

let validate_machine clauses =
  let expected = [ "input-symbol"; "input-stream"; "input-cost" ] in
  if selected_heads expected clauses = expected then Ok ()
  else Error "finite input declarations must occur in order: input-symbol, input-stream, input-cost"

let validate_cost clauses =
  let expected = [ "on-symbol"; "on-end"; "transition"; "emit" ] in
  if selected_heads expected clauses = expected then Ok ()
  else Error "input-cost children must occur in order: on-symbol, on-end, transition, emit"
