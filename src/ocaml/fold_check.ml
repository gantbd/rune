(* fold_check — resolves a set of context tags against a .fold.rune's own
   rule table, returning the union of roles that fold in.

   rune/sme/folding.grounding.rune has specified this mechanism since
   before this tool existed — citation-grounded (Moggi's monads,
   Meijer-Fokkinga-Paterson-1991's catamorphisms) — but was prose-only.
   rune/req/folding.md is the requirements record; scry.ml's validate_fold
   closed the structural half (a fold rune is scry-checked); this closes
   the second half, the same split lattice_check itself already
   established for orthogonality: scry validates structure, a separate
   tool resolves and computes against it — deliberately not a scry
   subcommand, for the same reason (ADR-0260: scry validates surface
   grammar only, cross-file resolution lives in a separate layer).

   Deliberately source-agnostic about where tags come from — an FSM's
   own (context …) states, or an agent's ad-hoc query mid-conversation.
   Tags are just arguments; this tool has no opinion on their origin
   (rune/req/folding.md's own "Settled — fold_check, one tool for both
   consumers").

   An unmatched tag is not an error — the tag vocabulary is deliberately
   open (rune/req/folding.md never closes it), so "no rule for this tag"
   is a normal, informative outcome: nothing folds in beyond the default
   ensemble. What IS an error: a role a MATCHED rule actually names
   failing to resolve to a real grounding rune — a real authoring
   mistake in the fold table, caught here rather than only failing once
   someone tries to consult that role.

   Reuses parsexp/sexplib0 directly, same as lattice_check.ml — trusts
   its input is already scry-valid, not a second validator. *)

let read_file path =
  let ic = open_in path in
  let n = in_channel_length ic in
  let s = really_input_string ic n in
  close_in ic;
  s

let die fmt = Printf.ksprintf (fun s -> prerr_endline ("fold_check: " ^ s); exit 2) fmt

let parse_file path =
  let contents =
    try read_file path
    with Sys_error msg -> die "cannot read %s: %s" path msg
  in
  match Parsexp.Single.parse_string contents with
  | Ok s -> s
  | Error err ->
    die "parse failed in %s: %s" path (Parsexp.Parse_error.message err)

(* ---- fold grammar: (fold NAME (rosetta ...) (rule TAG role role ...) ...) ---- *)

let load_fold path : (string * string list) list =
  let sexp = parse_file path in
  match sexp with
  | Sexplib0.Sexp.List (Sexplib0.Sexp.Atom "fold" :: Sexplib0.Sexp.Atom _name :: body) ->
    List.filter_map
      (function
        | Sexplib0.Sexp.List (Sexplib0.Sexp.Atom "rule" :: Sexplib0.Sexp.Atom tag :: roles) ->
          let role_names =
            List.filter_map (function Sexplib0.Sexp.Atom r -> Some r | _ -> None) roles
          in
          Some (tag, role_names)
        | _ -> None)
      body
  | _ -> die "%s is not a (fold NAME (rosetta …) (rule TAG role …)*) rune" path

(* ---- grounding: (grounding NAME (rosetta …) …) — existence is all that
   matters here, unlike lattice_check's own load_concern, since fold_check
   doesn't need a role's own (concern …) tag, only that the role itself is
   real ---- *)

let resolve_role ~roles_dir ~tag role =
  let path = Filename.concat roles_dir (role ^ ".grounding.rune") in
  if not (Sys.file_exists path) then
    die "rule '%s' names role '%s', which does not resolve to a file — expected %s" tag role path

let () =
  let args = Array.to_list Sys.argv in
  let roles_dir = ref "rune/sme" in
  let list_rules = ref false in
  let role_filter = ref None in
  let rest = ref [] in
  let rec parse_args = function
    | [] -> ()
    | "--roles-dir" :: dir :: tl -> roles_dir := dir; parse_args tl
    | "--list-rules" :: tl -> list_rules := true; parse_args tl
    | "--role" :: role :: tl -> role_filter := Some role; parse_args tl
    | a :: tl -> rest := a :: !rest; parse_args tl
  in
  (match args with
   | _ :: tl -> parse_args tl
   | [] -> ());
  let positional = List.rev !rest in
  match positional, !list_rules, !role_filter with
  | [fold_path], true, role_filter ->
    let rules = load_fold fold_path in
    let selected =
      match role_filter with
      | None -> rules
      | Some role -> List.filter (fun (_tag, roles) -> List.mem role roles) rules
    in
    List.iter
      (fun (tag, roles) ->
        List.iter (resolve_role ~roles_dir:!roles_dir ~tag) roles;
        Printf.printf "%s: %s\n" tag (String.concat ", " roles))
      selected;
    Printf.printf "\nsummary: %d rule(s) listed%s\n"
      (List.length selected)
      (match role_filter with None -> "" | Some role -> " for role '" ^ role ^ "'");
    exit 0
  | fold_path :: (_ :: _ as tags), false, None ->
    let rules = load_fold fold_path in
    let all_roles = ref [] in
    List.iter
      (fun tag ->
        match List.assoc_opt tag rules with
        | None -> Printf.printf "%s: (no rule — nothing folds in beyond the default ensemble)\n" tag
        | Some roles ->
          List.iter (resolve_role ~roles_dir:!roles_dir ~tag) roles;
          Printf.printf "%s: %s\n" tag (String.concat ", " roles);
          List.iter (fun r -> if not (List.mem r !all_roles) then all_roles := r :: !all_roles) roles)
      tags;
    let union = List.rev !all_roles in
    Printf.printf "\nsummary: %d tag(s) checked, %d unique role(s) fold in%s\n"
      (List.length tags) (List.length union)
      (if union = [] then "" else ": " ^ String.concat ", " union);
    exit 0
  | _ ->
    die "usage: fold_check FOLD.rune TAG [TAG ...] [--roles-dir DIR]\n       fold_check FOLD.rune --list-rules [--role ROLE] [--roles-dir DIR]"
