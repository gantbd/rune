(* The shared rules of machine-data admission (fsm/rune-data-admission-shared-v1.machine.rune).

   A refusal is a closed rule name, a subject kind with a 1-based position and integer facts rendered as
   decimal strings: exactly the record that the teaching table of the refusal renders. Positions are
   1-based so that a source and a decoded object name the same subject by the same number. This module
   knows no source syntax, no object syntax and no catalogue. *)

type refusal = { rule : string; kind : string; ix : int; facts : string list }

let ucmp = Int64.unsigned_compare

(* Tile the range [0, top] of the scrutinee of state [state] (a component of [bits] bits) by the intervals of its
   edges. Each edge is (its 1-based position, its intervals sorted and disjoint). Every fault of the sweep, in sweep order:
   an interval above the range, an overlap, a gap, or an uncovered tail. The sweep goes on past a fault, so that a state with
   two faults names both; the first of them is the refusal that Weave gives. *)
let tiling_all ~state ~bits ~top (edges : (int * (int64 * int64) list) list) : refusal list =
  let all =
    List.concat_map (fun (ix, ivs) -> List.map (fun (lo, hi) -> (lo, hi, ix)) ivs) edges
    |> List.stable_sort (fun (a, _, _) (b, _, _) -> ucmp a b)
  in
  let u = Printf.sprintf "%Lu" in
  let found = ref [] in
  let add r = found := r :: !found in
  let gap e = add { rule = "tiling-gap"; kind = "state"; ix = state; facts = [ u e; string_of_int bits ] } in
  let overlap lo = add { rule = "tiling-overlap"; kind = "state"; ix = state; facts = [ u lo ] } in
  let umax a b = if ucmp a b >= 0 then a else b in
  (* where the sweep stands after an interval ending at hi: nothing is expected past the top *)
  let after e hi = if ucmp hi top >= 0 then None else Some (umax e (Int64.add hi 1L)) in
  let rec sweep expected = function
    | [] -> (match expected with None -> () | Some e -> gap e)
    | (lo, hi, ix) :: rest ->
        (match expected with
         | None -> overlap lo; sweep None rest
         | Some e ->
             if ucmp lo e < 0 then (overlap lo; sweep (after e hi) rest)
             else begin
               if ucmp lo e > 0 then gap e;
               if ucmp hi top > 0 then (add { rule = "range-outside"; kind = "edge"; ix; facts = [ string_of_int bits ] }; sweep None rest)
               else sweep (after lo hi) rest
             end)
  in
  sweep (Some 0L) all;
  List.rev !found

let tiling ~state ~bits ~top edges : refusal option = match tiling_all ~state ~bits ~top edges with r :: _ -> Some r | [] -> None

(* Kahn's order of the states 0 .. n-1 over the edges that read no symbol, given as (source, destination)
   pairs. Ok the states in the order they were settled (a state before every state it reaches), or Error
   (the first state, in state order, that a cycle keeps out of the order, how many states are kept out). *)
let compute_order ~n (edges : (int * int) list) : (int list, int * int) result =
  let indeg = Array.make n 0 and out = Array.make n [] in
  List.iter (fun (s, d) -> indeg.(d) <- indeg.(d) + 1; out.(s) <- d :: out.(s)) edges;
  let queue = Queue.create () and order = ref [] in
  Array.iteri (fun s d -> if d = 0 then Queue.add s queue) indeg;
  while not (Queue.is_empty queue) do
    let s = Queue.pop queue in
    order := s :: !order;
    List.iter (fun t -> indeg.(t) <- indeg.(t) - 1; if indeg.(t) = 0 then Queue.add t queue) out.(s)
  done;
  let settled = List.length !order in
  if settled = n then Ok (List.rev !order)
  else begin
    let removed = Array.make n false in
    List.iter (fun s -> removed.(s) <- true) !order;
    let first = ref (-1) in
    Array.iteri (fun s r -> if (not r) && !first < 0 then first := s) removed;
    Error (!first, n - settled)
  end

let compute_cycle ~n edges : refusal option =
  match compute_order ~n edges with
  | Ok _ -> None
  | Error (first, _) -> Some { rule = "compute-cycle"; kind = "state"; ix = first + 1; facts = [] }

(* ---- the form of a machine, by index ------------------------------------------------------------------ *)

