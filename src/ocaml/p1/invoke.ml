(* Canonical Rune test/interpret entrypoint.

   This launcher intentionally contains no Rune semantics. `test` replaces the
   process with the exact sibling Scry validator; the five admitted interpreter
   modes replace it with the exact sibling finite_input_p1 evaluator. Keeping
   those implementations intact preserves their qualified refusals and
   historical executable/provenance identities.

   The interpreter surface is deliberately bounded to finite-input-v1. An
   unsupported mode is refused here rather than routed to a broader host tool. *)

let usage =
  String.concat "\n"
    [ "usage:";
      "  invoke test RUNE";
      "  invoke (decode|run-word|step|decode-result-class|decode-phase) \\";
      "    --stage0-law LAW [--ir CANONICAL_IR] < request.json";
      "";
      "`test` performs canonical Rune validation through the exact sibling Scry.";
      "Interpretation is limited to the admitted finite-input-v1 semantic slice;";
      "unsupported semantics and identities refuse without fallback." ]

let refuse message =
  prerr_endline ("invoke: " ^ message);
  prerr_endline usage;
  exit 2

let sibling name =
  let executable =
    try Unix.realpath Sys.executable_name
    with Unix.Unix_error (error, operation, _) ->
      refuse
        (Printf.sprintf "cannot resolve canonical executable: %s: %s"
           operation (Unix.error_message error))
  in
  Filename.concat (Filename.dirname executable) name

let exec sibling_name argv0 arguments =
  let target = sibling sibling_name in
  if not (Sys.file_exists target) then
    refuse (Printf.sprintf "required qualified sibling is absent: %s" target);
  Unix.execv target (Array.of_list (argv0 :: arguments))

let tail () =
  let count = Array.length Sys.argv in
  List.init (count - 2) (fun index -> Sys.argv.(index + 2))

let () =
  if Array.length Sys.argv < 2 then refuse "one mode is required";
  let mode = Sys.argv.(1) in
  match mode with
  | "help" | "--help" | "-h" -> print_endline usage
  | "test" ->
      if Array.length Sys.argv < 3 then refuse "test requires a Rune source";
      exec "../scry.exe" "scry" (tail ())
  | ("decode" | "run-word" | "step" | "decode-result-class" | "decode-phase") ->
      exec "finite_input_p1.exe" "finite_input_p1" (mode :: tail ())
  | unsupported ->
      refuse
        (Printf.sprintf
           "unsupported mode %S; general Rune interpretation is not admitted"
           unsupported)
