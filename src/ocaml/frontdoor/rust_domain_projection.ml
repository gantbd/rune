(* rust-domain-v1: pure projection of one domain IR to one Rust module.

   An OCaml translation of the retired Smith domain-rust rail (slices 1a and 1b): the same
   closed algebra, the same resolver, call-graph check, and bidirectional type
   checker, and the same canonical codec law. No I/O or external generator; the same
   IR bytes always yield the same module bytes. Constructs outside the slice refuse
   Unsupported_construct and are never dropped. *)

module Sexp = Sexplib0.Sexp
module P = Rust_machine_projection

let refuse = P.refuse
let target_id = "rust-domain-v1"
let generator = "rune weave rust-domain-v1"
let max_declarations = 1024
let max_functions = 256
let max_ports = 64
let max_fields = 256
let max_variants = 1024

(* ---------- AST ---------- *)

type ty =
  | U8 | U16 | U32 | U64 | Bool | Unit
  | Named of string
  | Option of ty
  | Result of ty * ty
  | Array of ty * int
  | Pair of ty * ty
  | Effect of string
  | BSeq of ty * int
  | BSet of ty * int
  | BMap of ty * ty * int

type field = { name : string; ty : ty }
type cvalue = CU64 of string | CBytes of string
type decl =
  | Newtype of string * ty
  | Fixed of string * int
  | Record of string * field list
  | Enum of string * (string * ty option) list
  | Constant of string * ty * cvalue
type pmethod = { mname : string; margs : field list }
type port = { pname : string; methods : pmethod list }

type expr =
  | Arg of string | Bool_ of bool | U64_ of string
  | Int_ of ty * string                      (* u8 | u16 | u32 literal *)
  | Arith of string * expr * expr            (* wrapping_add | wrapping_sub | wrapping_mul *)
  | Bitop of string * expr * expr            (* & | | ^ *)
  | Bitnot of expr
  | Shift of string * expr * int             (* shl | shr | rotl | rotr by a constant *)
  | Cast of ty * expr                        (* integer to integer, as in Rust `as` *)
  | Construct of string * (string * expr) list
  | Get of expr * string
  | Variant of string * string * expr option
  | Newtype_ of string * expr
  | Constant_ of string
  | Pair_ of expr * expr | First of expr | Second of expr
  | Eq of expr * expr | And of expr list | Or of expr list | Not of expr
  | Checked of string * expr * expr          (* checked_add | checked_sub *)
  | Order of string * expr * expr            (* < <= > >= *)
  | If of expr * expr * expr
  | Let of string * expr * expr
  | Match of expr * (string * string option * expr) list
  | Call of string * expr list
  | Call_method of string * string * expr list
  | Request of string * string * expr list
  | Some_ of expr | None_ | Ok_ of expr | Err_ of expr
  | Empty
  | Seq_push of expr * expr
  | Seq_get of expr * expr                   (* the item at a u64 index, or None *)
  | Set_insert of expr * expr
  | Set_remove of expr * expr
  | Map_insert of expr * expr * expr
  | Map_get of expr * expr
  | Map_remove of expr * expr
  | Contains of expr * expr
  | Len of expr
  | Fold of expr * string * expr * string * expr  (* collection acc init item body *)

type func = { owner : string option; fname : string; args : field list; returns : ty; body : expr }
type codec = { cty : ty; encode : string; decode : string }
type domain = {
  dname : string; module_name : string; decls : decl list; ports : port list;
  funcs : func list; codecs : codec list;
}

(* ---------- identifiers ---------- *)

let is_letter c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
let is_digit c = c >= '0' && c <= '9'

let ident text =
  let n = String.length text in
  if n < 1 || n > 64 || not (is_letter text.[0])
     || not (String.for_all (fun c -> is_letter c || is_digit c || c = '_') text)
     || List.mem text P.rust_keywords || text = "Self"
  then refuse P.Name_invalid;
  text

let atom = function Sexp.Atom a -> a | Sexp.List _ -> refuse P.Ir_invalid

(* ---------- parsing ---------- *)

let digits_u64 text =
  let n = String.length text in
  if n = 0 || n > 20 || not (String.for_all is_digit text) then refuse P.Ir_invalid;
  if n = 20 && String.compare text "18446744073709551615" > 0 then refuse P.Ir_invalid;
  text

let positive_bound text limit =
  match int_of_string_opt text with
  | Some n when n > 0 && n <= limit -> n
  | _ -> refuse P.Ir_invalid

let rec parse_ty = function
  | Sexp.Atom "u8" -> U8 | Sexp.Atom "u16" -> U16 | Sexp.Atom "u32" -> U32
  | Sexp.Atom "u64" -> U64 | Sexp.Atom "bool" -> Bool | Sexp.Atom "unit" -> Unit
  | Sexp.Atom "ByteChunkMaterializeResultV4" -> refuse P.Unsupported_construct
  | Sexp.Atom name -> Named (ident name)
  | Sexp.List [ Sexp.Atom "option"; inner ] -> Option (parse_ty inner)
  | Sexp.List [ Sexp.Atom "result"; ok; err ] -> Result (parse_ty ok, parse_ty err)
  | Sexp.List [ Sexp.Atom "pair"; a; b ] -> Pair (parse_ty a, parse_ty b)
  | Sexp.List [ Sexp.Atom "effect-request"; Sexp.Atom port ] -> Effect (ident port)
  | Sexp.List [ Sexp.Atom "array"; inner; Sexp.Atom bound ] ->
      (match parse_ty inner with
       | U8 -> Array (U8, positive_bound bound 1_048_576)
       | _ -> refuse P.Unsupported_construct)
  | Sexp.List [ Sexp.Atom "bounded-seq"; inner; Sexp.Atom bound ] ->
      BSeq (parse_ty inner, positive_bound bound 65_536)
  | Sexp.List [ Sexp.Atom "bounded-set"; inner; Sexp.Atom bound ] ->
      BSet (parse_ty inner, positive_bound bound 65_536)
  | Sexp.List [ Sexp.Atom "bounded-map"; key; value; Sexp.Atom bound ] ->
      BMap (parse_ty key, parse_ty value, positive_bound bound 65_536)
  | Sexp.List _ -> refuse P.Ir_invalid

let parse_field head = function
  | Sexp.List [ Sexp.Atom h; Sexp.Atom name; ty ] when String.equal h head ->
      { name = ident name; ty = parse_ty ty }
  | _ -> refuse P.Ir_invalid

