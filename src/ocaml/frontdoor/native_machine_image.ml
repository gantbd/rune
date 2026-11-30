(* Engrave cell for machine-kernel-v1 (fsm/rune-engrave-machine-kernel-v1): one signed
   aarch64 Mach-O executable whose only behavior is the kernel step over the table of
   one verified object. Pure: bytes in, bytes out. No host tool, compiler, or
   fallback runs; the instruction words below are the fixed program, reviewed against
   the assembly in the comment.

   Contract of the executable: stdin is exactly six bytes, u16be state, u16be edge,
   u8 pre, u8 post, with pre and post 0 or 1; stdout is three bytes, u8 code then
   u16be state; the exit status is the code. Codes: 0 advanced, 1 InvalidState,
   2 InvalidEdge, 3 EdgeNotFromState, 4 PreconditionFalse, 5 PostconditionFalse.
   A refusal reports the state unchanged. Any other request exits 64 with no output. *)

let target = "aarch64-apple-darwin-machine-kernel-v1"
let identity = "rune.machine-kernel.v1"
(* sha256 of fsm/rune-engrave-machine-kernel-v1.machine.rune; tests recompute it. *)
let fsm_digest_hex =
  "a0169b08ea912c32572fc3ed1f085f78fed1272f75dcbee53324f9828349e08c"

let text_offset = 784
let page = 0x4000

(* The engraved program is the Actor Profile v1 attempt law over the compact answer
   stream of Kernel_native, which defines its request and reply bytes. Register use:
     x19 request length   x20 answer cursor   x21 answer end   x22 state
     x23 sticky fault (tag + 1, 0 none)   x24 eligible count   x25 first denied edge
     x26 eligible list    x27 selected edge   x28 reply buffer   x7 table
   The table (little endian) is u16 states, u16 edges, u16 gates, u16 clauses, one 16 byte record per edge (u16
   source, u16 destination, u16 event, u8 flags (bit 0 precondition, bit 1 invoke), u8 outcome count, u16 gate
   or 0xFFFF, six bytes of zero), one rung byte per state (1 compelled, 2 choose), one 4 byte record per gate
   (u16 first clause, u16 clause count), one 4 byte record per clause (u16 first literal, u16 literal count), and
   one byte per literal use (low 7 bits the literal number, bit 7 negation). No instruction depends on host data. *)
module A = Aarch64

