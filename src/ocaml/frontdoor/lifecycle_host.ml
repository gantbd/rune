(* The host of the lifecycle driver (fsm/rune-lifecycle-driver-v1): a thin adapter that lets
   the driver machine run Rune. The driver decides every step; this host only

     1. answers the questions the driver names, from a closed table of facts,
     2. performs the declared effect of the edge the driver took, with the real rune tools,
     3. reports that effect's verdict as the next attempt's facts.

   It never chooses a route, never skips a phase, and never decides an outcome: a question it
   does not recognize refuses the operation. The driver runs either as its engraved native
   image or as the in-process reference VM (Kernel_native), and both must give the same
   trace. A test tool until the owner admits a public command.

   usage: lifecycle_host --rune RUNE --object DRIVER.rune.obj --ir DRIVER.rune.ir
            [--image DRIVER_EXE] --source SRC --work DIR --route invoke|engrave|project
            [--profile P --entry E --engrave-target T] [--oracle-identity HEX] *)

module K = Machine_kernel

let die code fmt = Printf.ksprintf (fun s -> prerr_endline ("lifecycle_host: " ^ s); exit code) fmt

let read_file path =
  let ic = open_in_bin path in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s

let write_file path text =
  let oc = open_out_bin path in
  output_string oc text;
  close_out oc

let args =
  let tbl = Hashtbl.create 16 in
  let a = Sys.argv in
  let i = ref 1 in
  while !i < Array.length a do
    if String.length a.(!i) > 2 && String.sub a.(!i) 0 2 = "--" && !i + 1 < Array.length a then begin
      Hashtbl.replace tbl (String.sub a.(!i) 2 (String.length a.(!i) - 2)) a.(!i + 1);
      i := !i + 2
    end else die 2 "malformed arguments"
  done;
  tbl

let arg name = match Hashtbl.find_opt args name with Some v -> v | None -> die 2 "missing --%s" name
let arg_opt name = Hashtbl.find_opt args name

let rune = arg "rune"
let work = arg "work"
let source = arg "source"
let route = arg "route"

(* run a process, wait, and give its exit status; output goes to a log in the work directory *)
let run_process ?stdin_file ?stdout_file ~log exe argv =
  let null = Unix.openfile "/dev/null" [ Unix.O_RDONLY ] 0 in
  let input = match stdin_file with Some p -> Unix.openfile p [ Unix.O_RDONLY ] 0 | None -> null in
  let out_path = match stdout_file with Some p -> p | None -> Filename.concat work (log ^ ".out") in
  let out = Unix.openfile out_path [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] 0o600 in
  let err = Unix.openfile (Filename.concat work (log ^ ".err")) [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] 0o600 in
  let pid = Unix.create_process exe (Array.of_list (exe :: argv)) input out err in
  List.iter Unix.close (if input == null then [ null; out; err ] else [ null; input; out; err ]);
  match snd (Unix.waitpid [] pid) with
  | Unix.WEXITED code -> code
  | Unix.WSIGNALED s | Unix.WSTOPPED s -> 128 + abs s

(* ---- the driver: its object, and the prose of its outcomes from its typed IR ---- *)

let table, _ =
  match K.inspect_object ~profile_digest:K.profile_digest (read_file (arg "object")) with
  | Ok v -> v
  | Error _ -> die 2 "the driver object is not a valid machine-kernel-v1 object"

let outcome_prose =
  let module Sexp = Sexplib0.Sexp in
  match Parsexp.Single.parse_string (read_file (arg "ir")) with
  | Ok (Sexp.List (Sexp.Atom "actor" :: _ :: items)) ->
      List.concat_map
        (function
          | Sexp.List (Sexp.Atom "postconditions" :: entries) ->
              List.filter_map
                (function
                  | Sexp.List [ Sexp.Atom "postcondition"; Sexp.List [ Sexp.Atom "state"; Sexp.Atom s ]; Sexp.List texts ] ->
                      Some (s, List.map (function Sexp.Atom t -> t | x -> Sexp.to_string x) texts)
                  | _ -> None)
                entries
          | _ -> [])
        items
  | _ -> die 2 "the driver IR is not an actor IR"

(* ---- the facts: a closed table; nothing outside it can be answered ---- *)

let base = Filename.remove_extension (Filename.basename source)
let ir_path = Filename.concat work (base ^ ".rune.ir")
let object_path = Filename.concat work (base ^ ".rune.obj")
let executable_path = Filename.concat work (base ^ ".exe")
let project_dir = Filename.concat work "projection"

let facts : (string, bool) Hashtbl.t = Hashtbl.create 16

let wellformed =
  Sys.file_exists source
  && List.mem route [ "invoke"; "engrave"; "project" ]
  && (route <> "engrave" || arg_opt "engrave-target" <> None)
  && (route = "project" || (arg_opt "profile" <> None && arg_opt "entry" <> None))

let () =
  Hashtbl.replace facts "request-wellformed" wellformed;
  Hashtbl.replace facts "route-invoke" (route = "invoke");
  Hashtbl.replace facts "route-engrave" (route = "engrave");
  Hashtbl.replace facts "route-project" (route = "project");
  (* the injected fault of the tests: a host that asserts two routes at once must be stopped
     by the driver, never obeyed *)
  if arg_opt "inject" = Some "two-routes" then Hashtbl.replace facts "route-engrave" true

let fact name = match Hashtbl.find_opt facts name with Some v -> v | None -> false

