(* Levels 0 and 1 of the machine-data surface (req/machine-data-surface-v1.md): the finite generator
   and the first-order schema.

   A pure function from a parsed source form to a parsed source form. It is a fold over the finite
   syntax of the source (a catamorphism, the free construction); it never unfolds. The forms it
   understands are

     (for ((x ITER) ...) FORM ...)      splice FORMs once per element; several bindings walk in lockstep
                                        and must have EQUAL size (nest `for` for a product)
       ITER = (range LO HI) | (set ATOM ...) | (val p) for a range or set parameter
     (val x)                            the value of a loop variable or schema parameter
     (add X K) (sub X K)                index arithmetic: X a (val x) or integer, K a literal
     (name PART ...) (text PART ...)    concatenation of atoms, strings and integers
     (schema NAME KIND (p ...) FORM ...)    define a first-order Reader arrow over a finite context
                                        (only in a machine source: in a config the word is ordinary data)
     (use NAME ARG ...)                 instantiate it; ARG is an atom, a (val x), a range or a set

   Everything else passes through untouched, so a source without these forms is returned unchanged.

   Totality and the non-Turing rule. Every iteration domain is a literal range or set (or a schema
   parameter bound to one), so how much a loop produces is known from the source alone. A schema
   body sees only its parameters, and `use` may name only a schema defined EARLIER in the file, as
   seen from the definition: the schema graph is a DAG, with no recursion, no function value (an
   argument is an atom, a range or a set, never a schema), no evaluator, and no I/O. Loop depth,
   instantiation depth, the number of iterations and the number of generated forms are bounded, and
   each bound is checked BEFORE the iteration or instantiation that would exceed it, so the work
   is bounded by the constants below. A loop variable or parameter is a Reader environment entry that
   exists only while expanding and is read only through `(val x)`: a bare atom is always a literal,
   so a variable can never collide with, or shadow, a declared name, and renaming every binder
   consistently never changes the output. *)

module Sexp = Sexplib0.Sexp

type refusal = { message : string; at : string }

exception Refuse of refusal

let refuse at fmt = Printf.ksprintf (fun message -> raise (Refuse { message; at })) fmt

let max_generated = 4095
let max_iterations = 16384
let max_depth = 3
let max_use_depth = 4

let is_digits s = s <> "" && String.length s <= 5 && String.for_all (fun c -> c >= '0' && c <= '9') s
let is_for = function Sexp.List (Sexp.Atom "for" :: _) -> true | _ -> false
let is_use = function Sexp.List (Sexp.Atom "use" :: _) -> true | _ -> false
let is_schema = function Sexp.List (Sexp.Atom "schema" :: _) -> true | _ -> false

let literal_int ~at s =
  if not (is_digits s) then refuse at "expected a non-negative integer literal of at most five digits, got %s" s;
  int_of_string s

type value = Scalar of string | Dom of Sexp.t
type schema = { kind : string; params : string list; body : Sexp.t list }

type state = {
  machine : bool;  (* schema and use are forms of a machine source only; elsewhere the words are ordinary data *)
  mutable defs : (string * schema) list;  (* the schemas defined so far, newest first *)
  mutable generated : int;
  mutable iterations : int;
}

let spend_iterations st ~at n =
  if st.iterations + n > max_iterations then
    refuse at "the expansion would run %d iterations, above the bound %d" (st.iterations + n) max_iterations;
  st.iterations <- st.iterations + n

let spend_forms st ~at n =
  if st.generated + n > max_generated then
    refuse at "the expansion would generate %d forms, above the bound %d" (st.generated + n) max_generated;
  st.generated <- st.generated + n

(* ---- the iteration domain: closed and finite, known from the source alone ---- *)

let resolve env = function
  | Sexp.List [ Sexp.Atom "val"; Sexp.Atom a ] -> (
      match List.assoc_opt a env with
      | Some (Dom d) -> d
      | Some (Scalar _) -> refuse a "%s is a scalar, not a range or a set" a
      | None -> refuse a "unbound variable %s" a)
  | d -> d

let domain env it =
  match resolve env it with
  | Sexp.List [ Sexp.Atom "range"; Sexp.Atom lo; Sexp.Atom hi ] ->
      let l = literal_int ~at:lo lo and h = literal_int ~at:hi hi in
      if l > h then refuse "range" "(range %d %d): the lower bound exceeds the upper bound" l h;
      if h - l + 1 > max_generated then refuse "range" "(range %d %d): larger than the expansion bound %d" l h max_generated;
      List.init (h - l + 1) (fun k -> string_of_int (l + k))
  | Sexp.List (Sexp.Atom "set" :: items) ->
      if List.length items > max_generated then refuse "set" "(set ...): larger than the expansion bound %d" max_generated;
      List.map (function Sexp.Atom a -> a | _ -> refuse "set" "(set ...): elements must be plain atoms or literals") items
  | _ -> refuse "for" "a binding's domain must be (range LO HI), (set ...) or (val p) naming one"

