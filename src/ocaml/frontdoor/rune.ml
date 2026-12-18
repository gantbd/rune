(* Canonical Rune tool front door.

   Routing is explicit and closed. Canonical lifecycle suffixes select the
   file compositor; each compositor delegates exactly once to the existing
   Scry or Weave kernel. This dispatcher owns no language semantics and
   provides no fallback. *)

let usage =
  String.concat "\n"
    [ "usage:";
      "  rune oracle";
      "  rune oracle --format rune";
      "  rune oracle TOPIC [--format rune]";
      "  rune scry SOURCE [-o OUTPUT]";
      "  rune weave --profile PROFILE --entry ENTRY INPUT [-o OUTPUT]";
      "  rune weave --target rust --out-dir DIR INPUT.rune|INPUT.rune.ir";
      "  rune weave --list-targets";
      "  rune invoke --profile byte-chunk-materialize-v4 --entry ENTRY INPUT [--binding-hex BI4]";
      "  rune invoke OBJECT.rune.obj [--binding-hex BI4]";
      "  rune invoke actor SOURCE --transcript RAET";
      "  rune invoke machine-kernel-v1 OBJECT.rune.obj --state N --answers HEX";
      "  rune invoke machine-kernel-v1 OBJECT.rune.obj --plan";
      "  rune invoke byte-chunk-materialize-v4 --request-hex RQ4 \\";
      "    [--binding-hex BI4]";
      "  rune invoke byte-chunk-materialize-v4 --source SOURCE --entry ENTRY \\";
      "    [--binding-hex BI4]";
      "  rune invoke (decode|run-word|step|decode-result-class|decode-phase) \\";
      "    --stage0-law LAW [--ir CANONICAL_IR] < request.json";
      "  rune engrave --profile PROFILE --entry ENTRY SOURCE_OR_IR [-o OUTPUT]";
      "  rune engrave OBJECT [-o OUTPUT]";
      "  rune engrave [--os OS] [--arch ARCH] OBJECT.rune.obj [-o OUTPUT]";
      "  rune engrave --list-targets";
      "  rune augur";
      "  rune melts record OBJECT.rune.obj --run R --producer P --generation G --answer true|false --out DIR [--ns T1,T2,T3,T4,T5,T6]";
      "  rune scribe FILE|DIR...";
      "  rune scribe --check FILE|DIR...";
      "  rune scribe -o OUTPUT FILE";
      "  rune scribe [--dry] SENTENCE [then SENTENCE]... in FILE   (rune oracle authoring teaches the sentences)";
      "  rune engrave --target aarch64-apple-darwin-machine-kernel-v1 OBJECT.rune.obj [-o OUTPUT]";
      "";
      "Scry validates .rune source and writes canonical .rune.ir.";
      "Weave creates or reuses canonical .rune.ir and emits .rune.obj.";
      "Invoke interprets admitted finite-input-v1, Actor Profile v1, and BCM4 slices.";
      "Engrave creates or reuses durable intermediates, then currently refuses";
      "MissingObjectEngraveImplementation at the final artifact boundary.";
      "Unsupported commands and semantics refuse without fallback." ]

let invoke_usage =
  String.concat "\n"
    [ "usage:";
      "  rune invoke --profile byte-chunk-materialize-v4 --entry ENTRY SOURCE.rune [--binding-hex BI4]";
      "  rune invoke --profile byte-chunk-materialize-v4 --entry ENTRY INPUT.rune.ir [--binding-hex BI4]";
      "  rune invoke INPUT.rune.obj [--binding-hex BI4]";
      "";
      "Canonical suffix forms use one RUNEFAB1 inspector and BCM4 kernel.";
      "Named compatibility modes remain explicit and never receive malformed canonical requests." ]

let refuse message =
  prerr_endline ("rune: " ^ message);
  prerr_endline usage;
  exit 2

let executable_directory () =
  try Filename.dirname (Unix.realpath Sys.executable_name)
  with Unix.Unix_error (error, operation, _) ->
    refuse
      (Printf.sprintf "cannot resolve canonical executable: %s: %s"
         operation (Unix.error_message error))

(* Qualified child tools are run and awaited, not exec'd, so the front door can
   settle exactly one observation (Oracle L16) and still return the child status. *)
let run_child ~phase target argv0 arguments =
  if not (Sys.file_exists target) then
    refuse (Printf.sprintf "required qualified tool is absent: %s" target);
  Observation.begin_ ~phase ~arguments;
  flush_all ();
  match Unix.fork () with
  | 0 ->
      (try Unix.execv target (Array.of_list (argv0 :: arguments))
       with _ -> Unix._exit 127)
  | pid ->
      let rec wait () =
        match Unix.waitpid [] pid with
        | _, Unix.WEXITED code -> code
        | _, (Unix.WSIGNALED signal | Unix.WSTOPPED signal) -> 128 + abs signal
        | exception Unix.Unix_error (Unix.EINTR, _, _) -> wait ()
      in
      let status = wait () in
      Observation.finish ~status;
      status

let tail () =
  let count = Array.length Sys.argv in
  List.init (count - 2) (fun index -> Sys.argv.(index + 2))

let () =
  if Array.length Sys.argv < 2 then (print_endline usage; exit 0);
  let directory = executable_directory () in
  let build_root = Filename.dirname directory in
  match Sys.argv.(1) with
  | "help" | "--help" | "-h" -> print_endline usage
  | "oracle" -> Oracle_core.run (tail ())
  | "scry" ->
      (match tail () with
       | [ "--help" ] ->
           print_endline
             "usage: rune scry SOURCE.rune [-o OUTPUT.rune.ir]\n       rune scry --format rune SOURCE.rune\n\nScry accepts regular-file input and output only. --format rune prints the report of every fault, as Rune, and writes nothing."
       | arguments ->
           exit
             (Composition_core.run_scry
                ~scry_path:(Filename.concat build_root "scry.exe") arguments))
  | "weave" ->
      exit
        (Composition_core.run_weave
           ~scry_path:(Filename.concat build_root "scry.exe") (tail ()))
  | "invoke" ->
      let arguments = tail () in
      (match arguments with
      | [ ("help" | "--help" | "-h") ] -> print_endline invoke_usage
      | ("actor" | "byte-chunk-materialize-v4" | "decode" | "run-word" | "step"
        | "decode-result-class" | "decode-phase") :: _ ->
          exit (run_child ~phase:"invoke" (Filename.concat build_root "p1/invoke.exe") "invoke" arguments)
      | _ ->
          exit
            (Composition_core.run_invoke
               ~scry_path:(Filename.concat build_root "scry.exe") arguments))
  | "augur" ->
      exit (Augur.run ~scry_path:(Filename.concat build_root "scry.exe") (tail ()))
  | "scribe" ->
      exit
        (Composition_core.run_scribe
           ~scry_path:(Filename.concat build_root "scry.exe") (tail ()))
  | "melts" -> exit (Melts.run (tail ()))
  | "engrave" ->
      exit
        (Composition_core.run_engrave
           ~scry_path:(Filename.concat build_root "scry.exe") (tail ()))
  | unsupported ->
      refuse (Printf.sprintf "unsupported subcommand %S" unsupported)