let program_sites =
  let items = ref [] and pos = ref 0 and got = ref [] and table_site = ref (-1) in
  let emit i = items := i :: !items; (match i with A.Label _ -> () | _ -> incr pos) in
  let w x = emit (A.I x) in
  let got_call slot =
    got := !pos :: !got;
    w (A.adrp_placeholder ~rd:16); w (A.ldr_got ~rt:16 ~rn:16 ~slot); w (A.blr ~rn:16)
  in
  let lbl n = emit (A.Label n) in
  let put16 ~reg ~off =
    w (A.lsr_w ~rd:5 ~rn:reg ~amount:8);
    w (A.sturb ~rt:5 ~rn:28 ~imm:off); w (A.sturb ~rt:reg ~rn:28 ~imm:(off + 1))
  in
  let put8 ~reg ~off = w (A.sturb ~rt:reg ~rn:28 ~imm:off) in
  let imm ~rd v = w (A.movz ~rd ~imm:v ~shift:0) in
  let finish_with ~len = imm ~rd:3 len; emit (A.B "finish") in
  (* The question about to be asked, kept in the reply buffer while no fault is set, so a
     MissingExchange reply can name it: kind, a u16 id, and a u8 index (x31 for zero). x0
     is dead at every call site, so it is the scratch register. *)
  let skips = ref 0 in
  let ctx ~kind ~id ~extra =
    incr skips;
    let skip = Printf.sprintf "ctx%d" !skips in
    emit (A.Cbnz (23, skip));
    imm ~rd:0 kind; w (A.sturb ~rt:0 ~rn:28 ~imm:8);
    w (A.lsr_w ~rd:0 ~rn:id ~amount:8); w (A.sturb ~rt:0 ~rn:28 ~imm:9);
    w (A.sturb ~rt:id ~rn:28 ~imm:10);
    w (A.sturb ~rt:extra ~rn:28 ~imm:11);
    emit (A.Label skip)
  in
  (* main *)
  w A.stp_fp_lr_push; w A.mov_fp_sp;
  for _ = 1 to 5 do w (A.sub_sp ~imm:4080) done;
  w (A.add_imm ~rd:28 ~rn:31 ~imm:0);
  for k = 0 to 7 do w (A.str_off ~rt:31 ~rn:28 ~imm:(16 + (8 * k))) done;
  w (A.add_imm ~rd:26 ~rn:28 ~imm:80);
  w (A.add_imm ~rd:1 ~rn:26 ~imm:4080); w (A.add_imm ~rd:1 ~rn:1 ~imm:4080); w (A.add_imm ~rd:1 ~rn:1 ~imm:32);
  w (A.mov ~rd:20 ~rm:1);
  imm ~rd:0 0; imm ~rd:2 8192;
  got_call 0;
  w (A.mov ~rd:19 ~rm:0);
  imm ~rd:4 8192; w (A.cmp_reg ~rn:19 ~rm:4); emit (A.Bcond (A.hs, "bad"));
  w (A.cmp_imm ~rn:19 ~imm:2); emit (A.Bcond (A.lo, "bad"));
  w (A.ldurb ~rt:3 ~rn:20 ~imm:0); w (A.ldurb ~rt:4 ~rn:20 ~imm:1);
  w (A.orr_lsl ~rd:22 ~rn:4 ~rm:3 ~amount:8);
  w (A.add_reg_lsl ~rd:21 ~rn:20 ~rm:19 ~amount:0);
  w (A.add_imm ~rd:20 ~rn:20 ~imm:2);
  imm ~rd:23 0; imm ~rd:24 0; imm ~rd:25 0xFFFF;
  table_site := !pos;
  w 0x90000007l; w (A.add_imm ~rd:7 ~rn:7 ~imm:0);
  w (A.ldrh_off ~rt:8 ~rn:7 ~imm:0); w (A.ldrh_off ~rt:9 ~rn:7 ~imm:2);
  w (A.cmp_reg ~rn:22 ~rm:8); emit (A.Bcond (A.hs, "lineage"));
  imm ~rd:10 0;
  (* scan the outgoing edges in authored order *)
  lbl "scan";
  w (A.cmp_reg ~rn:10 ~rm:9); emit (A.Bcond (A.hs, "scan_done"));
  w (A.add_imm ~rd:11 ~rn:7 ~imm:8); w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:10 ~amount:4);
  w (A.ldrh_off ~rt:12 ~rn:11 ~imm:0); w (A.cmp_reg ~rn:12 ~rm:22); emit (A.Bcond (A.ne, "scan_next"));
  w (A.ldurb ~rt:13 ~rn:11 ~imm:6);
  w (A.and_one ~rd:14 ~rn:13); emit (A.Cbz (14, "no_pre"));
  ctx ~kind:1 ~id:10 ~extra:31;
  emit (A.Bl "eval_answer"); emit (A.Cbnz (0, "no_pre"));
  imm ~rd:4 1; emit (A.B "denied");
  lbl "no_pre";
  w (A.ldrh_off ~rt:14 ~rn:11 ~imm:8); imm ~rd:4 0xFFFF; w (A.cmp_reg ~rn:14 ~rm:4);
  emit (A.Bcond (A.eq, "no_gate"));
  w (A.mov ~rd:0 ~rm:14); emit (A.Bl "gate_eval"); emit (A.Cbnz (0, "no_gate"));
  imm ~rd:4 9; emit (A.B "denied");
  lbl "no_gate";
  w (A.lsr_w ~rd:14 ~rn:13 ~amount:1); w (A.and_one ~rd:14 ~rn:14); emit (A.Cbz (14, "eligible"));
  ctx ~kind:3 ~id:10 ~extra:31;
  emit (A.Bl "settle_answer"); emit (A.Cbz (0, "eligible"));
  imm ~rd:4 2; w (A.cmp_imm ~rn:0 ~imm:1); emit (A.Bcond (A.eq, "denied")); imm ~rd:4 3;
  lbl "denied";
  imm ~rd:14 0xFFFF; w (A.cmp_reg ~rn:25 ~rm:14); emit (A.Bcond (A.ne, "scan_next"));
  w (A.mov ~rd:25 ~rm:10); w (A.mov ~rd:27 ~rm:4); emit (A.B "scan_next");
  lbl "eligible";
  w (A.add_reg_lsl ~rd:1 ~rn:26 ~rm:24 ~amount:1); w (A.strh_off ~rt:10 ~rn:1 ~imm:0);
  w (A.add_imm ~rd:24 ~rn:24 ~imm:1);
  lbl "scan_next";
  w (A.add_imm ~rd:10 ~rn:10 ~imm:1); emit (A.B "scan");
  lbl "scan_done";
  emit (A.Cbnz (24, "have_eligible"));
  imm ~rd:14 0xFFFF; w (A.cmp_reg ~rn:25 ~rm:14); emit (A.Bcond (A.ne, "first_denied"));
  imm ~rd:4 1; put8 ~reg:4 ~off:0; imm ~rd:4 0; put8 ~reg:4 ~off:1; finish_with ~len:2;
  lbl "first_denied";
  imm ~rd:4 1; put8 ~reg:4 ~off:0; put8 ~reg:27 ~off:1; put16 ~reg:25 ~off:2; finish_with ~len:4;
  lbl "have_eligible";
  w (A.cmp_imm ~rn:24 ~imm:1); emit (A.Bcond (A.ne, "many"));
  w (A.ldrh_off ~rt:27 ~rn:26 ~imm:0); emit (A.B "selected");
  lbl "many";
  w (A.add_imm ~rd:11 ~rn:7 ~imm:8); w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:9 ~amount:4);
  w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:22 ~amount:0); w (A.ldurb ~rt:13 ~rn:11 ~imm:0);
  w (A.cmp_imm ~rn:13 ~imm:1); emit (A.Bcond (A.ne, "choose"));
  imm ~rd:4 1; put8 ~reg:4 ~off:0; imm ~rd:4 5; put8 ~reg:4 ~off:1; put16 ~reg:24 ~off:2; finish_with ~len:4;
  lbl "choose";
  ctx ~kind:5 ~id:24 ~extra:31;
  emit (A.Bl "choose_answer");
  emit (A.Cbnz (0, "chosen"));
  imm ~rd:4 1; put8 ~reg:4 ~off:0; imm ~rd:4 6; put8 ~reg:4 ~off:1; finish_with ~len:2;
  lbl "chosen";
  w (A.sub_imm ~rd:14 ~rn:0 ~imm:1); w (A.cmp_reg ~rn:14 ~rm:24); emit (A.Bcond (A.lo, "in_range"));
  imm ~rd:4 1; put8 ~reg:4 ~off:0; imm ~rd:4 7; put8 ~reg:4 ~off:1;
  put16 ~reg:14 ~off:2; put16 ~reg:24 ~off:4; finish_with ~len:6;
  lbl "in_range";
  w (A.add_reg_lsl ~rd:1 ~rn:26 ~rm:14 ~amount:1); w (A.ldrh_off ~rt:27 ~rn:1 ~imm:0);
  lbl "selected";
  (* destination outcomes of the selected edge, one answer each, stopping at the first false *)
  w (A.add_imm ~rd:11 ~rn:7 ~imm:8); w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:27 ~amount:4);
  w (A.ldurb ~rt:15 ~rn:11 ~imm:7); imm ~rd:14 0;
  lbl "posts";
  w (A.cmp_reg ~rn:14 ~rm:15); emit (A.Bcond (A.hs, "advanced"));
  ctx ~kind:4 ~id:27 ~extra:14;
  emit (A.Bl "eval_answer"); emit (A.Cbnz (0, "post_ok"));
  imm ~rd:4 1; put8 ~reg:4 ~off:0; imm ~rd:4 4; put8 ~reg:4 ~off:1;
  put16 ~reg:27 ~off:2; put8 ~reg:14 ~off:4; finish_with ~len:5;
  lbl "post_ok";
  w (A.add_imm ~rd:14 ~rn:14 ~imm:1); emit (A.B "posts");
  lbl "advanced";
  imm ~rd:4 0; put8 ~reg:4 ~off:0; put16 ~reg:27 ~off:1;
  w (A.ldrh_off ~rt:4 ~rn:11 ~imm:2); put16 ~reg:4 ~off:3;
  w (A.ldrh_off ~rt:4 ~rn:11 ~imm:4); put16 ~reg:4 ~off:5; finish_with ~len:7;
  lbl "lineage";
  imm ~rd:23 10; finish_with ~len:0;
  (* a sticky fault replaces the outcome; surplus answers are a fault too *)
  lbl "finish";
  emit (A.Cbz (23, "check_surplus"));
  imm ~rd:4 2; put8 ~reg:4 ~off:0; w (A.sub_imm ~rd:4 ~rn:23 ~imm:1); put8 ~reg:4 ~off:1;
  imm ~rd:3 2;
  w (A.cmp_imm ~rn:23 ~imm:1); emit (A.Bcond (A.ne, "send"));
  (* a missing answer names its question: kind, id, index *)
  for k = 0 to 3 do
    w (A.ldurb ~rt:5 ~rn:28 ~imm:(8 + k)); w (A.sturb ~rt:5 ~rn:28 ~imm:(2 + k))
  done;
  imm ~rd:3 6; emit (A.B "send");
  lbl "check_surplus";
  w (A.cmp_reg ~rn:20 ~rm:21); emit (A.Bcond (A.eq, "send"));
  imm ~rd:4 2; put8 ~reg:4 ~off:0; imm ~rd:4 1; put8 ~reg:4 ~off:1; imm ~rd:3 2;
  lbl "send";
  w (A.mov ~rd:2 ~rm:3); w (A.mov ~rd:1 ~rm:28); imm ~rd:0 1;
  got_call 1;
  w (A.ldurb ~rt:0 ~rn:28 ~imm:0);
  got_call 2; w A.brk;
  lbl "bad";
  imm ~rd:0 64; got_call 2; w A.brk;
  (* subroutines: take the next answer under the sticky-fault rule *)
  lbl "eval_answer";
  emit (A.Cbnz (23, "ea_false"));
  w (A.cmp_reg ~rn:20 ~rm:21); emit (A.Bcond (A.hs, "ea_missing"));
  w (A.ldurb ~rt:0 ~rn:20 ~imm:0); w (A.add_imm ~rd:20 ~rn:20 ~imm:1);
  w (A.cmp_imm ~rn:0 ~imm:1); emit (A.Bcond (A.hi, "ea_malformed"));
  w A.ret;
  lbl "ea_missing"; imm ~rd:23 1; imm ~rd:0 0; w A.ret;
  lbl "ea_malformed"; imm ~rd:23 6; imm ~rd:0 0; w A.ret;
  lbl "ea_false"; imm ~rd:0 0; w A.ret;
  (* a gate's DNF over literal answers: clauses in authored order, literals in authored order,
     the first false literal ends its clause, the first true clause ends the gate, and every
     literal is asked at most once per attempt (the memo holds answer + 1) *)
  lbl "gate_eval";
  w (A.stp_push ~rt:10 ~rt2:11); w (A.stp_push ~rt:30 ~rt2:31);
  w (A.add_imm ~rd:1 ~rn:7 ~imm:8); w (A.add_reg_lsl ~rd:1 ~rn:1 ~rm:9 ~amount:4);
  w (A.add_reg_lsl ~rd:1 ~rn:1 ~rm:8 ~amount:0);
  w (A.ldrh_off ~rt:3 ~rn:7 ~imm:4); w (A.add_reg_lsl ~rd:2 ~rn:1 ~rm:3 ~amount:2);
  w (A.ldrh_off ~rt:3 ~rn:7 ~imm:6); w (A.add_reg_lsl ~rd:3 ~rn:2 ~rm:3 ~amount:2);
  w (A.add_reg_lsl ~rd:4 ~rn:1 ~rm:0 ~amount:2);
  w (A.ldrh_off ~rt:5 ~rn:4 ~imm:0); w (A.ldrh_off ~rt:6 ~rn:4 ~imm:2);
  imm ~rd:17 0;
  lbl "ge_clause";
  w (A.cmp_reg ~rn:17 ~rm:6); emit (A.Bcond (A.hs, "ge_false"));
  w (A.add_reg_lsl ~rd:4 ~rn:5 ~rm:17 ~amount:0); w (A.add_reg_lsl ~rd:4 ~rn:2 ~rm:4 ~amount:2);
  w (A.ldrh_off ~rt:10 ~rn:4 ~imm:0); w (A.ldrh_off ~rt:11 ~rn:4 ~imm:2);
  imm ~rd:16 0;
  lbl "ge_lit";
  w (A.cmp_reg ~rn:16 ~rm:11); emit (A.Bcond (A.hs, "ge_true"));
  w (A.add_reg_lsl ~rd:4 ~rn:10 ~rm:16 ~amount:0); w (A.add_reg_lsl ~rd:4 ~rn:3 ~rm:4 ~amount:0);
  w (A.ldurb ~rt:4 ~rn:4 ~imm:0);
  w (A.lsr_w ~rd:14 ~rn:4 ~amount:7); w (A.and_7f ~rd:4 ~rn:4);
  w (A.add_imm ~rd:1 ~rn:28 ~imm:16); w (A.add_reg_lsl ~rd:1 ~rn:1 ~rm:4 ~amount:0);
  w (A.ldurb ~rt:0 ~rn:1 ~imm:0); emit (A.Cbnz (0, "ge_known"));
  ctx ~kind:2 ~id:4 ~extra:31;
  emit (A.Bl "eval_answer");
  w (A.add_imm ~rd:0 ~rn:0 ~imm:1); w (A.sturb ~rt:0 ~rn:1 ~imm:0);
  lbl "ge_known";
  w (A.cmp_imm ~rn:0 ~imm:2); w (A.cset ~rd:0 ~cond:A.eq); w (A.eor_reg ~rd:0 ~rn:0 ~rm:14);
  emit (A.Cbz (0, "ge_next_clause"));
  w (A.add_imm ~rd:16 ~rn:16 ~imm:1); emit (A.B "ge_lit");
  lbl "ge_next_clause";
  w (A.add_imm ~rd:17 ~rn:17 ~imm:1); emit (A.B "ge_clause");
  lbl "ge_true"; imm ~rd:0 1; emit (A.B "ge_ret");
  lbl "ge_false"; imm ~rd:0 0;
  lbl "ge_ret";
  w (A.ldp_pop ~rt:30 ~rt2:31); w (A.ldp_pop ~rt:10 ~rt2:11); w A.ret;
  lbl "settle_answer";
  emit (A.Cbnz (23, "sa_unknown"));
  w (A.cmp_reg ~rn:20 ~rm:21); emit (A.Bcond (A.hs, "sa_missing"));
  w (A.ldurb ~rt:0 ~rn:20 ~imm:0); w (A.add_imm ~rd:20 ~rn:20 ~imm:1);
  w (A.cmp_imm ~rn:0 ~imm:2); emit (A.Bcond (A.hi, "sa_malformed"));
  w A.ret;
  lbl "sa_missing"; imm ~rd:23 1; imm ~rd:0 2; w A.ret;
  lbl "sa_malformed"; imm ~rd:23 6; imm ~rd:0 2; w A.ret;
  lbl "sa_unknown"; imm ~rd:0 2; w A.ret;
  lbl "choose_answer";
  emit (A.Cbnz (23, "ch_zero"));
  w (A.sub_reg ~rd:1 ~rn:21 ~rm:20); w (A.cmp_imm ~rn:1 ~imm:2); emit (A.Bcond (A.lo, "ch_missing"));
  w (A.ldurb ~rt:0 ~rn:20 ~imm:0); w (A.ldurb ~rt:1 ~rn:20 ~imm:1);
  w (A.orr_lsl ~rd:0 ~rn:1 ~rm:0 ~amount:8); w (A.add_imm ~rd:20 ~rn:20 ~imm:2);
  w A.ret;
  lbl "ch_missing"; imm ~rd:23 1; imm ~rd:0 0; w A.ret;
  lbl "ch_zero"; imm ~rd:0 0; w A.ret;
  (A.assemble (List.rev !items), List.rev !got, !table_site)

