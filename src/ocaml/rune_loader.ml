(* rune_loader — implements rune/fsm/rune-loader.machine.rune: resolves an
   entry rune's (ref …) targets transitively into a loaded, queryable set.

   Algorithm (worked out on paper before this file was written, per the
   spec's own `how` fields — see rune-loader.machine.rune's `resolving`
   state): three-color marking (white/gray/black, Cormen et al.'s DFS
   cycle detection), keyed by each target's RESOLVED FILE PATH, not by its
   qualified name. A flat visited set would falsely flag a diamond-shaped
   shared dependency as a cycle; keying by qualified name instead of file
   path would let the same file re-enter unflagged through a second
   address, or falsely flag a legitimately shared file reached by two
   different names. Both are exercised directly by
   test/fixtures/rune-loader/{diamond,shared-alias}.

   Every unresolved target and every cycle found across the WHOLE closure
   is collected before deciding pass/fail — never short-circuiting on the
   first problem found, the same non-determinism fix already applied twice
   elsewhere in this session (axon.machine.rune's loading-registry and
   starting-services).

   Delegates each individual target's resolution to ref_resolve (a
   separate tool, invoked as a subprocess — matching this toolchain's own
   established composition pattern, e.g. smith invoking scry) rather than
   reimplementing namespace/barename lookup here.

   Indexing (once resolution succeeds) cannot itself fail — see
   rune-loader.machine.rune's indexing state for why bare-name convenience
   lookup was deliberately dropped, eliminating indexing's only possible
   failure mode. This file's success path is a straight print, no
   collision handling needed. *)

let die fmt = Printf.ksprintf (fun s -> prerr_endline ("rune_loader: " ^ s); exit 2) fmt

(* ---- locating ref_resolve (ADR-0041-style precedence, matching smith's
   own --scry / $SMITH_SCRY / $PATH resolution order) ---- *)

let ref_resolve_path = ref None

let default_ref_resolve () =
  match Sys.getenv_opt "RUNE_LOADER_REF_RESOLVE" with
  | Some p -> p
  | None ->
    let sibling = Filename.concat (Filename.dirname Sys.executable_name) "ref_resolve" in
    if Sys.file_exists sibling then sibling else "ref_resolve"

(* ---- subprocess invocation of ref_resolve for one target ---- *)

let read_all fd =
  let buf = Buffer.create 256 in
  let chunk = Bytes.create 4096 in
  let rec loop () =
    let n = Unix.read fd chunk 0 4096 in
    if n > 0 then begin
      Buffer.add_subbytes buf chunk 0 n;
      loop ()
    end
  in
  (try loop () with End_of_file -> ());
  Buffer.contents buf

let run_ref_resolve ~namespaces target : (string, string) result =
  let ref_resolve = match !ref_resolve_path with Some p -> p | None -> default_ref_resolve () in
  let ns_args = List.concat_map (fun (ns, dir) -> [ "--namespace"; ns ^ "=" ^ dir ]) namespaces in
  let argv = Array.of_list (ref_resolve :: target :: ns_args) in
  let stdout_r, stdout_w = Unix.pipe ~cloexec:false () in
  let stderr_r, stderr_w = Unix.pipe ~cloexec:false () in
  let pid =
    try Unix.create_process ref_resolve argv Unix.stdin stdout_w stderr_w
    with Unix.Unix_error (e, _, _) ->
      die "cannot run ref_resolve (%s): %s — set RUNE_LOADER_REF_RESOLVE or place it beside rune_loader"
        ref_resolve (Unix.error_message e)
  in
  Unix.close stdout_w;
  Unix.close stderr_w;
  let out = read_all stdout_r in
  let err = read_all stderr_r in
  Unix.close stdout_r;
  Unix.close stderr_r;
  let (_, status) = Unix.waitpid [] pid in
  match status with
  | Unix.WEXITED 0 -> Ok (String.trim out)
  | _ -> Error (String.trim err)