let rec parse_expr = function
  | Sexp.List [ Sexp.Atom "arg"; Sexp.Atom n ] -> Arg (ident n)
  | Sexp.List [ Sexp.Atom "bool"; Sexp.Atom "true" ] -> Bool_ true
  | Sexp.List [ Sexp.Atom "bool"; Sexp.Atom "false" ] -> Bool_ false
  | Sexp.List [ Sexp.Atom "u64"; Sexp.Atom v ] -> U64_ (digits_u64 v)
  | Sexp.List [ Sexp.Atom ("u8" | "u16" | "u32" as t); Sexp.Atom v ] ->
      let ty, bits = (match t with "u8" -> (U8, 8) | "u16" -> (U16, 16) | _ -> (U32, 32)) in
      let text = digits_u64 v in
      if String.length text > 10
         || Int64.compare (Int64.of_string ("0u" ^ text)) (Int64.sub (Int64.shift_left 1L bits) 1L) > 0
      then refuse P.Ir_invalid;
      Int_ (ty, text)
  | Sexp.List [ Sexp.Atom ("wrap-add" | "wrap-sub" | "wrap-mul" as op); a; b ] ->
      Arith ((match op with "wrap-add" -> "wrapping_add" | "wrap-sub" -> "wrapping_sub" | _ -> "wrapping_mul"),
             parse_expr a, parse_expr b)
  | Sexp.List [ Sexp.Atom ("bit-and" | "bit-or" | "bit-xor" as op); a; b ] ->
      Bitop ((match op with "bit-and" -> "&" | "bit-or" -> "|" | _ -> "^"), parse_expr a, parse_expr b)
  | Sexp.List [ Sexp.Atom "bit-not"; a ] -> Bitnot (parse_expr a)
  | Sexp.List [ Sexp.Atom ("shl" | "shr" | "rotl" | "rotr" as op); a; Sexp.Atom n ] ->
      if n = "" || String.length n > 2 || not (String.for_all is_digit n) then refuse P.Ir_invalid;
      Shift (op, parse_expr a, int_of_string n)
  | Sexp.List [ Sexp.Atom "cast"; t; a ] -> Cast (parse_ty t, parse_expr a)
  | Sexp.List (Sexp.Atom "construct" :: Sexp.Atom name :: fields) when fields <> [] ->
      Construct (ident name,
        List.map
          (function
            | Sexp.List [ Sexp.Atom "field"; Sexp.Atom n; e ] -> (ident n, parse_expr e)
            | _ -> refuse P.Ir_invalid)
          fields)
  | Sexp.List [ Sexp.Atom "get"; e; Sexp.Atom f ] -> Get (parse_expr e, ident f)
  | Sexp.List [ Sexp.Atom "variant"; Sexp.Atom t; Sexp.Atom v ] -> Variant (ident t, ident v, None)
  | Sexp.List [ Sexp.Atom "variant"; Sexp.Atom t; Sexp.Atom v; e ] ->
      Variant (ident t, ident v, Some (parse_expr e))
  | Sexp.List [ Sexp.Atom "newtype"; Sexp.Atom t; e ] -> Newtype_ (ident t, parse_expr e)
  | Sexp.List [ Sexp.Atom "constant"; Sexp.Atom n ] -> Constant_ (ident n)
  | Sexp.List [ Sexp.Atom "pair"; a; b ] -> Pair_ (parse_expr a, parse_expr b)
  | Sexp.List [ Sexp.Atom "first"; e ] -> First (parse_expr e)
  | Sexp.List [ Sexp.Atom "second"; e ] -> Second (parse_expr e)
  | Sexp.List [ Sexp.Atom "eq"; a; b ] -> Eq (parse_expr a, parse_expr b)
  | Sexp.List (Sexp.Atom "and" :: es) when es <> [] -> And (List.map parse_expr es)
  | Sexp.List (Sexp.Atom "or" :: es) when es <> [] -> Or (List.map parse_expr es)
  | Sexp.List [ Sexp.Atom "not"; e ] -> Not (parse_expr e)
  | Sexp.List [ Sexp.Atom "checked-add"; a; b ] -> Checked ("checked_add", parse_expr a, parse_expr b)
  | Sexp.List [ Sexp.Atom "checked-sub"; a; b ] -> Checked ("checked_sub", parse_expr a, parse_expr b)
  | Sexp.List [ Sexp.Atom ("lt" | "le" | "gt" | "ge" as op); a; b ] ->
      let sym = match op with "lt" -> "<" | "le" -> "<=" | "gt" -> ">" | _ -> ">=" in
      Order (sym, parse_expr a, parse_expr b)
  | Sexp.List [ Sexp.Atom "if"; c; y; n ] -> If (parse_expr c, parse_expr y, parse_expr n)
  | Sexp.List [ Sexp.Atom "let"; Sexp.List [ Sexp.Atom "bind"; Sexp.Atom n; v ]; body ] ->
      Let (ident n, parse_expr v, parse_expr body)
  | Sexp.List (Sexp.Atom "match" :: scrutinee :: cases) when cases <> [] ->
      Match (parse_expr scrutinee,
        List.map
          (function
            | Sexp.List [ Sexp.Atom "case"; Sexp.Atom tag; body ] -> (tag, None, parse_expr body)
            | Sexp.List [ Sexp.Atom "case"; Sexp.Atom tag; Sexp.List [ Sexp.Atom "bind"; Sexp.Atom b ]; body ] ->
                (tag, Some (ident b), parse_expr body)
            | _ -> refuse P.Ir_invalid)
          cases)
  | Sexp.List (Sexp.Atom "call" :: Sexp.Atom n :: args) -> Call (ident n, List.map parse_expr args)
  | Sexp.List (Sexp.Atom "call-method" :: Sexp.Atom o :: Sexp.Atom n :: args) ->
      Call_method (ident o, ident n, List.map parse_expr args)
  | Sexp.List (Sexp.Atom "request" :: Sexp.Atom p :: Sexp.Atom m :: args) ->
      Request (ident p, ident m, List.map parse_expr args)
  | Sexp.List [ Sexp.Atom "some"; e ] -> Some_ (parse_expr e)
  | Sexp.List [ Sexp.Atom "none" ] -> None_
  | Sexp.List [ Sexp.Atom "ok"; e ] -> Ok_ (parse_expr e)
  | Sexp.List [ Sexp.Atom "err"; e ] -> Err_ (parse_expr e)
  | Sexp.List [ Sexp.Atom "empty" ] -> Empty
  | Sexp.List [ Sexp.Atom "seq-push"; c; v ] -> Seq_push (parse_expr c, parse_expr v)
  | Sexp.List [ Sexp.Atom "seq-get"; c; i ] -> Seq_get (parse_expr c, parse_expr i)
  | Sexp.List [ Sexp.Atom "set-insert"; c; v ] -> Set_insert (parse_expr c, parse_expr v)
  | Sexp.List [ Sexp.Atom "set-remove"; c; v ] -> Set_remove (parse_expr c, parse_expr v)
  | Sexp.List [ Sexp.Atom "map-insert"; c; k; v ] -> Map_insert (parse_expr c, parse_expr k, parse_expr v)
  | Sexp.List [ Sexp.Atom "map-get"; c; k ] -> Map_get (parse_expr c, parse_expr k)
  | Sexp.List [ Sexp.Atom "map-remove"; c; k ] -> Map_remove (parse_expr c, parse_expr k)
  | Sexp.List [ Sexp.Atom "contains"; c; v ] -> Contains (parse_expr c, parse_expr v)
  | Sexp.List [ Sexp.Atom "len"; c ] -> Len (parse_expr c)
  | Sexp.List
      [ Sexp.Atom "fold"; c; Sexp.List [ Sexp.Atom "acc"; Sexp.Atom acc; init ];
        Sexp.List [ Sexp.Atom "item"; Sexp.Atom item ]; body ] ->
      Fold (parse_expr c, ident acc, parse_expr init, ident item, parse_expr body)
  | Sexp.List (Sexp.Atom ("domain-expr" | "byte-chunk-materialize-v4") :: _) ->
      (* The byte-chunk intrinsic belongs to the neutral route (weave --profile
         byte-chunk-materialize-v4), not to the Rust projection fork. *)
      refuse P.Unsupported_construct
  | _ -> refuse P.Ir_invalid

let clause name items =
  List.find_map
    (function Sexp.List (Sexp.Atom h :: rest) when String.equal h name -> Some rest | _ -> None)
    items

let parse_decl = function
  | Sexp.List [ Sexp.Atom "newtype"; Sexp.Atom n; t ] -> Newtype (ident n, parse_ty t)
  | Sexp.List [ Sexp.Atom "fixed-bytes"; Sexp.Atom n; Sexp.Atom w ] ->
      Fixed (ident n, positive_bound w 1_048_576)
  | Sexp.List (Sexp.Atom "record" :: Sexp.Atom n :: fields) when fields <> [] ->
      if List.length fields > max_fields then refuse P.Bound_exceeded;
      Record (ident n, List.map (parse_field "field") fields)
  | Sexp.List (Sexp.Atom "enum" :: Sexp.Atom n :: variants) when variants <> [] ->
      if List.length variants > max_variants then refuse P.Bound_exceeded;
      Enum (ident n,
        List.map
          (function
            | Sexp.List [ Sexp.Atom "variant"; Sexp.Atom v ] -> (ident v, None)
            | Sexp.List [ Sexp.Atom "variant"; Sexp.Atom v; t ] -> (ident v, Some (parse_ty t))
            | _ -> refuse P.Ir_invalid)
          variants)
  | Sexp.List [ Sexp.Atom "constant"; Sexp.Atom n; t; Sexp.List [ Sexp.Atom "u64"; Sexp.Atom v ] ] ->
      Constant (ident n, parse_ty t, CU64 (digits_u64 v))
  | Sexp.List [ Sexp.Atom "constant"; Sexp.Atom n; t; Sexp.List [ Sexp.Atom "bytes"; Sexp.Atom v ] ] ->
      Constant (ident n, parse_ty t, CBytes v)
  | _ -> refuse P.Ir_invalid

let parse_port = function
  | Sexp.List (Sexp.Atom "port" :: Sexp.Atom n :: methods) when methods <> [] ->
      { pname = ident n;
        methods =
          List.map
            (function
              | Sexp.List
                  [ Sexp.Atom "method"; Sexp.Atom m; Sexp.List (Sexp.Atom "args" :: args);
                    Sexp.List [ Sexp.Atom "returns"; _ ] ] ->
                  { mname = ident m; margs = List.map (parse_field "arg") args }
              | _ -> refuse P.Ir_invalid)
            methods }
  | _ -> refuse P.Ir_invalid

let parse_function = function
  | Sexp.List
      [ Sexp.Atom "function"; Sexp.Atom n; Sexp.List (Sexp.Atom "args" :: args);
        Sexp.List [ Sexp.Atom "returns"; r ]; Sexp.List [ Sexp.Atom "body"; body ] ] ->
      { owner = None; fname = ident n; args = List.map (parse_field "arg") args;
        returns = parse_ty r; body = parse_expr body }
  | Sexp.List
      [ Sexp.Atom "method"; Sexp.Atom o; Sexp.Atom n; Sexp.List (Sexp.Atom "args" :: args);
        Sexp.List [ Sexp.Atom "returns"; r ]; Sexp.List [ Sexp.Atom "body"; body ] ] ->
      { owner = Some (ident o); fname = ident n; args = List.map (parse_field "arg") args;
        returns = parse_ty r; body = parse_expr body }
  | _ -> refuse P.Ir_invalid

let parse_codec = function
  | Sexp.List
      [ Sexp.Atom "codec"; t; Sexp.List [ Sexp.Atom "encode"; Sexp.Atom e ];
        Sexp.List [ Sexp.Atom "decode"; Sexp.Atom d ] ] ->
      { cty = parse_ty t; encode = ident e; decode = ident d }
  | _ -> refuse P.Ir_invalid

