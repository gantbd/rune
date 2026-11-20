(* Rune-owned graph check for a selected machine. Scry remains the grammar
   validator; this adds explicit terminal and mandatory-stage assertions.
   It does not interpret prose outcomes or prove runtime behavior. *)

module Sexp = Sexplib0.Sexp

let failures = ref []
let fail fmt = Printf.ksprintf (fun message -> failures := message :: !failures) fmt

let parse_file path =
  try
    let channel = open_in path in
    let source = really_input_string channel (in_channel_length channel) in
    close_in channel;
    match Parsexp.Single.parse_string source with
    | Ok sexp -> Some sexp
    | Error error ->
      fail "%s: %s" path (Parsexp.Parse_error.message error);
      None
  with Sys_error message -> fail "%s: %s" path message; None

let child_name head = function
  | Sexp.List (Sexp.Atom found :: Sexp.Atom name :: _) when String.equal found head -> Some name
  | _ -> None

let edge_end head clauses =
  List.find_map (child_name head) clauses

let rec visit edges skipped reached state =
  if Some state = skipped || List.mem state reached then reached
  else
    let reached = state :: reached in
    List.fold_left
      (fun acc (source, target) ->
        if String.equal source state then visit edges skipped acc target else acc)
      reached edges

let check path terminal required =
  match parse_file path with
  | Some (Sexp.List (Sexp.Atom "machine" :: Sexp.Atom name :: body)) ->
    let initial = List.find_map (child_name "initial") body in
    let states = List.filter_map (child_name "state") body in
    let edges =
      List.filter_map
        (function
          | Sexp.List (Sexp.Atom "edge" :: clauses) ->
            (match edge_end "from" clauses, edge_end "to" clauses with
             | Some source, Some target -> Some (source, target)
             | _ -> fail "%s: malformed edge" path; None)
          | _ -> None)
        body
    in
    (match initial with
     | None -> fail "%s: missing initial state" path
     | Some start ->
       if not (List.mem start states) then fail "%s: undeclared initial %s" path start;
       let reachable = visit edges None [] start in
       List.iter
         (fun state ->
           if not (List.mem state reachable) then
             fail "%s: unreachable state %s" path state)
         states;
       List.iter
         (fun (source, target) ->
           if not (List.mem source states) then fail "%s: undeclared edge source %s" path source;
           if not (List.mem target states) then fail "%s: undeclared edge target %s" path target)
         edges;
       if not (List.mem terminal states) then fail "%s: undeclared terminal %s" path terminal;
       let sinks =
         List.filter
           (fun state -> not (List.exists (fun (source, _) -> String.equal source state) edges))
           states
       in
       if sinks <> [terminal] then
         fail "%s: terminal sinks are [%s], expected [%s]" path
           (String.concat ", " sinks) terminal;
       let reverse_edges = List.map (fun (source, target) -> target, source) edges in
       let can_complete = visit reverse_edges None [] terminal in
       List.iter
         (fun state ->
           if not (List.mem state can_complete) then
             fail "%s: state %s cannot reach %s" path state terminal)
         states;
       List.iter
         (fun required_state ->
           if not (List.mem required_state states) then
             fail "%s: required stage %s is undeclared" path required_state
           else if List.mem terminal (visit edges (Some required_state) [] start) then
             fail "%s: %s can be reached without %s" path terminal required_state)
         required;
       let rec check_order = function
         | earlier :: (later :: _ as rest) ->
           if List.mem later (visit edges (Some earlier) [] start) then
             fail "%s: %s can be reached before %s" path later earlier;
           check_order rest
         | _ -> ()
       in
       check_order required);
    List.iter (fun message -> prerr_endline ("machine_path_check: " ^ message))
      (List.rev !failures);
    Printf.printf "machine_path_check: %s: %d states, %d edges, %d failures\n"
      name (List.length states) (List.length edges) (List.length !failures);
    if !failures <> [] then exit 1
  | Some _ ->
    fail "%s: expected a machine rune" path;
    List.iter (fun message -> prerr_endline ("machine_path_check: " ^ message))
      (List.rev !failures);
    exit 1
  | None ->
    List.iter (fun message -> prerr_endline ("machine_path_check: " ^ message))
      (List.rev !failures);
    exit 1

let () =
  match Array.to_list Sys.argv with
  | _ :: path :: terminal :: required -> check path terminal required
  | _ ->
    prerr_endline
      "usage: machine_path_check MACHINE.rune TERMINAL [REQUIRED_STAGE ...]";
    exit 2
