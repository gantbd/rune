(* Level 0 of the machine-data surface (req/machine-data-surface-v1.md): the finite generator.

   A pure function from a parsed source form to a parsed source form. It is a fold over the
   finite syntax of the source (a catamorphism): the only forms it understands are

     (for $v ITER FORM ...)        splice FORMs once per element of ITER
     (for ($a $b) (zip I J) FORM ...)   walk two closed sequences of EQUAL size together
     ITER = (range LO HI) | (set ATOM ...) | (zip ITER ITER)   closed and finite; (set) is empty
     (add X K) (sub X K)           index arithmetic: X a loop variable or integer, K a literal
     (name PART ...)  (text PART ...)   concatenation of atoms, strings and integers

   and the three builders are recognized only inside a `for` body. Everything else passes through
   untouched, so a source without `for` is returned unchanged.

   Totality and the non-Turing rule: every iteration domain is a literal range or set, so the
   amount of output is known from the source alone, before anything is expanded (`size_bound`).
   There is no recursion, no function value, no evaluator, no I/O. Loop variables start with `$`,
   so a variable can never collide with, or shadow, a declared name, and a `$` atom inside a body
   that is not a bound variable is a refusal. *)

module Sexp = Sexplib0.Sexp

type refusal = { message : string; at : string }

exception Refuse of refusal

let refuse at fmt = Printf.ksprintf (fun message -> raise (Refuse { message; at })) fmt

(* the admitted expansion bound: generated state, edge, gate and signal forms *)
let max_generated = 4095
let max_depth = 3

let is_var s = String.length s > 1 && s.[0] = '$'
let is_digits s = s <> "" && String.length s <= 5 && String.for_all (fun c -> c >= '0' && c <= '9') s
let is_for = function Sexp.List (Sexp.Atom "for" :: _) -> true | _ -> false

let literal_int ~at s =
  if not (is_digits s) then refuse at "(for ...): expected a non-negative integer literal of at most five digits, got %s" s;
  int_of_string s

(* ---- the iteration domain: closed and finite, known from the source alone ---- *)

let rec domain = function
  | Sexp.List [ Sexp.Atom "range"; Sexp.Atom lo; Sexp.Atom hi ] ->
      let l = literal_int ~at:lo lo and h = literal_int ~at:hi hi in
      if l > h then refuse "range" "(range %d %d): the lower bound exceeds the upper bound" l h;
      if h - l + 1 > max_generated then refuse "range" "(range %d %d): larger than the expansion bound %d" l h max_generated;
      List.init (h - l + 1) (fun i -> [ string_of_int (l + i) ])
  | Sexp.List (Sexp.Atom "set" :: items) ->
      if List.length items > max_generated then refuse "set" "(set ...): larger than the expansion bound %d" max_generated;
      List.map
        (function
          | Sexp.Atom a when not (is_var a) -> [ a ]
          | _ -> refuse "set" "(set ...): elements must be plain atoms or literals")
        items
  | Sexp.List [ Sexp.Atom "zip"; a; b ] ->
      let simple = function
        | Sexp.List (Sexp.Atom ("range" | "set") :: _) as d -> domain d
        | _ -> refuse "zip" "(zip A B): each side must be a (range ...) or a (set ...)"
      in
      let xs = simple a and ys = simple b in
      if List.length xs <> List.length ys then
        refuse "zip" "(zip A B): the two sequences have different sizes (%d and %d)" (List.length xs) (List.length ys);
      List.map2 (fun x y -> x @ y) xs ys
  | _ -> refuse "for" "(for VAR ITER ...): ITER must be (range LO HI), (set ...) or (zip A B)"

(* ---- the size known before anything is expanded ---- *)

let counted_heads = [ "state"; "edge"; "gate"; "signal" ]

let rec weight depth form =
  match form with
  | Sexp.List (Sexp.Atom "for" :: _ :: iter :: body) ->
      if depth + 1 > max_depth then refuse "for" "(for ...): nested deeper than %d" max_depth;
      let n = List.length (domain iter) in
      n * List.fold_left (fun acc f -> acc + weight (depth + 1) f) 0 body
  | Sexp.List (Sexp.Atom h :: rest) ->
      (if List.mem h counted_heads then 1 else 0) + List.fold_left (fun acc f -> acc + weight depth f) 0 rest
  | Sexp.List xs -> List.fold_left (fun acc f -> acc + weight depth f) 0 xs
  | Sexp.Atom _ -> 0