let parse = function
  | Sexp.List (Sexp.Atom "domain" :: Sexp.Atom name :: items) ->
      let module_name =
        match clause "module" items with
        | Some [ Sexp.Atom m ] -> m
        | _ -> refuse P.Ir_invalid
      in
      if module_name <> String.lowercase_ascii module_name then refuse P.Name_invalid;
      let section n f = match clause n items with Some xs -> List.map f xs | None -> [] in
      { dname = ident name; module_name = ident module_name;
        decls = section "types" parse_decl; ports = section "ports" parse_port;
        funcs = section "functions" parse_function; codecs = section "codecs" parse_codec }
  | _ -> refuse P.Ir_invalid

(* ---------- resolution ---------- *)

let decl_name = function
  | Newtype (n, _) | Fixed (n, _) | Record (n, _) | Enum (n, _) | Constant (n, _, _) -> n

let unique what items =
  if List.length (List.sort_uniq String.compare items) <> List.length items then
    refuse (if what = `Name then P.Name_collision else P.Ir_invalid)

let rec type_refs names ports = function
  | Named n -> if not (List.mem n names) then refuse P.Ir_invalid
  | Option t -> type_refs names ports t
  | Result (a, b) | Pair (a, b) -> type_refs names ports a; type_refs names ports b
  | Array (t, _) | BSeq (t, _) | BSet (t, _) -> type_refs names ports t
  | BMap (k, v, _) -> type_refs names ports k; type_refs names ports v
  | Effect p -> if not (List.mem p ports) then refuse P.Ir_invalid
  | U8 | U16 | U32 | U64 | Bool | Unit -> ()

let function_key f = match f.owner with None -> f.fname | Some o -> o ^ "::" ^ f.fname

(* Direct children of an expression. *)
let children = function
  | Arg _ | Bool_ _ | U64_ _ | Int_ _ | Constant_ _ | None_ | Empty -> []
  | Construct (_, fs) -> List.map snd fs
  | Get (e, _) | Newtype_ (_, e) | First e | Second e | Not e | Some_ e | Ok_ e | Err_ e | Len e
  | Bitnot e | Shift (_, e, _) | Cast (_, e) -> [ e ]
  | Variant (_, _, e) -> Option.to_list e
  | Pair_ (a, b) | Eq (a, b) | Checked (_, a, b) | Order (_, a, b) | Let (_, a, b) | Arith (_, a, b) | Bitop (_, a, b)
  | Seq_push (a, b) | Seq_get (a, b) | Set_insert (a, b) | Set_remove (a, b) | Map_get (a, b)
  | Map_remove (a, b) | Contains (a, b) -> [ a; b ]
  | Map_insert (a, b, c) | If (a, b, c) -> [ a; b; c ]
  | And es | Or es -> es
  | Match (s, cases) -> s :: List.map (fun (_, _, b) -> b) cases
  | Call (_, args) | Call_method (_, _, args) | Request (_, _, args) -> args
  | Fold (c, _, init, _, body) -> [ c; init; body ]


let validate d =
  if List.length d.decls > max_declarations then refuse P.Bound_exceeded;
  if List.length d.funcs > max_functions || List.length d.ports > max_ports then
    refuse P.Bound_exceeded;
  let type_names =
    List.filter_map (function Constant _ -> None | x -> Some (decl_name x)) d.decls in
  let port_names = List.map (fun p -> p.pname) d.ports in
  unique `Name
    (List.map decl_name d.decls @ port_names
     @ List.filter_map (fun f -> if f.owner = None then Some f.fname else None) d.funcs
     @ List.concat_map (fun c -> [ c.encode; c.decode ]) d.codecs);
  unique `Name (List.map function_key d.funcs);
  let refs = type_refs type_names port_names in
  List.iter
    (function
      | Newtype (_, t) -> refs t
      | Fixed _ -> ()
      | Record (_, fs) ->
          unique `Ir (List.map (fun f -> f.name) fs); List.iter (fun f -> refs f.ty) fs
      | Enum (_, vs) ->
          unique `Ir (List.map fst vs); List.iter (fun (_, t) -> Option.iter refs t) vs
      | Constant (_, t, v) ->
          refs t;
          (match (t, v) with
           | U64, CU64 _ -> ()
           | Array (U8, n), CBytes b when String.length b = n -> ()
           | _ -> refuse P.Ir_invalid))
    d.decls;
  List.iter
    (fun p ->
      unique `Name (List.map (fun m -> P.variant_name m.mname) p.methods);
      List.iter
        (fun m ->
          unique `Ir (List.map (fun f -> f.name) m.margs);
          List.iter (fun f -> refs f.ty) m.margs)
        p.methods)
    d.ports;
  List.iter
    (fun f ->
      Option.iter (fun o -> if not (List.mem o type_names) then refuse P.Ir_invalid) f.owner;
      unique `Ir (List.map (fun a -> a.name) f.args);
      List.iter (fun a -> refs a.ty) f.args;
      refs f.returns)
    d.funcs;
  List.iter (fun c -> refs c.cty) d.codecs

(* Pure functions may not recurse, directly or through other functions. *)
let check_call_graph d =
  let rec calls acc = function
    | Call (n, args) -> List.fold_left calls (n :: acc) args
    | Call_method (o, n, args) -> List.fold_left calls ((o ^ "::" ^ n) :: acc) args
    | Arg _ | Bool_ _ | U64_ _ | Int_ _ | Constant_ _ | None_ | Empty -> acc
    | Construct (_, fs) -> List.fold_left (fun a (_, e) -> calls a e) acc fs
    | Get (e, _) | Newtype_ (_, e) | First e | Second e | Not e | Some_ e | Ok_ e | Err_ e | Len e
    | Bitnot e | Shift (_, e, _) | Cast (_, e) -> calls acc e
    | Variant (_, _, e) -> (match e with Some e -> calls acc e | None -> acc)
    | Pair_ (a, b) | Eq (a, b) | Checked (_, a, b) | Order (_, a, b) | Let (_, a, b) | Arith (_, a, b) | Bitop (_, a, b)
    | Seq_push (a, b) | Seq_get (a, b) | Set_insert (a, b) | Set_remove (a, b) | Map_get (a, b)
    | Map_remove (a, b) | Contains (a, b) -> calls (calls acc a) b
    | Map_insert (a, b, c) -> calls (calls (calls acc a) b) c
    | Fold (c, _, init, _, body) -> calls (calls (calls acc c) init) body
    | And es | Or es -> List.fold_left calls acc es
    | If (c, y, n) -> calls (calls (calls acc c) y) n
    | Match (s, cases) -> List.fold_left (fun a (_, _, b) -> calls a b) (calls acc s) cases
    | Request (_, _, args) -> List.fold_left calls acc args
  in
  let graph = List.map (fun f -> (function_key f, calls [] f.body)) d.funcs in
  let rec visit stack key =
    if List.mem key stack then refuse P.Recursive_call;
    match List.assoc_opt key graph with
    | None -> ()
    | Some targets -> List.iter (visit (key :: stack)) targets
  in
  List.iter (fun (key, _) -> visit [] key) graph

(* ---------- type checking (bidirectional, translated from Smith) ---------- *)

let find_record d name =
  List.find_map (function Record (n, fs) when n = name -> Some fs | _ -> None) d.decls
let find_enum d name =
  List.find_map (function Enum (n, vs) when n = name -> Some vs | _ -> None) d.decls
let find_newtype d name =
  List.find_map (function Newtype (n, t) when n = name -> Some t | _ -> None) d.decls
let find_constant d name =
  List.find_map (function Constant (n, t, _) when n = name -> Some t | _ -> None) d.decls
let find_function d owner name =
  List.find_opt (fun f -> f.owner = owner && f.fname = name) d.funcs

let is_int = function U8 | U16 | U32 | U64 -> true | _ -> false
let int_bits = function U8 -> 8 | U16 -> 16 | U32 -> 32 | _ -> 64

let bind env name t =
  if List.mem_assoc name env then refuse P.Type_mismatch; (name, t) :: env

let rec check d env expected e =
  let actual =
    match e with
    | Some_ x ->
        (match expected with Option inner -> check d env inner x; expected | _ -> refuse P.Type_mismatch)
    | None_ -> (match expected with Option _ -> expected | _ -> refuse P.Type_mismatch)
    | Empty ->
        (match expected with BSeq _ | BSet _ | BMap _ -> expected | _ -> refuse P.Type_mismatch)
    | Ok_ x ->
        (match expected with Result (ok, _) -> check d env ok x; expected | _ -> refuse P.Type_mismatch)
    | Err_ x ->
        (match expected with Result (_, err) -> check d env err x; expected | _ -> refuse P.Type_mismatch)
    | If (c, y, n) -> check d env Bool c; check d env expected y; check d env expected n; expected
    | Let (name, v, body) ->
        let vt = infer d env v in
        check d (bind env name vt) expected body; expected
    | Match (scrutinee, cases) ->
        let st = infer d env scrutinee in
        let expected_cases =
          match st with
          | Option inner -> [ ("None", None); ("Some", Some inner) ]
          | Result (ok, err) -> [ ("Ok", Some ok); ("Err", Some err) ]
          | _ -> refuse P.Unsupported_construct
        in
        let tags = List.map (fun (t, _, _) -> t) cases in
        if List.length (List.sort_uniq String.compare tags) <> List.length tags
           || List.sort String.compare tags
              <> List.sort String.compare (List.map fst expected_cases)
        then refuse P.Type_mismatch;
        List.iter
          (fun (tag, binder, body) ->
            let payload = List.assoc tag expected_cases in
            (match (payload, binder) with
             | Some _, Some _ | None, None -> ()
             | _ -> refuse P.Type_mismatch);
            let env' = match (binder, payload) with Some n, Some t -> bind env n t | _ -> env in
            check d env' expected body)
          cases;
        expected
    | Construct (name, fields) ->
        let declared = match find_record d name with Some fs -> fs | None -> refuse P.Ir_invalid in
        List.iter
          (fun (f : field) ->
            match List.assoc_opt f.name fields with
            | Some value -> check d env f.ty value
            | None -> refuse P.Ir_invalid)
          declared;
        if List.length fields <> List.length declared then refuse P.Ir_invalid;
        Named name
    | Variant (name, variant, payload) ->
        let vs = match find_enum d name with Some vs -> vs | None -> refuse P.Ir_invalid in
        let pt = match List.assoc_opt variant vs with Some t -> t | None -> refuse P.Ir_invalid in
        (match (pt, payload) with
         | Some t, Some e -> check d env t e
         | None, None -> ()
         | _ -> refuse P.Type_mismatch);
        Named name
    | Newtype_ (name, v) ->
        let inner = match find_newtype d name with Some t -> t | None -> refuse P.Ir_invalid in
        check d env inner v; Named name
    | _ -> infer d env e
  in
  if actual <> expected then refuse P.Type_mismatch

and infer d env e =
  match e with
  | Arg n -> (match List.assoc_opt n env with Some t -> t | None -> refuse P.Ir_invalid)
  | Bool_ _ -> Bool
  | U64_ _ -> U64
  | Int_ (t, _) -> t
  | Arith (_, a, b) | Bitop (_, a, b) ->
      let t = infer d env a in
      if not (is_int t) then refuse P.Type_mismatch;
      check d env t b; t
  | Bitnot a -> let t = infer d env a in if not (is_int t) then refuse P.Type_mismatch; t
  | Shift (_, a, n) ->
      let t = infer d env a in
      if not (is_int t) || n >= int_bits t then refuse P.Type_mismatch;
      t
  | Cast (t, a) ->
      if not (is_int t) || not (is_int (infer d env a)) then refuse P.Type_mismatch;
      t
  | Construct (n, _) | Variant (n, _, _) | Newtype_ (n, _) -> check d env (Named n) e; Named n
  | Constant_ n -> (match find_constant d n with Some t -> t | None -> refuse P.Ir_invalid)
  | Pair_ (a, b) -> Pair (infer d env a, infer d env b)
  | First p -> (match infer d env p with Pair (a, _) -> a | _ -> refuse P.Type_mismatch)
  | Second p -> (match infer d env p with Pair (_, b) -> b | _ -> refuse P.Type_mismatch)
  | Eq (a, b) -> check d env (infer d env a) b; Bool
  | And es | Or es -> List.iter (check d env Bool) es; Bool
  | Not x -> check d env Bool x; Bool
  | Checked (_, a, b) -> check d env U64 a; check d env U64 b; Option U64
  | Order (_, a, b) ->
      let t = infer d env a in
      if not (is_int t) then refuse P.Type_mismatch;
      check d env t b; Bool
  | Get (base, f) ->
      (match infer d env base with
       | Named n ->
           (match find_record d n with
            | Some fs ->
                (match List.find_opt (fun (x : field) -> x.name = f) fs with
                 | Some x -> x.ty
                 | None -> refuse P.Ir_invalid)
            | None -> refuse P.Type_mismatch)
       | _ -> refuse P.Type_mismatch)
  | Some_ x -> Option (infer d env x)
  | If (c, y, n) -> check d env Bool c; let t = infer d env y in check d env t n; t
  | Let (name, v, body) -> let vt = infer d env v in infer d (bind env name vt) body
  | Match (_, (_, _, first) :: _) ->
      (* Smith infers from the first case body (extended with its binder), then checks all. *)
      let t = infer_case d env e first in check d env t e; t
  | Call (name, args) -> call_type d env (find_function d None name) args
  | Call_method (o, name, args) -> call_type d env (find_function d (Some o) name) args
  | Request (port, meth, args) ->
      let m =
        match List.find_opt (fun p -> p.pname = port) d.ports with
        | Some p -> (match List.find_opt (fun m -> m.mname = meth) p.methods with
                     | Some m -> m | None -> refuse P.Ir_invalid)
        | None -> refuse P.Ir_invalid
      in
      if List.length m.margs <> List.length args then refuse P.Ir_invalid;
      List.iter2 (fun (p : field) a -> check d env p.ty a) m.margs args;
      Effect port
  | Seq_push (c, v) ->
      (match infer d env c with
       | BSeq (item, _) as t -> check d env item v; Option t
       | _ -> refuse P.Type_mismatch)
  | Seq_get (c, i) ->
      (match infer d env c with
       | BSeq (item, _) -> check d env U64 i; Option item
       | _ -> refuse P.Type_mismatch)
  | Set_insert (c, v) ->
      (match infer d env c with
       | BSet (item, _) as t -> check d env item v; Option t
       | _ -> refuse P.Type_mismatch)
  | Set_remove (c, v) ->
      (match infer d env c with
       | BSet (item, _) as t -> check d env item v; t
       | _ -> refuse P.Type_mismatch)
  | Map_insert (c, k, v) ->
      (match infer d env c with
       | BMap (kt, vt, _) as t -> check d env kt k; check d env vt v; Option t
       | _ -> refuse P.Type_mismatch)
  | Map_get (c, k) ->
      (match infer d env c with
       | BMap (kt, vt, _) -> check d env kt k; Option vt
       | _ -> refuse P.Type_mismatch)
  | Map_remove (c, k) ->
      (match infer d env c with
       | BMap (kt, _, _) as t -> check d env kt k; t
       | _ -> refuse P.Type_mismatch)
  | Contains (c, v) ->
      (match infer d env c with
       | BSeq (item, _) | BSet (item, _) -> check d env item v; Bool
       | BMap (kt, _, _) -> check d env kt v; Bool
       | _ -> refuse P.Type_mismatch)
  | Len c ->
      (match infer d env c with
       | BSeq _ | BSet _ | BMap _ -> U64
       | _ -> refuse P.Type_mismatch)
  | Fold (c, acc, init, item, body) ->
      let item_ty =
        match infer d env c with
        | BSeq (t, _) | BSet (t, _) -> t
        | _ -> refuse P.Type_mismatch
      in
      let acc_ty = infer d env init in
      let env' = bind (bind env acc acc_ty) item item_ty in
      check d env' acc_ty body; acc_ty
  | Empty | None_ | Ok_ _ | Err_ _ | Match (_, []) -> refuse P.Type_mismatch

and infer_case d env whole first =
  (* Bind the first case's payload so its body can be inferred. *)
  match whole with
  | Match (scrutinee, cases) ->
      let st = infer d env scrutinee in
      let tag, binder, _ = List.hd cases in
      let payload =
        match (st, tag) with
        | Option inner, "Some" -> Some inner
        | Result (ok, _), "Ok" -> Some ok
        | Result (_, err), "Err" -> Some err
        | _ -> None
      in
      let env' = match (binder, payload) with Some n, Some t -> bind env n t | _ -> env in
      infer d env' first
  | _ -> refuse P.Type_mismatch

and call_type d env target args =
  match target with
  | None -> refuse P.Ir_invalid
  | Some f ->
      if List.length f.args <> List.length args then refuse P.Ir_invalid;
      List.iter2 (fun (p : field) a -> check d env p.ty a) f.args args;
      f.returns

let type_check d =
  List.iter
    (fun f ->
      let env = List.map (fun (a : field) -> (a.name, a.ty)) f.args in
      check d env f.returns f.body)
    d.funcs

(* ---------- rendering ---------- *)

let rec rust_ty = function
  | U8 -> "u8" | U16 -> "u16" | U32 -> "u32" | U64 -> "u64" | Bool -> "bool" | Unit -> "()"
  | Named n -> n
  | Option t -> Printf.sprintf "Option<%s>" (rust_ty t)
  | Result (a, b) -> Printf.sprintf "Result<%s, %s>" (rust_ty a) (rust_ty b)
  | Array (t, n) -> Printf.sprintf "[%s; %d]" (rust_ty t) n
  | Pair (a, b) -> Printf.sprintf "(%s, %s)" (rust_ty a) (rust_ty b)
  | Effect p -> p ^ "Request"
  | BSeq (t, n) -> Printf.sprintf "BoundedSeq<%s, %d>" (rust_ty t) n
  | BSet (t, n) -> Printf.sprintf "BoundedSet<%s, %d>" (rust_ty t) n
  | BMap (k, v, n) -> Printf.sprintf "BoundedMap<%s, %s, %d>" (rust_ty k) (rust_ty v) n

(* ---------- type-directed, precedence-aware expression rendering ----------

   Precedence of the produced text (higher binds tighter):
     0 block-like or struct-literal (needs parens as an operand, receiver, or condition)
     1 ||   2 &&   3 comparison   8 unary   9 cast   10 atom or postfix chain
   Parentheses are emitted only where the grammar needs them, and values are cloned only
   when their type is not Copy, so the output needs no lint allowances. *)

let rec is_copy d = function
  | U8 | U16 | U32 | U64 | Bool | Unit -> true
  | Named n -> named_is_copy d n
  | Option t | Array (t, _) -> is_copy d t
  | Result (a, b) | Pair (a, b) -> is_copy d a && is_copy d b
  | Effect p -> port_is_copy d p
  | BSeq _ | BSet _ | BMap _ -> false

and named_is_copy d n =
  match
    List.find_opt (fun x -> (match x with Constant _ -> false | _ -> true) && decl_name x = n) d.decls
  with
  | Some (Newtype (_, t)) -> is_copy d t
  | Some (Fixed _) -> true
  | Some (Record (_, fs)) -> List.for_all (fun (f : field) -> is_copy d f.ty) fs
  | Some (Enum (_, vs)) ->
      List.for_all (fun (_, t) -> match t with None -> true | Some t -> is_copy d t) vs
  | _ -> false

and port_is_copy d p =
  match List.find_opt (fun port -> port.pname = p) d.ports with
  | Some port ->
      List.for_all (fun m -> List.for_all (fun (a : field) -> is_copy d a.ty) m.margs) port.methods
  | None -> false

let copy_of d env e = try is_copy d (infer d env e) with P.Refuse _ -> false

let rp (s, p) required = if p < required then "(" ^ s ^ ")" else s

let inverse_order = function "<" -> ">=" | "<=" -> ">" | ">" -> "<=" | _ -> "<"

let payload_binding d env scrutinee tag =
  match (infer d env scrutinee, tag) with
  | Option inner, "Some" -> Some inner
  | Result (ok, _), "Ok" -> Some ok
  | Result (_, err), "Err" -> Some err
  | _ -> None

(* Idiomatic lowerings for the Option shapes clippy::all would otherwise reject:
     match checked_sub { None => 0, Some(b) => b } ->  a.saturating_sub(b)
     match o { None => D, Some(b) => b }          ->  o.unwrap_or_default() / o.unwrap_or(D)
     match o { None => None, Some(b) => Some(e) } ->  o.map(|b| e)
   Anything else stays an ordinary, exhaustive match. *)
let option_cases (t1, b1, e1) (t2, b2, e2) =
  match ((t1, b1, e1), (t2, b2, e2)) with
  | ("None", None, n), ("Some", Some b, s) | ("Some", Some b, s), ("None", None, n) -> Some (n, b, s)
  | _ -> None

let is_place = function Arg _ | Constant_ _ | Get _ | First _ | Second _ -> true | _ -> false

(* A place is rendered without a clone so it can be borrowed or read field-wise. *)
let rec place d env e =
  match e with
  | Arg n | Constant_ n -> n
  | Get (b, f) -> place d env b ^ "." ^ f
  | First p -> place d env p ^ ".0"
  | Second p -> place d env p ^ ".1"
  | e -> rp (rx d env e) 10

and value d env e =
  let s = place d env e in
  if copy_of d env e then s else s ^ ".clone()"

and str d env e = fst (rx d env e)

and cmp d env e = if is_place e then place d env e else rp (rx d env e) 4

and recv d env e = if is_place e then value d env e else rp (rx d env e) 10

and borrowed d env e = "&" ^ (if is_place e then place d env e else rp (rx d env e) 9)

and option_shape d env scrutinee c1 c2 =
  match (infer d env scrutinee, option_cases c1 c2) with
  | Option inner, Some (n, b, s) ->
      let recv_s = rp (rx d env scrutinee) 10 in
      (match (n, s) with
       | U64_ "0", Arg b' when String.equal b b' && (match scrutinee with Checked ("checked_sub", _, _) -> true | _ -> false) ->
           (match scrutinee with
            | Checked (_, x, y) -> Some (Printf.sprintf "%s.saturating_sub(%s)" (recv d env x) (str d env y), 10)
            | _ -> None)
       | n, Arg b' when String.equal b b' ->
           (match n with
            | U64_ "0" | Bool_ false -> Some (recv_s ^ ".unwrap_or_default()", 10)
            | n -> Some (Printf.sprintf "%s.unwrap_or(%s)" recv_s (str d env n), 10))
       | None_, Some_ inner_e ->
           Some (Printf.sprintf "%s.map(|%s| %s)" recv_s b (str d ((b, inner) :: env) inner_e), 10)
       | _ -> None)
  | _ -> None
  | exception P.Refuse _ -> None

and rx d env e : string * int =
  match e with
  | Arg _ | Constant_ _ | Get _ | First _ | Second _ -> (value d env e, 10)
  | Bool_ b -> (string_of_bool b, 10)
  | U64_ v -> (v ^ "u64", 10)
  | Int_ (t, v) -> (v ^ rust_ty t, 10)
  | Arith (op, a, b) -> (Printf.sprintf "%s.%s(%s)" (recv d env a) op (str d env b), 10)
  | Bitop (op, a, b) -> (Printf.sprintf "%s %s %s" (rp (rx d env a) 10) op (rp (rx d env b) 10), 0)
  | Bitnot a -> ("!" ^ rp (rx d env a) 10, 8)
  | Shift ("shl", a, n) -> (Printf.sprintf "%s << %d" (rp (rx d env a) 10) n, 0)
  | Shift ("shr", a, n) -> (Printf.sprintf "%s >> %d" (rp (rx d env a) 10) n, 0)
  | Shift ("rotl", a, n) -> (Printf.sprintf "%s.rotate_left(%d)" (recv d env a) n, 10)
  | Shift (_, a, n) -> (Printf.sprintf "%s.rotate_right(%d)" (recv d env a) n, 10)
  | Cast (t, a) -> (Printf.sprintf "%s as %s" (rp (rx d env a) 8) (rust_ty t), 9)
  | Construct (n, fs) ->
      let field (f, x) =
        let v = str d env x in
        if String.equal v f then f else f ^ ": " ^ v
      in
      (Printf.sprintf "%s { %s }" n (String.concat ", " (List.map field fs)), 0)
  | Variant (t, v, None) -> (Printf.sprintf "%s::%s" t v, 10)
  | Variant (t, v, Some x) -> (Printf.sprintf "%s::%s(%s)" t v (str d env x), 10)
  | Newtype_ (t, x) -> (Printf.sprintf "%s(%s)" t (str d env x), 10)
  | Pair_ (a, b) -> (Printf.sprintf "(%s, %s)" (str d env a) (str d env b), 10)
  | Eq (a, b) -> (Printf.sprintf "%s == %s" (cmp d env a) (cmp d env b), 3)
  | Order (op, a, b) -> (Printf.sprintf "%s %s %s" (cmp d env a) op (cmp d env b), 3)
  | Not (Eq (a, b)) -> (Printf.sprintf "%s != %s" (cmp d env a) (cmp d env b), 3)
  | Not (Order (op, a, b)) ->
      (Printf.sprintf "%s %s %s" (cmp d env a) (inverse_order op) (cmp d env b), 3)
  | Not x -> ("!" ^ rp (rx d env x) 10, 8)
  | And es -> (String.concat " && " (List.map (fun x -> rp (rx d env x) 2) es), 2)
  | Or es -> (String.concat " || " (List.map (fun x -> rp (rx d env x) 1) es), 1)
  | Checked (op, a, b) -> (Printf.sprintf "%s.%s(%s)" (recv d env a) op (str d env b), 10)
  | If (c, y, n) ->
      ( Printf.sprintf "if %s { %s } else { %s }" (rp (rx d env c) 1) (str d env y) (str d env n), 0 )
  | Let (n, v, b) ->
      let env' = (n, infer d env v) :: env in
      (Printf.sprintf "{ let %s = %s; %s }" n (str d env v) (str d env' b), 0)
  | Match (s, [ (t1, b1, e1); (t2, b2, e2) ]) when option_shape d env s (t1, b1, e1) (t2, b2, e2) <> None ->
      (match option_shape d env s (t1, b1, e1) (t2, b2, e2) with
       | Some rendered -> rendered
       | None -> assert false)
  | Match (s, cases) ->
      let arm (tag, binder, body) =
        match binder with
        | Some name ->
            let env' = match payload_binding d env s tag with Some t -> (name, t) :: env | None -> env in
            Printf.sprintf "%s(%s) => %s," tag name (str d env' body)
        | None -> Printf.sprintf "%s => %s," tag (str d env body)
      in
      (Printf.sprintf "match %s { %s }" (rp (rx d env s) 1) (String.concat " " (List.map arm cases)), 0)
  | Call (n, args) -> (Printf.sprintf "%s(%s)" n (String.concat ", " (List.map (str d env) args)), 10)
  | Call_method (o, n, args) ->
      (Printf.sprintf "%s::%s(%s)" o n (String.concat ", " (List.map (str d env) args)), 10)
  | Request (p, m, args) ->
      ( Printf.sprintf "%sRequest::%s { %s }" p (P.variant_name m)
          (String.concat ", " (List.mapi (fun i a -> Printf.sprintf "arg%d: %s" i (str d env a)) args)),
        0 )
  | Some_ x -> (Printf.sprintf "Some(%s)" (str d env x), 10)
  | None_ -> ("None", 10)
  | Ok_ x -> (Printf.sprintf "Ok(%s)" (str d env x), 10)
  | Err_ x -> (Printf.sprintf "Err(%s)" (str d env x), 10)
  | Empty -> ("Default::default()", 10)
  | Seq_push (c, v) -> (Printf.sprintf "%s.pushed(%s)" (recv d env c) (str d env v), 10)
  | Set_insert (c, v) -> (Printf.sprintf "%s.inserted(%s)" (recv d env c) (str d env v), 10)
  | Set_remove (c, v) -> (Printf.sprintf "%s.removed(%s)" (recv d env c) (borrowed d env v), 10)
  | Map_insert (c, k, v) ->
      (Printf.sprintf "%s.inserted(%s, %s)" (recv d env c) (str d env k) (str d env v), 10)
  | Map_get (c, k) -> (Printf.sprintf "%s.get(%s)" (rp (place d env c, 10) 10) (borrowed d env k), 10)
  | Map_remove (c, k) -> (Printf.sprintf "%s.removed(%s)" (recv d env c) (borrowed d env k), 10)
  | Contains (c, v) -> (Printf.sprintf "%s.contains(%s)" (place d env c) (borrowed d env v), 10)
  | Seq_get (c, i) -> (Printf.sprintf "%s.get_at(%s)" (place d env c) (str d env i), 10)
  | Len c -> (Printf.sprintf "%s.len() as u64" (place d env c), 9)
  | Fold (c, acc, init, item, body) ->
      let item_ty = match infer d env c with BSeq (t, _) | BSet (t, _) -> t | t -> t in
      let env' = (item, item_ty) :: (acc, infer d env init) :: env in
      ( Printf.sprintf "%s.iter().cloned().fold(%s, |%s, %s| %s)" (place d env c) (str d env init)
          acc item (str d env' body),
        10 )

(* Function bodies: leading lets become statements, anything else is the tail expression. *)
let rec body_lines d env e =
  match e with
  | Let (n, v, b) ->
      Printf.sprintf "let %s = %s;" n (str d env v) :: body_lines d ((n, infer d env v) :: env) b
  | e -> [ str d env e ]

let rec used_args e =
  match e with Arg n -> [ n ] | e -> List.concat_map used_args (children e)

let max_len t = Printf.sprintf "<%s as DomainCodec>::MAX_ENCODED_LEN" (rust_ty t)

let rec max_of = function
  | [] -> "0usize"
  | [ x ] -> x
  | x :: rest -> let r = max_of rest in Printf.sprintf "if %s > %s { %s } else { %s }" x r x r

let preamble =
  {|#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CodecError {
    Truncated,
    Trailing,
    InvalidTag,
}

pub trait DomainCodec: Sized {
    const MAX_ENCODED_LEN: usize;
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError>;
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError>;
    fn encode(&self, o: &mut [u8]) -> Result<usize, CodecError> {
        let mut a = 0;
        self.encode_into(o, &mut a)?;
        Ok(a)
    }
    fn decode(i: &[u8]) -> Result<Self, CodecError> {
        let mut a = 0;
        let v = Self::decode_from(i, &mut a)?;
        if a != i.len() {
            return Err(CodecError::Trailing);
        }
        Ok(v)
    }
}

macro_rules! fixed {
    ($t:ty, $n:expr) => {
        impl DomainCodec for $t {
            const MAX_ENCODED_LEN: usize = $n;
            fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
                let e = a.checked_add($n).ok_or(CodecError::Truncated)?;
                if e > o.len() {
                    return Err(CodecError::Truncated);
                }
                o[*a..e].copy_from_slice(&self.to_le_bytes());
                *a = e;
                Ok(())
            }
            fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
                let e = a.checked_add($n).ok_or(CodecError::Truncated)?;
                let s = i.get(*a..e).ok_or(CodecError::Truncated)?;
                let mut b = [0u8; $n];
                b.copy_from_slice(s);
                *a = e;
                Ok(<$t>::from_le_bytes(b))
            }
        }
    };
}
fixed!(u8, 1);
fixed!(u16, 2);
fixed!(u32, 4);
fixed!(u64, 8);

impl DomainCodec for bool {
    const MAX_ENCODED_LEN: usize = 1;
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
        (*self as u8).encode_into(o, a)
    }
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
        match u8::decode_from(i, a)? {
            0 => Ok(false),
            1 => Ok(true),
            _ => Err(CodecError::InvalidTag),
        }
    }
}

impl DomainCodec for () {
    const MAX_ENCODED_LEN: usize = 0;
    fn encode_into(&self, _: &mut [u8], _: &mut usize) -> Result<(), CodecError> {
        Ok(())
    }
    fn decode_from(_: &[u8], _: &mut usize) -> Result<Self, CodecError> {
        Ok(())
    }
}

impl<T: DomainCodec> DomainCodec for Option<T> {
    const MAX_ENCODED_LEN: usize = 1 + T::MAX_ENCODED_LEN;
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
        match self {
            None => 0u8.encode_into(o, a),
            Some(v) => {
                1u8.encode_into(o, a)?;
                v.encode_into(o, a)
            }
        }
    }
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
        match u8::decode_from(i, a)? {
            0 => Ok(None),
            1 => Ok(Some(T::decode_from(i, a)?)),
            _ => Err(CodecError::InvalidTag),
        }
    }
}

impl<T: DomainCodec, E: DomainCodec> DomainCodec for Result<T, E> {
    const MAX_ENCODED_LEN: usize = 1 + if T::MAX_ENCODED_LEN > E::MAX_ENCODED_LEN {
        T::MAX_ENCODED_LEN
    } else {
        E::MAX_ENCODED_LEN
    };
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
        match self {
            Ok(v) => {
                0u8.encode_into(o, a)?;
                v.encode_into(o, a)
            }
            Err(e) => {
                1u8.encode_into(o, a)?;
                e.encode_into(o, a)
            }
        }
    }
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
        match u8::decode_from(i, a)? {
            0 => Ok(Ok(T::decode_from(i, a)?)),
            1 => Ok(Err(E::decode_from(i, a)?)),
            _ => Err(CodecError::InvalidTag),
        }
    }
}

