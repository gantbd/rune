(* ref_resolve — resolves one namespace-qualified (ref RELATION TARGET)
   target (shape NS:barename) to a real file on disk.

   Closes the "cross-rune target resolution is staged" gap scry's own
   (ref …) grammar comment names (ADR-0188/0189: relation ∈ the closed
   vocabulary, target well-formed — structural only, never followed to a
   real file). Deliberately namespace-qualified, not bare-name — a bare
   "rigor" is genuinely ambiguous in this workspace today: rune/sme/
   rigor.grounding.rune and pies/arch/spec/ade/rigor.machine.rune are two
   different things (a general falsifiability persona vs. pies' own
   elaborate FSM-shaped agent gate), confirmed real before this design
   started, not a hypothetical. A namespace prefix (rune:rigor vs
   pies:rigor) is the fix; a --namespace flag maps each prefix to the
   directory it searches, so the mapping survives a project's own internal
   reorganization (path-qualifying the target directly would not).

   This is the resolver rune-loader.machine.rune's own `resolving` state
   calls once per (ref …) target, transitively — it resolves ONE target,
   it does not walk a transitive closure or detect cycles (rune-loader's
   own job, layered on top of repeated calls to this tool).

   A target whose barename search matches more than one file in its
   namespace's directory is refused as ambiguous, not resolved to
   whichever match a directory listing happened to return first — see
   rune-loader.machine.rune's own resolving state, whose outcomes field
   folds "ambiguous" under the same "didn't resolve" umbrella as
   "no match", both named explicitly rather than silently picking one. *)

let die fmt = Printf.ksprintf (fun s -> prerr_endline ("ref_resolve: " ^ s); exit 2) fmt

(* recognized rune dialects, per scry.ml's own recognized_suffixes list —
   duplicated here rather than shared, since this tool has no dependency
   on scry's own module and re-deriving a 7-item literal list is cheaper
   than introducing a shared library for one constant *)
let dialects = [ "machine"; "realm"; "world"; "config"; "workspace"; "forge"; "grounding"; "lattice" ]

let candidates_for ~dir ~barename =
  if not (Sys.file_exists dir && Sys.is_directory dir) then []
  else
    let entries = Sys.readdir dir |> Array.to_list in
    let matches_bare = barename ^ ".rune" in
    let matches_typed = List.map (fun d -> barename ^ "." ^ d ^ ".rune") dialects in
    List.filter (fun e -> e = matches_bare || List.mem e matches_typed) entries
    |> List.sort compare
    |> List.map (fun e -> Filename.concat dir e)

let () =
  let args = Array.to_list Sys.argv |> List.tl in
  let namespaces : (string * string) list ref = ref [] in
  let rest = ref [] in
  let rec parse_args = function
    | [] -> ()
    | "--namespace" :: binding :: tl ->
      (match String.index_opt binding '=' with
       | None -> die "malformed --namespace binding %S — expected NS=DIR" binding
       | Some i ->
         let ns = String.sub binding 0 i in
         let dir = String.sub binding (i + 1) (String.length binding - i - 1) in
         namespaces := (ns, dir) :: !namespaces);
      parse_args tl
    | a :: tl -> rest := a :: !rest; parse_args tl
  in
  parse_args args;
  match List.rev !rest with
  | [ target ] ->
    (match String.index_opt target ':' with
     | None ->
       die "malformed target %S — expected NAMESPACE:barename (e.g. rune:rigor)" target
     | Some i ->
       let ns = String.sub target 0 i in
       let barename = String.sub target (i + 1) (String.length target - i - 1) in
       (match List.assoc_opt ns !namespaces with
        | None ->
          die "target %S names namespace %S, but no --namespace %s=DIR was given" target ns ns
        | Some dir ->
          (match candidates_for ~dir ~barename with
           | [] ->
             die "target %S does not resolve — no file named %s.rune or %s.<dialect>.rune in %s"
               target barename barename dir
           | [ path ] ->
             print_endline path;
             exit 0
           | many ->
             die "target %S is ambiguous — %d candidates match in %s: %s"
               target (List.length many) dir (String.concat ", " many))))
  | [] -> die "usage: ref_resolve NAMESPACE:barename --namespace NS=DIR [--namespace NS=DIR ...]"
  | _ :: _ ->
    die "usage: ref_resolve NAMESPACE:barename --namespace NS=DIR [--namespace NS=DIR ...] (exactly one target)"