let rec size_bound form =
  match form with
  | Sexp.List (Sexp.Atom "for" :: _) -> weight 0 form
  | Sexp.List xs -> List.fold_left (fun acc f -> acc + size_bound f) 0 xs
  | Sexp.Atom _ -> 0

(* ---- evaluation inside a for body ---- *)

let atom_of ~at = function Sexp.Atom a -> a | Sexp.List _ -> refuse at "expected an atom, found a list"

let rec eval env depth form =
  match form with
  | Sexp.Atom a when is_var a -> (
      match List.assoc_opt a env with Some v -> Sexp.Atom v | None -> refuse a "unbound loop variable %s" a)
  | Sexp.Atom _ -> form
  | Sexp.List [ Sexp.Atom (("add" | "sub") as op); x; Sexp.Atom k ] ->
      let x = atom_of ~at:op (eval env depth x) in
      let xv = literal_int ~at:op x and kv = literal_int ~at:k k in
      let r = if op = "add" then xv + kv else xv - kv in
      if r < 0 || r > max_generated then refuse op "(%s %s %s): the result %d is outside 0..%d" op x k r max_generated;
      Sexp.Atom (string_of_int r)
  | Sexp.List (Sexp.Atom ("name" | "text" as b) :: parts) ->
      if parts = [] then refuse b "(%s): at least one part is required" b;
      let strs = List.map (fun p -> atom_of ~at:b (eval env depth p)) parts in
      if b = "name" && List.exists (fun s -> s = "" || String.exists (fun c -> c = ' ' || c = '\n' || c = '\t' || c = '(' || c = ')' || c = '"') s) strs
      then refuse b "(name ...): parts must be non-empty plain atoms";
      Sexp.Atom (String.concat "" strs)
  | Sexp.List items -> Sexp.List (walk_items ~inside:true env depth items)

and walk_items ~inside env depth items =
  List.concat_map
    (fun item ->
      if is_for item then expand_for ~inside env depth item
      else if inside then [ eval env depth item ]
      else
        match item with
        | Sexp.List xs -> [ Sexp.List (walk_items ~inside:false env depth xs) ]
        | Sexp.Atom _ -> [ item ])
    items

and expand_for ~inside env depth form =
  match form with
  | Sexp.List (Sexp.Atom "for" :: pattern :: iter :: body) ->
      if depth + 1 > max_depth then refuse "for" "(for ...): nested deeper than %d" max_depth;
      let vars =
        match pattern with
        | Sexp.Atom v -> [ v ]
        | Sexp.List vs -> List.map (atom_of ~at:"for") vs
      in
      List.iter (fun v -> if not (is_var v) then refuse v "loop variable %s must start with $" v) vars;
      List.iteri
        (fun i v ->
          if List.mem_assoc v env then refuse v "loop variable %s shadows an enclosing variable" v;
          if List.exists (fun w -> w = v) (List.filteri (fun j _ -> j < i) vars) then refuse v "loop variable %s is repeated" v)
        vars;
      let rec heads = function
        | Sexp.List (Sexp.Atom "for" :: _ :: _ :: body) -> List.concat_map heads body
        | Sexp.List (Sexp.Atom h :: _) -> [ h ]
        | _ -> [ "" ]
      in
      (match List.sort_uniq compare (List.concat_map heads body) with
       | [ _ ] -> ()
       | _ -> refuse "for" "(for ...): a generator must splice forms of one kind, so the layout order stays well defined");
      let tuples = domain iter in
      List.iter
        (fun t -> if List.length t <> List.length vars then
            refuse "for" "(for ...): the pattern binds %d variable(s) but the domain yields %d" (List.length vars) (List.length t))
        tuples;
      ignore inside;
      List.concat_map (fun t -> walk_items ~inside:true (List.combine vars t @ env) (depth + 1) body) tuples
  | _ -> refuse "for" "malformed (for ...)"

let expand (source : Sexp.t) : (Sexp.t, refusal) result =
  try
    if is_for source then refuse "for" "(for ...) cannot be the whole source";
    let total = size_bound source in
    if total > max_generated then
      refuse "for" "the expansion would generate %d states, edges, gates and signals, above the bound %d" total max_generated;
    match source with
    | Sexp.List items -> Ok (Sexp.List (walk_items ~inside:false [] 0 items))
    | Sexp.Atom _ -> Ok source
  with Refuse r -> Error r
