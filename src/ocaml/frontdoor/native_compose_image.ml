(* Engrave cell for machine-compose-v1 (fsm/rune-engrave-machine-compose-v1, req/machine-compose-v1.md slice 5): one signed aarch64 Mach-O executable whose only
   behavior is the run of a composition object over the stage tables it links. Pure: bytes in, bytes out; no host tool, compiler or fallback runs.

   The executable answers what `rune invoke COMP --stage ... --input ... -o OUT` answers. Its request is read from stdin until end of input: for each declared
   input, in order, a u32be length and that many bytes (at most the declared bytes; nothing may follow). Its reply is written to stdout: a class byte (0 the output
   follows, 3 the request is malformed, 4 the run is refused), a u32be length and the output bytes; the exit status is the class.

   The image holds, in one program: a scheduler, and one routine of the engine of Native_data_image for each stage (the same generator, entered as a routine, with its
   own labels). The schedule is data, not code: the statements of the sealed composition as 128 byte records in the constant data, interpreted by one generic loop, so
   no loop of the image can be lengthened by the data. An expression is flattened at Engrave time into segments (a literal, zeros, or a slice of a value); a slice of a
   computed value has no native schedule and is refused. Every value has a region of the frame sized by its sealed bound, an address and a length; the frame is the sum
   of the bounds (refused above max_frame). A stage run is the chunked replay of Invoke (requests of at most the chunk of the image, the state and the instance carried);
   a statement that writes beyond its bound, a stage that does not halt, and a stage that refuses its stream refuse the run (class 4) with nothing else written. The image
   does not count steps: Invoke is the denotation.

   Register use of the scheduler: x29 is the frame (the engines never write x29, x30 or sp); the state of the run lives in slots at x29, every other register is a temporary.
   Constant data, little endian, reached from the one patched pair: the tables of the stages (16 byte aligned), the declared bytes of the inputs (u64 each), the statements
   (128 bytes: kind, destination value, destination capacity, stage, table offset, instance bytes, chunk, reply offset, initial state, emits, cut, cut x max, walk
   steps, offset of the instance segments, offset of the stream or value segments, value of a stream that is a bare name or all ones), the segment lists (a u64 count,
   then 32 bytes each: kind 0 literal 1 zeros 2 slice of a value, then three u64) and the literals. *)
module A = Aarch64
module M = Machine_data
module C = Machine_compose
module N = Native_data_image

let target = "aarch64-apple-darwin-machine-compose-v1"
let identity = "rune.machine-compose.v1"

(* sha256 of fsm/rune-engrave-machine-compose-v1.machine.rune; tests recompute it. *)
let fsm_digest_hex = "db9f1ed0432d9dbf2226f3d1f41991798430c4621cadeaf2ccc9cf8a3e87ab20"

(* the frame is on the stack of the main thread, which has 8 MiB; the bound leaves two for the image and the system *)
let max_frame = 6 * 1024 * 1024
let max_image = 2 * 1024 * 1024
let record = 128

exception Refused of string
let refuse reason = raise (Refused reason)

let round16 n = (n + 15) / 16 * 16
let huge = 0xFFFFFFFFFFFF

(* ---- expressions as segments -------------------------------------------------------------------------------------------------- *)

type seg = Lit of string | Zeros of int | Slice of int * int * int   (* value, offset, length *)

let clamp_sub s o l = let n = String.length s in let o = min o n in String.sub s o (min l (n - o))

let rec segments = function
  | C.Name i -> [ Slice (i, 0, huge) ]
  | C.Bytes s -> [ Lit s ]
  | C.Zeros n -> [ Zeros n ]
  | C.Cat l -> List.concat_map segments l
  | C.Slice (e, o, l) -> (
      match e with
      | C.Name i -> [ Slice (i, o, l) ]
      | C.Bytes s -> [ Lit (clamp_sub s o l) ]
      | C.Zeros n -> [ Zeros (max 0 (min l (n - o))) ]
      | C.Slice _ -> (
          match segments e with
          | [ Slice (i, o1, l1) ] -> [ Slice (i, o1 + o, if l1 = huge then l else max 0 (min l (l1 - o))) ]
          | [ Lit s ] -> [ Lit (clamp_sub s o l) ]
          | [ Zeros n ] -> [ Zeros (max 0 (min l (n - o))) ]
          | _ -> refuse "a slice of a computed value has no native schedule")
      | C.Cat _ -> refuse "a slice of a computed value has no native schedule")

(* ---- the constant data ------------------------------------------------------------------------------------------------------- *)

let u64_le v = String.init 8 (fun i -> Char.chr ((v lsr (8 * i)) land 0xff))
let pad_to b n = while Buffer.length b mod n <> 0 do Buffer.add_char b '\000' done

type stmt_kind = KValue | KRun | KProduct | KWalk

(* ---- the image ---------------------------------------------------------------------------------------------------------------- *)

let prefix_items p items =
  let n s = p ^ s in
  List.map
    (function
      | A.Label s -> A.Label (n s) | A.B s -> A.B (n s) | A.Bl s -> A.Bl (n s)
      | A.Bcond (c, s) -> A.Bcond (c, n s) | A.Cbz (r, s) -> A.Cbz (r, n s) | A.Cbnz (r, s) -> A.Cbnz (r, n s)
      | A.I _ as i -> i)
    items

