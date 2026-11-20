(* Render one scry-valid flow rune to a presentation or RDF projection. *)

module Sexp = Sexplib0.Sexp

let usage () =
  prerr_endline "usage: flow_export {mermaid|plantuml|rdf|shacl} FILE.flow.rune";
  exit 2

let has_comment source =
  let quoted = ref false and escaped = ref false and found = ref false in
  String.iter (fun c ->
    if !quoted then (
      if !escaped then escaped := false
      else if c = '\\' then escaped := true
      else if c = '"' then quoted := false
    ) else if c = '"' then quoted := true
    else if c = ';' then found := true) source;
  !found

let valid_filename path =
  let name = Filename.basename path in
  let segments = String.split_on_char '.' name |> List.rev in
  match segments with
  | "rune" :: "flow" :: _ :: _ -> true
  | "rune" :: [_] -> true
  | _ -> false

let () =
  match Array.to_list Sys.argv with
  | [_; target; path] ->
    let source = try
      let channel = open_in path in
      let length = in_channel_length channel in
      let text = really_input_string channel length in
      close_in channel; text
    with Sys_error message -> prerr_endline ("flow_export: " ^ message); exit 1 in
    if not (valid_filename path) then (
      prerr_endline "flow_export: expected a bare .rune or typed .flow.rune file";
      exit 1);
    if has_comment source then (
      prerr_endline "flow_export: comments are forbidden in Rune source";
      exit 1);
    let sexp = match Parsexp.Single.parse_string source with
      | Ok sexp -> sexp
      | Error error ->
        prerr_endline ("flow_export: " ^ Parsexp.Parse_error.message error); exit 1
    in
    let graph = match Flow_model.parse sexp with
      | Ok graph -> graph
      | Error errors ->
        List.iter (fun e -> prerr_endline ("flow_export: " ^ e)) errors; exit 1
    in
    let result = match target with
      | "mermaid" -> Flow_model.mermaid graph
      | "plantuml" -> Flow_model.plantuml graph
      | "rdf" -> Flow_model.rdf graph
      | "shacl" -> Flow_model.shacl
      | _ -> usage ()
    in
    print_string result
  | _ -> usage ()
