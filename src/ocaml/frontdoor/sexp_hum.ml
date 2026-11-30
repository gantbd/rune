(* Oracle for the canonical s-expression layer: reads one s-expression on stdin and prints
   Sexplib0's to_string_hum of it, as Weave's canonical-IR gate does. Exit 3 when the input
   is not exactly one s-expression. A test oracle for the Rune port, never a build step. *)
let () =
  let input = In_channel.input_all stdin in
  match Parsexp.Single.parse_string input with
  | Error _ -> exit 3
  | Ok value -> print_string (Sexplib0.Sexp.to_string_hum value)
