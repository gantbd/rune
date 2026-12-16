(* The edit sentences of `rune scribe` (req/scribe-edit-v1.md). Pure: sentences and a tree in, a tree out.
   A sentence reads as English with a closed set of keywords, one canonical spelling for each verb, and ends in `in FILE`
   (the caller's). Sentences are joined by the word `then`; the whole run is admitted once, by Scry, in the caller.
   The tree is Scribe's own, so the printer lays the result out and every output is canonical. A name is one
   argument, so a name that equals a keyword (a state called `to`) needs no quoting.

   Clauses follow the head of a sentence in any order and mean what they say; the forms of an edge are written in the order of
   the clauses. A made form is placed last unless the sentence says first, before X or after X. *)

open Scribe

exception Refused of string

let refuse fmt = Printf.ksprintf (fun s -> raise (Refused s)) fmt

let rosetta_keys = [ "intent"; "values"; "outcomes"; "who"; "what"; "when"; "where"; "why"; "how"; "extent"; "examples" ]

let usage =
  [ ("new machine", "new machine NAME because TEXT with KEY TEXT ... (every rosetta key not given by because)");
    ("new composition", "new composition NAME because TEXT with KEY TEXT ... (every rosetta key not given by because)");
    ("add machine", "add machine NAME [containing FORM]... [because TEXT] [with KEY TEXT]... [rosetta FORM] [PLACE]");
    ("add state", "add state NAME [containing FORM]... [because TEXT] [with KEY TEXT]... [rosetta FORM] [PLACE]");
    ("add signal", "add signal NAME [containing FORM]... [because TEXT] [with KEY TEXT]... [rosetta FORM] [PLACE]");
    ("add condition", "add condition NAME [containing FORM]... [because TEXT] [with KEY TEXT]... [rosetta FORM] [PLACE]");
    ("add relation", "add relation NAME [containing FORM]... [because TEXT] [with KEY TEXT]... [rosetta FORM] [PLACE]");
    ("add gate", "add gate NAME [requiring FORM] [containing FORM]... [because TEXT] [with KEY TEXT]... [rosetta FORM] [PLACE]");
    ("add edge",
     "add edge from A to B [CLAUSE]... [because TEXT] [with KEY TEXT]... [rosetta FORM] [PLACE], a clause being emitting SIGNAL, on symbol TYPE, on end, setting C to VALUE, when C is between LO and HI, when C is one of 'V V ...', gated by GATE, reads|writes|creates|destroys D or containing FORM");
    ("add component", "add component NAME as FORM [PLACE]");
    ("add exit", "add exit STATE to DESTINATION");
    ("add form", "add form FORM [PLACE]");
    ("add stage", "add stage NAME of MACHINE [PLACE]");
    ("add input", "add input NAME of N bytes [PLACE]");
    ("add let", "add let NAME as E [PLACE]");
    ("add ref", "add ref KIND TARGET [PLACE]");
    ("add run", "add run NAME of STAGE [instance E] [stream E] [bound N] [PLACE]");
    ("add product", "add product NAME of STAGE [cut N] [max N] [stream E] [bound N] [PLACE]");
    ("remove machine", "remove machine NAME");
    ("remove state", "remove state NAME");
    ("remove signal", "remove signal NAME");
    ("remove component", "remove component NAME");
    ("remove condition", "remove condition NAME");
    ("remove relation", "remove relation NAME");
    ("remove gate", "remove gate NAME");
    ("remove stage", "remove stage NAME");
    ("remove input", "remove input NAME");
    ("remove let", "remove let NAME");
    ("remove run", "remove run NAME");
    ("remove product", "remove product NAME");
    ("remove edge", "remove edge from A to B [containing FORM]...");
    ("remove exit", "remove exit STATE");
    ("remove form", "remove form FORM");
    ("set initial", "set initial to NAME");
    ("set permits", "set permits to EFFECT...");
    ("set input", "set input symbol TYPE to N bytes, or set input stream to K of TYPE, or set input cost to ON-SYMBOL ON-END TRANSITION EMIT");
    ("set output", "set output to E");
    ("rename state", "rename state A to B") ]

let scope_usage = "a sentence may begin within machine NAME, to be made inside a nested machine of the file"

let place_usage = "PLACE is first, last, before KIND NAME, after KIND NAME, before edge from A to B or after edge from A to B"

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

type target = Edge_between of string * string | Named of string * string
type place = Last | First | Before of target | After of target

type clause =
  | Because of string
  | With of string * string
  | Rosetta of node
  | Emitting of string
  | Containing of node
  | Setting of string * node
  | On_symbol of string
  | On_end
  | Between of string * string * string
  | One_of of string * string list
  | Gated of string
  | Effect of string * string
  | Requiring of node
  | Instance of node
  | Stream of node
  | Bound of string
  | Cut of string
  | Max of string
  | Place of place

type act =
  | New of string * string
  | Add_named of string * string
  | Add_edge of string * string
  | Add_component of string * node
  | Add_exit of string * string
  | Add_form of node
  | Add_stage of string * string
  | Add_input of string * string
  | Add_let of string * string * string (* run | product, name, stage *)
  | Add_value of string * node
  | Add_ref of string * string
  | Remove of string * string
  | Remove_edge of string * string
  | Remove_exit of string
  | Remove_form of node
  | Set_form of string * node (* the head replaced, or the form added *)
  | Rename_state of string * string

type sentence = { verb : string; act : act; clauses : clause list; scope : string list }

let effect_words = [ "reads"; "writes"; "creates"; "destroys" ]

let target_of verb = function
  | "edge" :: "from" :: a :: "to" :: b :: rest -> (Edge_between (name_arg verb a, name_arg verb b), rest)
  | kind :: name :: rest when List.mem kind [ "machine"; "state"; "signal"; "component"; "condition"; "relation"; "gate"; "stage"; "input"; "let"; "run"; "product" ] ->
      (Named (kind, name_arg verb name), rest)
  | _ -> words_error verb ("a place needs a target; " ^ place_usage)

let rec clauses verb = function
  | [] -> []
  | "because" :: t :: rest -> Because t :: clauses verb rest
  | "with" :: k :: t :: rest ->
      if List.mem k rosetta_keys then With (k, t) :: clauses verb rest
      else words_error verb (Printf.sprintf "with %s: %s is not a rosetta key (%s)" k k (String.concat ", " rosetta_keys))
  | "rosetta" :: f :: rest -> Rosetta (form_arg verb f) :: clauses verb rest
  | "emitting" :: s :: rest -> Emitting (name_arg verb s) :: clauses verb rest
  | "containing" :: f :: rest -> Containing (form_arg verb f) :: clauses verb rest
  | "setting" :: c :: "to" :: v :: rest -> Setting (name_arg verb c, form_arg verb v) :: clauses verb rest
  | "on" :: "symbol" :: t :: rest -> On_symbol (name_arg verb t) :: clauses verb rest
  | "on" :: "end" :: rest -> On_end :: clauses verb rest
  | "when" :: c :: "is" :: "between" :: lo :: "and" :: hi :: rest ->
      Between (name_arg verb c, name_arg verb lo, name_arg verb hi) :: clauses verb rest
  | "when" :: c :: "is" :: "one" :: "of" :: l :: rest ->
      let vs = List.filter (fun v -> v <> "") (String.split_on_char ' ' l) in
      if vs = [] || List.exists (fun v -> not (valid_atom v)) vs then words_error verb "when C is one of: say one or more values separated by spaces";
      One_of (name_arg verb c, vs) :: clauses verb rest
  | "gated" :: "by" :: g :: rest -> Gated (name_arg verb g) :: clauses verb rest
  | e :: d :: rest when List.mem e effect_words -> Effect (e, name_arg verb d) :: clauses verb rest
  | "requiring" :: f :: rest -> Requiring (form_arg verb f) :: clauses verb rest
  | "instance" :: f :: rest -> Instance (form_arg verb f) :: clauses verb rest
  | "stream" :: f :: rest -> Stream (form_arg verb f) :: clauses verb rest
  | "bound" :: n :: rest -> Bound (name_arg verb n) :: clauses verb rest
  | "cut" :: n :: rest -> Cut (name_arg verb n) :: clauses verb rest
  | "max" :: n :: rest -> Max (name_arg verb n) :: clauses verb rest
  | "first" :: rest -> Place First :: clauses verb rest
  | "last" :: rest -> Place Last :: clauses verb rest
  | ("before" | "after" as w) :: rest ->
      let t, rest = target_of verb rest in
      Place (if w = "before" then Before t else After t) :: clauses verb rest
  | w :: _ -> words_error verb (Printf.sprintf "%S is not where a clause can begin" w)

(* the clauses that a sentence may hold *)
let rosetta_clauses = [ `Because; `With; `Rosetta; `Place; `Containing ]

let kind_of = function
  | Because _ -> `Because
  | With _ -> `With
  | Rosetta _ -> `Rosetta
  | Emitting _ -> `Emitting
  | Containing _ -> `Containing
  | Setting _ -> `Setting
  | On_symbol _ -> `On_symbol
  | On_end -> `On_end
  | Between _ -> `Between
  | One_of _ -> `One_of
  | Gated _ -> `Gated
  | Effect _ -> `Effect
  | Requiring _ -> `Requiring
  | Instance _ -> `Instance
  | Stream _ -> `Stream
  | Bound _ -> `Bound
  | Cut _ -> `Cut
  | Max _ -> `Max
  | Place _ -> `Place

let sentence verb act rest ~allowed =
  let cs = clauses verb rest in
  List.iter (fun c -> if not (List.mem (kind_of c) allowed) then words_error verb "that clause has no place in this sentence") cs;
  let once what test = if List.length (List.filter test cs) > 1 then words_error verb (what ^ " is said twice") in
  once "because" (function Because _ -> true | _ -> false);
  once "rosetta" (function Rosetta _ -> true | _ -> false);
  once "a place" (function Place _ -> true | _ -> false);
  once "emitting" (function Emitting _ -> true | _ -> false);
  once "requiring" (function Requiring _ -> true | _ -> false);
  List.iter
    (function
      | With (k, _) -> if List.length (List.filter (function With (k', _) -> k = k' | _ -> false) cs) > 1 then words_error verb (Printf.sprintf "with %s is said twice" k)
      | _ -> ())
    cs;
  { verb; act; clauses = cs; scope = [] }

let edge_clauses = [ `Because; `With; `Rosetta; `Place; `Emitting; `Containing; `Setting; `On_symbol; `On_end; `Between; `One_of; `Gated; `Effect ]
let removable = [ "machine"; "state"; "signal"; "component"; "condition"; "relation"; "gate"; "stage"; "input"; "let"; "run"; "product" ]

let rec parse_sentence words =
  let n = name_arg in
  match words with
  | "within" :: "machine" :: name :: ((_ :: _) as rest) -> (
      match parse_sentence rest with
      | Ok ({ act = New _; _ }) -> refuse "within: a new file has no machine to be within"
      | Ok s -> Ok { s with scope = n "within" name :: s.scope }
      | Error _ as e -> e)
  | "new" :: (("machine" | "composition") as k) :: name :: rest ->
      let verb = "new " ^ k in
      Ok (sentence verb (New (k, n verb name)) rest ~allowed:[ `Because; `With; `Rosetta ])
  | "add" :: (("state" | "signal" | "condition" | "relation" | "machine") as k) :: name :: rest ->
      let verb = "add " ^ k in
      Ok (sentence verb (Add_named (k, n verb name)) rest ~allowed:rosetta_clauses)
  | "add" :: "gate" :: name :: rest ->
      let verb = "add gate" in
      Ok (sentence verb (Add_named ("gate", n verb name)) rest ~allowed:(`Requiring :: rosetta_clauses))
  | "add" :: "edge" :: "from" :: a :: "to" :: b :: rest ->
      Ok (sentence "add edge" (Add_edge (n "add edge" a, n "add edge" b)) rest ~allowed:edge_clauses)
  | "add" :: "component" :: name :: "as" :: form :: rest ->
      Ok (sentence "add component" (Add_component (n "add component" name, form_arg "add component" form)) rest ~allowed:[ `Place ])
  | [ "add"; "exit"; a; "to"; b ] -> Ok (sentence "add exit" (Add_exit (n "add exit" a, n "add exit" b)) [] ~allowed:[])
  | "add" :: "form" :: f :: rest -> Ok (sentence "add form" (Add_form (form_arg "add form" f)) rest ~allowed:[ `Place ])
  | "add" :: "stage" :: name :: "of" :: m :: rest ->
      Ok (sentence "add stage" (Add_stage (n "add stage" name, n "add stage" m)) rest ~allowed:[ `Place ])
  | "add" :: "input" :: name :: "of" :: k :: "bytes" :: rest ->
      Ok (sentence "add input" (Add_input (n "add input" name, n "add input" k)) rest ~allowed:[ `Place ])
  | "add" :: "let" :: name :: "as" :: e :: rest ->
      Ok (sentence "add let" (Add_value (n "add let" name, form_arg "add let" e)) rest ~allowed:[ `Place ])
  | "add" :: "ref" :: kind :: target :: rest ->
      Ok (sentence "add ref" (Add_ref (n "add ref" kind, n "add ref" target)) rest ~allowed:[ `Place ])
  | "add" :: "run" :: name :: "of" :: stage :: rest ->
      Ok (sentence "add run" (Add_let ("run", n "add run" name, n "add run" stage)) rest ~allowed:[ `Instance; `Stream; `Bound; `Place ])
  | "add" :: "product" :: name :: "of" :: stage :: rest ->
      Ok (sentence "add product" (Add_let ("product", n "add product" name, n "add product" stage)) rest ~allowed:[ `Cut; `Max; `Stream; `Bound; `Place ])
  | [ "remove"; kind; name ] when List.mem kind removable -> Ok (sentence ("remove " ^ kind) (Remove (kind, n ("remove " ^ kind) name)) [] ~allowed:[])
  | "remove" :: "edge" :: "from" :: a :: "to" :: b :: rest ->
      Ok (sentence "remove edge" (Remove_edge (n "remove edge" a, n "remove edge" b)) rest ~allowed:[ `Containing ])
  | [ "remove"; "exit"; a ] -> Ok (sentence "remove exit" (Remove_exit (n "remove exit" a)) [] ~allowed:[])
  | [ "remove"; "form"; f ] -> Ok (sentence "remove form" (Remove_form (form_arg "remove form" f)) [] ~allowed:[])
  | [ "set"; "initial"; "to"; name ] ->
      Ok (sentence "set initial" (Set_form ("initial", Form [ Token "initial"; Token (n "set initial" name) ])) [] ~allowed:[])
  | "set" :: "permits" :: "to" :: (_ :: _ as effects) ->
      Ok (sentence "set permits" (Set_form ("permits", Form (Token "permits" :: List.map (fun e -> Token (n "set permits" e)) effects))) [] ~allowed:[])
  | [ "set"; "input"; "symbol"; t; "to"; k; "bytes" ] ->
      let v = "set input" in
      Ok (sentence v (Set_form ("input-symbol", Form [ Token "input-symbol"; Token (n v t); Form [ Token "bytes"; Token (n v k) ] ])) [] ~allowed:[])
  | [ "set"; "input"; "stream"; "to"; k; "of"; t ] ->
      let v = "set input" in
      Ok (sentence v (Set_form ("input-stream", Form [ Token "input-stream"; Form [ Token "vector"; Token (n v k); Token (n v t) ] ])) [] ~allowed:[])
  | [ "set"; "input"; "cost"; "to"; a; b; c; d ] ->
      let v = "set input" in
      Ok
        (sentence v
           (Set_form
              ( "input-cost",
                Form
                  [ Token "input-cost"; Form [ Token "on-symbol"; Token (n v a) ]; Form [ Token "on-end"; Token (n v b) ];
                    Form [ Token "transition"; Token (n v c) ]; Form [ Token "emit"; Token (n v d) ] ] ))
           [] ~allowed:[])
  | [ "set"; "output"; "to"; e ] -> Ok (sentence "set output" (Set_form ("output", Form [ Token "output"; form_arg "set output" e ])) [] ~allowed:[])
  | [ "rename"; "state"; a; "to"; b ] -> Ok (sentence "rename state" (Rename_state (n "rename state" a, n "rename state" b)) [] ~allowed:[])
  | ("new" | "add" | "remove" | "set" | "rename") :: second :: _ ->
      let head = List.hd words ^ " " in
      let starts s p = String.length s >= String.length p && String.sub s 0 (String.length p) = p in
      let known = List.filter (fun (v, _) -> starts v head) usage in
      let narrowed = List.filter (fun (v, _) -> starts v (head ^ second)) known in
      refuse "%S is not a sentence of scribe (%s %s ...); the sentences are: %s; %s" (String.concat " " words) (List.hd words) second
        (String.concat "; " (List.map snd (if narrowed <> [] then narrowed else if known <> [] then known else usage)))
        (place_usage ^ "; " ^ scope_usage)
  | w :: _ -> refuse "%S does not begin a sentence of scribe; a sentence begins new, add, remove, set, rename or within" w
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

(* ---- applying a sentence to the tree of a machine or a composition ---- *)

let head_name = function Form (Token h :: _) -> Some h | _ -> None
let second = function Form (_ :: Token n :: _) -> Some n | _ -> None
let rosetta_of children = List.find_opt (fun c -> head_name c = Some "rosetta") children

let rosetta_form ~base cs =
  let because = List.find_map (function Because t -> Some t | _ -> None) cs in
  let withs = List.filter_map (function With (k, t) -> Some (k, t) | _ -> None) cs in
  match List.find_map (function Rosetta f -> Some f | _ -> None) cs with
  | Some f ->
      if head_name f <> Some "rosetta" then refuse "rosetta: the form must be (rosetta ...)";
      if because <> None || withs <> [] then refuse "rosetta FORM is the whole rosetta; because and with beside it are refused";
      f
  | None ->
      let from_base key =
        match base with
        | Some (Form (_ :: entries)) -> List.find_opt (fun e -> head_name e = Some key) entries
        | _ -> None
      in
      let entry key =
        match List.assoc_opt key withs with
        | Some text ->
            if key = "values" then begin
              let atoms = List.filter (fun a -> a <> "") (String.split_on_char ' ' text) in
              if atoms = [] || List.exists (fun a -> not (valid_atom a)) atoms then refuse "with values: say one or more atoms separated by spaces";
              Some (Form (Token "values" :: List.map (fun a -> Token a) atoms))
            end
            else Some (Form [ Token key; Token (quote text) ])
        | None -> (
            match (because, key) with
            | Some text, ("intent" | "outcomes") -> Some (Form [ Token key; Token (quote text) ])
            | _ -> from_base key)
      in
      let entries = List.map (fun k -> (k, entry k)) rosetta_keys in
      let missing = List.filter_map (function k, None -> Some k | _ -> None) entries in
      if missing <> [] then
        refuse "the rosetta lacks %s: say because TEXT (intent and outcomes) and with KEY TEXT for each other key" (String.concat ", " missing);
      Form (Token "rosetta" :: List.filter_map snd entries)

let edge_has parts a b = List.exists (fun c -> c = Form [ Token "from"; Token a ]) parts && List.exists (fun c -> c = Form [ Token "to"; Token b ]) parts

let describe = function
  | Edge_between (a, b) -> Printf.sprintf "edge from %s to %s" a b
  | Named (k, n) -> Printf.sprintf "%s %s" k n

let matches target c =
  match (target, c) with
  | Edge_between (a, b), Form (Token "edge" :: parts) -> edge_has parts a b
  | Named (("run" | "product") as k, n), Form (Token "let" :: Token n' :: Form (Token k' :: _) :: _) -> n = n' && k = k'
  | Named (k, n), c -> head_name c = Some k && second c = Some n
  | _ -> false

let index_of target children =
  let idx = List.mapi (fun i c -> (i, c)) children |> List.filter (fun (_, c) -> matches target c) |> List.map fst in
  match idx with
  | [ i ] -> i
  | [] -> refuse "place: there is no %s" (describe target)
  | many -> refuse "place: %d forms are %s, so it cannot be a place" (List.length many) (describe target)

let insert ~root children item place =
  let rec take i = function [] -> [] | x :: r -> if i = 0 then [] else x :: take (i - 1) r in
  let rec drop i = function [] -> [] | _ :: r as l -> if i = 0 then l else drop (i - 1) r in
  let at i = take i children @ [ item ] @ drop i children in
  match place with
  | Last -> (
      (* a composition ends in its output: anything else is made before it *)
      let out = List.mapi (fun i c -> (i, c)) children |> List.filter (fun (_, c) -> head_name c = Some "output") in
      match (root, out, head_name item) with
      | "composition", [ (i, _) ], h when h <> Some "output" -> at i
      | _ -> children @ [ item ])
  | First ->
      let after_rosetta = match List.find_opt (fun (_, c) -> head_name c = Some "rosetta") (List.mapi (fun i c -> (i, c)) children) with Some (i, _) -> i + 1 | None -> 0 in
      at after_rosetta
  | Before t -> at (index_of t children)
  | After t -> at (index_of t children + 1)

let place_of cs = List.fold_left (fun acc -> function Place p -> p | _ -> acc) Last cs

let edge_form a b ~base cs =
  let clause_form = function
    | Emitting s -> Some (Form [ Token "emit"; Token s ])
    | Containing f -> Some f
    | Setting (c, v) -> Some (Form [ Token "next"; Token c; v ])
    | On_symbol t -> Some (Form [ Token "on-symbol"; Token t; Token "any" ])
    | On_end -> Some (Form [ Token "on-end" ])
    | Between (c, lo, hi) -> Some (Form [ Token "on-value"; Token c; Form [ Token "range"; Token lo; Token hi ] ])
    | One_of (c, vs) -> Some (Form [ Token "on-value"; Token c; Form (Token "set" :: List.map (fun v -> Token v) vs) ])
    | Gated g -> Some (Form [ Token "gate"; Token g ])
    | Effect (e, d) -> Some (Form [ Token e; Token d ])
    | _ -> None
  in
  let r = rosetta_form ~base cs in
  let explicit = List.exists (function Rosetta _ -> true | _ -> false) cs in
  let clause_form = function Rosetta _ -> Some r | c -> clause_form c in
  Form ([ Token "edge"; Form [ Token "from"; Token a ]; Form [ Token "to"; Token b ] ] @ (if explicit then [] else [ r ]) @ List.filter_map clause_form cs)

let let_form kind name stage cs =
  let part = function
    | Instance f -> Some (Form [ Token "instance"; f ])
    | Stream f -> Some (Form [ Token "stream"; f ])
    | Bound n -> Some (Form [ Token "bound"; Token n ])
    | Cut n -> Some (Form [ Token "cut"; Token n ])
    | Max n -> Some (Form [ Token "max"; Token n ])
    | _ -> None
  in
  Form [ Token "let"; Token name; Form (Token kind :: Token stage :: List.filter_map part cs) ]

let machine_acts = function
  | Add_stage _ | Add_input _ | Add_let _ | Add_value _ -> false
  | Set_form ("output", _) -> false
  | Remove (("stage" | "input" | "let" | "run" | "product"), _) -> false
  | _ -> true

let composition_acts = function
  | Add_named _ | Add_edge _ | Add_component _ | Add_exit _ | Remove_edge _ | Remove_exit _ | Rename_state _ -> false
  | Set_form (("initial" | "permits" | "input-symbol" | "input-stream" | "input-cost"), _) -> false
  | Remove (("state" | "signal" | "component" | "condition" | "relation" | "gate"), _) -> false
  | _ -> true

let rec apply_one node s =
  match (s.scope, node) with
  | m :: rest, Some (Form (Token root :: Token name :: children)) ->
      let i = index_of (Named ("machine", m)) children in
      let nested = apply_one (Some (List.nth children i)) { s with scope = rest } in
      Form (Token root :: Token name :: List.mapi (fun j c -> if j = i then nested else c) children)
  | _ :: _, _ -> refuse "within: the file does not hold a machine to be within"
  | [], _ -> apply_here node s

and apply_here node s =
  match (node, s.act) with
  | None, New (k, name) -> Form [ Token k; Token name; rosetta_form ~base:None s.clauses ]
  | Some _, New (k, _) -> refuse "new %s: the file already holds one" k
  | None, _ -> refuse "the file does not exist; begin with: %s or %s" (usage_of "new machine") (usage_of "new composition")
  | Some (Form (Token (("machine" | "composition") as root) :: Token name :: children)), act ->
      if root = "machine" && not (machine_acts act) then refuse "%s: that sentence is for a composition, and this file holds a machine" s.verb;
      if root = "composition" && not (composition_acts act) then refuse "%s: that sentence is for a machine, and this file holds a composition" s.verb;
      let base = rosetta_of children in
      let rebuild cs = Form (Token root :: Token name :: cs) in
      let place = place_of s.clauses in
      let exists kind n = List.exists (fun c -> matches (Named (kind, n)) c) children in
      let put item = rebuild (insert ~root children item place) in
      let replace_or_put head item =
        if List.exists (fun c -> head_name c = Some head) children then begin
          let seen = ref false in
          rebuild (List.map (fun c -> if head_name c = Some head && not !seen then (seen := true; item) else c) children)
        end
        else put item
      in
      (match act with
       | New _ -> assert false
       | Add_named (kind, n) ->
           if exists kind n then refuse "add %s: a %s called %s is already there" kind kind n;
           let r = rosetta_form ~base s.clauses in
           let explicit = List.exists (function Rosetta _ -> true | _ -> false) s.clauses in
           let part = function Requiring f -> Some (Form [ Token "criteria"; f ]) | Containing f -> Some f | Rosetta _ -> Some r | _ -> None in
           put (Form ([ Token kind; Token n ] @ (if explicit then [] else [ r ]) @ List.filter_map part s.clauses))
       | Add_edge (a, b) -> put (edge_form a b ~base s.clauses)
       | Add_component (n, ty) ->
           if exists "component" n then refuse "add component: a component called %s is already there" n;
           put (Form [ Token "component"; Token n; ty ])
       | Add_exit (a, b) -> (
           match List.find_opt (fun c -> head_name c = Some "exits") children with
           | Some (Form (Token "exits" :: pairs)) ->
               if List.exists (function Form (Token x :: _) -> x = a | _ -> false) pairs then refuse "add exit: %s already has an exit" a;
               rebuild (List.map (fun c -> if head_name c = Some "exits" then Form (Token "exits" :: pairs @ [ Form [ Token a; Token b ] ]) else c) children)
           | _ -> put (Form [ Token "exits"; Form [ Token a; Token b ] ]))
       | Add_form f ->
           if List.mem f children then refuse "add form: that form is already there";
           put f
       | Add_stage (n, m) ->
           if exists "stage" n then refuse "add stage: a stage called %s is already there" n;
           put (Form [ Token "stage"; Token n; Token m ])
       | Add_input (n, k) ->
           if exists "input" n then refuse "add input: an input called %s is already there" n;
           put (Form [ Token "input"; Token n; Form [ Token "bytes"; Token k ] ])
       | Add_let (kind, n, stage) ->
           if List.exists (fun c -> match c with Form (Token "let" :: Token n' :: _) -> n = n' | _ -> false) children then
             refuse "add %s: a name %s is already defined" kind n;
           put (let_form kind n stage s.clauses)
       | Add_value (n, e) ->
           if List.exists (fun c -> match c with Form (Token "let" :: Token n' :: _) -> n = n' | _ -> false) children then
             refuse "add let: a name %s is already defined" n;
           put (Form [ Token "let"; Token n; e ])
       | Add_ref (k, t) ->
           let f = Form [ Token "ref"; Token k; Token t ] in
           if List.mem f children then refuse "add ref: that reference is already there";
           put f
       | Remove (kind, n) ->
           if not (exists kind n) then refuse "remove %s: there is no %s called %s" kind kind n;
           rebuild (List.filter (fun c -> not (matches (Named (kind, n)) c)) children)
       | Remove_edge (a, b) ->
           let contain = List.filter_map (function Containing f -> Some f | _ -> None) s.clauses in
           let hits =
             List.filter
               (fun c -> match c with Form (Token "edge" :: parts) -> edge_has parts a b && List.for_all (fun f -> List.mem f parts) contain | _ -> false)
               children
           in
           (match hits with
            | [ m ] -> rebuild (List.filter (fun c -> c != m) children)
            | [] -> refuse "remove edge: there is no edge from %s to %s%s" a b (if contain = [] then "" else " with that clause")
            | many -> refuse "remove edge: %d edges run from %s to %s; say which with containing FORM" (List.length many) a b)
       | Remove_exit a -> (
           match List.find_opt (fun c -> head_name c = Some "exits") children with
           | Some (Form (Token "exits" :: pairs)) when List.exists (function Form (Token x :: _) -> x = a | _ -> false) pairs ->
               let rest = List.filter (function Form (Token x :: _) -> x <> a | _ -> true) pairs in
               if rest = [] then rebuild (List.filter (fun c -> head_name c <> Some "exits") children)
               else rebuild (List.map (fun c -> if head_name c = Some "exits" then Form (Token "exits" :: rest) else c) children)
           | _ -> refuse "remove exit: %s has no exit" a)
       | Remove_form f ->
           if not (List.mem f children) then refuse "remove form: there is no such form in the %s" root;
           rebuild (List.filter (fun c -> c <> f) children)
       | Set_form (head, item) ->
           if head = "output" && not (List.exists (fun c -> head_name c = Some "output") children) then rebuild (children @ [ item ])
           else replace_or_put head item
       | Rename_state (a, b) ->
           if not (exists "state" a) then refuse "rename state: there is no state called %s" a;
           if exists "state" b then refuse "rename state: a state called %s is already there" b;
           let swap t = if t = Token a then Token b else t in
           let rename = function
             | Form (Token "state" :: Token n :: rest) when n = a -> Form (Token "state" :: Token b :: rest)
             | Form (Token "edge" :: parts) ->
                 Form (Token "edge" :: List.map (function Form [ Token (("from" | "to") as k); t ] -> Form [ Token k; swap t ] | p -> p) parts)
             | Form (Token "initial" :: t :: rest) -> Form (Token "initial" :: swap t :: rest)
             | Form (Token "exits" :: pairs) -> Form (Token "exits" :: List.map (function Form [ x; y ] -> Form [ swap x; swap y ] | p -> p) pairs)
             | c -> c
           in
           rebuild (List.map rename children))
  | Some _, _ -> refuse "the file does not hold one machine or one composition"

let apply node sentences =
  try Ok (Option.get (List.fold_left (fun n s -> Some (apply_one n s)) node sentences)) with Refused m -> Error m
