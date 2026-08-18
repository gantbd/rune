(* lattice_check — resolves a named set of SME roles to their real
   rune/sme/*.grounding.rune files, reads each one's (concern A B) tags,
   and computes real ensemble-orthogonality verdicts against a .lattice.rune
   file's facet structure.

   This is the second, previously-open half of the gap named three times
   without being closed: axon/plan/GAP_ANALYSIS.md item 1, CONCERN-
   TAXONOMY.md's own Open section, and scry's own (ensemble …) grammar
   comment, which explicitly defers "semantic validation that referenced
   roles resolve to runes" to a future layer. The .lattice.rune grammar
   extension (scry.ml's validate_lattice) closed the first half — the
   taxonomy's structure is now scry-checked. This closes the second half:
   the actual cross-file resolution + meet computation nothing performed
   before. CONCERN-TAXONOMY.md's "Computed meets" table can now be an
   actual computed table, not a hand-checked one wearing that name.

   Deliberately NOT built as a scry subcommand or grammar extension — scry
   is single-file, surface-grammar-only by explicit precedent (pies'
   ADR-0260: "scry validates the surface grammar only," cross-file
   resolution lives in a separate layer). This tool is that separate
   layer, sized to what axon actually needs: no mu-convergence math, no
   recursive ensemble folds — just resolve names, look up facets, compare.

   Reuses parsexp/sexplib0 directly (same libraries scry.ml uses) rather
   than duplicating scry's own validation logic — this tool trusts its
   inputs are already scry-valid; it is a downstream consumer, not a
   second validator. *)

let read_file path =
  let ic = open_in path in
  let n = in_channel_length ic in
  let s = really_input_string ic n in
  close_in ic;
  s

let die fmt = Printf.ksprintf (fun s -> prerr_endline ("lattice_check: " ^ s); exit 2) fmt

let parse_file path =
  let contents =
    try read_file path
    with Sys_error msg -> die "cannot read %s: %s" path msg
  in
  match Parsexp.Single.parse_string contents with
  | Ok s -> s
  | Error err ->
    die "parse failed in %s: %s" path (Parsexp.Parse_error.message err)

(* ---- lattice grammar: (lattice NAME (rosetta ...) (facet NAME (member A B) ...) ...) ---- *)

let load_lattice path : (string * string, string) Hashtbl.t =
  let sexp = parse_file path in
  let table = Hashtbl.create 64 in
  (match sexp with
   | Sexplib0.Sexp.List (Sexplib0.Sexp.Atom "lattice" :: Sexplib0.Sexp.Atom _name :: body) ->
     List.iter
       (function
         | Sexplib0.Sexp.List (Sexplib0.Sexp.Atom "facet" :: Sexplib0.Sexp.Atom fname :: members) ->
           List.iter
             (function
               | Sexplib0.Sexp.List [ Sexplib0.Sexp.Atom "member"; Sexplib0.Sexp.Atom a; Sexplib0.Sexp.Atom b ] ->
                 Hashtbl.replace table (a, b) fname
               | _ -> ())
             members
         | _ -> ())
       body
   | _ -> die "%s is not a (lattice NAME (rosetta …) (facet …)*) rune" path);
  table

(* ---- grounding: (grounding NAME (rosetta …) (concern A B)? …) ---- *)

let load_concern path : (string * string) option =
  let sexp = parse_file path in
  match sexp with
  | Sexplib0.Sexp.List (Sexplib0.Sexp.Atom "grounding" :: Sexplib0.Sexp.Atom _name :: body) ->
    List.find_map
      (function
        | Sexplib0.Sexp.List [ Sexplib0.Sexp.Atom "concern"; Sexplib0.Sexp.Atom a; Sexplib0.Sexp.Atom b ] ->
          Some (a, b)
        | _ -> None)
      body
  | _ -> die "%s is not a (grounding NAME (rosetta …) …) rune" path

let resolve_role ~roles_dir role : string * (string * string) =
  let path = Filename.concat roles_dir (role ^ ".grounding.rune") in
  if not (Sys.file_exists path) then
    die "role '%s' does not resolve to a file — expected %s" role path;
  match load_concern path with
  | Some pair -> (path, pair)
  | None ->
    die "role '%s' (%s) has no (concern …) clause — not registered in the orthogonality system" role path

let facet_of lattice (a, b) =
  match Hashtbl.find_opt lattice (a, b) with
  | Some f -> f
  | None ->
    die "concern pair (%s %s) is not registered in the lattice — the lattice file needs updating, or this role's tags drifted from it" a b

let () =
  let args = Array.to_list Sys.argv in
  let roles_dir = ref "rune/sme" in
  let rest = ref [] in
  let rec parse_args = function
    | [] -> ()
    | "--roles-dir" :: dir :: tl -> roles_dir := dir; parse_args tl
    | a :: tl -> rest := a :: !rest; parse_args tl
  in
  (match args with
   | _ :: tl -> parse_args tl
   | [] -> ());
  let positional = List.rev !rest in
  match positional with
  | lattice_path :: (_ :: _ :: _ as roles) ->
    let lattice = load_lattice lattice_path in
    let resolved = List.map (fun r -> (r, resolve_role ~roles_dir:!roles_dir r)) roles in
    let pairs =
      let rec combos = function
        | [] -> []
        | x :: xs -> List.map (fun y -> (x, y)) xs @ combos xs
      in
      combos resolved
    in
    let any_non_orthogonal = ref false in
    List.iter
      (fun ((r1, (_, c1)), (r2, (_, c2))) ->
        let f1 = facet_of lattice c1 in
        let f2 = facet_of lattice c2 in
        if f1 = f2 then begin
          any_non_orthogonal := true;
          Printf.printf "%s + %s: NOT orthogonal (%s / %s — same facet root)\n" r1 r2 f1 f2
        end else
          Printf.printf "%s + %s: orthogonal (%s / %s)\n" r1 r2 f1 f2)
      pairs;
    if !any_non_orthogonal then begin
      Printf.printf "\nsummary: %d pair(s) checked, at least one NOT orthogonal — this ensemble's agreement should not be treated as independent evidence (arch/PRINCIPLES.md's productive-adversariality principle)\n" (List.length pairs);
      exit 1
    end else begin
      Printf.printf "\nsummary: %d pair(s) checked, all orthogonal\n" (List.length pairs);
      exit 0
    end
  | [] ->
    die "usage: lattice_check LATTICE.rune ROLE ROLE [ROLE ...] [--roles-dir DIR]"
  | _ :: _ ->
    die "need a lattice rune and at least two role names — orthogonality is pairwise (usage: lattice_check LATTICE.rune ROLE ROLE [ROLE ...] [--roles-dir DIR])"
