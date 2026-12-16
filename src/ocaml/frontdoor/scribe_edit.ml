(* The edit sentences of `rune scribe` (req/scribe-edit-v1.md). Pure: sentences and a tree in, a tree out.
   A sentence reads as English with a closed set of keywords, one canonical spelling for each verb:
     new machine NAME because TEXT [with KEY TEXT]...
     add state NAME [because TEXT] [with KEY TEXT]...
     add signal NAME [because TEXT] [with KEY TEXT]...
     add edge from A to B [emitting SIGNAL] [containing FORM]... [because TEXT] [with KEY TEXT]...
     add component NAME as FORM
     add form FORM
     remove form FORM
     remove state|signal|component NAME
     remove edge from A to B [containing FORM]...
     set initial to NAME
     rename state A to B
   Sentences are joined by the word `then`; the whole run is admitted once, by Scry, in the caller.
   The tree is Scribe's own, so the printer lays the result out and every output is canonical. A name is one
   argument, so a name that equals a keyword (a state called `to`) needs no quoting. *)

open Scribe

exception Refused of string

let refuse fmt = Printf.ksprintf (fun s -> raise (Refused s)) fmt

let rosetta_keys = [ "intent"; "values"; "outcomes"; "who"; "what"; "when"; "where"; "why"; "how"; "extent"; "examples" ]

let usage =
  [ ("new machine", "new machine NAME because TEXT with KEY TEXT ... (every rosetta key not given by because)");
    ("add state", "add state NAME [because TEXT] [with KEY TEXT]...");
    ("add signal", "add signal NAME [because TEXT] [with KEY TEXT]...");
    ("add edge", "add edge from A to B [emitting SIGNAL] [containing FORM]... [because TEXT] [with KEY TEXT]...");
    ("add component", "add component NAME as FORM");
    ("remove state", "remove state NAME");
    ("remove signal", "remove signal NAME");
    ("remove component", "remove component NAME");
    ("remove edge", "remove edge from A to B [containing FORM]...");
    ("set initial", "set initial to NAME");
    ("rename state", "rename state A to B") ]

let usage_of verb = try List.assoc verb usage with Not_found -> verb

let words_error verb what = refuse "%s: the sentence is: %s" what (usage_of verb)

let valid_atom s =
  s <> "" && not (String.exists (function ' ' | '\t' | '\n' | '\r' | '(' | ')' | '"' | ';' -> true | _ -> false) s)

let name_arg verb s = if valid_atom s then s else words_error verb (Printf.sprintf "%S is not a name (no spaces, parentheses, quotes or semicolons)" s)

let quote s =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter (function '"' -> Buffer.add_string b "\\\"" | '\\' -> Buffer.add_string b "\\\\" | c -> Buffer.add_char b c) s;
  Buffer.add_char b '"';
  Buffer.contents b

let form_arg verb s =
  match Scribe.read s with
  | Ok node -> node
  | Error reason -> words_error verb (Printf.sprintf "%S is not one form (%s)" s reason)

(* ---- sentences ---- *)

type spec = { because : string option; withs : (string * string) list }

type sentence =
  | New_machine of string * spec
  | Add of string * string * spec (* state | signal *)
  | Add_edge of string * string * string option * node list * spec
  | Add_component of string * node
  | Add_form of node
  | Remove_form of node
  | Remove of string * string
  | Remove_edge of string * string * node list
  | Set_initial of string
  | Rename_state of string * string

(* the clauses that may follow the head of a sentence, each a keyword and its arguments *)
type clause = Because of string | With of string * string | Emitting of string | Containing of string

let rec clauses verb = function
  | [] -> []
  | "because" :: t :: rest -> Because t :: clauses verb rest
  | "with" :: k :: t :: rest ->
      if List.mem k rosetta_keys then With (k, t) :: clauses verb rest
      else words_error verb (Printf.sprintf "with %s: %s is not a rosetta key (%s)" k k (String.concat ", " rosetta_keys))
  | "emitting" :: s :: rest -> Emitting s :: clauses verb rest
  | "containing" :: f :: rest -> Containing f :: clauses verb rest
  | w :: _ -> words_error verb (Printf.sprintf "%S is not where a clause can begin (because, with, emitting, containing)" w)

let spec_of verb cs ~allowed =
  let because = ref None and withs = ref [] in
  List.iter
    (fun c ->
      match c with
      | Because t ->
          if !because <> None then words_error verb "because is said twice";
          because := Some t
      | With (k, t) ->
          if List.mem_assoc k !withs then words_error verb (Printf.sprintf "with %s is said twice" k);
          withs := (k, t) :: !withs
      | Emitting _ -> if not (List.mem `Emitting allowed) then words_error verb "emitting has no place in this sentence"
      | Containing _ -> if not (List.mem `Containing allowed) then words_error verb "containing has no place in this sentence")
    cs;
  { because = !because; withs = List.rev !withs }