let program, got_adrps, table_site = program_sites
let program_bytes = 4 * Array.length program
let table_adrp = table_site
let table_add = table_site + 1

let set_u8 b o v = Bytes.set b o (Char.chr (v land 0xff))
let set_u16le b o v = set_u8 b o v; set_u8 b (o + 1) (v lsr 8)

let set_u32le b o v =
  for i = 0 to 3 do
    set_u8 b (o + i) (Int32.to_int (Int32.logand (Int32.shift_right_logical v (8 * i)) 0xffl))
  done

let set_u64le b o v =
  for i = 0 to 7 do
    set_u8 b (o + i) (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * i)) 0xffL))
  done

let set_u32be b o v =
  for i = 0 to 3 do
    set_u8 b (o + i) (Int32.to_int (Int32.logand (Int32.shift_right_logical v (8 * (3 - i))) 0xffl))
  done

let set_u64be b o v =
  for i = 0 to 7 do
    set_u8 b (o + i) (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * (7 - i))) 0xffL))
  done

let set_string b o s = Bytes.blit_string s 0 b o (String.length s)

let set_name16 b o s =
  if String.length s > 16 then invalid_arg "segment name";
  set_string b o s

let set_segment b o ~name ~vmaddr ~vmsize ~fileoff ~filesize ~prot ~nsects ~flags ~cmdsize =
  set_u32le b o 0x19l; set_u32le b (o + 4) (Int32.of_int cmdsize);
  set_name16 b (o + 8) name;
  set_u64le b (o + 24) vmaddr; set_u64le b (o + 32) vmsize;
  set_u64le b (o + 40) fileoff; set_u64le b (o + 48) filesize;
  set_u32le b (o + 56) (Int32.of_int prot); set_u32le b (o + 60) (Int32.of_int prot);
  set_u32le b (o + 64) (Int32.of_int nsects); set_u32le b (o + 68) (Int32.of_int flags)

