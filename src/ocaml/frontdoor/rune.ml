(* Canonical Rune tool front door.

   Routing is explicit and closed: Scry validates, Invoke interprets the
   admitted finite-input-v1 slice, and Engrave projects through unchanged
   Smith. Weave is discoverable but unavailable until its qualified
   implementation exists. This dispatcher owns no language semantics and
   provides no fallback. *)

let usage =
  String.concat "\n"
    [ "usage:";
      "  rune oracle";
      "  rune oracle --format rune";
      "  rune scry RUNE";
      "  rune weave TYPED_IR -o OBJECT";
      "    unavailable: MissingWeaveNeutralObjectImplementation";
      "  rune invoke actor SOURCE --transcript RAET";
      "  rune invoke byte-chunk-materialize-v4 --request-hex RQ4 \\";
      "    [--binding-hex BI4]";
      "  rune invoke byte-chunk-materialize-v4 --source SOURCE --entry ENTRY \\";
      "    [--binding-hex BI4]";
      "  rune invoke (decode|run-word|step|decode-result-class|decode-phase) \\";
      "    --stage0-law LAW [--ir CANONICAL_IR] < request.json";
      "  rune engrave <SMITH_COMMAND> [ARGS...]";
      "";
      "Scry validates Rune source and returns a typed validation outcome.";
      "Weave is specified but not implemented; invocation refuses without output.";
      "Invoke interprets admitted finite-input-v1, Actor Profile v1, and BCM4 slices.";
      "Engrave projects through the exact qualified Smith implementation.";
      "Unsupported commands and semantics refuse without fallback." ]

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

let exec target argv0 arguments =
  if not (Sys.file_exists target) then
    refuse (Printf.sprintf "required qualified tool is absent: %s" target);
  Unix.execv target (Array.of_list (argv0 :: arguments))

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
      exec (Filename.concat build_root "scry.exe") "scry" (tail ())
  | "weave" ->
      prerr_endline
        "rune: weave: MissingWeaveNeutralObjectImplementation: unavailable";
      exit 2
  | "invoke" ->
      exec (Filename.concat build_root "p1/invoke.exe") "invoke" (tail ())
  | "engrave" ->
      exec (Filename.concat build_root "../../../rust/target/debug/smith")
        "engrave" (tail ())
  | unsupported ->
      refuse (Printf.sprintf "unsupported subcommand %S" unsupported)