let parse_sentence words =
  match words with
  | "new" :: "machine" :: name :: rest ->
      let verb = "new machine" in
      Ok (New_machine (name_arg verb name, spec_of verb (clauses verb rest) ~allowed:[]))
  | ("add" :: ("state" | "signal") :: _ as all) -> (
      match all with
      | _ :: kind :: name :: rest ->
          let verb = "add " ^ kind in
          Ok (Add (kind, name_arg verb name, spec_of verb (clauses verb rest) ~allowed:[]))
      | _ -> words_error ("add " ^ List.nth all 1) "a name is missing")
  | "add" :: "edge" :: "from" :: a :: "to" :: b :: rest ->
      let verb = "add edge" in
      let cs = clauses verb rest in
      let emit = List.filter_map (function Emitting s -> Some s | _ -> None) cs in
      let contain = List.filter_map (function Containing f -> Some (form_arg verb f) | _ -> None) cs in
      if List.length emit > 1 then words_error verb "emitting is said twice";
      Ok (Add_edge (name_arg verb a, name_arg verb b, (match emit with [ s ] -> Some (name_arg verb s) | _ -> None), contain,
                    spec_of verb cs ~allowed:[ `Emitting; `Containing ]))
  | [ "add"; "component"; name; "as"; form ] -> Ok (Add_component (name_arg "add component" name, form_arg "add component" form))
  | [ "add"; "form"; form ] -> Ok (Add_form (form_arg "add form" form))
  | [ "remove"; "form"; form ] -> Ok (Remove_form (form_arg "remove form" form))
  | [ "remove"; (("state" | "signal" | "component") as kind); name ] -> Ok (Remove (kind, name_arg ("remove " ^ kind) name))
  | "remove" :: "edge" :: "from" :: a :: "to" :: b :: rest ->
      let verb = "remove edge" in
      let cs = clauses verb rest in
      List.iter (function Containing _ -> () | _ -> words_error verb "only containing may follow") cs;
      Ok (Remove_edge (name_arg verb a, name_arg verb b, List.filter_map (function Containing f -> Some (form_arg verb f) | _ -> None) cs))
  | [ "set"; "initial"; "to"; name ] -> Ok (Set_initial (name_arg "set initial" name))
  | [ "rename"; "state"; a; "to"; b ] -> Ok (Rename_state (name_arg "rename state" a, name_arg "rename state" b))
  | ("new" | "add" | "remove" | "set" | "rename") :: second :: _ ->
      let head = List.hd words ^ " " in
      let known = List.filter (fun (v, _) -> String.length v > String.length head && String.sub v 0 (String.length head) = head) usage in
      refuse "%S is not a sentence of scribe (%s %s ...); the sentences are: %s" (String.concat " " words) (List.hd words) second
        (String.concat "; " (List.map snd (if known = [] then usage else known)))
  | w :: _ -> refuse "%S does not begin a sentence of scribe; a sentence begins new, add, remove, set or rename" w
  | [] -> refuse "an empty sentence"

(* the words of a command line, cut at `then` *)
let parse words =
  let rec cut acc current = function
    | [] -> List.rev (List.rev current :: acc)
    | "then" :: rest -> cut (List.rev current :: acc) [] rest
    | w :: rest -> cut acc (w :: current) rest
  in
  let rec all = function
    | [] -> Ok []
    | s :: rest -> (
        match (try parse_sentence s with Refused m -> Error m) with
        | Error _ as e -> e
        | Ok sentence -> ( match all rest with Ok more -> Ok (sentence :: more) | Error _ as e -> e))
  in
  if words = [] then Error "no sentence was given" else all (cut [] [] words)

(* ---- applying a sentence to a machine ---- *)

let head_name = function Form (Token h :: _) -> Some h | _ -> None
let second = function Form (_ :: Token n :: _) -> Some n | _ -> None
let rosetta_of children = List.find_opt (fun c -> head_name c = Some "rosetta") children

