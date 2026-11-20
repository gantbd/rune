(* Rune-owned cross-file self-check. Scry validates each file's grammar and
   reachability; this tool checks the authored FSM-context -> fold -> SME
   boundary without relying on a consumer project's audit catalog. *)

module Sexp = Sexplib0.Sexp

let failures = ref []
let fail fmt = Printf.ksprintf (fun message -> failures := message :: !failures) fmt

let parse_file path =
  try
    let channel = open_in path in
    let length = in_channel_length channel in
    let source = really_input_string channel length in
    close_in channel;
    match Parsexp.Single.parse_string source with
    | Ok sexp -> Some sexp
    | Error error ->
      fail "%s: %s" path (Parsexp.Parse_error.message error);
      None
  with Sys_error message ->
    fail "%s: %s" path message;
    None

let atom = function Sexp.Atom value -> Some value | _ -> None

let rules_of_fold path =
  match parse_file path with
  | Some (Sexp.List (Sexp.Atom "fold" :: Sexp.Atom _ :: body)) ->
    List.filter_map
      (function
        | Sexp.List (Sexp.Atom "rule" :: Sexp.Atom tag :: roles) ->
          let names = List.filter_map atom roles in
          if List.length names <> List.length roles then
            fail "%s: rule %s contains a non-atom role" path tag;
          Some (tag, names)
        | _ -> None)
      body
  | Some _ -> fail "%s: expected a fold rune" path; []
  | None -> []

let rec contexts_of_sexp = function
  | Sexp.List (Sexp.Atom "context" :: tags) -> List.filter_map atom tags
  | Sexp.List children -> List.concat_map contexts_of_sexp children
  | Sexp.Atom _ -> []

let contexts_of_machine path =
  match parse_file path with
  | Some (Sexp.List (Sexp.Atom "machine" :: Sexp.Atom _ :: _ as body)) ->
    contexts_of_sexp (Sexp.List body)
  | Some _ -> fail "%s: expected a machine rune" path; []
  | None -> []

let check_role roles_dir role =
  let path = Filename.concat roles_dir (role ^ ".grounding.rune") in
  (* Two established qualified filename roles use a dash in the grounding
     head. Keep these compatibility aliases explicit, not a permissive
     punctuation-normalization rule that could hide future naming drift. *)
  let declared_name =
    match role with
    | "security.stride" -> "security-stride"
    | "ui.tui" -> "ui-tui"
    | other -> other
  in
  match parse_file path with
  | Some (Sexp.List (Sexp.Atom "grounding" :: Sexp.Atom declared :: _))
      when String.equal declared declared_name -> ()
  | Some _ -> fail "%s: role file does not declare grounding %s" path declared_name
  | None -> ()

let () =
  match Array.to_list Sys.argv with
  | _ :: fold_path :: roles_dir :: (_ :: _ as machines) ->
    let rules = rules_of_fold fold_path in
    let roles =
      List.concat_map snd rules |> List.sort_uniq String.compare
    in
    List.iter (check_role roles_dir) roles;
    let contexts =
      List.concat_map contexts_of_machine machines
      |> List.sort_uniq String.compare
    in
    List.iter
      (fun tag ->
        if not (List.mem_assoc tag rules) then
          fail "context %s has no rule in %s" tag fold_path)
      contexts;
    List.iter (fun message -> prerr_endline ("corpus_check: " ^ message))
      (List.rev !failures);
    Printf.printf
      "corpus_check: %d machines, %d context tags, %d fold rules, %d roles, %d failures\n"
      (List.length machines) (List.length contexts) (List.length rules)
      (List.length roles) (List.length !failures);
    if !failures <> [] then exit 1
  | _ ->
    prerr_endline
      "usage: corpus_check FOLD.rune ROLES_DIR MACHINE.rune [MACHINE.rune ...]";
    exit 2