(* ---- evaluation inside a generator ---- *)

let atom_of ~at = function Sexp.Atom a -> a | Sexp.List _ -> refuse at "expected an atom, found a list"

let kind_of_form _st = function
  | Sexp.List (Sexp.Atom "use" :: Sexp.Atom kind :: _) -> kind   (* a use states the kind it generates, so the form is local *)
  | Sexp.List (Sexp.Atom h :: _) -> h
  | _ -> ""

let rec kinds st form =
  match form with
  | Sexp.List (Sexp.Atom "for" :: _ :: body) -> List.concat_map (kinds st) body
  | f -> [ kind_of_form st f ]

let rec eval st env depth ud form =
  match form with
  | Sexp.List [ Sexp.Atom "val"; Sexp.Atom a ] -> (
      match List.assoc_opt a env with
      | Some (Scalar v) -> Sexp.Atom v
      | Some (Dom _) -> refuse a "%s is a range or a set: it can only be iterated or passed on" a
      | None -> refuse a "unbound variable %s" a)
  | Sexp.List (Sexp.Atom "val" :: _) -> refuse "val" "malformed (val NAME)"
  | Sexp.Atom _ -> form
  | Sexp.List [ Sexp.Atom (("add" | "sub") as op); x; Sexp.Atom k ] ->
      let x = atom_of ~at:op (eval st env depth ud x) in
      let xv = literal_int ~at:op x and kv = literal_int ~at:k k in
      let r = if op = "add" then xv + kv else xv - kv in
      if r < 0 || r > max_generated then refuse op "(%s %s %s): the result %d is outside 0..%d" op x k r max_generated;
      Sexp.Atom (string_of_int r)
  | Sexp.List (Sexp.Atom (("name" | "text") as b) :: parts) ->
      if parts = [] then refuse b "(%s): at least one part is required" b;
      let strs = List.map (fun p -> atom_of ~at:b (eval st env depth ud p)) parts in
      if b = "name" && List.exists (fun s -> s = "" || String.exists (fun c -> c = ' ' || c = '\n' || c = '\t' || c = '(' || c = ')' || c = '"') s) strs
      then refuse b "(name ...): parts must be non-empty plain atoms";
      Sexp.Atom (String.concat "" strs)
  | Sexp.List items -> Sexp.List (walk_items st ~inside:true ~count:false env depth ud items)

and walk_items st ~inside ~count env depth ud items =
  List.concat_map
    (fun item ->
      if is_for item then expand_for st env depth ud item
      else if st.machine && is_use item then expand_use st env depth ud item
      else if st.machine && is_schema item then begin
        if inside then refuse "schema" "(schema ...) is only valid outside a generator and outside a schema";
        define st item;
        []
      end
      else if inside then (if count then spend_forms st ~at:"for" 1; [ eval st env depth ud item ])
      else
        match item with
        | Sexp.List xs -> [ Sexp.List (walk_items st ~inside:false ~count:false env depth ud xs) ]
        | Sexp.Atom _ -> [ item ])
    items

