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

let max_image = 4 * 16384 + 1024

let encode ~table ~object_sha ~fsm_digest =
  Macho_container.build ~identity ~program ~got_adrps ~table_patch:(Some (table_adrp, table_add))
    ~const:(Machine_plan.table_bytes table ^ Machine_plan.lineage ~object_sha ~fsm_digest)