impl<A: DomainCodec, B: DomainCodec> DomainCodec for (A, B) {
    const MAX_ENCODED_LEN: usize = A::MAX_ENCODED_LEN + B::MAX_ENCODED_LEN;
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
        self.0.encode_into(o, a)?;
        self.1.encode_into(o, a)
    }
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
        Ok((A::decode_from(i, a)?, B::decode_from(i, a)?))
    }
}

impl<const N: usize> DomainCodec for [u8; N] {
    const MAX_ENCODED_LEN: usize = N;
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
        let e = a.checked_add(N).ok_or(CodecError::Truncated)?;
        if e > o.len() {
            return Err(CodecError::Truncated);
        }
        o[*a..e].copy_from_slice(self);
        *a = e;
        Ok(())
    }
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
        let e = a.checked_add(N).ok_or(CodecError::Truncated)?;
        let mut b = [0u8; N];
        b.copy_from_slice(i.get(*a..e).ok_or(CodecError::Truncated)?);
        *a = e;
        Ok(b)
    }
}
|}

let collections_runtime =
  {|
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BoundedSeq<T, const N: usize> {
    items: Vec<T>,
}

impl<T, const N: usize> Default for BoundedSeq<T, N> {
    fn default() -> Self {
        Self { items: Vec::new() }
    }
}

impl<T: Clone, const N: usize> BoundedSeq<T, N> {
    pub fn get_at(&self, index: u64) -> Option<T> {
        usize::try_from(index).ok().and_then(|i| self.items.get(i)).cloned()
    }
    pub fn pushed(mut self, value: T) -> Option<Self> {
        if self.items.len() >= N {
            return None;
        }
        self.items.push(value);
        Some(self)
    }
    pub fn contains(&self, value: &T) -> bool
    where
        T: PartialEq,
    {
        self.items.contains(value)
    }
    pub fn iter(&self) -> core::slice::Iter<'_, T> {
        self.items.iter()
    }
    pub fn len(&self) -> usize {
        self.items.len()
    }
    pub fn is_empty(&self) -> bool {
        self.items.is_empty()
    }
}

