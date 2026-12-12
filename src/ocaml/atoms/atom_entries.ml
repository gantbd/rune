(* The closed lowering catalogue, read: tokens, entries, digests (fsm/rune-lowering-catalogue-v1). One reader, in a library that Scry and
   Weave both link, so that the signature of an atom is read once and the entry digest is one text. The receipts and the phases stay
   with the Weave (atom_catalogue.ml): they depend on a target and are no fact of the source.

   Refusals are (kind, reason): InvalidCatalogue. *)

exception Refuse of string * string

let refuse kind reason = raise (Refuse (kind, reason))

(* ---- tokens: the same reading as the oracle (strings keep their quotes), so the entry digest is one text ---- *)

type node = A of string | L of node list

let tokenize text =
  let n = String.length text in
  let toks = ref [] in
  let i = ref 0 in
  let is_space c = c = ' ' || c = '\n' || c = '\t' || c = '\r' || c = '\012' || c = '\011' in
  while !i < n do
    let c = text.[!i] in
    if is_space c then incr i
    else if c = '(' || c = ')' then (toks := String.make 1 c :: !toks; incr i)
    else if c = '"' then begin
      let j = ref (!i + 1) in
      while !j < n && text.[!j] <> '"' do (if text.[!j] = '\\' then incr j); incr j done;
      if !j >= n then refuse "InvalidCatalogue" "an unterminated string";
      toks := String.sub text !i (!j + 1 - !i) :: !toks;
      i := !j + 1
    end else begin
      let j = ref !i in
      while !j < n && not (is_space text.[!j]) && text.[!j] <> '(' && text.[!j] <> ')' && text.[!j] <> '"' do incr j done;
      toks := String.sub text !i (!j - !i) :: !toks;
      i := !j
    end
  done;
  List.rev !toks

let parse text =
  let rec node = function
    | "(" :: rest ->
        let rec items acc = function
          | ")" :: rest -> (L (List.rev acc), rest)
          | [] -> refuse "InvalidCatalogue" "an unclosed list"
          | toks -> let x, rest = node toks in items (x :: acc) rest
        in
        items [] rest
    | ")" :: _ -> refuse "InvalidCatalogue" "an unmatched close"
    | t :: rest -> (A t, rest)
    | [] -> refuse "InvalidCatalogue" "an empty text"
  in
  match node (tokenize text) with x, [] -> x | _ -> refuse "InvalidCatalogue" "text after the config"

let rec show = function A s -> s | L l -> "(" ^ String.concat " " (List.map show l) ^ ")"
let head = function L (A h :: _) -> Some h | _ -> None

let sha text = Finite_input_sha256.hex (Finite_input_sha256.digest text)

(* ---- the catalogue ---- *)

type ground = Theorem of string | Receipt of string | Choice of string | Derived of string

type entry = {
  name : string;
  kind : string;
  ins : string list;       (* operand types as written: u16, u1 *)
  outs : string list;
  family : bool;           (* has (widths ...) or (amounts ...): not a fixed generator *)
  cost : int;
  digest : string;         (* recomputed here from the kind, type and schema clauses *)
  clauses : string;        (* the canonical text the digest is taken over, which an object carries *)
  grounds : ground list;
  lowerings : (string * ground list) list;
}

type catalogue = { entries : entry list; theorems : string list; sha : string }

let ground_of = function
  | L [ A "theorem"; A id ] | L (A "theorem" :: A id :: _) -> Theorem id
  | L [ A "receipt"; A id ] -> Receipt id
  | L [ A "choice"; A id ] -> Choice id
  | L [ A "derived-from"; A id ] -> Derived id
  | g -> refuse "InvalidCatalogue" ("an unknown ground " ^ show g)

let grounds_of items = List.map ground_of items

let read_catalogue text =
  let cfg = match parse text with L (A "config" :: A _ :: rest) -> rest | _ -> refuse "InvalidCatalogue" "not a config" in
  let theorems =
    List.concat_map
      (function
        | L (A "theorems" :: ts) -> List.filter_map (function L (A "theorem" :: A id :: _) -> Some id | _ -> None) ts
        | _ -> [])
      cfg
  in
  let entries =
    List.filter_map
      (function
        | L (A "atom" :: A name :: fields) ->
            let kind = ref "" and ins = ref [] and outs = ref [] and family = ref false and cost = ref 0 in
            let grounds = ref [] and lowerings = ref [] in
            let clauses = ref [] in
            List.iter
              (fun f ->
                match head f with
                | Some ("kind" | "type" | "schema") -> clauses := f :: !clauses
                | _ -> ())
              fields;
            List.iter
              (function
                | L [ A "kind"; A k ] -> kind := k
                | L (A "type" :: parts) ->
                    List.iter
                      (function
                        | L (A "in" :: ts) -> ins := List.map (function A t -> t | _ -> refuse "InvalidCatalogue" "a type") ts
                        | L (A "out" :: ts) -> outs := List.map (function A t -> t | _ -> refuse "InvalidCatalogue" "a type") ts
                        | L (A ("widths" | "amounts") :: _) -> family := true
                        | _ -> refuse "InvalidCatalogue" "a clause of type")
                      parts
                | L [ A "cost"; A c ] -> (
                    match int_of_string_opt c with
                    | Some v when v >= 1 -> cost := v
                    | _ -> refuse "InvalidCatalogue" (Printf.sprintf "the cost of %s is not a positive integer" name))
                | L (A "grounds-in" :: gs) -> grounds := grounds_of gs
                | L (A "lowering" :: A low :: rest) ->
                    let own = List.concat_map (function L (A "grounds-in" :: gs) -> grounds_of gs | _ -> []) rest in
                    lowerings := (low, own) :: !lowerings
                | _ -> ())
              fields;
            if !cost = 0 then refuse "InvalidCatalogue" (Printf.sprintf "the atom %s has no cost" name);
            let text = show (L (A "atom" :: A name :: List.rev !clauses)) in
            let digest = sha text in
            Some { name; kind = !kind; ins = !ins; outs = !outs; family = !family; cost = !cost; digest; clauses = text;
                   grounds = !grounds; lowerings = List.rev !lowerings }
        | _ -> None)
      cfg
  in
  let rec ascending = function a :: (b :: _ as r) -> String.compare a.name b.name < 0 && ascending r | _ -> true in
  if not (ascending entries) then refuse "InvalidCatalogue" "entries are not strictly ascending by name";
  { entries; theorems; sha = sha text }