let set_section b o ~sect ~seg ~addr ~size ~fileoff ~align ~flags =
  set_name16 b o sect; set_name16 b (o + 16) seg;
  set_u64le b (o + 32) addr; set_u64le b (o + 40) size;
  set_u32le b (o + 48) (Int32.of_int fileoff); set_u32le b (o + 52) (Int32.of_int align);
  set_u32le b (o + 64) flags

let round_up value unit = (value + unit - 1) / unit * unit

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

let bind_stream =
  "\x11\x51\x72\x00\x40_read\x00\x90\x40_write\x00\x90\x40_exit\x00\x90\x00"

(* Largest image: a 4095 edge table. *)
let max_image = 4 * 16384 + 1024

(* The one Mach-O and ad hoc signature builder, shared by every native cell. [table_patch]
   is (adrp index, add index) of an instruction pair that addresses the start of
   [const]; the GOT loads at [got_adrps] address read, write, and exit. *)
let build ~identity ~program ~got_adrps ~table_patch ~const =
  let program_bytes = 4 * Array.length program in
  let const_offset = round_up (text_offset + program_bytes) 16 in
  let text_size = round_up (const_offset + String.length const) page in
  let base = 0x1_0000_0000L in
  let at offset = Int64.add base (Int64.of_int offset) in
  let bind_off = text_size + page in
  let sig_off = round_up (bind_off + String.length bind_stream) 32 in
  let identity_bytes = identity ^ "\x00" in
  let slots_limit = sig_off in
  let slots = (slots_limit + page - 1) / page in
  let cd_length = 88 + String.length identity_bytes + (32 * slots) in
  let blob_length = 20 + cd_length in
  let total = sig_off + blob_length in
  let image = Bytes.make total '\000' in
  set_u32le image 0 0xfeedfacfl; set_u32le image 4 0x0100000cl;
  set_u32le image 12 2l; set_u32le image 16 11l; set_u32le image 20 752l;
  set_u32le image 24 0x00200085l;
  set_segment image 32 ~name:"__PAGEZERO" ~vmaddr:0L ~vmsize:0x1_0000_0000L ~fileoff:0L
    ~filesize:0L ~prot:0 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_segment image 104 ~name:"__TEXT" ~vmaddr:base ~vmsize:(Int64.of_int text_size)
    ~fileoff:0L ~filesize:(Int64.of_int text_size) ~prot:5 ~nsects:2 ~flags:0 ~cmdsize:232;
  set_section image 176 ~sect:"__text" ~seg:"__TEXT" ~addr:(at text_offset)
    ~size:(Int64.of_int program_bytes) ~fileoff:text_offset ~align:2 ~flags:0x80000400l;
  set_section image 256 ~sect:"__const" ~seg:"__TEXT" ~addr:(at const_offset)
    ~size:(Int64.of_int (String.length const)) ~fileoff:const_offset ~align:4 ~flags:0l;
  set_segment image 336 ~name:"__DATA_CONST" ~vmaddr:(at text_size) ~vmsize:(Int64.of_int page)
    ~fileoff:(Int64.of_int text_size) ~filesize:(Int64.of_int page) ~prot:3 ~nsects:1
    ~flags:0x10 ~cmdsize:152;
  set_section image 408 ~sect:"__got" ~seg:"__DATA_CONST" ~addr:(at text_size) ~size:24L
    ~fileoff:text_size ~align:3 ~flags:0l;
  set_segment image 488 ~name:"__LINKEDIT" ~vmaddr:(at (text_size + page))
    ~vmsize:(Int64.of_int page) ~fileoff:(Int64.of_int (text_size + page))
    ~filesize:(Int64.of_int (total - bind_off)) ~prot:1 ~nsects:0 ~flags:0 ~cmdsize:72;
  set_u32le image 560 0x80000022l; set_u32le image 564 48l;
  set_u32le image 576 (Int32.of_int bind_off);
  set_u32le image 580 (Int32.of_int (String.length bind_stream));
  set_u32le image 608 0x0el; set_u32le image 612 32l; set_u32le image 616 12l;
  set_string image 620 "/usr/lib/dyld";
  set_u32le image 640 0x0cl; set_u32le image 644 56l; set_u32le image 648 24l;
  set_u32le image 652 2l; set_u32le image 656 0x054f0000l; set_u32le image 660 0x00010000l;
  set_string image 664 "/usr/lib/libSystem.B.dylib";
  set_u32le image 696 0x1bl; set_u32le image 700 24l;
  set_u32le image 720 0x32l; set_u32le image 724 24l; set_u32le image 728 1l;
  set_u32le image 732 0x001a0000l; set_u32le image 736 0x001b0000l;
  set_u32le image 744 0x80000028l; set_u32le image 748 24l;
  set_u64le image 752 (Int64.of_int text_offset);
  set_u32le image 768 0x1dl; set_u32le image 772 16l;
  set_u32le image 776 (Int32.of_int sig_off); set_u32le image 780 (Int32.of_int blob_length);
  (* program, with the page relative addresses of the table and the GOT patched in *)
  let page_of address = address / 4096 in
  let adrp rd target_page here_page =
    let delta = target_page - here_page in
    Int32.logor
      (Int32.logor 0x90000000l (Int32.of_int rd))
      (Int32.logor
         (Int32.shift_left (Int32.of_int (delta land 3)) 29)
         (Int32.shift_left (Int32.of_int ((delta asr 2) land 0x7ffff)) 5))
  in
  Array.iteri
    (fun index word ->
      let here = text_offset + (4 * index) in
      let word =
        if List.mem index got_adrps then adrp 16 (page_of text_size) (page_of here)
        else
          match table_patch with
          | Some (adrp_index, _) when index = adrp_index ->
              adrp 7 (page_of const_offset) (page_of here)
          | Some (_, add_index) when index = add_index ->
              Int32.logor 0x910000e7l (Int32.of_int ((const_offset land 0xfff) lsl 10))
          | _ -> word
      in
      set_u32le image here word)
    program;
  set_string image const_offset const;
  set_string image bind_off bind_stream;
  (* UUID binds the whole pre-signature header and body *)
  set_string image 704 (String.sub (Finite_input_sha256.digest (Bytes.sub_string image 0 slots_limit)) 0 16);
  let cd = sig_off + 20 in
  set_u32be image sig_off 0xfade0cc0l;
  set_u32be image (sig_off + 4) (Int32.of_int blob_length);
  set_u32be image (sig_off + 8) 1l;
  set_u32be image (sig_off + 16) 20l;
  set_u32be image cd 0xfade0c02l;
  set_u32be image (cd + 4) (Int32.of_int cd_length);
  set_u32be image (cd + 8) 0x00020400l;
  set_u32be image (cd + 12) 2l;
  set_u32be image (cd + 16) (Int32.of_int (88 + String.length identity_bytes));
  set_u32be image (cd + 20) 88l;
  set_u32be image (cd + 28) (Int32.of_int slots);
  set_u32be image (cd + 32) (Int32.of_int slots_limit);
  set_u8 image (cd + 36) 32; set_u8 image (cd + 37) 2; set_u8 image (cd + 39) 14;
  set_u64be image (cd + 56) (Int64.of_int slots_limit);
  set_u64be image (cd + 72) (Int64.of_int text_size);
  set_u64be image (cd + 80) 1L;
  set_string image (cd + 88) identity_bytes;
  let hashes = cd + 88 + String.length identity_bytes in
  for slot = 0 to slots - 1 do
    let start = slot * page in
    let length = min page (slots_limit - start) in
    set_string image (hashes + (32 * slot))
      (Finite_input_sha256.digest (Bytes.sub_string image start length))
  done;
  Bytes.unsafe_to_string image

let encode ~table ~object_sha ~fsm_digest =
  build ~identity ~program ~got_adrps ~table_patch:(Some (table_adrp, table_add))
    ~const:(table_bytes table ^ lineage ~object_sha ~fsm_digest)