impl<T: DomainCodec, const N: usize> DomainCodec for BoundedSeq<T, N> {
    const MAX_ENCODED_LEN: usize = 4 + N * T::MAX_ENCODED_LEN;
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
        let n = u32::try_from(self.items.len()).map_err(|_| CodecError::InvalidTag)?;
        n.encode_into(o, a)?;
        for value in &self.items {
            value.encode_into(o, a)?;
        }
        Ok(())
    }
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
        let n = u32::decode_from(i, a)? as usize;
        if n > N {
            return Err(CodecError::InvalidTag);
        }
        let mut items = Vec::with_capacity(n);
        for _ in 0..n {
            items.push(T::decode_from(i, a)?);
        }
        Ok(Self { items })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BoundedSet<T, const N: usize> {
    items: Vec<T>,
}

impl<T, const N: usize> Default for BoundedSet<T, N> {
    fn default() -> Self {
        Self { items: Vec::new() }
    }
}

impl<T: Clone + PartialEq, const N: usize> BoundedSet<T, N> {
    pub fn inserted(mut self, value: T) -> Option<Self> {
        if self.items.contains(&value) {
            return Some(self);
        }
        if self.items.len() >= N {
            return None;
        }
        self.items.push(value);
        Some(self)
    }
    pub fn removed(mut self, value: &T) -> Self {
        self.items.retain(|item| item != value);
        self
    }
    pub fn contains(&self, value: &T) -> bool {
        self.items.contains(value)
    }
    pub fn iter(&self) -> core::slice::Iter<'_, T> {
        self.items.iter()
    }
    pub fn len(&self) -> usize {
        self.items.len()
    }
    pub fn is_empty(&self) -> bool {
        self.items.is_empty()
    }
}

