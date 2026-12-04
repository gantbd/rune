(* The offline oracle of the lowering catalogue.

     atom_oracle schema  ATOM                 the table digest of the canonical schema (the OCaml expander)
     atom_oracle builtin ATOM [--fault NAME]  the table digest of the VM built-in (atom_builtins.ml), optionally with an
                                              injected fault, which must change the digest
     atom_oracle native ATOM [--fault NAME]   the table digest of the NATIVE lowering (atom_native.ml): the image is run on
                                              every row and its output is digested here, so the image computes and this
                                              program decides nothing about the values
     atom_oracle words ATOM                   the words of the native lowering, one hex word per line
     atom_oracle straight-line-selftest       the straight-line proof must accept the real sequence and refuse each bad one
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
      | "and32" -> fun i buf pos -> let a, b = corpus i in put_be buf pos 32 (B.and32 a b)
      | "xor32" -> fun i buf pos -> let a, b = corpus i in put_be buf pos 32 (B.xor32 a b)
      | "not32" -> fun i buf pos -> let a, _ = corpus i in put_be buf pos 32 (B.not32 a)
      | "add32" -> fun i buf pos -> let a, b = corpus i in put_be buf pos 32 (B.add32 a b)
      | _ when String.length id = 9 && String.sub id 0 6 = "rotr32" ->
          let k = int_of_string (String.sub id 7 2) in
          fun i buf pos -> let a, _ = corpus i in put_be buf pos 32 (B.rotr32 k a)
      | _ when String.length id = 8 && String.sub id 0 5 = "shr32" ->
          let k = int_of_string (String.sub id 6 2) in
          fun i buf pos -> let a, _ = corpus i in put_be buf pos 32 (B.shr32 k a)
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
    | "and32", "or-instead" -> fun i buf pos -> let x, y = corpus i in put_be buf pos 32 (x lor y)
    | "xor32", "or-instead" -> fun i buf pos -> let x, y = corpus i in put_be buf pos 32 (x lor y)
    | "not32", "identity" -> fun i buf pos -> let x, _ = corpus i in put_be buf pos 32 x
    | "not32", "low-half" -> fun i buf pos -> let x, _ = corpus i in put_be buf pos 32 (x lxor 0xFFFF)
    | "add32", "carry-dropped" -> fun i buf pos ->
        let x, y = corpus i in put_be buf pos 32 ((((x lsr 16) + (y lsr 16)) land 0xFFFF) lsl 16 lor ((x + y) land 0xFFFF))
    | "add32", "saturate" -> fun i buf pos -> let x, y = corpus i in put_be buf pos 32 (min (x + y) 0xFFFFFFFF)
    | _, "rotate-left" when String.length a.id = 9 && String.sub a.id 0 6 = "rotr32" -> fun i buf pos ->
        let k = int_of_string (String.sub a.id 7 2) and x, _ = corpus i in
        put_be buf pos 32 (((x lsl k) lor (x lsr (32 - k))) land 0xFFFFFFFF)
    | _, "amount-plus-one" when String.length a.id = 9 && String.sub a.id 0 6 = "rotr32" -> fun i buf pos ->
        let k = int_of_string (String.sub a.id 7 2) + 1 and x, _ = corpus i in put_be buf pos 32 (B.rotr32 k x)
    | _, "rotate-instead" when String.length a.id = 8 && String.sub a.id 0 5 = "shr32" -> fun i buf pos ->
        let k = int_of_string (String.sub a.id 6 2) and x, _ = corpus i in put_be buf pos 32 (B.rotr32 k x)
    | _, "arithmetic" when String.length a.id = 8 && String.sub a.id 0 5 = "shr32" -> fun i buf pos ->
        let k = int_of_string (String.sub a.id 6 2) and x, _ = corpus i in
        let signed = if x >= 0x80000000 then x - 0x100000000 else x in
        put_be buf pos 32 ((signed asr k) land 0xFFFFFFFF)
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

(* ---- the native lowering: run the image, digest what it writes ---- *)

let native_lowering id fault =
  match id with
  | "add16c" -> (match fault with Some "b-skew" | None -> Atom_native.add16c () | Some f -> Atom_native.add16c ~fault:f ())
  | _ when Atom_native.word_entry id <> None ->
      (match fault with
       | None | Some "le-input" -> Atom_native.word_lowering id
       | Some f -> (try Atom_native.word_lowering ~fault:f id with Failure m -> die "%s" m))
  | _ -> die "no native lowering for %s" id

let read_exactly fd buf len =
  let rec go off =
    if off < len then
      match Unix.read fd buf off (len - off) with
      | 0 -> die "the image closed its output after %d of %d bytes of a chunk" off len
      | n -> go (off + n)
  in
  go 0

(* a word entry: the harness chooses the corpus rows, the image computes, and the harness digests (one row per chunk) *)
let run_native_word (a : atom) fault =
  let lowering = native_lowering a.id fault in
  (match Atom_native.straight_line lowering with Ok () -> () | Error e -> die "the sequence is not straight-line: %s" e);
  let harness_fault = if fault = Some "le-input" then Some "le-input" else None in
  let path = Filename.temp_file "rune-atom-native" ".exe" in
  let oc = open_out_bin path in
  output_string oc (Atom_native.word_image ?harness_fault lowering); close_out oc;
  Unix.chmod path 0o700;
  let rows = 1 lsl a.n in
  let in_r, in_w = Unix.pipe ~cloexec:true () and out_r, out_w = Unix.pipe ~cloexec:true () in
  let pid = Unix.create_process path [| path |] in_r out_w Unix.stderr in
  Unix.close in_r; Unix.close out_w;
  let bit_atom = a.widths = [ 1 ] in      (* a 1 bit generator: the table is its whole domain, a is i lsr 1 and b is i land 1 (not1: a is i), one row per chunk, the result is the low byte *)
  let req = Bytes.create (rows * 8) in
  for i = 0 to rows - 1 do
    let x, y = if bit_atom then (if a.id = "not1" then (i, 0) else (i lsr 1, i land 1)) else corpus i in
    put_be req (i * 8) 32 x; put_be req ((i * 8) + 4) 32 y
  done;
  (* a writer thread would be needed if the pipe were smaller than a request; feed in blocks and read as we go *)
  let out = Array.make rows "" in
  let buf = Bytes.create 4 in
  let fed = ref 0 in
  for i = 0 to rows - 1 do
    if i >= !fed then begin
      let n = min 512 (rows - !fed) in
      ignore (Unix.write in_w req (!fed * 8) (n * 8)); fed := !fed + n
    end;
    read_exactly out_r buf 4;
    out.(i) <- (if bit_atom then Digest.BLAKE256.(to_hex (string (String.make 1 (Bytes.get buf 3)))) else Digest.BLAKE256.(to_hex (bytes buf)))
  done;
  Unix.close in_w; Unix.close out_r;
  (match snd (Unix.waitpid [] pid) with Unix.WEXITED 0 -> () | _ -> die "the image did not exit cleanly");
  Sys.remove path;
  Printf.printf "atom=%s rows=%d chunks=%d table=%s\n%!" a.id rows (Array.length out) (digest_of_chunks a out)

let run_native (a : atom) fault =
  if Atom_native.word_entry a.id <> None then run_native_word a fault else
  let lowering = native_lowering a.id fault in
  (match Atom_native.straight_line lowering with Ok () -> () | Error e -> die "the sequence is not straight-line: %s" e);
  let harness_fault = if fault = Some "b-skew" then Some "b-skew" else None in
  let path = Filename.temp_file "rune-atom-native" ".exe" in
  let oc = open_out_bin path in
  output_string oc (Atom_native.image ?harness_fault lowering); close_out oc;
  Unix.chmod path 0o700;
  let chunks = 1 lsl chunk_bits a.n in
  let chunk_bytes = (1 lsl (a.n - chunk_bits a.n)) * row_bytes a.widths in
  let out = Array.make chunks "" in
  let procs = max 1 (min (Domain.recommended_domain_count ()) chunks) in
  let per = (chunks + procs - 1) / procs in
  let one p () =
    let lo = p * per and hi = min (chunks - 1) (((p + 1) * per) - 1) in
    if lo <= hi then begin
      let in_r, in_w = Unix.pipe ~cloexec:true () and out_r, out_w = Unix.pipe ~cloexec:true () in
      let pid = Unix.create_process path [| path |] in_r out_w Unix.stderr in
      Unix.close in_r; Unix.close out_w;
      let req = Bytes.create 4 in
      Bytes.set req 0 (Char.chr (lo lsr 8)); Bytes.set req 1 (Char.chr (lo land 255));
      Bytes.set req 2 (Char.chr (hi lsr 8)); Bytes.set req 3 (Char.chr (hi land 255));
      ignore (Unix.write in_w req 0 4); Unix.close in_w;
      let buf = Bytes.create chunk_bytes in
      for k = lo to hi do
        read_exactly out_r buf chunk_bytes;
        out.(k) <- Digest.BLAKE256.(to_hex (bytes buf))
      done;
      Unix.close out_r;
      match snd (Unix.waitpid [] pid) with
      | Unix.WEXITED 0 -> ()
      | _ -> die "the image did not exit cleanly"
    end
  in
  let ds = List.init (procs - 1) (fun p -> Domain.spawn (one (p + 1))) in
  one 0 ();
  List.iter Domain.join ds;
  Sys.remove path;
  Printf.printf "atom=%s rows=%d chunks=%d table=%s\n%!" a.id (1 lsl a.n) chunks (digest_of_chunks a out)

(* the checker of the straight-line law, shown able to fail on a corpus of bad sequences *)
let selftest () =
  let module A = Aarch64 in
  let good = Atom_native.add16c () in
  let with_words ws = { good with Atom_native.words = Array.of_list ws } in
  let ws = Array.to_list good.Atom_native.words in
  let bad =
    [ "a branch", with_words (ws @ [ A.ret ]);
      "a load", with_words (A.ldur ~rt:3 ~rn:0 ~imm:0 :: List.tl ws);
      "a call", with_words (A.blr ~rn:0 :: ws);
      "a stack effect", with_words (A.sub_sp ~imm:16 :: ws);
      "a read before a write", with_words [ A.add_reg_lsl ~rd:3 ~rn:0 ~rm:1 ~amount:0; A.add_reg_lsl ~rd:4 ~rn:3 ~rm:9 ~amount:0 ];
      "a write outside the contract", with_words (A.movz ~rd:9 ~imm:1 ~shift:0 :: ws);
      "a result never written", with_words (List.filteri (fun i _ -> i <> 3) ws);
      "an empty sequence", with_words [];
      "a sequence over the bound", with_words (ws @ ws @ ws @ ws) ]
  in
  (match Atom_native.straight_line good with Ok () -> print_endline "accepted: the add16c sequence" | Error e -> die "the real sequence was refused: %s" e);
  List.iter
    (fun (name, l) ->
      match Atom_native.straight_line l with
      | Error e -> Printf.printf "refused: %s (%s)\n" name e
      | Ok () -> die "accepted %s" name)
    bad

let () =
  match List.tl (Array.to_list Sys.argv) with
  | [ "list" ] -> List.iter (fun a -> print_endline a.id) atoms
  | "schema" :: id :: _ -> (match find id with Some a -> run a | None -> die "unknown atom %s" id)
  | "builtin" :: id :: rest ->
    let base = builtin_atom id in
    run (match arg_after "--fault" rest with None -> base | Some f -> faulty base f)
  | "native" :: id :: rest -> (match find id with Some a -> run_native a (arg_after "--fault" rest) | None -> die "unknown atom %s" id)
  | [ "straight-line-selftest" ] -> selftest ()
  | [ "words"; id ] -> Array.iter (fun w -> Printf.printf "%08lx\n" w) (native_lowering id None).Atom_native.words
  | _ -> die "usage: atom_oracle (schema|builtin|native) ATOM [--fault NAME] | list"