(* ---- parsing a resolved file's own (ref RELATION TARGET) clauses ---- *)

let read_file path =
  let ic = open_in path in
  let n = in_channel_length ic in
  let s = really_input_string ic n in
  close_in ic;
  s

let extract_refs path : string list =
  let contents =
    try read_file path
    with Sys_error msg -> die "cannot read resolved file %s: %s" path msg
  in
  match Parsexp.Single.parse_string contents with
  | Error err -> die "parse failed in %s: %s" path (Parsexp.Parse_error.message err)
  | Ok sexp ->
    (match sexp with
     | Sexplib0.Sexp.List (Sexplib0.Sexp.Atom _head :: Sexplib0.Sexp.Atom _name :: body) ->
       List.filter_map
         (function
           | Sexplib0.Sexp.List
               [ Sexplib0.Sexp.Atom "ref"; Sexplib0.Sexp.Atom _relation; Sexplib0.Sexp.Atom target ] ->
             Some target
           | _ -> None)
         body
     | _ -> [])

(* ---- three-color transitive resolution, keyed by resolved file path ---- *)

(* white (unvisited) is represented by absence from the colors table
   entirely, not a third constructor — avoids an unused-constructor warning
   for a color that would never actually be stored *)
type color = Gray | Black

let colors : (string, color) Hashtbl.t = Hashtbl.create 64
let resolved_index : (string * string) list ref = ref [] (* (qualified-name, file-path); may contain duplicate entries for a target reached more than once — deduplicated at print time, not here, so the DFS itself stays simple *)
let unresolved : string list ref = ref []
let cycles : string list list ref = ref []

let rec resolve_file ~namespaces ~path_stack file_path =
  match Hashtbl.find_opt colors file_path with
  | Some Black -> () (* already fully resolved via another branch — a shared dependency, not a cycle *)
  | Some Gray ->
    (* file_path reappears while still on the active path — a real cycle *)
    cycles := List.rev (file_path :: path_stack) :: !cycles
  | None ->
    Hashtbl.replace colors file_path Gray;
    let refs = extract_refs file_path in
    List.iter
      (fun target ->
        match run_ref_resolve ~namespaces target with
        | Error _msg -> unresolved := target :: !unresolved
        | Ok child_path ->
          resolved_index := (target, child_path) :: !resolved_index;
          resolve_file ~namespaces ~path_stack:(file_path :: path_stack) child_path)
      refs;
    Hashtbl.replace colors file_path Black

(* ---- CLI ---- *)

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
    | "--ref-resolve" :: path :: tl ->
      ref_resolve_path := Some path;
      parse_args tl
    | a :: tl -> rest := a :: !rest; parse_args tl
  in
  parse_args args;
  let namespaces = List.rev !namespaces in
  match List.rev !rest with
  | [ entry_path ] ->
    if not (Sys.file_exists entry_path) then
      die "entry rune does not exist: %s" entry_path;
    resolve_file ~namespaces ~path_stack:[] entry_path;
    if !unresolved = [] && !cycles = [] then begin
      Printf.printf "ready: %s\n" entry_path;
      (* dedup by qualified name — the same target can be reached more than
         once (e.g. via two sibling refs each pointing at it), and while
         that's harmless to cycle detection (the second visit finds it
         already black and doesn't recurse), the printed index should still
         have exactly one line per qualified name, not one per visit *)
      List.rev !resolved_index
      |> List.sort_uniq compare
      |> List.iter (fun (ns, path) -> Printf.printf "%s %s\n" ns path);
      exit 0
    end
    else begin
      prerr_endline "rune_loader: load failed";
      (match List.sort_uniq compare !unresolved with
       | [] -> ()
       | ts ->
         prerr_endline "unresolved targets:";
         List.iter (fun t -> Printf.eprintf "  %s\n" t) ts);
      (match !cycles with
       | [] -> ()
       | cs ->
         prerr_endline "cycles:";
         List.iter (fun cyc -> Printf.eprintf "  %s\n" (String.concat " -> " cyc)) cs);
      exit 1
    end
  | [] -> die "usage: rune_loader ENTRY.rune --namespace NS=DIR [--namespace NS=DIR ...]"
  | _ :: _ -> die "usage: rune_loader ENTRY.rune --namespace NS=DIR [--namespace NS=DIR ...] (exactly one entry)"