impl<T: DomainCodec + PartialEq, const N: usize> DomainCodec for BoundedSet<T, N> {
    const MAX_ENCODED_LEN: usize = 4 + N * T::MAX_ENCODED_LEN;
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
        let n = u32::try_from(self.items.len()).map_err(|_| CodecError::InvalidTag)?;
        n.encode_into(o, a)?;
        for value in &self.items {
            value.encode_into(o, a)?;
        }
        Ok(())
    }
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
        let n = u32::decode_from(i, a)? as usize;
        if n > N {
            return Err(CodecError::InvalidTag);
        }
        let mut items = Vec::with_capacity(n);
        for _ in 0..n {
            let value = T::decode_from(i, a)?;
            if items.contains(&value) {
                return Err(CodecError::InvalidTag);
            }
            items.push(value);
        }
        Ok(Self { items })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BoundedMap<K, V, const N: usize> {
    items: Vec<(K, V)>,
}

impl<K, V, const N: usize> Default for BoundedMap<K, V, N> {
    fn default() -> Self {
        Self { items: Vec::new() }
    }
}

impl<K: Clone + PartialEq, V: Clone, const N: usize> BoundedMap<K, V, N> {
    pub fn inserted(mut self, key: K, value: V) -> Option<Self> {
        if let Some(entry) = self
            .items
            .iter_mut()
            .find(|(candidate, _)| candidate == &key)
        {
            entry.1 = value;
            return Some(self);
        }
        if self.items.len() >= N {
            return None;
        }
        self.items.push((key, value));
        Some(self)
    }
    pub fn removed(mut self, key: &K) -> Self {
        self.items.retain(|(candidate, _)| candidate != key);
        self
    }
    pub fn get(&self, key: &K) -> Option<V> {
        self.items
            .iter()
            .find(|(candidate, _)| candidate == key)
            .map(|(_, value)| value.clone())
    }
    pub fn contains(&self, key: &K) -> bool {
        self.items.iter().any(|(candidate, _)| candidate == key)
    }
    pub fn len(&self) -> usize {
        self.items.len()
    }
    pub fn is_empty(&self) -> bool {
        self.items.is_empty()
    }
}

