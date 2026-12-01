(* Neutral plan layer (req/native-targets-v1.md): the machine-kernel-v1 table bytes and the
   lineage record, computed from the object alone. No isa, container or abi fact appears here. *)
let rung_code = function Machine_kernel.No_rung -> 0 | Machine_kernel.Compelled -> 1 | Machine_kernel.Choose -> 2

(* The table the program indexes; its layout is documented with the program. The gate,
   clause, and literal arrays flatten Scry's DNF in authored order. *)
let table_bytes (table : Machine_kernel.table) =
  let b = Buffer.create 64 in
  let u16 v = Buffer.add_char b (Char.chr (v land 0xff)); Buffer.add_char b (Char.chr (v lsr 8)) in
  let u8 v = Buffer.add_char b (Char.chr v) in
  let clauses = Array.to_list table.gates |> List.concat_map (fun g -> g.Machine_kernel.clauses) in
  u16 (Array.length table.states);
  u16 (Array.length table.edges);
  u16 (Array.length table.gates);
  u16 (List.length clauses);
  Array.iter
    (fun (e : Machine_kernel.edge) ->
      u16 e.source; u16 e.destination; u16 e.event;
      u8 ((if e.pre = None then 0 else 1) lor (if e.invoke = None then 0 else 2));
      u8 (List.length e.posts);
      u16 (match e.gate with None -> 0xFFFF | Some (g, _) -> g);
      u16 0; u16 0; u16 0)
    table.edges;
  Array.iter (fun r -> u8 (rung_code r)) table.rungs;
  let first_clause = ref 0 in
  Array.iter
    (fun g ->
      u16 !first_clause; u16 (List.length g.Machine_kernel.clauses);
      first_clause := !first_clause + List.length g.Machine_kernel.clauses)
    table.gates;
  let first_literal = ref 0 in
  List.iter
    (fun clause -> u16 !first_literal; u16 (List.length clause); first_literal := !first_literal + List.length clause)
    clauses;
  List.iter (List.iter (fun (id, negated) -> u8 (id lor (if negated then 0x80 else 0)))) clauses;
  Buffer.contents b

let lineage ~object_sha ~fsm_digest = "RUNEMK01" ^ object_sha ^ fsm_digest