(* Component types and the writes and output bytes of an edge, by 1-based or 0-based index as the caller's table has them (an
   index into [comps] is 0-based here; a subject position in a refusal is 1-based). Atoms are signatures that a catalogue
   decides and enter as [Atom] with the signature that the catalogue gives them, which [atoms] below checks and the typing leaves alone. *)
type cty = U of int | Enum of int   (* a u N, or an enum of k members *)

(* the signature of an atom that the closed catalogue gives its name: unknown, an entry without one fixed signature (a family, or
   not one result: the number of results), or the widths in bits of its operands and of its one result *)
type asig = Unknown | No_fixed_signature of int | Sig of int list * int

(* an operand of an atom: a literal ([Op_outside] when no u64 holds it), the old value of a component, the symbol, or a view of four components *)
type operand = Op_lit of int64 | Op_outside | Op_copy of int | Op_symbol | Op_view of int array

type atom_use = { sg : asig; ops : operand list }

type source = Lit of int64 | Outside | Copy of int | Symbol | Atom of atom_use
(* Lit: an unsigned value; Outside: a literal that no component of any type can hold (above 2^64 - 1, or no member of an enum) *)

type outbyte = Out_lit of int | Out_copy of int | Out_symbol | Out_byte of int * int

type edge = { writes : (int * source) list; output : outbyte list }

let bits_of = function
  | U n -> n
  | Enum k -> if k <= 1 then 0 else (let rec go b = if 1 lsl b >= k then b else go (b + 1) in go 1)

let max_value = function
  | U n -> if n = 0 then 0L else if n = 64 then -1L else Int64.sub (Int64.shift_left 1L n) 1L
  | Enum k -> Int64.of_int (k - 1)

(* the bounds of the profile: parameters of machine-data-v1, never laws *)
let max_components = 65_535
let max_width_bits = 1_048_576
let max_symbol_bytes = 8
let max_output = 32

let refuse rule kind ix facts = Some { rule; kind; ix; facts }

(* the bounds, in the order the first refusal is named: counts, product width, symbol width, the output of each edge *)
let bounds ~(comps : cty array) ~(symbol_width : int option) ~(edges : edge array) : refusal option =
  let n = Array.length comps in
  let total = Array.fold_left (fun a c -> a + bits_of c) 0 comps in
  let nbytes e = List.length e.output in
  if n > max_components then refuse "component-count" "machine" 0 [ string_of_int n; string_of_int max_components ]
  else if total > max_width_bits then refuse "width-product" "machine" 0 [ string_of_int total; string_of_int max_width_bits ]
  else
    match symbol_width with
    | Some w when w > max_symbol_bytes -> refuse "symbol-width" "machine" 0 [ string_of_int w; string_of_int max_symbol_bytes ]
    | _ ->
        let bad = ref None in
        Array.iteri (fun i e -> if !bad = None && nbytes e > max_output then bad := refuse "edge-output-bound" "edge" (i + 1) [ string_of_int (nbytes e); string_of_int max_output ]) edges;
        !bad

(* the typing of the writes and the output bytes of every edge: every fault, in edge order (writes, then output). The first is
   the refusal; the others are what an advisory report adds. *)
let typing_all ~(comps : cty array) ~(symbol_width : int option) ~(edges : edge array) : refusal list =
  let found = ref [] in
  let fail rule ix facts = found := { rule; kind = "edge"; ix; facts } :: !found in
  Array.iteri
    (fun i e ->
      let ix = i + 1 in
      let seen = ref [] in
      List.iter
        (fun (w, src) ->
          if List.mem w !seen then fail "component-written-twice" ix [];
          seen := w :: !seen;
          let ty = comps.(w) in
          match src with
          | Lit v -> if ucmp v (max_value ty) > 0 then fail "literal-out-of-range" ix [ string_of_int (bits_of ty) ]
          | Outside -> fail "literal-out-of-range" ix [ string_of_int (bits_of ty) ]
          | Copy c ->
              if c = w then fail "explicit-keep" ix []
              else if comps.(c) <> ty then fail "copy-type-mismatch" ix []
          | Symbol ->
              (match symbol_width with
               | None -> fail "symbol-no-input" ix []
               | Some sw -> if sw <= max_symbol_bytes && ty <> U (8 * sw) then fail "symbol-write-width" ix [ string_of_int (8 * sw) ])   (* a symbol above the bound is the rule symbol-width *)
          | Atom _ -> ())
        e.writes;
      List.iter
        (function
          | Out_lit n -> if n < 0 || n > 255 then fail "output-byte-shape" ix []
          | Out_copy c -> if comps.(c) <> U 8 then fail "output-old-width" ix []
          | Out_symbol ->
              (match symbol_width with
               | None -> fail "symbol-no-input" ix []
               | Some sw -> if sw <= max_symbol_bytes && sw <> 1 then fail "output-symbol-width" ix [])
          | Out_byte (c, k) ->
              (match comps.(c) with
               | U n when n >= 8 && n <= 64 && n mod 8 = 0 -> if k < 0 || k >= n / 8 then fail "output-byte-outside" ix []
               | _ -> fail "output-byte-component" ix []))
        e.output)
    edges;
  List.rev !found