impl<K: DomainCodec + PartialEq, V: DomainCodec, const N: usize> DomainCodec
    for BoundedMap<K, V, N>
{
    const MAX_ENCODED_LEN: usize = 4 + N * (K::MAX_ENCODED_LEN + V::MAX_ENCODED_LEN);
    fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {
        let n = u32::try_from(self.items.len()).map_err(|_| CodecError::InvalidTag)?;
        n.encode_into(o, a)?;
        for (key, value) in &self.items {
            key.encode_into(o, a)?;
            value.encode_into(o, a)?;
        }
        Ok(())
    }
    fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {
        let n = u32::decode_from(i, a)? as usize;
        if n > N {
            return Err(CodecError::InvalidTag);
        }
        let mut items = Vec::with_capacity(n);
        for _ in 0..n {
            let key = K::decode_from(i, a)?;
            if items.iter().any(|(candidate, _)| candidate == &key) {
                return Err(CodecError::InvalidTag);
            }
            let value = V::decode_from(i, a)?;
            items.push((key, value));
        }
        Ok(Self { items })
    }
}
|}

(* rustfmt layout (max_width 100) for the generated items whose width depends on names. *)
let max_width = 100

(* `head = a + b;`: one line when it fits; else the whole value one level deeper; else the
   terms wrapped one per line with a leading `+`. *)
let assign_sum indent head terms =
  let value = String.concat " + " terms in
  let one = Printf.sprintf "%s%s = %s;" indent head value in
  if String.length one <= max_width then one ^ "\n"
  else
    let deeper = indent ^ "    " in
    let next = deeper ^ value ^ ";" in
    if String.length next <= max_width then Printf.sprintf "%s%s =\n%s\n" indent head next
    else
      match terms with
      | first :: (_ :: _ as rest) ->
          Printf.sprintf "%s%s = %s\n%s;\n" indent head first
            (String.concat "\n" (List.map (fun t -> deeper ^ "+ " ^ t) rest))
      | _ -> Printf.sprintf "%s%s =\n%s\n" indent head next

let assign indent head value = assign_sum indent head [ value ]

(* `pat => expr,`: one line when it fits, else the arm body in a block. *)
let arm indent pat expr =
  let one = Printf.sprintf "%s%s => %s," indent pat expr in
  if String.length one <= max_width then one ^ "\n"
  else Printf.sprintf "%s%s => {\n%s    %s\n%s}\n" indent pat indent expr indent

let render d ~ir_sha =
  let b = Buffer.create 8192 in
  let add fmt = Printf.ksprintf (Buffer.add_string b) fmt in
  let derive_for name =
    if named_is_copy d name then "#[derive(Clone, Copy, Debug, PartialEq, Eq)]"
    else "#[derive(Clone, Debug, PartialEq, Eq)]"
  in
  add "// @generated by %s; no target text was accepted.\n" generator;
  add "// source-ir-sha256: %s\n" ir_sha;
  add "pub mod %s {\n    #![forbid(unsafe_code)]\n\n" d.module_name;
  let const_str name value = assign "    " (Printf.sprintf "pub const %s: &str" name) (Printf.sprintf "%S" value) in
  Buffer.add_string b (const_str "DOMAIN_NAME" d.dname);
  Buffer.add_string b (const_str "DOMAIN_MODULE" d.module_name);
  Buffer.add_string b (const_str "TYPED_IR_SHA256" ("sha256:" ^ ir_sha));
  Buffer.add_string b (const_str "GENERATOR" generator);
  add "\n";
  let rstrip text =
    let n = ref (String.length text) in
    while !n > 0 && text.[!n - 1] = '\n' do decr n done;
    String.sub text 0 !n
  in
  String.split_on_char '\n' (rstrip (preamble ^ collections_runtime))
  |> List.iter (fun line -> if line = "" then add "\n" else add "    %s\n" line);
  List.iter
    (function
      | Newtype (n, t) ->
          add "\n    %s\n    pub struct %s(pub %s);\n\n" (derive_for n) n (rust_ty t);
          add "    impl DomainCodec for %s {\n" n;
          Buffer.add_string b (assign "        " "const MAX_ENCODED_LEN: usize" (max_len t));
          add "        fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {\n            self.0.encode_into(o, a)\n        }\n";
          add "        fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {\n            Ok(Self(<%s as DomainCodec>::decode_from(i, a)?))\n        }\n    }\n" (rust_ty t)
      | Fixed (n, w) ->
          add "\n    %s\n    pub struct %s(pub [u8; %d]);\n\n" (derive_for n) n w;
          add "    impl DomainCodec for %s {\n" n;
          Buffer.add_string b (assign "        " "const MAX_ENCODED_LEN: usize" (string_of_int w));
          add "        fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {\n            self.0.encode_into(o, a)\n        }\n";
          add "        fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {\n            Ok(Self(<[u8; %d] as DomainCodec>::decode_from(i, a)?))\n        }\n    }\n" w
      | Record (n, fs) ->
          add "\n    %s\n    pub struct %s {\n" (derive_for n) n;
          List.iter (fun (f : field) -> add "        pub %s: %s,\n" f.name (rust_ty f.ty)) fs;
          add "    }\n\n    impl DomainCodec for %s {\n" n;
          Buffer.add_string b
            (assign_sum "        " "const MAX_ENCODED_LEN: usize" (List.map (fun (f : field) -> max_len f.ty) fs));
          add "        fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {\n";
          List.iter (fun (f : field) -> add "            self.%s.encode_into(o, a)?;\n" f.name) fs;
          add "            Ok(())\n        }\n";
          add "        fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {\n            Ok(Self {\n";
          List.iter (fun (f : field) -> add "                %s: <%s as DomainCodec>::decode_from(i, a)?,\n" f.name (rust_ty f.ty)) fs;
          add "            })\n        }\n    }\n"
      | Enum (n, vs) ->
          add "\n    %s\n    pub enum %s {\n" (derive_for n) n;
          List.iter (fun (v, t) -> match t with
            | Some t -> add "        %s(%s),\n" v (rust_ty t)
            | None -> add "        %s,\n" v) vs;
          let terms =
            List.fold_left (fun acc t -> if List.mem t acc then acc else acc @ [ t ]) []
              (List.map max_len (List.filter_map snd vs))
          in
          let max_expr =
            match terms with
            | [] -> "2"
            | [ one ] -> "2 + " ^ one
            | many -> "2 + (" ^ max_of many ^ ")"
          in
          add "    }\n\n    impl DomainCodec for %s {\n" n;
          Buffer.add_string b (assign "        " "const MAX_ENCODED_LEN: usize" max_expr);
          add "        fn encode_into(&self, o: &mut [u8], a: &mut usize) -> Result<(), CodecError> {\n            match self {\n";
          List.iteri (fun i (v, t) -> match t with
            | Some _ -> add "                Self::%s(x) => {\n                    (%du16).encode_into(o, a)?;\n                    x.encode_into(o, a)?\n                }\n" v i
            | None -> add "                Self::%s => (%du16).encode_into(o, a)?,\n" v i) vs;
          add "            }\n            Ok(())\n        }\n";
          add "        fn decode_from(i: &[u8], a: &mut usize) -> Result<Self, CodecError> {\n            match u16::decode_from(i, a)? {\n";
          List.iteri (fun idx (v, t) -> match t with
            | Some t ->
                Buffer.add_string b
                  (arm "                " (string_of_int idx)
                     (Printf.sprintf "Ok(Self::%s(<%s as DomainCodec>::decode_from(i, a)?))" v (rust_ty t)))
            | None -> add "                %d => Ok(Self::%s),\n" idx v) vs;
          add "                _ => Err(CodecError::InvalidTag),\n            }\n        }\n    }\n"
      | Constant (n, t, CU64 v) -> add "\n    pub const %s: %s = %s;\n" n (rust_ty t) v
      | Constant (n, t, CBytes bytes) ->
          add "\n    pub const %s: %s = [%s];\n" n (rust_ty t)
            (String.concat ", " (List.init (String.length bytes) (fun i -> string_of_int (Char.code bytes.[i])))))
    d.decls;
  List.iter
    (fun p ->
      add "\n    %s\n    pub enum %sRequest {\n"
        (if port_is_copy d p.pname then "#[derive(Clone, Copy, Debug, PartialEq, Eq)]"
         else "#[derive(Clone, Debug, PartialEq, Eq)]") p.pname;
      List.iter
        (fun m ->
          add "        %s {%s},\n" (P.variant_name m.mname)
            (if m.margs = [] then ""
             else " " ^ String.concat ", " (List.mapi (fun i (a : field) -> Printf.sprintf "arg%d: %s" i (rust_ty a.ty)) m.margs) ^ " "))
        p.methods;
      add "    }\n")
    d.ports;
  let signature f =
    let used = used_args f.body in
    Printf.sprintf "pub fn %s(%s) -> %s" f.fname
      (String.concat ", "
         (List.map
            (fun (a : field) ->
              (if List.mem a.name used then a.name else "_" ^ a.name) ^ ": " ^ rust_ty a.ty)
            f.args))
      (rust_ty f.returns)
  in
  let body_text indent f =
    let env = List.map (fun (a : field) -> (a.name, a.ty)) f.args in
    String.concat ("\n" ^ indent) (body_lines d env f.body)
  in
  List.iter
    (fun f ->
      if f.owner = None then add "\n    %s {\n        %s\n    }\n" (signature f) (body_text "        " f))
    d.funcs;
  let owners = List.sort_uniq String.compare (List.filter_map (fun f -> f.owner) d.funcs) in
  List.iter
    (fun owner ->
      add "\n    impl %s {\n" owner;
      List.iter (fun f -> if f.owner = Some owner then add "        %s {\n            %s\n        }\n" (signature f) (body_text "            " f)) d.funcs;
      add "    }\n")
    owners;
  List.iter
    (fun c ->
      let t = rust_ty c.cty in
      add "\n    pub fn %s(value: &%s, out: &mut [u8]) -> Result<usize, CodecError> {\n        value.encode(out)\n    }\n" c.encode t;
      add "\n    pub fn %s(input: &[u8]) -> Result<%s, CodecError> {\n        <%s as DomainCodec>::decode(input)\n    }\n" c.decode t t)
    d.codecs;
  add "}\n";
  Buffer.contents b

