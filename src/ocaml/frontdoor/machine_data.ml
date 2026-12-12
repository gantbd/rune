(* The machine-data-v1 profile: Weave, the object, the inspector and the reference step law
   (fsm/rune-weave-machine-data-v1, fsm/rune-product-step-v1, req/machine-data-surface-v1.md).

   A machine of this profile carries a PRODUCT of bounded typed components. Its instance is
   (object digest, control state, tuple of component values), packed bit by bit; its step selects the one
   joint edge that a case over one scrutinee compels (a component or the input symbol), evaluates every
   write on the PRE-step tuple, and gives every component exactly one value. Nothing here is a function
   value, an expression tree or a fixpoint: an edge holds a canonical interval list and a sparse list of
   writes, each a literal, a copy of an old value or the input symbol.

   Slice 3a: atoms are refused (UnknownAtom, with the reason that catalogue resolution is the next slice),
   so every machine this admits is decided by literals, copies and the symbol alone.

   A refusal carries the Weave receipt ordinal of the existing vocabulary (the kernel's) and a reason that
   only the tests and the oracle tool read. *)

module Sexp = Sexplib0.Sexp

let profile_id = "machine-data-v1"
let profile_version = 5   (* 2: the certificate carries steps_per_symbol and run_bound, and a cycle of compute edges is refused (fsm/rune-data-run-bound-v1); 3: an atom operand may be a view of four u8 components (fsm/rune-data-word-atoms-v1) *)
let payload_kind = "machine-data-table"

(* the limits of this profile, derived and not borrowed from another profile (req/machine-data-profile-v1.md,
   the bound fixed point): a Scry IR (at most 16 MiB) must be weavable, indexes are u16, a product is at most
   2^20 bits (128 KiB per instance) *)
let max_ir = 16_777_216
let max_object = 16_777_216
let max_components = 65_535
let max_states = 65_535
let max_edges = 65_535
let max_width_bits = 1_048_576
let max_symbol_bytes = 8
let max_output = 32   (* output bytes of one edge: a chosen constant above the 18 a canonical indentation needs (req/compute-storage-streaming-v1.md section 7) *)
let max_identifier = 256

(* the Weave receipt ordinals this profile settles with (the vocabulary the kernel uses) *)
let ord_object = 2
let ord_profile = 4
let ord_kind = 5
let ord_ir = 6
let ord_entry = 7
let ord_identity = 8
let ord_profile_digest = 9
let ord_bound = 10
let ord_atom = 11
let ord_digest = 14

exception Refuse of int * string

let refuse ordinal reason = raise (Refuse (ordinal, reason))

let digest = Weave_core.digest

(* ---- the table ------------------------------------------------------------------------------ *)

type cty = U of int | Enum of string array

type comp = { cname : string; cty : cty }

(* a value written to a component *)
type operand = Op_lit of int64 | Op_copy of int | Op_symbol | Op_view of int array   (* a view: four u8 components read as one big endian u32, never written *)

type source = Lit of int64 | Copy of int | Symbol | Atom of int * operand list   (* an index into the atoms of the table *)

type write = { wcomp : int; source : source }

(* a declared output byte (fsm/rune-data-emit-v1): a literal, the old value of a u8 component, or the one byte symbol; never a write *)
type outbyte = Out_lit of int | Out_copy of int | Out_symbol | Out_byte of int * int   (* Out_byte (c, k): the k-th byte from the most significant of the component c (fsm/rune-data-byte-output-v1) *)

type scrut = No_scrut | Comp_scrut of int | Symbol_scrut

type edge = {
  src : int;
  dst : int;
  intervals : (int64 * int64) list;  (* canonical over the scrutinee range; empty for an end edge or a lone edge *)
  is_end : bool;
  writes : write list;               (* sorted by component, at most one each, no keep *)
  output : outbyte list;             (* the bytes this edge declares, in order, read from the pre-step values; at most max_output *)
}

type table = {
  name : string;
  comps : comp array;
  states : string array;
  initial : int;
  scruts : scrut array;
  symbol_width : int option;         (* bytes, 0 to 8 *)
  stream_max : int;                  (* the declared bound on the symbols of one stream; 0 without input *)
  edges : edge array;
  atoms : Atom_catalogue.resolved array;   (* ascending by name; empty when no edge uses an atom *)
  binding : (string * string * string) option;   (* catalogue sha, receipts sha, built-in digest: set exactly when atoms exist *)
}

let ucmp = Int64.unsigned_compare
let ule a b = ucmp a b <= 0

let bits_of = function
  | U n -> n
  | Enum names ->
      let k = Array.length names in
      let rec go b = if 1 lsl b >= k then b else go (b + 1) in
      if k <= 1 then 0 else go 1

(* the largest value of a component: 2^N - 1 (unsigned, so N = 64 is all ones), or the last enum index *)
let max_value = function
  | U n -> if n = 0 then 0L else if n = 64 then -1L else Int64.sub (Int64.shift_left 1L n) 1L
  | Enum names -> Int64.of_int (Array.length names - 1)

let bytes_of_bits b = (b + 7) / 8

let symbol_max w = if w = 0 then 0L else if w = 8 then -1L else Int64.sub (Int64.shift_left 1L (8 * w)) 1L

let is_letter c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')

let legal_identifier text =
  let length = String.length text in
  length >= 1 && length <= max_identifier && is_letter text.[0]
  && String.for_all (fun c -> is_letter c || (c >= '0' && c <= '9') || c = '-' || c = '_') text

(* ---- layout: derived, never stored (2^64 does not fit a u64) -------------------------------- *)

let layout table =
  let n = Array.length table.comps in
  let offsets = Array.make n 0 and widths = Array.make n 0 in
  let total = ref 0 in
  Array.iteri
    (fun i c ->
      offsets.(i) <- !total;
      widths.(i) <- bits_of c.cty;
      total := !total + widths.(i))
    table.comps;
  (offsets, widths, !total)

let width_bits table = let _, _, t = layout table in t

(* ---- validation, shared by the Weave admission and by the inspector --------------------------- *)

(* A refusal of the shared rules, as the Weave reason: the rule, the subject and the integer facts that Scry names too
   (rune_data_admission, fsm/rune-data-admission-shared-v1). The ordinal is the one the profile always used for it. *)
let refuse_rule (r : Data_admission.refusal) =
  let ordinal =
    if List.mem r.Data_admission.rule [ "compute-cycle"; "component-count"; "width-product"; "symbol-width"; "edge-output-bound" ] then ord_bound
    else if List.mem r.Data_admission.rule [ "atom-unknown"; "atom-no-fixed-signature"; "atom-arity"; "atom-result-width"; "atom-operand-width"; "view-distinct"; "view-width" ] then ord_atom
    else ord_ir
  in
  refuse ordinal (Printf.sprintf "rule=%s;%s=%d;facts=%s" r.Data_admission.rule r.Data_admission.kind r.Data_admission.ix (String.concat "," r.Data_admission.facts))

(* the intervals of an edge in an object are canonical (sorted, disjoint, merged): a property of the object format,
   which a source cannot break because Scry emits them so; the tiling of a range by them is the shared rule *)
let check_canonical ~what edges_intervals =
  List.iter
    (fun (_, ivs) ->
      let rec canon = function
        | (lo, hi) :: ((lo2, _) :: _ as rest) ->
            if ucmp lo hi > 0 then refuse ord_ir (what ^ ": an interval has its lower bound above its upper bound");
            (* sorted, disjoint and NOT adjacent: adjacent intervals must have been merged *)
            if ucmp hi (-1L) = 0 || ucmp (Int64.add hi 1L) lo2 >= 0 then
              refuse ord_ir (what ^ ": the intervals of an edge are unsorted, overlapping or adjacent and unmerged");
            canon rest
        | [ (lo, hi) ] -> if ucmp lo hi > 0 then refuse ord_ir (what ^ ": an interval has its lower bound above its upper bound")
        | [] -> ()
      in
      canon ivs)
    edges_intervals

(* the table as the shared form of the admission rules (rune_data_admission): the same machine, by index *)
let shared_comps table = Array.map (fun c -> match c.cty with U n -> Data_admission.U n | Enum names -> Data_admission.Enum (Array.length names)) table.comps
let shared_operand = function
  | Op_lit v -> Data_admission.Op_lit v
  | Op_copy c -> Data_admission.Op_copy c
  | Op_symbol -> Data_admission.Op_symbol
  | Op_view cs -> Data_admission.Op_view cs

(* the signature of an atom of the table: the entry that the object carries (an object is read without the catalogue) *)
let shared_atom table ai ops =
  let sg =
    if ai < 0 || ai >= Array.length table.atoms then Data_admission.Unknown
    else
      let a = table.atoms.(ai) in
      Data_admission.Sig (a.Atom_catalogue.in_widths, a.Atom_catalogue.out_width)
  in
  Data_admission.Atom { Data_admission.sg; ops = List.map shared_operand ops }

let shared_edges_of ~atom (edges : edge array) =
  Array.map
    (fun e ->
      { Data_admission.writes =
          List.map
            (fun w -> (w.wcomp, (match w.source with Lit v -> Data_admission.Lit v | Copy c -> Data_admission.Copy c | Symbol -> Data_admission.Symbol | Atom (ai, ops) -> atom ai ops)))
            e.writes;
        output =
          List.map (function Out_lit n -> Data_admission.Out_lit n | Out_copy c -> Data_admission.Out_copy c | Out_symbol -> Data_admission.Out_symbol | Out_byte (c, k) -> Data_admission.Out_byte (c, k)) e.output })
    edges

let shared_edges table = shared_edges_of ~atom:(shared_atom table) table.edges

(* ---- the run bound (fsm/rune-data-run-bound-v1) ------------------------------------------------------------ *)

(* An edge is consuming when its state reads the input symbol or the end, compute otherwise. The compute edges must be acyclic: a cycle
   of them is an unbounded computation inside one symbol. Kahn's order over the compute edges ranks the states, and the longest chain
   of compute edges follows by one pass. Ok (longest chain) or Error of the number of states a cycle keeps out of the order. *)
let chains_by weight table =
  let n = Array.length table.states in
  let compute e = table.scruts.(e.src) <> Symbol_scrut in
  let out = Array.make n [] in
  Array.iter (fun e -> if compute e then out.(e.src) <- (weight e, e.dst) :: out.(e.src)) table.edges;
  match Data_admission.compute_order ~n (List.concat (Array.to_list (Array.mapi (fun s l -> List.map (fun (_, t) -> (s, t)) l) out))) with
  | Error (_, kept) -> Error kept
  | Ok settled ->
      (* the reverse of the settled order, so every successor of a state is settled before it *)
      let chain = Array.make n 0 in
      List.iter (fun s -> chain.(s) <- List.fold_left (fun m (w, t) -> max m (w + chain.(t))) 0 out.(s)) (List.rev settled);
      Ok chain

let chains table = chains_by (fun _ -> 1) table

(* the most output bytes between two symbols: a reading edge's output and the output of the compute chain after it, or a chain from any
   state. Computed over the same acyclic compute subgraph as the step bound, so the engraved frame holds what a run can emit, not the
   product of the longest chain and the widest edge. *)
let emit_per_symbol table =
  match chains_by (fun e -> List.length e.output) table with
  | Error _ -> 0
  | Ok c ->
      let reading e = table.scruts.(e.src) = Symbol_scrut in
      let m = Array.fold_left max 0 c in
      Array.fold_left (fun m e -> if reading e then max m (List.length e.output + c.(e.dst)) else m) m table.edges

let longest_compute_chain table =
  match chains table with Error k -> Error k | Ok c -> Ok (Array.fold_left max 0 c)

(* the most steps between two symbols (the compute chain and the consuming step that ends it) and the most steps of a whole run: the
   symbols of the longest stream and the end each follow a chain, and a chain may follow the last. Without input there is only the chain. *)
let run_bounds table =
  match longest_compute_chain table with
  | Error k -> Error k
  | Ok l ->
      (match table.symbol_width with
       | None -> Ok (l, l)
       | Some _ -> Ok (l + 1, ((table.stream_max + 1) * (l + 1)) + l))

let validate table =
  let ncomp = Array.length table.comps and nstate = Array.length table.states in
  (* the counts of states and edges are a bound of the object (a source cannot reach them); the others are the shared rules *)
  if nstate > max_states || Array.length table.edges > max_edges then refuse ord_bound "a count exceeds the profile bound";
  if nstate = 0 || table.initial < 0 || table.initial >= nstate then refuse ord_ir "the initial state is not a state";
  (match table.symbol_width with Some w when w < 0 -> refuse ord_ir "a symbol has a negative width" | _ -> ());
  (match Data_admission.bounds ~comps:(shared_comps table) ~symbol_width:table.symbol_width ~edges:(shared_edges table) with
   | Some r -> refuse_rule r
   | None -> ());
  Array.iter
    (fun e ->
      if e.src < 0 || e.src >= nstate || e.dst < 0 || e.dst >= nstate then refuse ord_ir "an edge names a state outside the table";
      List.iter
        (function
          | Out_lit _ | Out_symbol -> ()
          | Out_copy c | Out_byte (c, _) -> if c < 0 || c >= ncomp then refuse ord_ir "an output names a component outside the table")
        e.output;
      let last = ref (-1) in
      List.iter
        (fun w ->
          if w.wcomp < 0 || w.wcomp >= ncomp then refuse ord_ir "a write names a component outside the table";
          if w.wcomp < !last then refuse ord_ir "writes are not sorted by component";
          last := w.wcomp;
          match w.source with
          | Lit _ | Symbol -> ()
          | Copy c -> if c < 0 || c >= ncomp then refuse ord_ir "a copy names a component outside the table"
          | Atom (ai, ops) ->
              (* the signature of the use is the shared rules atoms, run below on every edge; what an object must hold here is only its indices *)
              if ai < 0 || ai >= Array.length table.atoms then refuse ord_atom "AtomMismatch: a use names an atom outside the table";
              List.iter
                (function
                  | Op_lit _ | Op_symbol -> ()
                  | Op_copy c -> if c < 0 || c >= ncomp then refuse ord_ir "an operand names a component outside the table"
                  | Op_view cs ->
                      if Array.length cs <> 4 then refuse ord_atom "a view names four components";
                      Array.iter (fun c -> if c < 0 || c >= ncomp then refuse ord_ir "a view names a component outside the table") cs)
                ops)
        e.writes)
    table.edges;
  (match Data_admission.atoms ~comps:(shared_comps table) ~symbol_width:table.symbol_width ~edges:(shared_edges table) with
   | Some r -> refuse_rule r
   | None -> ());
  (match Data_admission.typing ~comps:(shared_comps table) ~symbol_width:table.symbol_width ~edges:(shared_edges table) with
   | Some r -> refuse_rule r
   | None -> ());
  (* atoms are bound to the built-ins this binary runs: an object built against others is stale *)
  (match Array.length table.atoms, table.binding with
   | 0, None -> ()
   | 0, Some _ -> refuse ord_atom "an object without atoms carries an atom binding"
   | _, None -> refuse ord_atom "an object with atoms carries no atom binding"
   | _, Some (_, _, builtins) ->
       if builtins <> Atom_bindings.builtin_digest then refuse ord_atom "the built-ins of the object differ from the built-ins of this binary (stale)");
  let rec ascending = function a :: (b :: _ as r) -> String.compare a.Atom_catalogue.atom b.Atom_catalogue.atom < 0 && ascending r | _ -> true in
  if not (ascending (Array.to_list table.atoms)) then refuse ord_atom "the atoms are not strictly ascending by name";
  Array.iter
    (fun (a : Atom_catalogue.resolved) ->
      if Atom_catalogue.builtin a.Atom_catalogue.atom = None then refuse ord_atom (a.Atom_catalogue.atom ^ " has no built-in in this binary");
      if a.Atom_catalogue.lowering <> "vm" && a.Atom_catalogue.lowering <> "aarch64" then refuse ord_atom "an atom names a lowering outside the closed list";
      if not (Atom_catalogue.clauses_ok a) then refuse ord_atom (a.Atom_catalogue.atom ^ ": the clauses the object carries do not hash to its entry digest or disagree with its widths");
      if a.Atom_catalogue.cost < 1 then refuse ord_atom "an atom costs at least one")
    table.atoms;
  (* the scrutinee of each control state, and the tiling of its range by its edges (one sorted sweep) *)
  Array.iteri
    (fun s scrut ->
      let indexed = List.filter (fun (_, e) -> e.src = s) (List.mapi (fun i e -> (i + 1, e)) (Array.to_list table.edges)) in
      let outs = List.map snd indexed in
      match scrut with
      | No_scrut ->
          if List.length outs > 1 then
            refuse ord_ir "a state with several edges and no scrutinee is not compelled (no choose rung on the data rail)";
          List.iter (fun e -> if e.is_end || e.intervals <> [] then refuse ord_ir "a state without a scrutinee has an edge with a case") outs
      | Comp_scrut c ->
          if c < 0 || c >= ncomp then refuse ord_ir "a scrutinee names a component outside the table";
          if List.exists (fun e -> e.is_end) outs then refuse ord_ir "an end edge belongs to a reading state";
          if List.exists (fun e -> e.intervals = []) outs then refuse ord_ir "an edge of a scrutinised state has no case";
          let ivs = List.map (fun (i, e) -> (i, e.intervals)) indexed in
          check_canonical ~what:(Printf.sprintf "state %s" table.states.(s)) ivs;
          (match Data_admission.tiling ~state:(s + 1) ~bits:(bits_of table.comps.(c).cty) ~top:(max_value table.comps.(c).cty) ivs with
           | Some r -> refuse_rule r
           | None -> ())
      | Symbol_scrut ->
          let w = match table.symbol_width with Some w -> w | None -> refuse ord_ir "a symbol scrutinee in a machine without input" in
          let ends = List.length (List.filter (fun e -> e.is_end) outs) in
          let symbols = List.filter (fun (_, e) -> not e.is_end) indexed in
          let ivs = List.map (fun (i, e) -> (i, e.intervals)) symbols in
          check_canonical ~what:(Printf.sprintf "state %s" table.states.(s)) ivs;
          (match Data_admission.reading_state ~state:(s + 1) ~width:w ~ends ~symbols:ivs with
           | Some r -> refuse_rule r
           | None -> ()))
    table.scruts;
  (let compute = List.filter_map (fun e -> if table.scruts.(e.src) <> Symbol_scrut then Some (e.src, e.dst) else None) (Array.to_list table.edges) in
   match Data_admission.compute_cycle ~n:nstate compute with
   | Some r -> refuse_rule r
   | None -> ())

(* ---- admission of the canonical Scry IR --------------------------------------------------------- *)

let top_level =
  [ "states"; "initial"; "input"; "components"; "events"; "compass"; "narrative"; "rune-source"; "postconditions"; "rungs"; "transitions" ]

let head_of = function Sexp.List (Sexp.Atom head :: _) -> head | _ -> refuse ord_ir "a clause is not headed by an atom"

let clause name items =
  List.find_map (function Sexp.List (Sexp.Atom head :: rest) when String.equal head name -> Some rest | _ -> None) items

let no_duplicates items = List.length (List.sort_uniq String.compare items) = List.length items

let atoms items = List.map (function Sexp.Atom v -> v | Sexp.List _ -> refuse ord_ir "an atom is expected") items

let index_of what names name =
  let rec find i = function
    | [] -> refuse ord_ir (Printf.sprintf "%s '%s' is not declared" what name)
    | head :: rest -> if String.equal head name then i else find (i + 1) rest
  in
  find 0 names

let parse_u64 s =
  if not (s <> "" && String.for_all (fun c -> c >= '0' && c <= '9') s && (String.length s = 1 || s.[0] <> '0')) then
    refuse ord_ir "a value is a canonical decimal";
  match Int64.of_string_opt ("0u" ^ s) with Some v -> v | None -> refuse ord_ir "a value exceeds 64 bits"

let value_of_literal ?(checked = true) ty text =
  match ty with
  | U _ ->
      let v = parse_u64 text in
      (* the value written to a component is checked against its range by the shared typing (literal-out-of-range) *)
      if checked && ucmp v (max_value ty) > 0 then refuse ord_ir (Printf.sprintf "%s is outside the range of its component" text);
      v
  | Enum names ->
      let rec find i = if i >= Array.length names then refuse ord_ir (Printf.sprintf "'%s' is not a value of the enum" text) else if names.(i) = text then Int64.of_int i else find (i + 1) in
      find 0

(* merge the intervals of one edge into the canonical list: sorted, disjoint, adjacent ones merged *)
let canonical intervals =
  let sorted = List.sort (fun (a, _) (b, _) -> ucmp a b) intervals in
  let rec go acc = function
    | [] -> List.rev acc
    | (lo, hi) :: rest -> (
        match acc with
        | (plo, phi) :: acc' when ucmp phi (-1L) <> 0 && ucmp (Int64.add phi 1L) lo >= 0 ->
            if ucmp lo phi <= 0 then refuse ord_ir "an edge names a value twice"
            else go ((plo, if ucmp hi phi > 0 then hi else phi) :: acc') rest
        | _ -> go ((lo, hi) :: acc) rest)
  in
  go [] sorted

let parse_hex_literal ~width text =
  (* L:HEX, the existing symbol literal: L is the byte count and must equal the declared width *)
  match String.index_opt text ':' with
  | None -> refuse ord_ir "a symbol literal is L:HEX"
  | Some i ->
      let l = String.sub text 0 i and hex = String.sub text (i + 1) (String.length text - i - 1) in
      if int_of_string_opt l <> Some width || String.length hex <> 2 * width then
        refuse ord_ir "a symbol literal must be exactly as many bytes as the declared symbol";
      String.fold_left
        (fun acc c ->
          let d = match c with '0' .. '9' -> Char.code c - 48 | 'a' .. 'f' -> Char.code c - 87 | _ -> refuse ord_ir "a symbol literal is lowercase hexadecimal" in
          Int64.logor (Int64.shift_left acc 4) (Int64.of_int d))
        0L hex

(* the catalogue, the receipts and the lowering a weave resolves its atoms against: named by the caller, never defaulted *)
type atom_inputs = { catalogue : string; receipts : string; lowering : string }

let admit ?atoms:(atom_inputs : atom_inputs option) ~entry ir =
  if String.length ir > max_ir then refuse ord_bound "the IR exceeds the profile bound";
  let sexp = match Parsexp.Single.parse_string ir with Ok v -> v | Error _ -> refuse ord_ir "the IR is not an S-expression" in
  let name, items =
    match sexp with
    | Sexp.List (Sexp.Atom "actor" :: Sexp.Atom name :: items) -> (name, items)
    | Sexp.List (Sexp.Atom _ :: _) -> refuse ord_kind "the IR has no actor head"
    | _ -> refuse ord_ir "the IR is not an actor"
  in
  let heads = List.map head_of items in
  List.iter (fun h -> if not (List.mem h top_level) then refuse ord_kind (Printf.sprintf "the field (%s …) is outside the closed vocabulary of this profile" h)) heads;
  if not (no_duplicates heads) then refuse ord_ir "a clause is repeated";
  if not (String.equal entry name) then refuse ord_entry "the entry names no machine of the IR";
  if not (legal_identifier name) then refuse ord_identity "the machine name is not a legal identifier";
  let use_order : (string * int) list ref = ref [] in
  let state_ids = atoms (match clause "states" items with Some r -> r | None -> refuse ord_ir "no states") in
  let initial_id = match clause "initial" items with Some [ Sexp.Atom a ] -> a | _ -> refuse ord_ir "no initial state" in
  if state_ids = [] || not (no_duplicates state_ids) then refuse ord_ir "the states are empty or repeated";
  List.iter (fun id -> if not (legal_identifier id) then refuse ord_identity "a state is not a legal identifier") state_ids;
  let initial = index_of "state" state_ids initial_id in
  (* components, in declared order *)
  let comps =
    match clause "components" items with
    | None -> [||]
    | Some entries ->
        Array.of_list
          (List.map
             (function
               | Sexp.List [ Sexp.Atom "component"; Sexp.Atom cname; ty ] ->
                   if not (legal_identifier cname) then refuse ord_identity "a component is not a legal identifier";
                   let cty =
                     match ty with
                     | Sexp.List [ Sexp.Atom "u"; Sexp.Atom n ] -> (
                         match int_of_string_opt n with
                         | Some n when n >= 0 && n <= 64 -> U n
                         | _ -> refuse ord_ir "(u N) needs N from 0 to 64")
                     | Sexp.List (Sexp.Atom "enum" :: vs) ->
                         let vs = atoms vs in
                         if vs = [] || not (no_duplicates vs) then refuse ord_ir "an enum needs distinct names, at least one";
                         List.iter (fun v -> if not (legal_identifier v) then refuse ord_identity "an enum value is not a legal identifier") vs;
                         Enum (Array.of_list vs)
                     | _ -> refuse ord_ir "a component type is (u N) or (enum …)"
                   in
                   { cname; cty }
               | _ -> refuse ord_ir "a component is (component NAME TYPE)")
             entries)
  in
  if not (no_duplicates (Array.to_list (Array.map (fun c -> c.cname) comps))) then refuse ord_ir "a component is declared twice";
  let comp_ids = Array.to_list (Array.map (fun c -> c.cname) comps) in
  let comp_index n = index_of "component" comp_ids n in
  (* the input declaration: the symbol width; the type name labels the edges *)
  let symbol_type, symbol_width, stream_max =
    match clause "input" items with
    | None -> (None, None, 0)
    | Some body ->
        let ty, w =
          match clause "symbol" body with
          | Some [ Sexp.Atom ty; Sexp.List [ Sexp.Atom "bytes"; Sexp.Atom w ] ] -> (
              match int_of_string_opt w with
              | Some w when w >= 0 -> (ty, w)   (* the bound of the symbol is the shared rule symbol-width, run by validate before the width is used *)
              | Some _ -> refuse ord_ir "the symbol width is an integer"
              | None -> refuse ord_ir "the symbol width is an integer")
          | _ -> refuse ord_ir "the input declares (symbol TYPE (bytes W))"
        in
        let n =
          match clause "stream" body with
          | Some [ Sexp.List [ Sexp.Atom "vector"; Sexp.Atom n; Sexp.Atom sty ] ] when sty = ty -> (
              match int_of_string_opt n with
              | Some n when n >= 0 && n <= 65_535 -> n
              | _ -> refuse ord_bound "the stream bound is an integer from 0 to 65535")
          | _ -> refuse ord_ir "the input declares (stream (vector N TYPE))"
        in
        (Some ty, Some w, n)
  in
  (* the transitions *)
  let transitions = match clause "transitions" items with Some r -> r | None -> refuse ord_ir "no transitions" in
  let parsed =
    List.map
      (function
        | Sexp.List (Sexp.Atom "transition" :: body) ->
            let heads = List.map head_of body in
            List.iter
              (fun h ->
                if not (List.mem h [ "from"; "to"; "on"; "input"; "emits"; "data" ]) then
                  refuse ord_kind (Printf.sprintf "the transition field (%s …) is not carried by this profile" h))
              heads;
            if not (no_duplicates heads) then refuse ord_ir "a transition clause is repeated";
            let one n = match clause n body with Some [ Sexp.Atom a ] -> a | _ -> refuse ord_ir (Printf.sprintf "a transition needs (%s X)" n) in
            (match clause "emits" body with
             | None | Some [] -> ()
             | Some _ -> refuse ord_kind "an emitted signal is not carried by this profile");
            let src = index_of "state" state_ids (one "from") and dst = index_of "state" state_ids (one "to") in
            (* the label, then the data clause *)
            let label =
              match clause "input" body with
              | None -> `None
              | Some _ when symbol_width = None -> refuse ord_ir "an input label in a machine without an input declaration"
              | Some [ Sexp.Atom "end" ] -> `End
              | Some [ Sexp.List [ Sexp.Atom "symbol"; Sexp.Atom ty; Sexp.Atom what ] ] ->
                  if Some ty <> symbol_type then refuse ord_ir "the label names another symbol type";
                  let w = match symbol_width with Some w -> w | None -> 0 in
                  if what = "any" then `Any else `Lit (parse_hex_literal ~width:w what)
              | Some _ -> refuse ord_ir "a malformed input label"
            in
            let data = match clause "data" body with Some d -> d | None -> [] in
            let on_value, nexts =
              List.fold_left
                (fun (ov, ns) d ->
                  match d with
                  | Sexp.List [ Sexp.Atom "on-value"; Sexp.Atom c; set ] -> (
                      if ov <> None then refuse ord_ir "more than one scrutinee on an edge";
                      let ci = comp_index c in
                      let ty = comps.(ci).cty in
                      match set with
                      | Sexp.List (Sexp.Atom "set" :: vs) ->
                          let vs = List.map (fun v -> let x = value_of_literal ty (List.hd (atoms [ v ])) in (x, x)) vs in
                          if vs = [] then refuse ord_ir "an empty (set)";
                          (Some (ci, canonical vs), ns)
                      | Sexp.List [ Sexp.Atom "range"; Sexp.Atom lo; Sexp.Atom hi ] -> (
                          match ty with
                          | Enum _ -> refuse ord_ir "an enum has no order, so it takes (set …)"
                          | U _ ->
                              let lo = value_of_literal ty lo and hi = value_of_literal ty hi in
                              if ucmp lo hi > 0 then refuse ord_ir "a range has its lower bound above its upper bound";
                              (Some (ci, [ (lo, hi) ]), ns))
                      | _ -> refuse ord_ir "a scrutinee set is (set …) or (range LO HI)")
                  | Sexp.List [ Sexp.Atom "next"; Sexp.Atom c; expr ] ->
                      let ci = comp_index c in
                      let ty = comps.(ci).cty in
                      let source =
                        match expr with
                        | Sexp.Atom lit -> Lit (value_of_literal ~checked:false ty lit)
                        | Sexp.List [ Sexp.Atom "old"; Sexp.Atom c2 ] -> Copy (comp_index c2)
                        | Sexp.List [ Sexp.Atom "symbol" ] -> Symbol
                        | Sexp.List (Sexp.Atom "atom" :: Sexp.Atom aname :: operands) ->
                            if not (legal_identifier aname) then refuse ord_atom "an atom name is not a legal identifier";
                            let ops =
                              List.map
                                (function
                                  | Sexp.Atom lit -> Op_lit (parse_u64 lit)
                                  | Sexp.List [ Sexp.Atom "old"; Sexp.Atom c2 ] -> Op_copy (comp_index c2)
                                  | Sexp.List [ Sexp.Atom "symbol" ] -> Op_symbol
                                  | Sexp.List [ Sexp.Atom "view"; Sexp.Atom c0; Sexp.Atom c1; Sexp.Atom c2; Sexp.Atom c3 ] ->
                                      Op_view [| comp_index c0; comp_index c1; comp_index c2; comp_index c3 |]
                                  | _ -> refuse ord_ir "an atom operand is a literal, (old C), (symbol) or (view C C C C)")
                                operands
                            in
                            (* provisional index: the order of first use, rewritten below to the ascending order of the table *)
                            let k = match List.assoc_opt aname !use_order with
                              | Some k -> k
                              | None -> let k = List.length !use_order in use_order := !use_order @ [ (aname, k) ]; k
                            in
                            Atom (k, ops)
                        | _ -> refuse ord_ir "a write is a literal, (old C), (symbol) or (atom …)"
                      in
                      (ov, { wcomp = ci; source } :: ns)
                  | Sexp.List (Sexp.Atom "output" :: _) -> (ov, ns)
                  | _ -> refuse ord_ir "a data clause is (on-value …), (next …) or (output …)")
                (None, []) data
            in
            let writes = List.sort (fun a b -> compare a.wcomp b.wcomp) nexts in
            let output =
              List.concat_map
                (function
                  | Sexp.List (Sexp.Atom "output" :: bytes) ->
                      if bytes = [] then refuse ord_ir "an output declares at least one byte";
                      List.map
                        (function
                          | Sexp.Atom lit -> (match int_of_string_opt lit with Some n when n >= 0 && n <= 255 -> Out_lit n | _ -> refuse ord_ir "an output byte is an integer from 0 to 255")
                          | Sexp.List [ Sexp.Atom "old"; Sexp.Atom c ] -> Out_copy (comp_index c)
                          | Sexp.List [ Sexp.Atom "symbol" ] -> Out_symbol
                          | Sexp.List [ Sexp.Atom "byte"; Sexp.Atom k; Sexp.Atom c ] -> (match int_of_string_opt k with Some k when k >= 0 && k < 8 -> Out_byte (comp_index c, k) | _ -> refuse ord_ir "a selected byte is a position from 0 to 7")
                          | _ -> refuse ord_ir "an output byte is a literal, (old C), (symbol) or (byte K C)")
                        bytes
                  | _ -> [])
                data
            in
            (src, dst, label, on_value, writes, output)
        | _ -> refuse ord_ir "a transition is (transition …)")
      transitions
  in
  (* one scrutinee per state: derived from its edges, then validated by the tiling *)
  let scruts = Array.make (List.length state_ids) No_scrut in
  List.iter
    (fun (src, _, label, on_value, _, _) ->
      let this =
        match label, on_value with
        | `None, None -> No_scrut
        | `None, Some (c, _) -> Comp_scrut c
        | (`Any | `Lit _ | `End), None -> Symbol_scrut
        | _, Some _ -> refuse ord_ir "an edge is scrutinised by both the input symbol and a component"
      in
      match scruts.(src), this with
      | No_scrut, _ -> if this <> No_scrut then scruts.(src) <- this
      | a, b -> if b <> No_scrut && a <> b then refuse ord_ir "the edges of a state do not share one scrutinee"
      )
    parsed;
  (* an unscrutinised edge beside a scrutinised one is a state with and without a case *)
  List.iter
    (fun (src, _, label, on_value, _, _) ->
      if scruts.(src) <> No_scrut && label = `None && on_value = None then refuse ord_ir "a state has edges with and without a scrutinee")
    parsed;
  let edges =
    Array.of_list
      (List.map
         (fun (src, dst, label, on_value, writes, output) ->
           let w = match symbol_width with Some w -> w | None -> 0 in
           let intervals, is_end =
             match label, on_value with
             | `None, None -> ([], false)
             | `None, Some (_, ivs) -> (ivs, false)
             | `Any, _ -> ([ (0L, symbol_max w) ], false)
             | `Lit v, _ -> ([ (v, v) ], false)
             | `End, _ -> ([], true)
           in
           { src; dst; intervals; is_end; writes; output })
         parsed)
  in
  (* resolve the atoms against the closed catalogue; the table indexes them in ascending order of name *)
  let resolved, binding, edges =
    match !use_order with
    | [] -> ([||], None, edges)
    | uses ->
        let inputs = match atom_inputs with
          | Some i -> i
          | None -> refuse ord_atom "UnknownAtom: an atom is used and the weave names no catalogue and no receipts"
        in
        (* the language rules on the use of an atom, against the catalogue that this toolchain carries: the rules that Scry ran on the source *)
        (let names = Array.of_list (List.map fst (List.sort (fun (_, a) (_, b) -> compare a b) uses)) in
         let pinned ai ops =
           Data_admission.Atom
             { Data_admission.sg = (if ai >= 0 && ai < Array.length names then Atom_pinned.signature names.(ai) else Data_admission.Unknown);
               ops = List.map shared_operand ops }
         in
         let sc = Array.map (fun c -> match c.cty with U n -> Data_admission.U n | Enum vs -> Data_admission.Enum (Array.length vs)) comps in
         let se = shared_edges_of ~atom:pinned edges in
         match Data_admission.bounds ~comps:sc ~symbol_width ~edges:se with
         | Some r -> refuse_rule r
         | None ->
             (match Data_admission.atoms ~comps:sc ~symbol_width ~edges:se with
              | Some r -> refuse_rule r
              | None -> ()));
        let rs =
          try Atom_catalogue.resolve ~catalogue:inputs.catalogue ~receipts:inputs.receipts ~lowering:inputs.lowering (List.map fst uses)
          with Atom_catalogue.Refuse (kind, reason) -> refuse ord_atom (kind ^ ": " ^ reason)
        in
        (* the entry that the object will carry is the entry of the pinned catalogue: the caller's file cannot change a signature *)
        List.iter
          (fun (a : Atom_catalogue.resolved) ->
            if Some a.Atom_catalogue.entry_digest <> Atom_pinned.entry_digest a.Atom_catalogue.atom then
              refuse ord_atom (Printf.sprintf "InvalidCatalogue: the entry of %s is not the entry of the catalogue this toolchain carries" a.Atom_catalogue.atom))
          rs;
        let rs = Array.of_list rs in
        let final name = let rec go i = if rs.(i).Atom_catalogue.atom = name then i else go (i + 1) in go 0 in
        let remap = List.map (fun (name, k) -> (k, final name)) uses in
        let edges =
          Array.map
            (fun e ->
              { e with
                writes =
                  List.map (fun w -> match w.source with Atom (k, ops) -> { w with source = Atom (List.assoc k remap, ops) } | _ -> w) e.writes })
            edges
        in
        (rs, Some (Atom_catalogue.catalogue_digest inputs.catalogue, Atom_catalogue.catalogue_digest inputs.receipts, Atom_bindings.builtin_digest), edges)
  in
  let table = { name; comps; states = Array.of_list state_ids; initial; scruts; symbol_width; stream_max; edges; atoms = resolved; binding } in
  validate table;
  table

(* The inspector's second reading: with the catalogue and the receipts the object names, every atom of the object must be
   what resolution gives now (entry digest, receipt, cost, widths) and the binding must name those very texts. An object
   resolved against another catalogue, or whose receipts have since gone stale, is refused. *)
let verify_atoms table (inputs : atom_inputs) =
  if Array.length table.atoms = 0 then Ok ()
  else
    match table.binding with
    | None -> Error ord_atom
    | Some (c, r, _) ->
        if c <> Atom_catalogue.catalogue_digest inputs.catalogue || r <> Atom_catalogue.catalogue_digest inputs.receipts then Error ord_atom
        else (
          let lowering = table.atoms.(0).Atom_catalogue.lowering in
          match Atom_catalogue.resolve ~catalogue:inputs.catalogue ~receipts:inputs.receipts ~lowering
                  (Array.to_list (Array.map (fun (a : Atom_catalogue.resolved) -> a.Atom_catalogue.atom) table.atoms)) with
          | exception Atom_catalogue.Refuse _ -> Error ord_atom
          | rs -> if rs = Array.to_list table.atoms then Ok () else Error ord_atom)

(* ---- the certificate and the plan ---------------------------------------------------------------- *)

type certificate = {
  c_width_bits : int;
  c_components : int;
  c_states : int;
  c_edges : int;
  c_cost_bound : int;       (* the maximum over every joint edge: one per component written, plus the atom costs (none yet) *)
  c_question_bound : int;   (* the symbol, when the machine reads input *)
  c_stream_max : int;       (* the declared bound on the symbols of one stream *)
  c_steps_per_symbol : int; (* the most steps between two symbols (the longest compute chain plus the consuming step); the chain alone without input *)
  c_run_bound : int;        (* the most steps of one whole run *)
  c_emit_bound : int;       (* the most output bytes any edge declares; 0 when none does *)
}

(* one per component written, plus the declared cost of every atom of the edge (sequence adds, choice takes the maximum) *)
let edge_cost table e =
  List.fold_left
    (fun total w -> total + 1 + (match w.source with Atom (ai, _) -> table.atoms.(ai).Atom_catalogue.cost | _ -> 0))
    0 e.writes

let certificate table =
  let _, _, total = layout table in
  { c_width_bits = total; c_components = Array.length table.comps; c_states = Array.length table.states;
    c_edges = Array.length table.edges;
    c_cost_bound = Array.fold_left (fun m e -> max m (edge_cost table e)) 0 table.edges;
    c_question_bound = (match table.symbol_width with Some _ -> 1 | None -> 0);
    c_stream_max = table.stream_max;
    c_steps_per_symbol = (match run_bounds table with Ok (a, _) -> a | Error _ -> 0);
    c_run_bound = (match run_bounds table with Ok (_, b) -> b | Error _ -> 0);
    c_emit_bound = Array.fold_left (fun m e -> max m (List.length e.output)) 0 table.edges }

let ty_text = function U n -> Printf.sprintf "u%d" n | Enum names -> "enum:" ^ String.concat "," (Array.to_list names)
let scrut_text table = function
  | No_scrut -> "none" | Symbol_scrut -> "symbol" | Comp_scrut c -> "component:" ^ table.comps.(c).cname
let operand_text table = function
  | Op_lit v -> Printf.sprintf "lit:%Lu" v | Op_copy c -> "copy:" ^ table.comps.(c).cname | Op_symbol -> "symbol"
  | Op_view cs -> "view:" ^ String.concat "," (Array.to_list (Array.map (fun c -> table.comps.(c).cname) cs))
let outbyte_text table = function
  | Out_lit n -> Printf.sprintf "lit:%d" n | Out_copy c -> "copy:" ^ table.comps.(c).cname | Out_symbol -> "symbol"
  | Out_byte (c, k) -> Printf.sprintf "byte:%d:%s" k table.comps.(c).cname
let source_text table = function
  | Lit v -> Printf.sprintf "lit:%Lu" v | Copy c -> "copy:" ^ table.comps.(c).cname | Symbol -> "symbol"
  | Atom (ai, ops) ->
      Printf.sprintf "atom:%s(%s)" table.atoms.(ai).Atom_catalogue.atom (String.concat ";" (List.map (operand_text table) ops))

let plan_text table =
  let b = Buffer.create 512 in
  let c = certificate table in
  Buffer.add_string b (Printf.sprintf "machine-data-v1 %s\n" table.name);
  Buffer.add_string b
    (Printf.sprintf "certificate width_bits=%d components=%d states=%d edges=%d cost_bound=%d question_bound=%d stream_max=%d steps_per_symbol=%d run_bound=%d emit_bound=%d emit_per_symbol=%d\n"
       c.c_width_bits c.c_components c.c_states c.c_edges c.c_cost_bound c.c_question_bound c.c_stream_max c.c_steps_per_symbol c.c_run_bound c.c_emit_bound (emit_per_symbol table));
  let offsets, widths, _ = layout table in
  Array.iteri
    (fun i comp -> Buffer.add_string b (Printf.sprintf "component %d %s %s offset=%d bits=%d\n" i comp.cname (ty_text comp.cty) offsets.(i) widths.(i)))
    table.comps;
  (match table.symbol_width with Some w -> Buffer.add_string b (Printf.sprintf "input symbol bytes=%d\n" w) | None -> ());
  Array.iteri
    (fun i (a : Atom_catalogue.resolved) ->
      Buffer.add_string b
        (Printf.sprintf "atom %d %s entry=%s receipt=%s lowering=%s cost=%d in=%s out=%d\n" i a.Atom_catalogue.atom a.Atom_catalogue.entry_digest
           a.Atom_catalogue.receipt a.Atom_catalogue.lowering a.Atom_catalogue.cost
           (String.concat "," (List.map string_of_int a.Atom_catalogue.in_widths)) a.Atom_catalogue.out_width))
    table.atoms;
  (match table.binding with
   | Some (c, r, bi) -> Buffer.add_string b (Printf.sprintf "binding catalogue=%s receipts=%s builtins=%s\n" c r bi)
   | None -> ());
  let chain = match chains table with Ok c -> c | Error _ -> Array.make (Array.length table.states) 0 in
  Array.iteri
    (fun i s ->
      Buffer.add_string b
        (Printf.sprintf "state %d %s%s scrutinee=%s chain=%d\n" i s (if i = table.initial then " initial" else "") (scrut_text table table.scruts.(i)) chain.(i)))
    table.states;
  Array.iteri
    (fun i e ->
      Buffer.add_string b
        (Printf.sprintf "edge %d %s->%s %s intervals=%s writes=%s%s\n" i table.states.(e.src) table.states.(e.dst)
           (if e.is_end then "end" else "case")
           (String.concat "," (List.map (fun (lo, hi) -> Printf.sprintf "%Lu-%Lu" lo hi) e.intervals))
           (String.concat "," (List.map (fun w -> table.comps.(w.wcomp).cname ^ "=" ^ source_text table w.source) e.writes))
           (if e.output = [] then "" else " output=" ^ String.concat "," (List.map (outbyte_text table) e.output))))
    table.edges;
  Buffer.contents b

let plan_digest table = digest (plan_text table)

(* ---- the object: the RUNEFAB1 container with its own profile id, flat indexable tables ---------------- *)

let put_value b ~bytes v =
  for k = bytes - 1 downto 0 do
    Weave_core.add_u8 b (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * k)) 0xffL))
  done

let scrut_bytes table = function
  | No_scrut -> 0
  | Symbol_scrut -> (match table.symbol_width with Some w -> w | None -> 0)
  | Comp_scrut c -> bytes_of_bits (bits_of table.comps.(c).cty)

(* a receipt id is an identifier, or "-" when the phase is held by a theorem or a derivation alone *)
let put_text b text = Weave_core.add_u16 b (String.length text); Buffer.add_string b text

let encode_payload ?seal ?run table =
  let b = Buffer.create 1024 in
  Weave_core.add_u16 b (Array.length table.comps);
  Weave_core.add_u16 b (Array.length table.states);
  Weave_core.add_u16 b table.initial;
  Weave_core.add_u16 b (Array.length table.edges);
  Weave_core.add_u16 b (Array.length table.atoms);
  (match table.symbol_width with None -> Weave_core.add_u8 b 0xff | Some w -> Weave_core.add_u8 b w; Weave_core.add_u16 b table.stream_max);
  (* the atoms, ascending by name: the entry digest recomputed by the Weave, the receipt, the lowering, the declared cost
     and the widths; then the binding (the catalogue, the receipts and the built-ins this object was resolved against) *)
  Array.iter
    (fun (a : Atom_catalogue.resolved) ->
      Weave_core.add_identifier b a.Atom_catalogue.atom;
      Buffer.add_string b (Weave_core.digest_of_hex a.Atom_catalogue.entry_digest);
      Weave_core.add_u32 b (Int32.of_int (String.length a.Atom_catalogue.clauses));
      Buffer.add_string b a.Atom_catalogue.clauses;
      put_text b a.Atom_catalogue.receipt;
      Weave_core.add_identifier b a.Atom_catalogue.lowering;
      Weave_core.add_u32 b (Int32.of_int a.Atom_catalogue.cost);
      Weave_core.add_u8 b (List.length a.Atom_catalogue.in_widths);
      List.iter (Weave_core.add_u8 b) a.Atom_catalogue.in_widths;
      Weave_core.add_u8 b a.Atom_catalogue.out_width)
    table.atoms;
  (match table.binding with
   | Some (c, r, bi) -> List.iter (fun h -> Buffer.add_string b (Weave_core.digest_of_hex h)) [ c; r; bi ]
   | None -> ());
  Array.iter
    (fun c ->
      Weave_core.add_identifier b c.cname;
      match c.cty with
      | U n -> Weave_core.add_u8 b 0; Weave_core.add_u8 b n
      | Enum names ->
          Weave_core.add_u8 b 1;
          Weave_core.add_u16 b (Array.length names);
          Array.iter (Weave_core.add_identifier b) names)
    table.comps;
  Array.iteri
    (fun i s ->
      Weave_core.add_identifier b s;
      match table.scruts.(i) with
      | No_scrut -> Weave_core.add_u8 b 0
      | Comp_scrut c -> Weave_core.add_u8 b 1; Weave_core.add_u16 b c
      | Symbol_scrut -> Weave_core.add_u8 b 2)
    table.states;
  Array.iter
    (fun e ->
      Weave_core.add_u16 b e.src;
      Weave_core.add_u16 b e.dst;
      Weave_core.add_u8 b (if e.is_end then 1 else 0);
      let sb = scrut_bytes table table.scruts.(e.src) in
      Weave_core.add_u16 b (List.length e.intervals);
      List.iter (fun (lo, hi) -> put_value b ~bytes:sb lo; put_value b ~bytes:sb hi) e.intervals;
      Weave_core.add_u16 b (List.length e.writes);
      List.iter
        (fun w ->
          Weave_core.add_u16 b w.wcomp;
          let vb = bytes_of_bits (bits_of table.comps.(w.wcomp).cty) in
          match w.source with
          | Lit v -> Weave_core.add_u8 b 0; put_value b ~bytes:vb v
          | Copy c -> Weave_core.add_u8 b 1; Weave_core.add_u16 b c
          | Symbol -> Weave_core.add_u8 b 2
          | Atom (ai, ops) ->
              Weave_core.add_u8 b 3;
              Weave_core.add_u16 b ai;
              Weave_core.add_u8 b (List.length ops);
              List.iter2
                (fun op width ->
                  match op with
                  | Op_lit v -> Weave_core.add_u8 b 0; put_value b ~bytes:(bytes_of_bits width) v
                  | Op_copy c -> Weave_core.add_u8 b 1; Weave_core.add_u16 b c
                  | Op_symbol -> Weave_core.add_u8 b 2
                  | Op_view cs -> Weave_core.add_u8 b 3; Array.iter (fun c -> Weave_core.add_u16 b c) cs)
                ops table.atoms.(ai).Atom_catalogue.in_widths)
        e.writes;
      Weave_core.add_u8 b (List.length e.output);
      List.iter
        (function
          | Out_lit n -> Weave_core.add_u8 b 0; Weave_core.add_u8 b n
          | Out_copy c -> Weave_core.add_u8 b 1; Weave_core.add_u16 b c
          | Out_symbol -> Weave_core.add_u8 b 2
          | Out_byte (c, k) -> Weave_core.add_u8 b 3; Weave_core.add_u16 b c; Weave_core.add_u8 b k)
        e.output)
    table.edges;
  let c = certificate table in
  Weave_core.add_u32 b (Int32.of_int c.c_width_bits);
  Weave_core.add_u32 b (Int32.of_int c.c_cost_bound);
  Weave_core.add_u16 b c.c_question_bound;
  Weave_core.add_u32 b (Int32.of_int c.c_steps_per_symbol);
  Weave_core.add_u32 b (Int32.of_int (match run with Some r -> r | None -> c.c_run_bound));
  Buffer.add_string b (match seal with Some d -> d | None -> plan_digest table);
  Buffer.contents b

let encode_object ?seal ?run ~profile_digest ~source_sha ~table () =
  let payload = encode_payload ?seal ?run table in
  let b = Buffer.create (256 + String.length payload) in
  Buffer.add_string b Weave_core.object_magic;
  Weave_core.add_u16 b 1;
  Weave_core.add_identifier b "rune";
  Weave_core.add_u16 b 1;
  Weave_core.add_identifier b profile_id;
  Weave_core.add_u16 b profile_version;
  Buffer.add_string b profile_digest;
  Weave_core.add_identifier b payload_kind;
  Weave_core.add_u16 b 1;
  Weave_core.add_identifier b table.name;
  Buffer.add_string b source_sha;
  Weave_core.add_u32 b (Int32.of_int (String.length payload));
  Buffer.add_string b (digest payload);
  Buffer.add_string b payload;
  Buffer.contents b

exception Malformed

let repeat n f =
  let acc = ref [] in
  for _ = 1 to n do acc := f () :: !acc done;
  List.rev !acc

let decode_payload ~name payload =
  let length = String.length payload in
  let pos = ref 0 in
  let need n = if n < 0 || !pos + n > length then raise Malformed in
  let u8 () = need 1; let v = Char.code payload.[!pos] in incr pos; v in
  let u16 () = need 2; let v = Weave_core.get_u16 payload !pos in pos := !pos + 2; v in
  let u32 () = need 4; let v = Int64.to_int (Int64.logand (Int64.of_int32 (Weave_core.get_u32 payload !pos)) 0xffffffffL) in pos := !pos + 4; v in
  let ident () =
    let n = u16 () in
    if n < 1 || n > max_identifier then raise Malformed;
    need n;
    let v = String.sub payload !pos n in
    pos := !pos + n;
    if not (legal_identifier v) then raise Malformed;
    v
  in
  let value ~bytes =
    need bytes;
    let v = ref 0L in
    for _ = 1 to bytes do v := Int64.logor (Int64.shift_left !v 8) (Int64.of_int (Char.code payload.[!pos])); incr pos done;
    !v
  in
  let ncomp = u16 () in
  let nstate = u16 () in
  let initial = u16 () in
  let nedge = u16 () in
  let natom = u16 () in
  let sw = u8 () in
  let symbol_width = if sw = 0xff then None else if sw <= max_symbol_bytes then Some sw else raise Malformed in
  let stream_max = if symbol_width = None then 0 else u16 () in
  let raw32 () = need 32; let v = String.sub payload !pos 32 in pos := !pos + 32; v in
  let text () =
    let n = u16 () in
    if n < 1 || n > max_identifier then raise Malformed;
    need n;
    let v = String.sub payload !pos n in
    pos := !pos + n;
    if v <> "-" && not (legal_identifier v) then raise Malformed;
    v
  in
  let atoms =
    Array.init natom (fun _ ->
        let atom = ident () in
        let entry_digest = Finite_input_sha256.hex (raw32 ()) in
        let clause_length = u32 () in
        if clause_length < 1 || clause_length > 65_536 then raise Malformed;
        need clause_length;
        let clauses = String.sub payload !pos clause_length in
        pos := !pos + clause_length;
        let receipt = text () in
        let lowering = ident () in
        let cost = u32 () in
        let nin = u8 () in
        let in_widths = repeat nin (fun () -> let w = u8 () in if w > 64 then raise Malformed; w) in
        let out_width = u8 () in
        if out_width > 64 then raise Malformed;
        { Atom_catalogue.atom; entry_digest; clauses; receipt; lowering; cost; in_widths; out_width })
  in
  let binding =
    if natom = 0 then None
    else begin
      let c = Finite_input_sha256.hex (raw32 ()) in
      let r = Finite_input_sha256.hex (raw32 ()) in
      let bi = Finite_input_sha256.hex (raw32 ()) in
      Some (c, r, bi)
    end
  in
  let comps =
    Array.init ncomp (fun _ ->
        let cname = ident () in
        match u8 () with
        | 0 -> let n = u8 () in if n > 64 then raise Malformed; { cname; cty = U n }
        | 1 ->
            let k = u16 () in
            if k < 1 then raise Malformed;
            { cname; cty = Enum (Array.init k (fun _ -> ident ())) }
        | _ -> raise Malformed)
  in
  let scruts = Array.make nstate No_scrut in
  let states =
    Array.init nstate (fun i ->
        let s = ident () in
        (scruts.(i) <- (match u8 () with 0 -> No_scrut | 1 -> let c = u16 () in Comp_scrut c | 2 -> Symbol_scrut | _ -> raise Malformed));
        s)
  in
  let table0 = { name; comps; states; initial; scruts; symbol_width; stream_max; edges = [||]; atoms; binding } in
  let edges =
    Array.init nedge (fun _ ->
        let src = u16 () in
        let dst = u16 () in
        let is_end = (match u8 () with 0 -> false | 1 -> true | _ -> raise Malformed) in
        if src >= nstate then raise Malformed;
        let sb = scrut_bytes table0 scruts.(src) in
        let niv = u16 () in
        let intervals = repeat niv (fun () -> let lo = value ~bytes:sb in let hi = value ~bytes:sb in (lo, hi)) in
        let nw = u16 () in
        let writes =
          repeat nw (fun () ->
              let wcomp = u16 () in
              if wcomp >= ncomp then raise Malformed;
              let vb = bytes_of_bits (bits_of comps.(wcomp).cty) in
              let source =
                match u8 () with
                | 0 -> Lit (value ~bytes:vb)
                | 1 -> Copy (u16 ())
                | 2 -> Symbol
                | 3 ->
                    let ai = u16 () in
                    if ai >= natom then raise Malformed;
                    let widths = atoms.(ai).Atom_catalogue.in_widths in
                    let nops = u8 () in
                    if nops <> List.length widths then raise Malformed;
                    let ops =
                      List.map
                        (fun width ->
                          match u8 () with
                          | 0 -> Op_lit (value ~bytes:(bytes_of_bits width))
                          | 1 -> Op_copy (u16 ())
                          | 2 -> Op_symbol
                          | 3 -> let c0 = u16 () in let c1 = u16 () in let c2 = u16 () in let c3 = u16 () in Op_view [| c0; c1; c2; c3 |]
                          | _ -> raise Malformed)
                        widths
                    in
                    Atom (ai, ops)
                | _ -> raise Malformed
              in
              { wcomp; source })
        in
        let nout = u8 () in
        if nout > max_output then raise Malformed;
        let output = repeat nout (fun () -> match u8 () with 0 -> Out_lit (u8 ()) | 1 -> Out_copy (u16 ()) | 2 -> Out_symbol | 3 -> let c = u16 () in let k = u8 () in Out_byte (c, k) | _ -> raise Malformed) in
        { src; dst; intervals; is_end; writes; output })
  in
  let table = { table0 with edges } in
  let width = u32 () in
  let cost = u32 () in
  let questions = u16 () in
  let steps = u32 () in
  let run = u32 () in
  need 32;
  let seal = String.sub payload !pos 32 in
  pos := !pos + 32;
  if !pos <> length then raise Malformed;
  (table, width, cost, questions, steps, run, seal)

let inspect_object ?reason ~profile_digest bytes =
  let length = String.length bytes in
  let ( let* ) result f = match result with Ok v -> f v | Error o -> Error o in
  let identifier offset =
    if offset + 2 > length then Error ()
    else
      let size = Weave_core.get_u16 bytes offset in
      if size < 1 || size > max_identifier || offset + 2 + size > length then Error ()
      else
        let value = String.sub bytes (offset + 2) size in
        if legal_identifier value then Ok (value, offset + 2 + size) else Error ()
  in
  if length > max_object || length < 10 then Error ord_object
  else if String.sub bytes 0 8 <> Weave_core.object_magic || Weave_core.get_u16 bytes 8 <> 1 then Error ord_object
  else
    let* language, offset = Result.map_error (fun () -> 3) (identifier 10) in
    if language <> "rune" || offset + 2 > length || Weave_core.get_u16 bytes offset <> 1 then Error 3
    else
      let* profile, offset = Result.map_error (fun () -> ord_profile) (identifier (offset + 2)) in
      if profile <> profile_id || offset + 34 > length || Weave_core.get_u16 bytes offset <> profile_version then Error ord_profile
      else if String.sub bytes (offset + 2) 32 <> profile_digest then Error ord_profile_digest
      else
        let* kind, offset = Result.map_error (fun () -> ord_kind) (identifier (offset + 34)) in
        if kind <> payload_kind || offset + 2 > length || Weave_core.get_u16 bytes offset <> 1 then Error ord_kind
        else
          let* name, offset = Result.map_error (fun () -> ord_identity) (identifier (offset + 2)) in
          if offset + 32 + 4 + 32 > length then Error ord_digest
          else
            let source_sha = String.sub bytes offset 32 in
            let payload_length =
              Int64.to_int (Int64.logand (Int64.of_int32 (Weave_core.get_u32 bytes (offset + 32))) 0xffffffffL)
            in
            let payload_offset = offset + 32 + 4 + 32 in
            if payload_length > max_object then Error ord_bound
            else if payload_offset + payload_length <> length then Error ord_digest
            else
              let payload = String.sub bytes payload_offset payload_length in
              if String.sub bytes (offset + 36) 32 <> digest payload then Error ord_digest
              else
                (match decode_payload ~name payload with
                 | exception Malformed -> Error ord_kind
                 | table, width, cost, questions, steps, run, seal -> (
                     (* an inspector recomputes everything and refuses any mismatch *)
                     match validate table with
                     | exception Refuse (ordinal, why) -> (match reason with Some r -> r := why | None -> ()); Error ordinal
                     | () ->
                         let c = certificate table in
                         if c.c_width_bits <> width || c.c_cost_bound <> cost || c.c_question_bound <> questions
                            || c.c_steps_per_symbol <> steps || c.c_run_bound <> run then Error ord_digest
                         else if seal <> plan_digest table then Error ord_digest
                         else Ok (table, source_sha)))

(* the profile an object names in its own header, read without trusting the rest of it: how Invoke and Engrave choose a runtime *)
let header_profile bytes =
  let length = String.length bytes in
  let identifier offset =
    if offset + 2 > length then None
    else
      let size = Weave_core.get_u16 bytes offset in
      if size < 1 || size > max_identifier || offset + 2 + size > length then None
      else Some (String.sub bytes (offset + 2) size, offset + 2 + size)
  in
  if length < 12 || String.sub bytes 0 8 <> Weave_core.object_magic then None
  else
    match identifier 10 with
    | Some (_, offset) when offset + 2 <= length -> Option.map fst (identifier (offset + 2))
    | _ -> None

(* ---- instances: the one canonical packed encoding ------------------------------------------------------ *)

let instance_bytes table = bytes_of_bits (width_bits table)

(* pack: each component in its bit width, most significant bit first, first component first, zero padded *)
let pack table (tuple : int64 array) =
  let offsets, widths, total = layout table in
  let out = Bytes.make (bytes_of_bits total) '\000' in
  Array.iteri
    (fun i v ->
      for k = 0 to widths.(i) - 1 do
        let bit = Int64.to_int (Int64.logand (Int64.shift_right_logical v (widths.(i) - 1 - k)) 1L) in
        if bit = 1 then (
          let pos = offsets.(i) + k in
          Bytes.set out (pos / 8) (Char.chr (Char.code (Bytes.get out (pos / 8)) lor (0x80 lsr (pos mod 8)))))
      done)
    tuple;
  Bytes.to_string out

(* unpack refuses every non-canonical form: a wrong length, an index at or above its state count, a set padding bit *)
let unpack table bytes =
  let offsets, widths, total = layout table in
  if String.length bytes <> bytes_of_bits total then Error "the instance has the wrong length"
  else
    let bit pos = (Char.code bytes.[pos / 8] lsr (7 - (pos mod 8))) land 1 in
    let padding_clear = ref true in
    for pos = total to (8 * String.length bytes) - 1 do if bit pos <> 0 then padding_clear := false done;
    if not !padding_clear then Error "a padding bit is set"
    else
      let result = Array.make (Array.length table.comps) 0L in
      let bad = ref None in
      Array.iteri
        (fun i _ ->
          let v = ref 0L in
          for k = 0 to widths.(i) - 1 do v := Int64.logor (Int64.shift_left !v 1) (Int64.of_int (bit (offsets.(i) + k))) done;
          if ucmp !v (max_value table.comps.(i).cty) > 0 then bad := Some "a component index is at or above its state count";
          result.(i) <- !v)
        table.comps;
      match !bad with Some m -> Error m | None -> Ok result

(* ---- the step law (fsm/rune-product-step-v1): the reference every later implementation must equal --------- *)

type input = No_input | Symbol_value of int64 | End_of_input

type outcome =
  | Advanced of { edge : int; dest : int; tuple : int64 array; output : string }   (* output: the declared bytes of the edge, from the pre-step tuple *)
  | Missing_symbol          (* the question: the input symbol, answered by the host *)
  | No_edge
  | Refused of string

let in_intervals v ivs = List.exists (fun (lo, hi) -> ucmp lo v <= 0 && ucmp v hi <= 0) ivs

let step table ~state ~(tuple : int64 array) ~input =
  if state < 0 || state >= Array.length table.states then Refused "the state is not in the table"
  else
    let outs = List.filter (fun (_, e) -> e.src = state) (List.mapi (fun i e -> (i, e)) (Array.to_list table.edges)) in
    let advance (i, e) =
      (* every write is read from the PRE-step tuple, and each component takes exactly one value *)
      let next = Array.copy tuple in
      let failed = ref None in
      List.iter
        (fun w ->
          next.(w.wcomp) <-
            (match w.source with
             | Lit v -> v
             | Copy c -> tuple.(c)
             | Symbol -> (match input with Symbol_value v -> v | _ -> failed := Some "the symbol is read on an edge that has none"; 0L)
             | Atom (ai, ops) -> (
                 (* the operands are read from the pre-step tuple and the symbol; the atom is a total built-in *)
                 let args =
                   List.map
                     (function
                       | Op_lit v -> Int64.to_int v
                       | Op_copy c -> Int64.to_int tuple.(c)
                       | Op_symbol -> (match input with Symbol_value v -> Int64.to_int v | _ -> failed := Some "the symbol is read on an edge that has none"; 0)
                       | Op_view cs -> Array.fold_left (fun acc c -> (acc lsl 8) lor Int64.to_int tuple.(c)) 0 cs)
                     ops
                 in
                 match Atom_catalogue.builtin table.atoms.(ai).Atom_catalogue.atom with
                 | Some f -> Int64.of_int (f args)
                 | None -> failed := Some "an atom has no built-in"; 0L)))
        e.writes;
      let output =
        String.concat ""
          (List.map
             (function
               | Out_lit n -> String.make 1 (Char.chr n)
               | Out_copy c -> String.make 1 (Char.chr (Int64.to_int tuple.(c) land 255))
               | Out_byte (c, k) ->
                   let nb = (match table.comps.(c).cty with U n -> n / 8 | Enum _ -> 1) in
                   String.make 1 (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical tuple.(c) (8 * (nb - 1 - k))) 0xffL)))
               | Out_symbol -> (match input with Symbol_value v -> String.make 1 (Char.chr (Int64.to_int v land 255)) | _ -> failed := Some "the symbol is output on an edge that has none"; "\000"))
             e.output)
      in
      match !failed with Some m -> Refused m | None -> Advanced { edge = i; dest = e.dst; tuple = next; output }
    in
    match table.scruts.(state), outs with
    | _, [] -> No_edge
    | No_scrut, [ x ] -> advance x
    | No_scrut, _ -> Refused "several edges and no scrutinee"
    | Comp_scrut c, _ -> (
        match List.find_opt (fun (_, e) -> in_intervals tuple.(c) e.intervals) outs with
        | Some x -> advance x
        | None -> Refused "no edge covers the value (the table is not tiled)")
    | Symbol_scrut, _ -> (
        match input with
        | No_input -> Missing_symbol
        | End_of_input -> (match List.find_opt (fun (_, e) -> e.is_end) outs with Some x -> advance x | None -> No_edge)
        | Symbol_value v -> (
            match List.find_opt (fun (_, e) -> (not e.is_end) && in_intervals v e.intervals) outs with
            | Some x -> advance x
            | None -> Refused "no edge covers the symbol (the table is not tiled)"))

(* ---- one attempt, as the runtimes reply to it ---------------------------------------------------------

   The reply is the closed encoding of the machine-kernel-v1 attempt law, so every runtime (Invoke, an engraved image) says the
   same bytes, and the exit status is its class:
     00 EDGE:u16 DEST:u16 INSTANCE     advanced: the next packed instance, at the width of the certificate
     01 00                            refused NoEligibleTransition: the state has no edge for this (a terminal state, or no end edge)
     02 00 06 00 00 00                transcript fault MissingExchange: the question is the input symbol (kind 6), answered by the host
     02 01                            transcript fault SurplusExchange: an input was given to a state that does not read
     02 05                            transcript fault MalformedCodec: a state outside the table, an instance of the wrong length, a set
                                       padding bit or an index at its state count, or a symbol of the wrong width *)

type request_input = Nothing | Symbol_bytes of string | End

let reply_advanced ?output ~edge ~dest instance =
  let b = Buffer.create (5 + String.length instance) in
  Weave_core.add_u8 b 0; Weave_core.add_u16 b edge; Weave_core.add_u16 b dest; Buffer.add_string b instance;
  (* an object that declares output carries the bytes after the instance: a count byte, then the bytes (fsm/rune-data-emit-v1) *)
  (match output with Some o -> Weave_core.add_u8 b (String.length o); Buffer.add_string b o | None -> ());
  Buffer.contents b

let attempt table ~state ~instance ~input =
  let malformed = "\002\005" in
  if state < 0 || state >= Array.length table.states then malformed
  else
    match unpack table instance with
    | Error _ -> malformed
    | Ok tuple -> (
        let reads = table.scruts.(state) = Symbol_scrut in
        match input, reads with
        | Nothing, true -> "\002\000\006\000\000\000"
        | (Symbol_bytes _ | End), false -> "\002\001"
        | _, _ -> (
            let step_input =
              match input with
              | Nothing -> Some No_input
              | End -> Some End_of_input
              | Symbol_bytes bytes -> (
                  match table.symbol_width with
                  | Some w when String.length bytes = w ->
                      let v = ref 0L in
                      String.iter (fun c -> v := Int64.logor (Int64.shift_left !v 8) (Int64.of_int (Char.code c))) bytes;
                      Some (Symbol_value !v)
                  | _ -> None)
            in
            match step_input with
            | None -> malformed
            | Some input -> (
                match step table ~state ~tuple ~input with
                | Advanced { edge; dest; tuple; output } ->
                    let emits = Array.exists (fun e -> e.output <> []) table.edges in
                    reply_advanced ?output:(if emits then Some output else None) ~edge ~dest (pack table tuple)
                | No_edge -> "\001\000"
                | Missing_symbol -> "\002\000\006\000\000\000"
                | Refused _ -> malformed)))

(* ---- the stream (fsm/rune-data-stream-v1) ---------------------------------------------------------------- *)

(* One request carries a state, an instance, a chunk of at most max_chunk symbols and the end flag. The chunk is consumed by the single
   attempt law, one attempt at a time: a state that reads takes the next symbol (or the end), a state that does not read takes its
   compute edge, and the walk rests when the machine waits for a symbol that the request no longer holds, or has no edge. Because the
   rest is a configuration of the machine and not of the chunk, a stream cut anywhere gives the same final instance and the same
   output (the chunked replay law). Rune performs no effect: the emitted bytes are returned, the driver owns every file. *)
let max_chunk = 4096

type stream_class = Waiting | Halted | Unmatched | Malformed_stream
type stream_reply = { cls : stream_class; sstate : int; consumed : int; sinstance : string; emitted : string; steps : int }

let stream table ~state ~instance ~symbols ~ended =
  let w = match table.symbol_width with Some w -> w | None -> 0 in
  let n = if w = 0 then 0 else String.length symbols / w in
  let cert = certificate table in
  let fuel = ref (((n + 2) * cert.c_steps_per_symbol) + 1) in
  let out = Buffer.create 64 in
  let steps = ref 0 in
  let rec go state instance used end_sent =
    let finish cls = { cls; sstate = state; consumed = used; sinstance = instance; emitted = Buffer.contents out; steps = !steps } in
    decr fuel;
    if !fuel < 0 then finish Malformed_stream
    else if state < 0 || state >= Array.length table.states then finish Malformed_stream
    else
      let reads = table.scruts.(state) = Symbol_scrut in
      let input, used', end_sent' =
        if not reads then (Some Nothing, used, end_sent)
        else if used < n then (Some (Symbol_bytes (String.sub symbols (used * w) w)), used + 1, end_sent)
        else if ended && not end_sent then (Some End, used, true)
        else (None, used, end_sent)
      in
      match input with
      | None -> finish Waiting
      | Some input -> (
          let reply = attempt table ~state ~instance ~input in
          match reply.[0] with
          | '\000' ->
              incr steps;
              let b i = Char.code reply.[i] in
              let dest = (b 3 lsl 8) lor b 4 in
              let width = bytes_of_bits (width_bits table) in
              let emits = Array.exists (fun e -> e.output <> []) table.edges in
              if emits then (let k = b (5 + width) in Buffer.add_string out (String.sub reply (6 + width) k));
              go dest (String.sub reply 5 width) used' end_sent'
          | '\001' -> finish (if reads then Unmatched else Halted)
          | _ -> finish Malformed_stream)
  in
  go state instance 0 false

let describe_reply table reply =
  let b i = Char.code reply.[i] in
  let w i = (b i lsl 8) lor b (i + 1) in
  match b 0 with
  | 0 ->
      let base = Printf.sprintf "advanced edge=%d state=%d name=%s" (w 1) (w 3) table.states.(w 3) in
      let at = 5 + bytes_of_bits (width_bits table) in
      if Array.exists (fun e -> e.output <> []) table.edges && String.length reply > at && b at > 0 then
        base ^ " output=" ^ String.concat "" (List.init (b at) (fun i -> Printf.sprintf "%02x" (b (at + 1 + i))))
      else base
  | 1 -> "refused NoEligibleTransition"
  | _ -> (
      match b 1 with
      | 0 -> "transcript-refused MissingExchange needs=symbol id=0 index=0"
      | 1 -> "transcript-refused SurplusExchange"
      | _ -> "transcript-refused MalformedCodec")

(* ---- the Weave route -------------------------------------------------------------------------------------- *)

(* Digest of fsm/rune-weave-machine-data-v1.machine.rune; tests recompute it. *)
let profile_digest_hex = "2e709b736d630b340219ebb4445496e1b27cc5834021bd2f0d412d1e96fb872f"
let profile_digest = Weave_core.digest_of_hex profile_digest_hex

let parse_command = function
  | "--profile" :: profile :: "--entry" :: entry :: "-o" :: path :: rest ->
      (* optional atom inputs, then the IR: --catalogue C --receipts R [--lowering L] *)
      let rec options acc = function
        | [ typed_ir ] -> Some (acc, typed_ir)
        | "--catalogue" :: c :: more when not (List.mem_assoc "catalogue" acc) -> options (("catalogue", c) :: acc) more
        | "--receipts" :: r :: more when not (List.mem_assoc "receipts" acc) -> options (("receipts", r) :: acc) more
        | "--lowering" :: l :: more when not (List.mem_assoc "lowering" acc) -> options (("lowering", l) :: acc) more
        | _ -> None
      in
      if profile <> profile_id then Error ord_profile
      else if path = "" || path = "-" || String.length path > Weave_core.max_path then Error 1
      else (
        match options [] rest with
        | None -> Error 1
        | Some (opts, typed_ir) -> (
            match List.assoc_opt "catalogue" opts, List.assoc_opt "receipts" opts with
            | None, None when not (List.mem_assoc "lowering" opts) -> Ok (entry, typed_ir, path, None)
            | Some c, Some r -> Ok (entry, typed_ir, path, Some (c, r, (match List.assoc_opt "lowering" opts with Some l -> l | None -> "vm")))
            | _ -> Error 1))
  | _ -> Error 1

(* work and memory of one weave, bounded by the profile's own limits (an IR, a payload and an object are each at most 16 MiB) *)
let work_ceiling = Int64.add (Int64.mul 3L (Int64.of_int max_ir)) 1L
let memory_ceiling = Int64.add work_ceiling 4096L

let execute arguments =
  try
    let tool = Weave_core.tool_context (Weave_core.executable_digest ()) in
    let context =
      ref (match tool with Ok c | Error (c, _) -> { c with Weave_core.profile = profile_digest })
    in
    let refuse_with ordinal = Weave_core.settle !context ~result:1 ~ordinal ~status:2 ~stdout_bytes:"" in
    (match tool with Ok _ -> () | Error (_, ordinal) -> refuse_with ordinal);
    match parse_command arguments with
    | Error ordinal -> refuse_with ordinal
    | Ok (entry, typed_ir_path, destination, atom_files) ->
        Observation.advance "profile-resolved";
        if Weave_core.preflight_destination destination <> Ok () then refuse_with 1;
        if not (legal_identifier entry) then refuse_with ord_identity;
        let typed_ir =
          match Weave_core.read_file ~maximum:max_ir typed_ir_path with
          | Ok bytes -> bytes
          | Error `Bound -> refuse_with ord_bound
          | exception _ -> refuse_with 1
        in
        if Weave_core.canonical_typed_ir typed_ir <> Ok () then refuse_with ord_ir;
        let source_sha = digest typed_ir in
        context := { !context with Weave_core.typed_ir = source_sha };
        Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
        let atoms =
          match atom_files with
          | None -> None
          | Some (c, r, lowering) ->
              let read_atom_file path = match Weave_core.read_file ~maximum:max_ir path with Ok b -> b | Error `Bound -> refuse_with ord_bound | exception _ -> refuse_with 1 in
              Some { catalogue = read_atom_file c; receipts = read_atom_file r; lowering }
        in
        let table = try admit ?atoms ~entry typed_ir with Refuse (ordinal, _) -> refuse_with ordinal in
        Observation.advance "machine-admitted";
        Observation.use ~name:"states" ~used:(Array.length table.states) ~maximum:max_states;
        Observation.use ~name:"edges" ~used:(Array.length table.edges) ~maximum:max_edges;
        let payload = encode_payload table in
        context := { !context with Weave_core.payload = digest payload };
        Observation.advance "table-built";
        let object_bytes = encode_object ~profile_digest ~source_sha ~table () in
        if String.length object_bytes > max_object then refuse_with ord_bound;
        (match inspect_object ~profile_digest object_bytes with Ok _ -> () | Error ordinal -> refuse_with ordinal);
        let work = Int64.of_int (String.length typed_ir + String.length payload + String.length object_bytes + 1) in
        let memory = Int64.add work 4096L in
        if Int64.compare work work_ceiling > 0 then refuse_with 12;
        if Int64.compare memory memory_ceiling > 0 then refuse_with 13;
        context := { !context with Weave_core.fabric = digest object_bytes; work_used = work; memory_used = memory };
        Observation.advance "object-emitted";
        (try Weave_core.atomic_publish destination object_bytes with _ -> refuse_with 1);
        Observation.advance "object-settled";
        Weave_core.settle !context ~result:0 ~ordinal:0 ~status:0 ~stdout_bytes:""
  with Weave_core.Settled result -> result
