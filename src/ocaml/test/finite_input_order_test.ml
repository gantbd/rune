module Sexp = Sexplib0.Sexp

let parse_clauses text =
  match Parsexp.Single.parse_string ("(root " ^ text ^ ")") with
  | Ok (Sexp.List (_ :: clauses)) -> clauses
  | _ -> failwith "fixture parse failed"

let expect_ok name result =
  match result with
  | Ok () -> Printf.printf "ok %s\n" name
  | Error message -> failwith (name ^ ": " ^ message)

let expect_error name result =
  match result with
  | Error _ -> Printf.printf "ok %s\n" name
  | Ok () -> failwith (name ^ ": expected refusal")

let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in channel)
    (fun () -> really_input_string channel (in_channel_length channel))

let () =
  expect_ok "machine canonical order"
    (Finite_input_order.validate_machine
       (parse_clauses "(rosetta x) (input-symbol t (bytes 0)) (input-stream (vector 1 t)) (input-cost x) (initial q)"));
  expect_error "machine reordered declarations"
    (Finite_input_order.validate_machine
       (parse_clauses "(input-stream (vector 1 t)) (input-symbol t (bytes 0)) (input-cost x)"));
  expect_ok "cost canonical order"
    (Finite_input_order.validate_cost
       (parse_clauses "(on-symbol 1) (on-end 1) (transition 1) (emit 1)"));
  expect_error "cost reordered children"
    (Finite_input_order.validate_cost
       (parse_clauses "(on-end 1) (on-symbol 1) (transition 1) (emit 1)"));
  let valid_ir =
    Parsexp.Single.parse_string_exn
      "(actor a(states q0 q1)(initial q0)(input(symbol t(bytes 0))(stream(vector 1 t))(cost(on-symbol 1)(on-end 1)(transition 1)(emit 1)))(events(event done))(compass x)(rune-source x)(rungs x)(postconditions x)(transitions(transition(from q0)(to q1)(input(symbol t 0:))(emits done))(transition(from q1)(to q1)(input end)(emits done))))"
  in
  expect_ok "typed finite IR"
    (Finite_input_ir.validate valid_ir);
  let hostile text =
    expect_error text (Finite_input_ir.validate (Parsexp.Single.parse_string_exn text))
  in
  hostile "(actor a(states q0)(initial q0)(events)(input(symbol t(bytes 0))(stream(vector 1 t))(cost(on-symbol 1)(on-end 1)(transition 1)(emit 1)))(transitions))";
  hostile "(actor a(states q0)(initial q0)(input(symbol t(bytes 0))(stream(vector 1 t))(cost(on-symbol 1)(transition 1)(on-end 1)(emit 1)))(events)(transitions))";
  hostile "(actor a(states q0)(initial q0)(input(symbol t(bytes 0))(stream(vector 1 t))(cost(on-symbol 1)(on-end 1)(transition 1)(emit 1)))(events)(transitions(transition(from q0)(to q0)(on done)(emits))))";
  hostile "(actor a(states q0)(initial q0)(input(symbol t(bytes 0))(stream(vector 1 t))(cost(on-symbol 1)(on-end 1)(transition 1)(emit 1)))(events)(transitions)(junk))";
  if Array.length Sys.argv = 2 then begin
    let root = Sys.argv.(1) in
    List.iter
      (fun name ->
        match Finite_input_ir.decode (read_file (Filename.concat root ("expected/" ^ name))) with
        | Ok _ -> Printf.printf "ok independent fixture %s\n" name
        | Error reason -> failwith (name ^ ": " ^ reason))
      [ "rune-finite-input-code-v1.semantic-ir.sexp";
        "rune-finite-input-advanced-test.semantic-ir.sexp";
        "rune-finite-input-result-oracle-test.semantic-ir.sexp";
        "rune-finite-input-overlap-mutant.semantic-ir.sexp" ];
    List.iter
      (fun (name, expected) ->
        match Finite_input_ir.decode (read_file (Filename.concat root ("hostile/" ^ name))) with
        | Error actual when String.equal actual expected ->
          Printf.printf "ok hostile %s -> %s\n" name expected
        | Error actual -> failwith (Printf.sprintf "%s: expected %s got %s" name expected actual)
        | Ok _ -> failwith (name ^ ": expected refusal"))
      [ "trailing-byte.semantic-ir.sexp", "CodecMalformed";
        "malformed-unclosed.semantic-ir.sexp", "CodecMalformed";
        "trailing-space.semantic-ir.sexp", "CodecNoncanonical";
        "extra-newline.semantic-ir.sexp", "CodecNoncanonical";
        "leading-whitespace.semantic-ir.sexp", "CodecNoncanonical";
        "pretty-printed.semantic-ir.sexp", "CodecNoncanonical";
        "reordered-input-fields.semantic-ir.sexp", "CodecNoncanonical";
        "missing-input-cost.semantic-ir.sexp", "MissingRequiredEntry";
        "duplicate-input-symbol.semantic-ir.sexp", "DuplicateDeclaration";
        "legacy-on-in-finite-transition.semantic-ir.sexp", "UnsupportedSemantic" ]
  end