let load_domain ir =
  let sexp =
    match Parsexp.Single.parse_string ir with Ok v -> v | Error _ -> refuse P.Ir_invalid
  in
  let d = parse sexp in
  validate d;
  check_call_graph d;
  type_check d;
  d

let project ~ir =
  try
    let d = load_domain ir in
    let ir_sha = P.sha256_hex ir in
    let module_bytes = render d ~ir_sha in
    if String.length module_bytes > P.max_module_bytes then refuse P.Bound_exceeded;
    Ok (P.build ~target:target_id ~ir_sha ~module_name:d.module_name ~module_bytes ())
  with P.Refuse reason -> Error reason

(* ---------- domain-test: the material-bound TEST projection ---------- *)

let test_target_id = "rust-domain-test-v1"

type texp = True_ of expr | Equal of expr * expr
type test = { tname : string; spath : string; sdigest : string; cases : (string * texp) list }

let safe_relative path =
  path <> "" && path.[0] <> '/'
  && List.for_all (fun part -> part <> "" && part <> "." && part <> "..") (String.split_on_char '/' path)

let valid_digest value =
  String.length value = 71 && String.sub value 0 7 = "sha256:"
  && String.for_all (function '0' .. '9' | 'a' .. 'f' -> true | _ -> false) (String.sub value 7 64)

let parse_test = function
  | Sexp.List (Sexp.Atom "domain-test" :: Sexp.Atom name :: sections) ->
      let heads =
        List.map (function Sexp.List (Sexp.Atom h :: _) -> h | _ -> refuse P.Ir_invalid) sections in
      if List.length (List.sort_uniq String.compare heads) <> List.length heads then refuse P.Ir_invalid;
      List.iter (fun h -> if not (List.mem h [ "version"; "subject"; "cases" ]) then refuse P.Ir_invalid) heads;
      let section n = match clause n sections with Some r -> r | None -> refuse P.Ir_invalid in
      (match section "version" with [ Sexp.Atom "1" ] -> () | _ -> refuse P.Ir_invalid);
      let spath, sdigest =
        match section "subject" with [ Sexp.Atom p; Sexp.Atom d ] -> (p, d) | _ -> refuse P.Ir_invalid in
      if not (safe_relative spath) || not (valid_digest sdigest) then refuse P.Ir_invalid;
      let cases =
        match section "cases" with
        | [] -> refuse P.Ir_invalid
        | cs ->
            List.map
              (function
                | Sexp.List [ Sexp.Atom "case"; Sexp.Atom n; Sexp.List [ Sexp.Atom "expect-true"; e ] ] ->
                    (ident n, True_ (parse_expr e))
                | Sexp.List [ Sexp.Atom "case"; Sexp.Atom n; Sexp.List [ Sexp.Atom "expect-eq"; a; b ] ] ->
                    (ident n, Equal (parse_expr a, parse_expr b))
                | _ -> refuse P.Ir_invalid)
              cs
      in
      let names = List.map fst cases in
      unique `Name names;
      if List.mem "lineage_is_bound" names then refuse P.Name_collision;
      { tname = ident name; spath; sdigest; cases }
  | _ -> refuse P.Ir_invalid

(* The subject binding of a domain-test IR, validated but not yet verified. *)
let subject_binding ~test_ir =
  try
    match Parsexp.Single.parse_string test_ir with
    | Error _ -> Error P.Ir_invalid
    | Ok sexp -> let t = parse_test sexp in Ok (t.spath, t.sdigest)
  with P.Refuse reason -> Error reason

let render_test d t ~test_ir_sha ~subject_hex =
  let b = Buffer.create 2048 in
  let add fmt = Printf.ksprintf (Buffer.add_string b) fmt in
  add "\n#[cfg(test)]\nmod domain_test_%s {\n    use super::%s::*;\n\n" (String.lowercase_ascii t.tname) d.module_name;
  add "    const SUBJECT_SHA256: &str = \"sha256:%s\";\n    const TEST_TYPED_IR_SHA256: &str = \"sha256:%s\";\n" subject_hex test_ir_sha;
  add "\n    #[test]\n    fn lineage_is_bound() {\n        assert_eq!(SUBJECT_SHA256.len(), 71);\n        assert_eq!(TEST_TYPED_IR_SHA256.len(), 71);\n    }\n";
  List.iter
    (fun (name, e) ->
      add "\n    #[test]\n    fn %s() {\n" name;
      (match e with
       | True_ x -> add "        assert!(%s);\n" (str d [] x)
       | Equal (l, Bool_ true) | Equal (Bool_ true, l) -> add "        assert!(%s);\n" (str d [] l)
       | Equal (l, Bool_ false) | Equal (Bool_ false, l) ->
           add "        assert!(!%s);\n" (rp (rx d [] l) 10)
       | Equal (l, r) -> add "        assert_eq!(%s, %s);\n" (str d [] l) (str d [] r));
      add "    }\n")
    t.cases;
  add "}\n";
  Buffer.contents b

let project_test ~test_ir ~subject_ir ~subject_sha256 =
  try
    let t =
      match Parsexp.Single.parse_string test_ir with
      | Ok sexp -> parse_test sexp
      | Error _ -> refuse P.Ir_invalid
    in
    if not (String.equal t.sdigest ("sha256:" ^ subject_sha256)) then refuse P.Subject_mismatch;
    let d = load_domain subject_ir in
    List.iter
      (fun (_, e) ->
        match e with
        | True_ x -> check d [] Bool x
        | Equal (l, r) -> check d [] (infer d [] l) r)
      t.cases;
    let subject_ir_sha = P.sha256_hex subject_ir and test_ir_sha = P.sha256_hex test_ir in
    let module_bytes =
      render d ~ir_sha:subject_ir_sha ^ render_test d t ~test_ir_sha ~subject_hex:subject_sha256
    in
    if String.length module_bytes > P.max_module_bytes then refuse P.Bound_exceeded;
    Ok (P.build ~target:test_target_id ~ir_sha:test_ir_sha
          ~extra:[ "subject-sha256 " ^ subject_sha256 ]
          ~module_name:(String.lowercase_ascii t.tname) ~module_bytes ())
  with P.Refuse reason -> Error reason