and expand_for st env depth ud form =
  match form with
  | Sexp.List (Sexp.Atom "for" :: Sexp.List bindings :: body) ->
      if depth + 1 > max_depth then refuse "for" "(for ...): nested deeper than %d" max_depth;
      if bindings = [] then refuse "for" "(for (...) ...): at least one binding is required";
      let bound =
        List.map
          (function
            | Sexp.List [ Sexp.Atom v; it ] when v <> "" -> (v, it)
            | _ -> refuse "for" "(for ((NAME ITER) ...) ...): each binding is a name and a domain")
          bindings
      in
      let names = List.map fst bound in
      List.iteri
        (fun i v ->
          if List.mem_assoc v env then refuse v "variable %s shadows an enclosing variable" v;
          if List.exists (fun w -> w = v) (List.filteri (fun j _ -> j < i) names) then refuse v "variable %s is bound twice" v)
        names;
      (match List.sort_uniq compare (List.concat_map (kinds st) body) with
       | [ _ ] -> ()
       | _ -> refuse "for" "(for ...): a generator must splice forms of one kind, so the layout order stays well defined");
      let columns = List.map (fun (_, it) -> domain env it) bound in
      let n = List.length (List.hd columns) in
      if List.exists (fun c -> List.length c <> n) columns then
        refuse "for" "(for ...): the bindings walk in lockstep but their domains have different sizes (%s)"
          (String.concat ", " (List.map (fun c -> string_of_int (List.length c)) columns));
      spend_iterations st ~at:"for" n;
      List.concat_map
        (fun k ->
          let env' = List.map2 (fun v col -> (v, Scalar (List.nth col k))) names columns @ env in
          walk_items st ~inside:true ~count:true env' (depth + 1) ud body)
        (List.init n (fun k -> k))
  | _ -> refuse "for" "malformed (for ((NAME ITER) ...) FORM ...)"

and define st = function
  | Sexp.List (Sexp.Atom "schema" :: Sexp.Atom name :: Sexp.Atom kind :: Sexp.List params :: body) ->
      if name = "" then refuse name "schema name must be a plain atom";
      if List.mem_assoc name st.defs then refuse name "schema %s is defined twice" name;
      let params = List.map (atom_of ~at:name) params in
      List.iteri
        (fun i p ->
          if p = "" then refuse name "schema parameter names must be plain atoms";
          if List.exists (fun q -> q = p) (List.filteri (fun j _ -> j < i) params) then refuse p "schema parameter %s is repeated" p)
        params;
      (* the body may name only schemas defined before it, and it generates exactly one kind *)
      let rec used = function
        | Sexp.List (Sexp.Atom "use" :: Sexp.Atom _ :: Sexp.Atom n :: _) ->
            if not (List.mem_assoc n st.defs) then refuse n "schema %s uses %s, which is not defined earlier in the file" name n
        | Sexp.List xs -> List.iter used xs
        | Sexp.Atom _ -> ()
      in
      List.iter used body;
      (match List.sort_uniq compare (List.concat_map (kinds st) body) with
       | [ k ] when k = kind -> ()
       | _ -> refuse name "schema %s declares kind %s but its body does not generate exactly that one kind" name kind);
      st.defs <- (name, { kind; params; body }) :: st.defs
  | Sexp.List (Sexp.Atom "schema" :: _) -> refuse "schema" "malformed (schema NAME KIND (p ...) FORM ...)"
  | _ -> refuse "schema" "malformed (schema ...)"

and expand_use st env depth ud form =
  match form with
  | Sexp.List (Sexp.Atom "use" :: Sexp.Atom kind :: Sexp.Atom name :: args) ->
      if ud + 1 > max_use_depth then refuse "use" "(use ...): instantiation nested deeper than %d" max_use_depth;
      let schema =
        match List.assoc_opt name st.defs with
        | Some s -> s
        | None -> refuse name "(use %s ...): no such schema defined earlier in the file" name
      in
      if schema.kind <> kind then
        refuse name "(use %s %s ...): the schema generates %s, not %s" kind name schema.kind kind;
      if List.length args <> List.length schema.params then
        refuse name "(use %s ...): %d argument(s) given, %d expected" name (List.length args) (List.length schema.params);
      let value arg =
        match arg with
        | Sexp.List [ Sexp.Atom "val"; Sexp.Atom a ] -> (
            match List.assoc_opt a env with
            | Some v -> v
            | None -> refuse a "unbound variable %s" a)
        | Sexp.List (Sexp.Atom ("range" | "set") :: _) as d -> ignore (domain env d); Dom d
        | other -> (
            match eval st env depth ud other with
            | Sexp.Atom v -> Scalar v
            | _ -> refuse name "(use %s ...): an argument is an atom, a (val x), a range or a set" name)
      in
      let env' = List.map2 (fun p a -> (p, value a)) schema.params args in
      (* the body names only schemas defined before it (checked at its definition), so the graph is a DAG *)
      walk_items st ~inside:true ~count:true env' 0 (ud + 1) schema.body
  | _ -> refuse "use" "malformed (use KIND NAME ARG ...)"

let expand (source : Sexp.t) : (Sexp.t, refusal) result =
  try
    let machine = match source with Sexp.List (Sexp.Atom "machine" :: _) -> true | _ -> false in
    if is_for source || (machine && (is_use source || is_schema source)) then
      refuse "for" "a generator, a schema or a use cannot be the whole source";
    let st = { machine; defs = []; generated = 0; iterations = 0 } in
    match source with
    | Sexp.List items -> Ok (Sexp.List (walk_items st ~inside:false ~count:false [] 0 0 items))
    | Sexp.Atom _ -> Ok source
  with Refuse r -> Error r
