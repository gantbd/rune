(* The canonical layout of a .rune source (req/scribe-and-augur-v0.md). Pure: bytes in, bytes out.
   A lossless token printer: no token (atom, string, number) is ever rewritten; only the whitespace
   between tokens and, for a machine, the order of its sections change. Comments are refused, never
   erased (they are forbidden in a rune and are Scry's error to raise). Scry is the authority on
   validity; this module only lays out text. *)

let width = 96

type node = Token of string | Form of node list

(* ---- reading: tokens exactly as authored ---- *)

let read text =
  let n = String.length text in
  let line = ref 1 and col = ref 0 in
  let pos = ref 0 in
  let error fmt = Printf.ksprintf (fun s -> Error s) fmt in
  let advance () =
    if text.[!pos] = '\n' then (incr line; col := 0) else incr col;
    incr pos
  in
  let rec skip () = if !pos < n && (match text.[!pos] with ' ' | '\t' | '\n' | '\r' -> true | _ -> false) then (advance (); skip ()) in
  let is_delim c = match c with ' ' | '\t' | '\n' | '\r' | '(' | ')' | '"' | ';' -> true | _ -> false in
  let rec parse_form depth =
    skip ();
    if !pos >= n then error "%d:%d: unexpected end of input" !line !col
    else
      match text.[!pos] with
      | ';' -> error "%d:%d: comment" !line !col
      | ')' -> error "%d:%d: unbalanced close" !line !col
      | '(' ->
          advance ();
          let rec children acc =
            skip ();
            if !pos >= n then error "%d:%d: unclosed form" !line !col
            else if text.[!pos] = ')' then (advance (); Ok (Form (List.rev acc)))
            else
              match parse_form (depth + 1) with
              | Ok node -> children (node :: acc)
              | Error _ as e -> e
          in
          children []
      | '"' ->
          let start = !pos in
          advance ();
          let rec string_end escaped =
            if !pos >= n then error "%d:%d: unclosed string" !line !col
            else
              let c = text.[!pos] in
              advance ();
              if escaped then string_end false
              else if c = '\\' then string_end true
              else if c = '"' then Ok (Token (String.sub text start (!pos - start)))
              else string_end false
          in
          string_end false
      | _ ->
          let start = !pos in
          while !pos < n && not (is_delim text.[!pos]) do advance () done;
          Ok (Token (String.sub text start (!pos - start)))
  in
  match parse_form 0 with
  | Error _ as e -> e
  | Ok node ->
      skip ();
      if !pos < n then error "%d:%d: more than one top-level form" !line !col else Ok node

(* ---- disclosure order of a machine's sections ---- *)

let rank_of_head = function
  | "rosetta" -> 0
  | "permits" -> 1
  | "ref" -> 2
  | "condition" -> 3
  | "initial" | "exits" | "component" -> 4
  | "state" | "machine" -> 5
  | "edge" -> 6
  | "relation" -> 7
  | "gate" -> 8
  | "signal" -> 9
  | _ -> 10

let head_of = function Form (Token h :: _) -> Some h | _ -> None
(* A (for ...) generator sits where the forms it splices belong: it takes the rank of what its body
   generates (the expander admits one kind per generator). A (schema NAME KIND ...) declares the kind
   it generates, a (use NAME ...) takes that kind's rank, and the definition itself sorts with the
   rosetta, ahead of every use. Sorting is stable, so the order inside a kind never changes. *)
let rec rank kinds node =
  match node with
  | Form (Token "for" :: _ :: first :: _) -> rank kinds first
  | Form (Token "schema" :: _) -> 1 (* right after the rosetta (0), before everything else *)
  | Form (Token "use" :: Token name :: _) -> (
      match List.assoc_opt name kinds with Some k -> 2 * rank_of_head k | None -> 20)
  | _ -> ( match head_of node with Some h -> 2 * rank_of_head h | None -> 20)

let schema_kinds children =
  List.filter_map
    (function Form (Token "schema" :: Token name :: Token kind :: _) -> Some (name, kind) | _ -> None)
    children

(* ---- layout ---- *)

(* code points, so a multi-byte character counts once *)
let length s =
  let count = ref 0 in
  String.iter (fun c -> if Char.code c land 0xC0 <> 0x80 then incr count) s;
  !count

let rec inline = function
  | Token t -> t
  | Form items -> "(" ^ String.concat " " (List.map inline items) ^ ")"

let rec pretty node indent =
  match node with
  | Token t -> t
  | Form [] -> "()"
  | Form items ->
      let flat = inline node in
      let forced = head_of node = Some "rosetta" && List.exists (function Form _ -> true | Token _ -> false) items in
      if (not forced) && indent + length flat <= width then flat
      else begin
        (* leading atoms (the head and the name) stay on the head line; break before the first form *)
        let rec split acc = function
          | (Token _ as t) :: rest -> split (t :: acc) rest
          | rest -> (List.rev acc, rest)
        in
        let atoms, children = split [] items in
        if children = [] then flat
        else begin
          let head_line = "(" ^ String.concat " " (List.map inline atoms) in
          let children =
            if head_of node = Some "machine" then (let kinds = schema_kinds children in List.stable_sort (fun a b -> compare (rank kinds a) (rank kinds b)) children)
            else children
          in
          let pad = String.make (indent + 2) ' ' in
          let buffer = Buffer.create 256 in
          Buffer.add_string buffer head_line;
          List.iteri
            (fun i child ->
              let text = pretty child (indent + 2) in
              if i > 0 && String.contains text '\n' then Buffer.add_char buffer '\n';
              Buffer.add_char buffer '\n';
              Buffer.add_string buffer pad;
              Buffer.add_string buffer text)
            children;
          Buffer.add_char buffer ')';
          Buffer.contents buffer
        end
      end

let format_source text =
  match read text with
  | Error reason -> Error reason
  | Ok node -> Ok (pretty node 0 ^ "\n")