let encode (t : C.t) (c : C.certificate) (tables : M.table array) ~object_sha ~fsm_digest =
  let ns = Array.length t.C.stages and ni = Array.length t.C.inputs and nl = Array.length t.C.lets in
  if Array.length tables <> ns then refuse "a table for each stage";
  Array.iter (fun tb -> match N.eligible tb with Some r -> refuse ("a stage the engine cannot hold: " ^ N.refusal_text r) | None -> ()) tables;
  let nv = ni + nl + 1 in
  let out_v = ni + nl in
  (* the engines, one routine per stage *)
  let engines = Array.map (fun tb -> N.engine_items ~routine:true tb) tables in
  let geo = Array.map (fun (_, _, _, g) -> g) engines in
  (* ---- the frame *)
  let slots_size = 256 in
  let addr_off = slots_size in
  let len_off = addr_off + round16 (8 * nv) in
  let wmax = Array.fold_left (fun m (g : N.geometry) -> max m g.N.inst_bytes) 0 geo in
  let inst0_off = len_off + round16 (8 * nv) in
  let inst_off = inst0_off + round16 wmax in
  let bound_of v = c.C.value_bound.(v) in
  (* a stream that is not a bare name is materialised: its bound is that of the expression *)
  let stream_names = Array.make nl (-1) and stream_segs = Array.make nl [] and inst_segs = Array.make nl [] and expr_segs = Array.make nl [] in
  let stmp = ref 0 in
  Array.iteri
    (fun j (_, s) ->
      let values = Array.sub c.C.value_bound 0 (ni + j) in
      let eb e = C.expr_bound t values e in
      match s with
      | C.Value e -> expr_segs.(j) <- segments e
      | C.Run { stream; instance; _ } | C.Product { stream; instance; _ } ->
          (match instance with Some e -> inst_segs.(j) <- segments e | None -> ());
          (match stream with
           | Some (C.Name i) -> stream_names.(j) <- i
           | Some e -> stream_segs.(j) <- segments e; stmp := max !stmp (eb e)
           | None -> ()))
    t.C.lets;
  let stmp_size = !stmp in
  let stmp_off = inst_off + round16 wmax in
  let eng_off = stmp_off + round16 stmp_size in
  let eng_size = Array.fold_left (fun m (g : N.geometry) -> max m g.N.frame) 0 geo in
  let inreq_max = Array.fold_left (fun a (_, n) -> a + n + 4) 0 t.C.inputs in
  let inreq_cap = inreq_max + 1 in
  let inreq_off = eng_off + eng_size in
  let regions = Array.make nv 0 in
  let cursor = ref (inreq_off + round16 inreq_cap) in
  for v = ni to nv - 1 do
    regions.(v) <- !cursor;
    cursor := !cursor + round16 (if v = out_v then c.C.output_bound else bound_of v)
  done;
  let frame = round16 (!cursor + 16) in
  if frame > max_frame then refuse "the frame of the composition is above the bound of the image";
  (* ---- the constant data *)
  let const = Buffer.create 4096 in
  let table_off = Array.make ns 0 in
  Array.iteri (fun k tb -> pad_to const 16; table_off.(k) <- Buffer.length const; Buffer.add_string const (N.table_bytes tb)) tables;
  pad_to const 16;
  let inbound_off = Buffer.length const in
  Array.iter (fun (_, n) -> Buffer.add_string const (u64_le n)) t.C.inputs;
  pad_to const 16;
  let stmt_off = Buffer.length const in
  Buffer.add_string const (String.make (record * (nl + 1)) '\000');
  let seg_list segs =
    (* literals first, then the list: the offset of the list *)
    let lits = List.map (function Lit s -> let o = Buffer.length const in Buffer.add_string const s; (Some o) | _ -> None) segs in
    pad_to const 8;
    let o = Buffer.length const in
    Buffer.add_string const (u64_le (List.length segs));
    List.iter2
      (fun s l ->
        let f k a b cc = Buffer.add_string const (u64_le k ^ u64_le a ^ u64_le b ^ u64_le cc) in
        match s, l with
        | Lit s, Some lo -> f 0 lo (String.length s) 0
        | Zeros n, _ -> f 1 0 n 0
        | Slice (v, off, len), _ -> f 2 v off len
        | Lit _, None -> assert false)
      segs lits;
    o
  in
  let rec_fields = Array.make (nl + 1) [||] in
  let check_fields f = if Array.length f <> 16 then invalid_arg "statement record"; f in
  let stage_of k = (geo.(k), tables.(k)) in
  Array.iteri
    (fun j (_, s) ->
      let v = ni + j in
      match s with
      | C.Value _ ->
          let e = seg_list expr_segs.(j) in
          rec_fields.(j) <- check_fields [| 0; v; bound_of v; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; e; -1 |]
      | C.Run { stage; _ } | C.Product { stage; _ } ->
          let g, tb = stage_of stage in
          let kind, cut, limit = match s with C.Run _ -> (1, 0, 0) | C.Product { cut; max; _ } -> (2, cut, cut * max) | _ -> assert false in
          let walk = tb.M.symbol_width = None in
          let kind = if walk then 3 else kind in
          let inst = seg_list inst_segs.(j) in
          let st = if stream_names.(j) >= 0 then 0 else seg_list stream_segs.(j) in
          rec_fields.(j) <- check_fields [| kind; v; bound_of v; stage; table_off.(stage); g.N.inst_bytes; g.N.chunk; g.N.reply_off; tb.M.initial;
                               (if N.emits tb then 1 else 0); cut; limit; t.C.stages.(stage).C.steps; inst; st; stream_names.(j) |])
    t.C.lets;
  let out_segs = seg_list (segments t.C.output) in
  rec_fields.(nl) <- check_fields [| 0; out_v; c.C.output_bound; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; 0; out_segs; -1 |];
  Buffer.add_string const "rune machine-compose engrave\000"; Buffer.add_string const object_sha; Buffer.add_string const fsm_digest;
  let const_bytes = Bytes.of_string (Buffer.contents const) in
  Array.iteri
    (fun j fields ->
      Array.iteri (fun k v -> Bytes.blit_string (u64_le (max v 0)) 0 const_bytes (stmt_off + (record * j) + (8 * k)) 8) fields)
    rec_fields;
  (* a stream value of all ones is -1 stored as 0xFFFF...: the loader compares the whole word *)
  Array.iteri
    (fun j fields ->
      Array.iteri (fun k v -> if v < 0 then Bytes.blit_string (String.make 8 '\255') 0 const_bytes (stmt_off + (record * j) + (8 * k)) 8) fields)
    rec_fields;
  (* ---- the scheduler *)
  let items = ref [] and pos = ref 0 and got = ref [] and table_site = ref (-1) in
  let emit i = items := i :: !items; (match i with A.Label _ -> () | _ -> incr pos) in
  let w x = emit (A.I x) in
  let lbl n = emit (A.Label n) in
  let got_call slot = got := !pos :: !got; w (A.adrp_placeholder ~rd:16); w (A.ldr_got ~rt:16 ~rn:16 ~slot); w (A.blr ~rn:16) in
  let imm ~rd v =
    if v < 0 || v > 0xFFFFFFFF then invalid_arg "imm";
    w (A.movz ~rd ~imm:(v land 0xFFFF) ~shift:0);
    if v > 0xFFFF then w (A.movk ~rd ~imm:(v lsr 16) ~shift:16)
  in
  let imm64 ~rd v = (* a constant of up to 48 bits *)
    w (A.movz ~rd ~imm:(v land 0xFFFF) ~shift:0); w (A.movk ~rd ~imm:((v lsr 16) land 0xFFFF) ~shift:16); w (A.movk ~rd ~imm:((v lsr 32) land 0xFFFF) ~shift:32)
  in
  let add rd rn rm = w (A.add_reg_lsl ~rd ~rn ~rm ~amount:0) in
  let times3 ~rd ~rn = add rd rn rn; add rd rd rd; add rd rd rd in      (* rd = rn * 8 *)
  let p_at ~rd off = imm ~rd off; add rd 29 rd in                      (* rd = frame + off *)
  let gensym = ref 0 in
  let fresh base = incr gensym; Printf.sprintf "%s%d" base !gensym in
  let slot k = 8 * k in
  let ld rt k = w (A.ldur ~rt ~rn:29 ~imm:(slot k)) and st rt k = w (A.stur ~rt ~rn:29 ~imm:(slot k)) in
  let s_const = 0 and s_stmt = 1 and s_left = 2 and s_dptr = 3 and s_dlen = 4 and s_dcap = 5 and s_sptr = 6 and s_slen = 7 and s_aptr = 8 and s_alen = 9
  and s_pos = 10 and s_state = 11 and s_budget = 12 and s_lr = 13 and s_cursor = 15 and s_remaining = 16 and s_cnt = 17 and s_hdr = 24 in
  (* x(rd) = the address of the slot of value v (the register vr holds the index): address table or length table *)
  let table_slot ~rd ~vr off = p_at ~rd off; times3 ~rd:(if vr = 17 then 18 else 17) ~rn:vr; add rd rd (if vr = 17 then 18 else 17) in
  let addr_of ~rd ~vr = table_slot ~rd ~vr addr_off in
  let len_of ~rd ~vr = table_slot ~rd ~vr len_off in
  let const_at ~rd off = ld rd s_const; if off > 0 then (imm ~rd:17 off; add rd rd 17) in
  (* ---- main *)
  w A.stp_fp_lr_push; w A.mov_fp_sp;
  if frame / 4080 > 0 then begin
    imm ~rd:0 (frame / 4080);
    lbl "grow"; w (A.sub_sp ~imm:4080); w (A.sub_imm ~rd:0 ~rn:0 ~imm:1); emit (A.Cbnz (0, "grow"))
  end;
  if frame mod 4080 > 0 then w (A.sub_sp ~imm:(frame mod 4080));
  w (A.add_imm ~rd:29 ~rn:31 ~imm:0);
  table_site := !pos;
  w (A.adrp_placeholder ~rd:7); w (A.add_imm ~rd:7 ~rn:7 ~imm:0); st 7 s_const;
  (* the request *)
  imm ~rd:19 0;
  lbl "rd";
  imm ~rd:2 inreq_cap; w (A.sub_reg ~rd:2 ~rn:2 ~rm:19); emit (A.Cbz (2, "rd_done"));
  p_at ~rd:1 inreq_off; add 1 1 19; imm ~rd:0 0;
  got_call 0;
  emit (A.Cbz (0, "rd_done"));
  imm ~rd:2 inreq_cap; w (A.sub_reg ~rd:2 ~rn:2 ~rm:19); w (A.cmp_reg ~rn:0 ~rm:2); emit (A.Bcond (A.hi, "malformed"));
  add 19 19 0; emit (A.B "rd");
  lbl "rd_done";
  imm ~rd:2 inreq_max; w (A.cmp_reg ~rn:19 ~rm:2); emit (A.Bcond (A.hi, "malformed"));
  st 19 s_remaining; p_at ~rd:0 inreq_off; st 0 s_cursor; imm ~rd:0 0; st 0 s_cnt;
  lbl "pin";
  ld 1 s_cnt; imm ~rd:2 ni; w (A.cmp_reg ~rn:1 ~rm:2); emit (A.Bcond (A.hs, "pin_done"));
  ld 3 s_remaining; w (A.cmp_imm ~rn:3 ~imm:4); emit (A.Bcond (A.lo, "malformed"));
  ld 4 s_cursor; imm ~rd:5 0;
  for k = 0 to 3 do w (A.ldurb ~rt:6 ~rn:4 ~imm:k); w (A.orr_lsl ~rd:5 ~rn:6 ~rm:5 ~amount:8) done;
  times3 ~rd:8 ~rn:1;
  const_at ~rd:7 inbound_off; add 7 7 8; w (A.ldur ~rt:7 ~rn:7 ~imm:0);
  w (A.cmp_reg ~rn:5 ~rm:7); emit (A.Bcond (A.hi, "malformed"));
  w (A.sub_imm ~rd:3 ~rn:3 ~imm:4); w (A.cmp_reg ~rn:5 ~rm:3); emit (A.Bcond (A.hi, "malformed"));
  w (A.sub_reg ~rd:3 ~rn:3 ~rm:5); st 3 s_remaining;
  w (A.add_imm ~rd:9 ~rn:4 ~imm:4);                      (* the address of the bytes *)
  add 4 4 5; w (A.add_imm ~rd:4 ~rn:4 ~imm:4); st 4 s_cursor;
  p_at ~rd:10 addr_off; add 10 10 8; w (A.stur ~rt:9 ~rn:10 ~imm:0);
  p_at ~rd:10 len_off; add 10 10 8; w (A.stur ~rt:5 ~rn:10 ~imm:0);
  w (A.add_imm ~rd:1 ~rn:1 ~imm:1); st 1 s_cnt; emit (A.B "pin");
  lbl "pin_done";
  ld 3 s_remaining; emit (A.Cbnz (3, "malformed"));
  (* the regions of the values the statements write *)
  for v = ni to nv - 1 do
    p_at ~rd:0 regions.(v); p_at ~rd:1 (addr_off + (8 * v)); w (A.stur ~rt:0 ~rn:1 ~imm:0);
    imm ~rd:0 0; p_at ~rd:1 (len_off + (8 * v)); w (A.stur ~rt:0 ~rn:1 ~imm:0)
  done;
  const_at ~rd:0 stmt_off; st 0 s_stmt; imm ~rd:0 (nl + 1); st 0 s_left;
  (* ---- the schedule *)
  lbl "sloop";
  ld 0 s_left; emit (A.Cbz (0, "finish"));
  ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:0);
  emit (A.Cbz (1, "k_value"));
  w (A.cmp_imm ~rn:1 ~imm:1); emit (A.Bcond (A.eq, "k_run"));
  w (A.cmp_imm ~rn:1 ~imm:2); emit (A.Bcond (A.eq, "k_product"));
  w (A.cmp_imm ~rn:1 ~imm:3); emit (A.Bcond (A.eq, "k_walk"));
  emit (A.B "refuse");
  lbl "next";
  ld 0 s_stmt; w (A.add_imm ~rd:0 ~rn:0 ~imm:record); st 0 s_stmt;
  ld 0 s_left; w (A.sub_imm ~rd:0 ~rn:0 ~imm:1); st 0 s_left; emit (A.B "sloop");
  (* a value: its segments into its region *)
  lbl "k_value";
  ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:8);                   (* destination value *)
  addr_of ~rd:3 ~vr:1; w (A.ldur ~rt:3 ~rn:3 ~imm:0);
  w (A.ldur ~rt:2 ~rn:0 ~imm:16);                              (* capacity *)
  w (A.ldur ~rt:4 ~rn:0 ~imm:112); const_at ~rd:5 0; add 0 5 4;  (* the segments *)
  w (A.mov ~rd:1 ~rm:3);
  emit (A.Bl "mat");
  ld 1 s_stmt; w (A.ldur ~rt:2 ~rn:1 ~imm:8); len_of ~rd:3 ~vr:2; w (A.stur ~rt:0 ~rn:3 ~imm:0);
  emit (A.B "next");
  (* a run, a product, a walk: the instance, then the stream *)
  let prep_instance () =
    ld 0 s_stmt; w (A.ldur ~rt:5 ~rn:0 ~imm:40);                 (* instance bytes *)
    p_at ~rd:6 inst0_off; imm ~rd:7 0;
    let zi = fresh "zi" in
    lbl zi; w (A.cmp_reg ~rn:7 ~rm:5); emit (A.Bcond (A.hs, zi ^ "d"));
    imm ~rd:8 0; add 9 6 7; w (A.sturb ~rt:8 ~rn:9 ~imm:0); w (A.add_imm ~rd:7 ~rn:7 ~imm:1); emit (A.B zi);
    lbl (zi ^ "d");
    w (A.ldur ~rt:4 ~rn:0 ~imm:104); const_at ~rd:3 0; add 0 3 4;
    w (A.mov ~rd:1 ~rm:6); w (A.mov ~rd:2 ~rm:5);
    emit (A.Bl "mat")
  in
  let prep_dest () =
    ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:8);
    addr_of ~rd:3 ~vr:1; w (A.ldur ~rt:3 ~rn:3 ~imm:0); st 3 s_dptr;
    imm ~rd:4 0; st 4 s_dlen; w (A.ldur ~rt:4 ~rn:0 ~imm:16); st 4 s_dcap
  in
  let prep_stream () =
    ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:120);                (* the value that is the stream, or all ones *)
    imm64 ~rd:2 0xFFFFFFFFFFFF; w (A.movk ~rd:2 ~imm:0xFFFF ~shift:48);
    let se = fresh "stream_expr" in
    w (A.cmp_reg ~rn:1 ~rm:2); emit (A.Bcond (A.eq, se));
    addr_of ~rd:3 ~vr:1; w (A.ldur ~rt:3 ~rn:3 ~imm:0); st 3 s_sptr;
    ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:120); len_of ~rd:3 ~vr:1; w (A.ldur ~rt:3 ~rn:3 ~imm:0); st 3 s_slen;
    emit (A.B (se ^ "d"));
    lbl se;
    w (A.ldur ~rt:4 ~rn:0 ~imm:112); const_at ~rd:3 0; add 0 3 4;
    p_at ~rd:1 stmp_off; imm ~rd:2 stmp_size; st 1 s_sptr;
    emit (A.Bl "mat"); st 0 s_slen;
    lbl (se ^ "d")
  in
  let store_len () = ld 1 s_stmt; w (A.ldur ~rt:2 ~rn:1 ~imm:8); len_of ~rd:3 ~vr:2; ld 4 s_dlen; w (A.stur ~rt:4 ~rn:3 ~imm:0) in
  lbl "k_run";
  prep_instance (); prep_dest (); prep_stream ();
  ld 0 s_sptr; st 0 s_aptr; ld 0 s_slen; st 0 s_alen;
  emit (A.Bl "run_one"); store_len (); emit (A.B "next");
  lbl "k_product";
  prep_instance (); prep_dest (); prep_stream ();
  ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:88); ld 2 s_slen; w (A.cmp_reg ~rn:2 ~rm:1); emit (A.Bcond (A.hi, "refuse"));
  imm ~rd:3 0; st 3 s_cnt;
  lbl "piece";
  ld 3 s_cnt; ld 2 s_slen; w (A.cmp_reg ~rn:3 ~rm:2); emit (A.Bcond (A.hs, "piece_done"));
  ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:80);                  (* cut *)
  w (A.sub_reg ~rd:4 ~rn:2 ~rm:3); w (A.cmp_reg ~rn:4 ~rm:1); emit (A.Bcond (A.ls, "piece_len"));
  w (A.mov ~rd:4 ~rm:1);
  lbl "piece_len";
  st 4 s_alen; ld 5 s_sptr; add 5 5 3; st 5 s_aptr;
  emit (A.Bl "run_one");
  ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:80); ld 3 s_cnt; add 3 3 1; st 3 s_cnt; emit (A.B "piece");
  lbl "piece_done";
  store_len (); emit (A.B "next");
  lbl "k_walk";
  prep_instance (); prep_dest ();
  emit (A.Bl "walk_one"); store_len (); emit (A.B "next");
  (* ---- mat: the segments at x0 into x1, at most x2 bytes; the length in x0 *)
  lbl "mat";
  w (A.ldur ~rt:3 ~rn:0 ~imm:0); w (A.add_imm ~rd:4 ~rn:0 ~imm:8); imm ~rd:5 0; w (A.mov ~rd:15 ~rm:1);
  lbl "mat_loop";
  emit (A.Cbz (3, "mat_done"));
  w (A.ldur ~rt:6 ~rn:4 ~imm:0); w (A.ldur ~rt:7 ~rn:4 ~imm:8); w (A.ldur ~rt:8 ~rn:4 ~imm:16); w (A.ldur ~rt:9 ~rn:4 ~imm:24);
  w (A.cmp_imm ~rn:6 ~imm:1); emit (A.Bcond (A.eq, "mat_zero"));
  w (A.cmp_imm ~rn:6 ~imm:2); emit (A.Bcond (A.eq, "mat_slice"));
  (* a literal: x7 offset, x8 length *)
  const_at ~rd:10 0; add 10 10 7; w (A.mov ~rd:11 ~rm:8); emit (A.B "mat_copy");
  lbl "mat_zero"; imm ~rd:10 0; w (A.mov ~rd:11 ~rm:8); emit (A.B "mat_len_check");
  lbl "mat_slice";
  (* x7 value, x8 offset, x9 length: the bytes that exist *)
  addr_of ~rd:10 ~vr:7; w (A.ldur ~rt:10 ~rn:10 ~imm:0);
  len_of ~rd:12 ~vr:7; w (A.ldur ~rt:12 ~rn:12 ~imm:0);
  imm ~rd:11 0; w (A.cmp_reg ~rn:8 ~rm:12); emit (A.Bcond (A.hs, "mat_copy"));          (* offset at or past the end: nothing *)
  add 10 10 8; w (A.sub_reg ~rd:12 ~rn:12 ~rm:8);
  w (A.mov ~rd:11 ~rm:9); w (A.cmp_reg ~rn:9 ~rm:12); emit (A.Bcond (A.ls, "mat_copy")); w (A.mov ~rd:11 ~rm:12);
  lbl "mat_copy";
  (* x10 source, x11 length *)
  w (A.add_reg_lsl ~rd:12 ~rn:5 ~rm:11 ~amount:0); w (A.cmp_reg ~rn:12 ~rm:2); emit (A.Bcond (A.hi, "refuse"));
  imm ~rd:13 0;
  lbl "mat_byte"; w (A.cmp_reg ~rn:13 ~rm:11); emit (A.Bcond (A.hs, "mat_next"));
  add 14 10 13; w (A.ldurb ~rt:14 ~rn:14 ~imm:0); add 12 15 5; add 12 12 13; w (A.sturb ~rt:14 ~rn:12 ~imm:0);
  w (A.add_imm ~rd:13 ~rn:13 ~imm:1); emit (A.B "mat_byte");
  lbl "mat_len_check";
  (* zeros: x11 bytes *)
  w (A.add_reg_lsl ~rd:12 ~rn:5 ~rm:11 ~amount:0); w (A.cmp_reg ~rn:12 ~rm:2); emit (A.Bcond (A.hi, "refuse"));
  imm ~rd:13 0;
  lbl "mat_zbyte"; w (A.cmp_reg ~rn:13 ~rm:11); emit (A.Bcond (A.hs, "mat_next"));
  imm ~rd:14 0; add 12 15 5; add 12 12 13; w (A.sturb ~rt:14 ~rn:12 ~imm:0);
  w (A.add_imm ~rd:13 ~rn:13 ~imm:1); emit (A.B "mat_zbyte");
  lbl "mat_next";
  add 5 5 11; w (A.add_imm ~rd:4 ~rn:4 ~imm:32); w (A.sub_imm ~rd:3 ~rn:3 ~imm:1); emit (A.B "mat_loop");
  lbl "mat_done"; w (A.mov ~rd:0 ~rm:5); w A.ret;
  (* ---- the call of the engine of the stage in x0 (x28 the frame of the engine, x24 the table, x19 the length of the request) *)
  let call_engine () =
    ld 0 s_stmt; w (A.ldur ~rt:1 ~rn:0 ~imm:24); w (A.ldur ~rt:2 ~rn:0 ~imm:32);
    const_at ~rd:24 0; add 24 24 2;
    p_at ~rd:28 eng_off;
    let done_ = fresh "ce_done" in
    for k = 0 to ns - 1 do
      let skip = fresh "ce" in
      if k < ns - 1 then (w (A.cmp_imm ~rn:1 ~imm:k); emit (A.Bcond (A.ne, skip)));
      emit (A.Bl (Printf.sprintf "e%d_entry" k));
      if k < ns - 1 then (emit (A.B done_); lbl skip)
    done;
    lbl done_
  in
  (* ---- run_one: the chunked replay of the stream (x aptr, alen) from the initial state into the destination *)
  lbl "run_one";
  st 30 s_lr;
  ld 0 s_stmt; w (A.ldur ~rt:5 ~rn:0 ~imm:40);                    (* W *)
  p_at ~rd:6 inst0_off; p_at ~rd:7 inst_off; imm ~rd:8 0;
  lbl "ci"; w (A.cmp_reg ~rn:8 ~rm:5); emit (A.Bcond (A.hs, "ci_done"));
  add 9 6 8; w (A.ldurb ~rt:9 ~rn:9 ~imm:0); add 10 7 8; w (A.sturb ~rt:9 ~rn:10 ~imm:0); w (A.add_imm ~rd:8 ~rn:8 ~imm:1); emit (A.B "ci");
  lbl "ci_done";
  w (A.ldur ~rt:1 ~rn:0 ~imm:64); st 1 s_state;                   (* the initial state *)
  imm ~rd:2 0; st 2 s_pos;
  w (A.ldur ~rt:3 ~rn:0 ~imm:48);                                 (* chunk *)
  ld 4 s_alen;                                                    (* the iterations: alen + 6 chunks *)
  for _ = 1 to 6 do add 4 4 3 done; st 4 s_budget;
  lbl "r_iter";
  ld 0 s_stmt; w (A.ldur ~rt:3 ~rn:0 ~imm:48); ld 4 s_budget; w (A.cmp_reg ~rn:4 ~rm:3); emit (A.Bcond (A.lo, "refuse"));
  w (A.sub_reg ~rd:4 ~rn:4 ~rm:3); st 4 s_budget;
  ld 5 s_alen; ld 6 s_pos; w (A.sub_reg ~rd:7 ~rn:5 ~rm:6);       (* the symbols left *)
  w (A.cmp_reg ~rn:7 ~rm:3); emit (A.Bcond (A.ls, "r_part")); w (A.mov ~rd:7 ~rm:3);
  lbl "r_part";                                                   (* x7 = the count of this request *)
  imm ~rd:8 1; add 9 6 7; w (A.cmp_reg ~rn:9 ~rm:5); emit (A.Bcond (A.hs, "r_end")); imm ~rd:8 0;
  lbl "r_end";                                                    (* x8 = the end flag *)
  p_at ~rd:28 eng_off;
  ld 1 s_state; w (A.lsr_w ~rd:2 ~rn:1 ~amount:8); w (A.sturb ~rt:2 ~rn:28 ~imm:0); w (A.sturb ~rt:1 ~rn:28 ~imm:1);
  imm ~rd:2 3; w (A.sturb ~rt:2 ~rn:28 ~imm:2); imm ~rd:2 0; w (A.sturb ~rt:2 ~rn:28 ~imm:3);
  w (A.lsr_w ~rd:2 ~rn:7 ~amount:8); w (A.sturb ~rt:2 ~rn:28 ~imm:4); w (A.sturb ~rt:7 ~rn:28 ~imm:5); w (A.sturb ~rt:8 ~rn:28 ~imm:6);
  w (A.ldur ~rt:5 ~rn:0 ~imm:40);                                 (* W *)
  p_at ~rd:10 inst_off; imm ~rd:11 0;
  lbl "r_ci"; w (A.cmp_reg ~rn:11 ~rm:5); emit (A.Bcond (A.hs, "r_ci_done"));
  add 12 10 11; w (A.ldurb ~rt:12 ~rn:12 ~imm:0); add 13 28 11; w (A.sturb ~rt:12 ~rn:13 ~imm:7); w (A.add_imm ~rd:11 ~rn:11 ~imm:1); emit (A.B "r_ci");
  lbl "r_ci_done";
  ld 12 s_aptr; ld 13 s_pos; add 12 12 13;                        (* the symbols *)
  add 14 28 5; w (A.add_imm ~rd:14 ~rn:14 ~imm:7); imm ~rd:11 0;
  lbl "r_cs"; w (A.cmp_reg ~rn:11 ~rm:7); emit (A.Bcond (A.hs, "r_cs_done"));
  add 15 12 11; w (A.ldurb ~rt:15 ~rn:15 ~imm:0); add 13 14 11; w (A.sturb ~rt:15 ~rn:13 ~imm:0); w (A.add_imm ~rd:11 ~rn:11 ~imm:1); emit (A.B "r_cs");
  lbl "r_cs_done";
  add 19 5 7; w (A.add_imm ~rd:19 ~rn:19 ~imm:7);                 (* the length of the request *)
  call_engine ();
  (* the reply at x28 + reply offset *)
  ld 0 s_stmt; w (A.ldur ~rt:3 ~rn:0 ~imm:56); p_at ~rd:28 eng_off; add 28 28 3;      (* x28 = the reply *)
  w (A.ldur ~rt:5 ~rn:0 ~imm:40);
  w (A.ldurb ~rt:1 ~rn:28 ~imm:1); w (A.ldurb ~rt:2 ~rn:28 ~imm:2); w (A.orr_lsl ~rd:6 ~rn:2 ~rm:1 ~amount:8); st 6 s_state;
  w (A.ldurb ~rt:1 ~rn:28 ~imm:3); w (A.ldurb ~rt:2 ~rn:28 ~imm:4); w (A.orr_lsl ~rd:7 ~rn:2 ~rm:1 ~amount:8);
  ld 8 s_pos; add 8 8 7; st 8 s_pos;
  p_at ~rd:10 inst_off; imm ~rd:11 0;
  lbl "r_ri"; w (A.cmp_reg ~rn:11 ~rm:5); emit (A.Bcond (A.hs, "r_ri_done"));
  add 12 28 11; w (A.ldurb ~rt:12 ~rn:12 ~imm:5); add 13 10 11; w (A.sturb ~rt:12 ~rn:13 ~imm:0); w (A.add_imm ~rd:11 ~rn:11 ~imm:1); emit (A.B "r_ri");
  lbl "r_ri_done";
  add 12 28 5; w (A.add_imm ~rd:12 ~rn:12 ~imm:5);                (* the emitted length u32 *)
  imm ~rd:9 0;
  for k = 0 to 3 do w (A.ldurb ~rt:13 ~rn:12 ~imm:k); w (A.orr_lsl ~rd:9 ~rn:13 ~rm:9 ~amount:8) done;
  ld 10 s_dlen; ld 11 s_dcap; add 13 10 9; w (A.cmp_reg ~rn:13 ~rm:11); emit (A.Bcond (A.hi, "refuse"));
  ld 14 s_dptr; add 14 14 10; w (A.add_imm ~rd:12 ~rn:12 ~imm:4); imm ~rd:15 0;
  lbl "r_eb"; w (A.cmp_reg ~rn:15 ~rm:9); emit (A.Bcond (A.hs, "r_eb_done"));
  add 16 12 15; w (A.ldurb ~rt:16 ~rn:16 ~imm:0); add 17 14 15; w (A.sturb ~rt:16 ~rn:17 ~imm:0); w (A.add_imm ~rd:15 ~rn:15 ~imm:1); emit (A.B "r_eb");
  lbl "r_eb_done";
  st 13 s_dlen;
  w (A.ldurb ~rt:1 ~rn:28 ~imm:0);
  emit (A.Cbz (1, "r_iter"));                                      (* waiting: the next request *)
  w (A.cmp_imm ~rn:1 ~imm:1); emit (A.Bcond (A.ne, "refuse"));
  ld 30 s_lr; w A.ret;
  (* ---- walk_one: attempts one at a time, from the initial state, until the stage halts *)
  lbl "walk_one";
  st 30 s_lr;
  ld 0 s_stmt; w (A.ldur ~rt:5 ~rn:0 ~imm:40);
  p_at ~rd:6 inst0_off; p_at ~rd:7 inst_off; imm ~rd:8 0;
  lbl "wi"; w (A.cmp_reg ~rn:8 ~rm:5); emit (A.Bcond (A.hs, "wi_done"));
  add 9 6 8; w (A.ldurb ~rt:9 ~rn:9 ~imm:0); add 10 7 8; w (A.sturb ~rt:9 ~rn:10 ~imm:0); w (A.add_imm ~rd:8 ~rn:8 ~imm:1); emit (A.B "wi");
  lbl "wi_done";
  w (A.ldur ~rt:1 ~rn:0 ~imm:64); st 1 s_state;
  w (A.ldur ~rt:2 ~rn:0 ~imm:96); w (A.add_imm ~rd:2 ~rn:2 ~imm:2); st 2 s_budget;
  lbl "w_iter";
  ld 4 s_budget; emit (A.Cbz (4, "refuse")); w (A.sub_imm ~rd:4 ~rn:4 ~imm:1); st 4 s_budget;
  p_at ~rd:28 eng_off;
  ld 1 s_state; w (A.lsr_w ~rd:2 ~rn:1 ~amount:8); w (A.sturb ~rt:2 ~rn:28 ~imm:0); w (A.sturb ~rt:1 ~rn:28 ~imm:1);
  imm ~rd:2 0; w (A.sturb ~rt:2 ~rn:28 ~imm:2); w (A.sturb ~rt:2 ~rn:28 ~imm:3);
  ld 0 s_stmt; w (A.ldur ~rt:5 ~rn:0 ~imm:40);
  p_at ~rd:10 inst_off; imm ~rd:11 0;
  lbl "w_ci"; w (A.cmp_reg ~rn:11 ~rm:5); emit (A.Bcond (A.hs, "w_ci_done"));
  add 12 10 11; w (A.ldurb ~rt:12 ~rn:12 ~imm:0); add 13 28 11; w (A.sturb ~rt:12 ~rn:13 ~imm:4); w (A.add_imm ~rd:11 ~rn:11 ~imm:1); emit (A.B "w_ci");
  lbl "w_ci_done";
  add 19 5 2; w (A.add_imm ~rd:19 ~rn:19 ~imm:4);
  call_engine ();
  ld 0 s_stmt; w (A.ldur ~rt:3 ~rn:0 ~imm:56); p_at ~rd:28 eng_off; add 28 28 3;
  w (A.ldur ~rt:5 ~rn:0 ~imm:40);
  w (A.ldurb ~rt:1 ~rn:28 ~imm:0);
  emit (A.Cbz (1, "w_adv"));
  w (A.cmp_imm ~rn:1 ~imm:1); emit (A.Bcond (A.ne, "refuse"));
  ld 30 s_lr; w A.ret;
  lbl "w_adv";
  w (A.ldurb ~rt:1 ~rn:28 ~imm:3); w (A.ldurb ~rt:2 ~rn:28 ~imm:4); w (A.orr_lsl ~rd:6 ~rn:2 ~rm:1 ~amount:8); st 6 s_state;
  p_at ~rd:10 inst_off; imm ~rd:11 0;
  lbl "w_ri"; w (A.cmp_reg ~rn:11 ~rm:5); emit (A.Bcond (A.hs, "w_ri_done"));
  add 12 28 11; w (A.ldurb ~rt:12 ~rn:12 ~imm:5); add 13 10 11; w (A.sturb ~rt:12 ~rn:13 ~imm:0); w (A.add_imm ~rd:11 ~rn:11 ~imm:1); emit (A.B "w_ri");
  lbl "w_ri_done";
  ld 0 s_stmt; w (A.ldur ~rt:9 ~rn:0 ~imm:72);                    (* emits *)
  emit (A.Cbz (9, "w_iter"));
  add 12 28 5; w (A.add_imm ~rd:12 ~rn:12 ~imm:5); w (A.ldurb ~rt:9 ~rn:12 ~imm:0); w (A.add_imm ~rd:12 ~rn:12 ~imm:1);   (* the count, then the bytes *)
  ld 10 s_dlen; ld 11 s_dcap; add 13 10 9; w (A.cmp_reg ~rn:13 ~rm:11); emit (A.Bcond (A.hi, "refuse"));
  ld 14 s_dptr; add 14 14 10; imm ~rd:15 0;
  lbl "w_eb"; w (A.cmp_reg ~rn:15 ~rm:9); emit (A.Bcond (A.hs, "w_eb_done"));
  add 16 12 15; w (A.ldurb ~rt:16 ~rn:16 ~imm:0); add 17 14 15; w (A.sturb ~rt:16 ~rn:17 ~imm:0); w (A.add_imm ~rd:15 ~rn:15 ~imm:1); emit (A.B "w_eb");
  lbl "w_eb_done";
  st 13 s_dlen; emit (A.B "w_iter");
  (* ---- the reply: class x21, then the length (x22) and the bytes at x23 *)
  lbl "finish";
  imm ~rd:21 0; imm ~rd:1 out_v; len_of ~rd:2 ~vr:1; w (A.ldur ~rt:22 ~rn:2 ~imm:0); imm ~rd:1 out_v; addr_of ~rd:2 ~vr:1; w (A.ldur ~rt:23 ~rn:2 ~imm:0);
  emit (A.B "reply");
  lbl "malformed"; imm ~rd:21 3; imm ~rd:22 0; imm ~rd:23 0; emit (A.B "reply");
  lbl "refuse"; imm ~rd:21 4; imm ~rd:22 0; imm ~rd:23 0;
  lbl "reply";
  p_at ~rd:20 (slot s_hdr);
  w (A.sturb ~rt:21 ~rn:20 ~imm:0);
  w (A.lsr_w ~rd:3 ~rn:22 ~amount:24); w (A.sturb ~rt:3 ~rn:20 ~imm:1);
  w (A.lsr_w ~rd:3 ~rn:22 ~amount:16); w (A.sturb ~rt:3 ~rn:20 ~imm:2);
  w (A.lsr_w ~rd:3 ~rn:22 ~amount:8); w (A.sturb ~rt:3 ~rn:20 ~imm:3); w (A.sturb ~rt:22 ~rn:20 ~imm:4);
  (* write x20 (5 bytes), then x23 (x22 bytes); x24 is the cursor and x25 what is left, both kept by the host *)
  w (A.mov ~rd:24 ~rm:20); imm ~rd:25 5;
  lbl "wr1";
  emit (A.Cbz (25, "wr1_done"));
  imm ~rd:0 1; w (A.mov ~rd:1 ~rm:24); w (A.mov ~rd:2 ~rm:25); got_call 1;
  w (A.cmp_imm ~rn:0 ~imm:0); emit (A.Bcond (A.eq, "wr_bad")); w (A.cmp_reg ~rn:0 ~rm:25); emit (A.Bcond (A.hi, "wr_bad"));
  add 24 24 0; w (A.sub_reg ~rd:25 ~rn:25 ~rm:0); emit (A.B "wr1");
  lbl "wr1_done";
  w (A.mov ~rd:24 ~rm:23); w (A.mov ~rd:25 ~rm:22);
  lbl "wr2";
  emit (A.Cbz (25, "wr2_done"));
  imm ~rd:0 1; w (A.mov ~rd:1 ~rm:24); w (A.mov ~rd:2 ~rm:25); got_call 1;
  w (A.cmp_imm ~rn:0 ~imm:0); emit (A.Bcond (A.eq, "wr_bad")); w (A.cmp_reg ~rn:0 ~rm:25); emit (A.Bcond (A.hi, "wr_bad"));
  add 24 24 0; w (A.sub_reg ~rd:25 ~rn:25 ~rm:0); emit (A.B "wr2");
  lbl "wr_bad"; imm ~rd:0 64; got_call 2; w A.brk;
  lbl "wr2_done";
  w (A.mov ~rd:0 ~rm:21); got_call 2; w A.brk;
  let scheduler = List.rev !items in
  let got_adrps = List.rev !got in
  let engine_part = List.concat (List.mapi (fun k (items, _, _, _) -> prefix_items (Printf.sprintf "e%d_" k) (A.Label "entry" :: items)) (Array.to_list engines)) in
  let program = A.assemble (scheduler @ engine_part) in
  Macho_container.build ~identity ~program ~got_adrps ~table_patch:(Some (!table_site, !table_site + 1)) ~const:(Bytes.to_string const_bytes)
