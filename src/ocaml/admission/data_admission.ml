(* The shared rules of machine-data admission (fsm/rune-data-admission-shared-v1.machine.rune).

   A refusal is a closed rule name, a subject kind with a 1-based position and integer facts rendered as
   decimal strings: exactly the record that the teaching table of the refusal renders. Positions are
   1-based so that a source and a decoded object name the same subject by the same number. This module
   knows no source syntax, no object syntax and no catalogue. *)

type refusal = { rule : string; kind : string; ix : int; facts : string list }

let ucmp = Int64.unsigned_compare

(* Tile the range [0, top] of the scrutinee of state [state] (a component of [bits] bits) by the intervals of its
   edges. Each edge is (its 1-based position, its intervals sorted and disjoint). The first fault in the sweep order
   is the refusal: an interval above the range, an overlap, a gap, or an uncovered tail. *)
let tiling ~state ~bits ~top (edges : (int * (int64 * int64) list) list) : refusal option =
  let all =
    List.concat_map (fun (ix, ivs) -> List.map (fun (lo, hi) -> (lo, hi, ix)) ivs) edges
    |> List.stable_sort (fun (a, _, _) (b, _, _) -> ucmp a b)
  in
  let u = Printf.sprintf "%Lu" in
  let rec sweep expected = function
    | [] ->
        (match expected with
         | None -> None
         | Some e -> Some { rule = "tiling-gap"; kind = "state"; ix = state; facts = [ u e; string_of_int bits ] })
    | (lo, hi, ix) :: rest ->
        (match expected with
         | None -> Some { rule = "tiling-overlap"; kind = "state"; ix = state; facts = [ u lo ] }
         | Some e ->
             if ucmp lo e < 0 then Some { rule = "tiling-overlap"; kind = "state"; ix = state; facts = [ u lo ] }
             else if ucmp lo e > 0 then Some { rule = "tiling-gap"; kind = "state"; ix = state; facts = [ u e; string_of_int bits ] }
             else if ucmp hi top > 0 then Some { rule = "range-outside"; kind = "edge"; ix; facts = [ string_of_int bits ] }
             else sweep (if ucmp hi top = 0 then None else Some (Int64.add hi 1L)) rest)
  in
  sweep (Some 0L) all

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