let typing ~comps ~symbol_width ~edges : refusal option =
  match typing_all ~comps ~symbol_width ~edges with r :: _ -> Some r | [] -> None

(* A state that reads input. [ends] is how many end edges it has; [symbols] are its symbol edges, each (position, intervals) of the
   symbol value (a literal is one interval of one value, an `any` is the whole range). The first fault is the refusal: two ends,
   no symbol edge, then the tiling of the symbol range of [width] bytes. *)
let symbol_max w = if w <= 0 then 0L else if w >= 8 then -1L else Int64.sub (Int64.shift_left 1L (8 * w)) 1L

let reading_state_all ~state ~width ~ends ~(symbols : (int * (int64 * int64) list) list) : refusal list =
  (if ends > 1 then [ { rule = "state-two-ends"; kind = "state"; ix = state; facts = [ string_of_int ends ] } ] else [])
  @ (if symbols = [] then [ { rule = "state-no-symbol-edge"; kind = "state"; ix = state; facts = [] } ]
     else tiling_all ~state ~bits:(8 * width) ~top:(symbol_max width) symbols)

let reading_state ~state ~width ~ends ~symbols : refusal option =
  match reading_state_all ~state ~width ~ends ~symbols with r :: _ -> Some r | [] -> None

(* The atoms of every edge, each a well typed arrow of the catalogue: its name an entry with one fixed signature, the operand count
   and widths of the signature, a result as wide as the component it writes, and the symbol or a view read at the width the signature
   asks. Every fault in edge order (writes in order, operands in order); the first is the refusal. *)
let atoms_all ~(comps : cty array) ~(symbol_width : int option) ~(edges : edge array) : refusal list =
  let found = ref [] in
  let fail rule ix facts = found := { rule; kind = "edge"; ix; facts } :: !found in
  let si = string_of_int in
  Array.iteri
    (fun i e ->
      let ix = i + 1 in
      List.iter
        (fun (w, src) ->
          match src with
          | Atom { sg = Unknown; _ } -> fail "atom-unknown" ix []
          | Atom { sg = No_fixed_signature n; _ } -> fail "atom-no-fixed-signature" ix [ si n ]
          | Atom { sg = Sig (ins, out); ops } ->
              let given = List.length ops and want = List.length ins in
              if given <> want then fail "atom-arity" ix [ si given; si want ]
              else begin
                if comps.(w) <> U out then fail "atom-result-width" ix [ si out; si (bits_of comps.(w)) ];
                List.iteri
                  (fun k (op, width) ->
                    let pos = si (k + 1) in
                    let bad () = fail "atom-operand-width" ix [ pos; si width ] in
                    match op with
                    | Op_lit v -> if ucmp v (max_value (U width)) > 0 then bad ()
                    | Op_outside -> bad ()
                    | Op_copy c -> if comps.(c) <> U width then bad ()
                    | Op_symbol ->
                        (match symbol_width with
                         | None -> fail "symbol-no-input" ix []
                         | Some sw -> if 8 * sw <> width then bad ())
                    | Op_view cs ->
                        if List.length (List.sort_uniq compare (Array.to_list cs)) <> Array.length cs then fail "view-distinct" ix []
                        else if Array.exists (fun c -> comps.(c) <> U 8) cs then fail "view-width" ix []
                        else if width <> 32 then bad ())
                  (List.combine ops ins)
              end
          | _ -> ())
        e.writes)
    edges;
  List.rev !found

let atoms ~comps ~symbol_width ~edges : refusal option =
  match atoms_all ~comps ~symbol_width ~edges with r :: _ -> Some r | [] -> None
