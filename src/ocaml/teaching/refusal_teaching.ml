(* The closed teaching table of the refusals of machine-data-v1 (rune-refusal-teaching-machine-data-v1.grounding.rune).
   A refusal renders the entry of its rule with its integer facts; the Oracle prints the same entries. A text is a pure function
   of the rule and its integers: the text of the source is never a slot. The table is checked when the module starts, so a fault of
   it appears in every run, never in one rare refusal. *)
module Sexp = Sexplib0.Sexp

let max_entry_bytes = 480
let max_slots = 3

let parse_table source : (string * string) list =
  match Parsexp.Single.parse_string source with
  | Error _ -> failwith "teaching table: the source does not parse"
  | Ok (Sexp.List (Sexp.Atom "grounding" :: _ :: clauses)) ->
    List.concat_map
      (function
        | Sexp.List (Sexp.Atom "surface" :: Sexp.Atom "activated" :: es) ->
          List.map
            (function
              | Sexp.List [ Sexp.Atom "entry"; Sexp.Atom id; Sexp.Atom _; Sexp.Atom text ] -> (id, text)
              | _ -> failwith "teaching table: an entry is (entry ID guidance TEXT)")
            es
        | _ -> [])
      clauses
  | Ok _ -> failwith "teaching table: not a grounding"

(* the tables by family, each a topic of the Oracle, and their entries in one list *)
let tables : (string * (string * string) list) list =
  List.map (fun (name, source) -> (name, parse_table source)) Teaching_source.tables

let entries : (string * string) list = List.concat_map snd tables

(* the slots of a text, in order of appearance: {1} {2} {3} *)
let slots text =
  let n = String.length text in
  let rec go i acc =
    if i >= n then List.rev acc
    else if text.[i] = '{' then begin
      if i + 2 < n && text.[i + 2] = '}' && text.[i + 1] >= '1' && text.[i + 1] <= '3'
      then go (i + 3) (Char.code text.[i + 1] - Char.code '0' :: acc)
      else failwith "teaching table: a brace that is not a slot"
    end else go (i + 1) acc
  in
  go 0 []

let slot_count text = List.fold_left max 0 (slots text)

let () =
  let seen = Hashtbl.create 32 in
  List.iter
    (fun (id, text) ->
      if Hashtbl.mem seen id then failwith ("teaching table: two entries for " ^ id);
      Hashtbl.add seen id ();
      if String.length text > max_entry_bytes then failwith ("teaching table: an entry above its maximum: " ^ id);
      let k = slot_count text in
      for s = 1 to k do
        if not (List.mem s (slots text)) then failwith ("teaching table: a slot is skipped in " ^ id)
      done)
    entries

let rules = List.map fst entries

(* the text of a rule with its facts, each a decimal numeral; the number of facts equals the number of slots *)
let render rule facts =
  let text = List.assoc rule entries in
  if List.length facts <> slot_count text then invalid_arg ("teaching table: the facts do not fit " ^ rule);
  let b = Buffer.create 256 in
  let n = String.length text in
  let rec go i =
    if i < n then
      if text.[i] = '{' then begin
        Buffer.add_string b (List.nth facts (Char.code text.[i + 1] - Char.code '1'));
        go (i + 3)
      end else (Buffer.add_char b text.[i]; go (i + 1))
  in
  go 0;
  Buffer.contents b