let outcome_fact token =
  match token with
  | "source-readable" -> Sys.file_exists source
  | "oracle-reachable" -> Sys.file_exists rune
  | "ir-present" -> Sys.file_exists ir_path
  | "object-present" -> Sys.file_exists object_path
  | "refusal-recorded" -> true
  | other -> die 3 "an outcome the host does not recognize: %s" other

let known_conditions =
  [ "request-wellformed"; "oracle-ok"; "scry-ok"; "weave-ok"; "route-invoke"; "route-engrave"; "route-project" ]

(* ---- the effects: each declared effect is one real tool run, never anything else ---- *)

let perform (x : K.effect_decl) =
  let step = x.K.ename in
  let log = "effect-" ^ step in
  let status =
    match step with
    | "read-oracle" ->
        let code = run_process ~log rune [ "oracle" ] in
        let ok_identity =
          match arg_opt "oracle-identity" with
          | None -> true
          | Some want ->
              let out = read_file (Filename.concat work (log ^ ".out")) in
              let n = String.length want in
              let rec has i = i + n <= String.length out && (String.sub out i n = want || has (i + 1)) in
              has 0
        in
        if code = 0 && ok_identity then 0 else 1
    | "create-ir" -> run_process ~log rune [ "scry"; source; "-o"; ir_path ]
    | "create-object" ->
        run_process ~log rune
          [ "weave"; "--profile"; arg "profile"; "--entry"; arg "entry"; ir_path; "-o"; object_path ]
    | "create-projection" ->
        run_process ~log rune [ "weave"; "--target"; "rust"; "--out-dir"; project_dir; ir_path ]
    | "read-object" ->
        if arg "profile" = "machine-kernel-v1" then
          run_process ~log rune [ "invoke"; "machine-kernel-v1"; object_path; "--plan" ]
        else run_process ~log rune [ "invoke"; object_path ]
    | "create-executable" ->
        run_process ~log rune [ "engrave"; "--target"; arg "engrave-target"; object_path; "-o"; executable_path ]
    | other -> die 3 "an effect the host does not recognize: %s" other
  in
  let ok = status = 0 in
  (match step with
   | "read-oracle" -> Hashtbl.replace facts "oracle-ok" ok
   | "create-ir" -> Hashtbl.replace facts "scry-ok" ok
   | "create-object" | "create-projection" -> Hashtbl.replace facts "weave-ok" ok
   | _ -> ());
  Printf.printf "performed %s verdict=%s\n%!" step (if ok then "ok" else "refused");
  ok

(* ---- one attempt of the driver: the image or the reference VM ---- *)

let image = arg_opt "image"

let attempt state answers =
  match image with
  | None -> Kernel_native.run table ~state answers
  | Some exe ->
      let request = Filename.concat work "request.bin" in
      write_file request (String.init 2 (fun i -> Char.chr ((state lsr (8 * (1 - i))) land 0xff)) ^ answers);
      let reply = Filename.concat work "reply.bin" in
      let code = run_process ~stdin_file:request ~stdout_file:reply ~log:"driver" exe [] in
      let bytes = read_file reply in
      if code = 64 && bytes = "" then die 3 "the driver image refused the request as malformed";
      bytes

let u16 s i = (Char.code s.[i] lsl 8) lor Char.code s.[i + 1]

let () =
  let state = ref table.K.initial in
  let answers = Buffer.create 16 in
  let last_ok = ref true in
  let finished = ref false in
  let attempts = ref 0 in
  Printf.printf "driver %s image=%s\n%!" table.K.name (match image with Some _ -> "engraved" | None -> "reference");
  while not !finished do
    incr attempts;
    if !attempts > 200 then die 3 "the driver did not settle within its bound";
    let reply = attempt !state (Buffer.contents answers) in
    match Char.code reply.[0] with
    | 0 ->
        let edge = u16 reply 1 and destination = u16 reply 3 in
        let e = table.K.edges.(edge) in
        Printf.printf "advanced %s -> %s\n%!" table.K.states.(!state) table.K.states.(destination);
        state := destination;
        Buffer.clear answers;
        List.iter (fun k -> last_ok := perform table.K.effects.(k) && !last_ok) e.K.bears;
        if not (Array.exists (fun (x : K.edge) -> x.K.source = destination) table.K.edges) then finished := true
        else if table.K.states.(destination) = "held" then finished := true
    | 2 when Char.code reply.[1] = 0 ->
        let kind = Char.code reply.[2] and id = u16 reply 3 and index = Char.code reply.[5] in
        (match kind with
         | 2 ->
             let name = table.K.literals.(id).K.predicate in
             if not (List.mem name known_conditions) then die 3 "a condition the host does not recognize: %s" name;
             Buffer.add_char answers (if fact name then '\001' else '\000')
         | 4 ->
             let destination = table.K.states.(table.K.edges.(id).K.destination) in
             let prose = try List.nth (List.assoc destination outcome_prose) index with _ -> die 3 "no outcome %d for %s" index destination in
             Buffer.add_char answers (if outcome_fact prose then '\001' else '\000')
         | 5 ->
             (* the host never chooses: a choice is declined, so a conflict refuses the operation *)
             Buffer.add_string answers "\000\000"
         | _ -> die 3 "a question kind the driver does not ask: %d" kind)
    | 1 ->
        Printf.printf "driver refused %s\n%!" (Kernel_native.describe table reply);
        last_ok := false; finished := true
    | _ -> die 3 "driver transcript fault: %s" (Kernel_native.describe table reply)
  done;
  let final = table.K.states.(!state) in
  let success = List.mem final [ "operation-complete"; "projected"; "engraved" ] && !last_ok in
  Printf.printf "final state=%s ok=%b attempts=%d\n%!" final success !attempts;
  exit (if success then 0 else 1)
