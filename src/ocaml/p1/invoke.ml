(* Compatibility entrypoint for the finite-input-v1 interpreter.

   The canonical surface is `rune invoke`. This direct launcher remains as a
   compatibility surface and replaces itself with the exact sibling
   finite_input_p1 evaluator. It owns no Rune semantics.

   The interpreter surface is deliberately bounded to finite-input-v1. An
   unsupported mode is refused here rather than routed to a broader host tool. *)

let usage =
  String.concat "\n"
    [ "usage:";
      "  invoke actor SOURCE --transcript RAET";
      "  invoke byte-chunk-materialize-v4 --request-hex RQ4 [--binding-hex BI4]";
      "  invoke byte-chunk-materialize-v4 --source SOURCE --entry ENTRY [--binding-hex BI4]";
      "  invoke (decode|run-word|step|decode-result-class|decode-phase) \\";
      "    --stage0-law LAW [--ir CANONICAL_IR] < request.json";
      "";
      "Interpretation is limited to finite-input-v1 and Actor Profile v1;";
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
  | "actor" -> exec "../actor/actor_invoke.exe" "actor_invoke" (tail ())
  | "byte-chunk-materialize-v4" ->
      exec "byte_chunk_materialize_v4_cli.exe" "byte_chunk_materialize_v4" (tail ())
  | ("decode" | "run-word" | "step" | "decode-result-class" | "decode-phase") ->
      exec "finite_input_p1.exe" "finite_input_p1" (mode :: tail ())
  | unsupported ->
      refuse
        (Printf.sprintf
           "unsupported mode %S; general Rune interpretation is not admitted"
           unsupported)
