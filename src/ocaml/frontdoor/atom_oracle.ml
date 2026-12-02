(* The offline oracle of the lowering catalogue.

     atom_oracle schema  ATOM                 the table digest of the canonical schema (the OCaml expander)
     atom_oracle builtin ATOM [--fault NAME]  the table digest of the VM built-in (atom_builtins.ml), optionally with an
                                              injected fault, which must change the digest
     atom_oracle list                         the atoms it knows

   Output: one line  atom=ID rows=N chunks=K table=HEX . The comparison itself is made by test/atom_qualify.py, which
   also runs the independent Python expander. A test tool, never linked into rune. *)

open Atom_schema

let die fmt = Printf.ksprintf (fun s -> prerr_endline ("atom_oracle: " ^ s); exit 2) fmt

let rec arg_after flag = function
  | f :: v :: _ when f = flag -> Some v
  | _ :: tl -> arg_after flag tl
  | [] -> None

(* the built-ins, read through the same row encoding as the schema *)
let builtin_atom id : atom =
  let module B = Atom_builtins in
  match find id with
  | None -> die "unknown atom %s" id
  | Some a ->
    let write =
      match id with
      | "add16c" -> fun i buf pos ->
          let a = i lsr 17 and b = (i lsr 1) land 0xFFFF and c = i land 1 in
          put_be buf pos 16 (B.add16c_sum a b c); put_be buf (pos + 2) 1 (B.add16c_carry a b c)
      | "and1" -> fun i buf pos -> put_be buf pos 1 (B.and1 (i lsr 1) (i land 1))
      | "or1" -> fun i buf pos -> put_be buf pos 1 (B.or1 (i lsr 1) (i land 1))
      | "xor1" -> fun i buf pos -> put_be buf pos 1 (B.xor1 (i lsr 1) (i land 1))
      | "not1" -> fun i buf pos -> put_be buf pos 1 (B.not1 i)
      | "eq8" -> fun i buf pos -> put_be buf pos 1 (B.eq8 (i lsr 8) (i land 0xFF))
      | "lt8" -> fun i buf pos -> put_be buf pos 1 (B.lt8 (i lsr 8) (i land 0xFF))
      | _ -> die "no built-in for %s" id
    in
    { a with write }

(* the injected faults: each wraps a correct built-in and must change the digest *)
let faulty (a : atom) fault : atom =
  let module B = Atom_builtins in
  let rows = 1 lsl a.n in
  let one_row i buf pos =
    (* the hardest fault to find: one output bit of one row *)
    if i = rows / 3 then
      let last = pos + bytes_of (List.hd a.widths) - 1 in
      Bytes.set buf last (Char.chr (Char.code (Bytes.get buf last) lxor 1))
  in
  let write =
    match a.id, fault with
    | _, "one-row" -> fun i buf pos -> a.write i buf pos; one_row i buf pos
    | "add16c", "carry-bit15" -> fun i buf pos ->
        let s = (i lsr 17) + ((i lsr 1) land 0xFFFF) + (i land 1) in
        put_be buf pos 16 (s land 0xFFFF); put_be buf (pos + 2) 1 ((s lsr 15) land 1)
    | "add16c", "cin-ignored" -> fun i buf pos ->
        let a = i lsr 17 and b = (i lsr 1) land 0xFFFF in
        put_be buf pos 16 (B.add16c_sum a b 0); put_be buf (pos + 2) 1 (B.add16c_carry a b 0)
    | "add16c", "no-wrap" -> fun i buf pos ->
        let s = (i lsr 17) + ((i lsr 1) land 0xFFFF) + (i land 1) in
        put_be buf pos 16 (min s 0xFFFF); put_be buf (pos + 2) 1 (s lsr 16)
    | "and1", "or-instead" -> fun i buf pos -> put_be buf pos 1 (B.or1 (i lsr 1) (i land 1))
    | "or1", "xor-instead" -> fun i buf pos -> put_be buf pos 1 (B.xor1 (i lsr 1) (i land 1))
    | "xor1", "or-instead" -> fun i buf pos -> put_be buf pos 1 (B.or1 (i lsr 1) (i land 1))
    | "not1", "identity" -> fun i buf pos -> put_be buf pos 1 i
    | "eq8", "le-instead" -> fun i buf pos -> put_be buf pos 1 (if (i lsr 8) <= (i land 0xFF) then 1 else 0)
    | "lt8", "le-instead" -> fun i buf pos -> put_be buf pos 1 (if (i lsr 8) <= (i land 0xFF) then 1 else 0)
    | "lt8", "signed" -> fun i buf pos ->
        let sg v = if v >= 128 then v - 256 else v in
        put_be buf pos 1 (if sg (i lsr 8) < sg (i land 0xFF) then 1 else 0)
    | _ -> die "no fault %s for %s" fault a.id
  in
  { a with write }

(* all chunks, spread over the domains *)
let run (a : atom) =
  let chunks = 1 lsl chunk_bits a.n in
  let out = Array.make chunks "" in
  let next = Atomic.make 0 in
  let worker () =
    let rec loop () =
      let k = Atomic.fetch_and_add next 1 in
      if k < chunks then (out.(k) <- chunk_digest a k; loop ())
    in
    loop ()
  in
  let n = max 1 (min (Domain.recommended_domain_count ()) chunks) in
  let ds = List.init (n - 1) (fun _ -> Domain.spawn worker) in
  worker ();
  List.iter Domain.join ds;
  Printf.printf "atom=%s rows=%d chunks=%d table=%s\n%!" a.id (1 lsl a.n) chunks (digest_of_chunks a out)

let () =
  match List.tl (Array.to_list Sys.argv) with
  | [ "list" ] -> List.iter (fun a -> print_endline a.id) atoms
  | "schema" :: id :: _ -> (match find id with Some a -> run a | None -> die "unknown atom %s" id)
  | "builtin" :: id :: rest ->
    let base = builtin_atom id in
    run (match arg_after "--fault" rest with None -> base | Some f -> faulty base f)
  | _ -> die "usage: atom_oracle (schema|builtin) ATOM [--fault NAME] | list"