let rosetta_form ~base spec =
  let from_base key =
    match base with
    | Some (Form (_ :: entries)) -> List.find_opt (fun e -> head_name e = Some key) entries
    | _ -> None
  in
  let entry key =
    match List.assoc_opt key spec.withs with
    | Some text ->
        if key = "values" then begin
          let atoms = List.filter (fun a -> a <> "") (String.split_on_char ' ' text) in
          if atoms = [] || List.exists (fun a -> not (valid_atom a)) atoms then refuse "with values: say one or more atoms separated by spaces";
          Some (Form (Token "values" :: List.map (fun a -> Token a) atoms))
        end
        else Some (Form [ Token key; Token (quote text) ])
    | None -> (
        match (spec.because, key) with
        | Some text, ("intent" | "outcomes") -> Some (Form [ Token key; Token (quote text) ])
        | _ -> from_base key)
  in
  let entries = List.map (fun k -> (k, entry k)) rosetta_keys in
  let missing = List.filter_map (function k, None -> Some k | _ -> None) entries in
  if missing <> [] then
    refuse "the rosetta lacks %s: say because TEXT (intent and outcomes) and with KEY TEXT for each other key" (String.concat ", " missing);
  Form (Token "rosetta" :: List.filter_map snd entries)

let edge_has children a b =
  List.exists (fun c -> c = Form [ Token "from"; Token a ]) children && List.exists (fun c -> c = Form [ Token "to"; Token b ]) children

let apply_one node sentence =
  match (node, sentence) with
  | None, New_machine (name, spec) ->
      Form [ Token "machine"; Token name; rosetta_form ~base:None spec ]
  | Some _, New_machine _ -> refuse "new machine: the file already holds a machine"
  | None, _ -> refuse "the file does not exist; begin with: %s" (usage_of "new machine")
  | Some (Form (Token "machine" :: Token name :: children)), s -> (
      let base = rosetta_of children in
      let rebuild cs = Form (Token "machine" :: Token name :: cs) in
      let exists kind n = List.exists (fun c -> head_name c = Some kind && second c = Some n) children in
      match s with
      | New_machine _ -> assert false
      | Add (kind, n, spec) ->
          if exists kind n then refuse "add %s: a %s called %s is already there" kind kind n;
          rebuild (children @ [ Form [ Token kind; Token n; rosetta_form ~base spec ] ])
      | Add_edge (a, b, emit, contain, spec) ->
          rebuild
            (children
             @ [ Form
                   ([ Token "edge"; Form [ Token "from"; Token a ]; Form [ Token "to"; Token b ]; rosetta_form ~base spec ]
                    @ (match emit with Some s -> [ Form [ Token "emit"; Token s ] ] | None -> [])
                    @ contain) ])
      | Add_component (n, ty) ->
          if exists "component" n then refuse "add component: a component called %s is already there" n;
          rebuild (children @ [ Form [ Token "component"; Token n; ty ] ])
      | Add_form f ->
          if List.mem f children then refuse "add form: that form is already there";
          rebuild (children @ [ f ])
      | Remove_form f ->
          if not (List.mem f children) then refuse "remove form: there is no such form in the machine";
          rebuild (List.filter (fun c -> c <> f) children)
      | Remove (kind, n) ->
          if not (exists kind n) then refuse "remove %s: there is no %s called %s" kind kind n;
          rebuild (List.filter (fun c -> not (head_name c = Some kind && second c = Some n)) children)
      | Remove_edge (a, b, contain) ->
          let matches =
            List.filter
              (fun c ->
                match c with
                | Form (Token "edge" :: parts) -> edge_has parts a b && List.for_all (fun f -> List.mem f parts) contain
                | _ -> false)
              children
          in
          (match matches with
           | [ m ] -> rebuild (List.filter (fun c -> c != m) children)
           | [] -> refuse "remove edge: there is no edge from %s to %s%s" a b (if contain = [] then "" else " with that clause")
           | many -> refuse "remove edge: %d edges run from %s to %s; say which with containing FORM" (List.length many) a b)
      | Set_initial n ->
          if List.exists (fun c -> head_name c = Some "initial") children then
            rebuild (List.map (fun c -> match c with Form (Token "initial" :: _ :: rest) -> Form (Token "initial" :: Token n :: rest) | c -> c) children)
          else rebuild (children @ [ Form [ Token "initial"; Token n ] ])
      | Rename_state (a, b) ->
          if not (exists "state" a) then refuse "rename state: there is no state called %s" a;
          if exists "state" b then refuse "rename state: a state called %s is already there" b;
          let swap t = if t = Token a then Token b else t in
          let rename = function
            | Form (Token "state" :: Token n :: rest) when n = a -> Form (Token "state" :: Token b :: rest)
            | Form (Token "edge" :: parts) ->
                Form (Token "edge" :: List.map (function
                  | Form [ Token (("from" | "to") as k); t ] -> Form [ Token k; swap t ]
                  | p -> p) parts)
            | Form (Token "initial" :: t :: rest) -> Form (Token "initial" :: swap t :: rest)
            | c -> c
          in
          rebuild (List.map rename children))
  | Some _, _ -> refuse "the file does not hold one machine"

let apply node sentences =
  try Ok (List.fold_left (fun n s -> Some (apply_one n s)) node sentences |> Option.get) with Refused m -> Error m
