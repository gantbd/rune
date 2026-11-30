(* Prints "assembly|word" for every encoder, so a test can assemble the text with the
   system assembler and compare word for word. *)
module A = Aarch64

let show text word = Printf.printf "%s|%08lx\n" text word

let () =
  List.iter
    (fun (text, word) -> show text word)
    [ ("movz x3, #513", A.movz ~rd:3 ~imm:513 ~shift:0);
      ("movz x3, #513, lsl #16", A.movz ~rd:3 ~imm:513 ~shift:16);
      ("movk x7, #65535, lsl #48", A.movk ~rd:7 ~imm:65535 ~shift:48);
      ("mov w4, #9", A.mov_w ~rd:4 ~imm:9);
      ("mov x2, x0", A.mov ~rd:2 ~rm:0);
      ("mov x29, sp", A.mov_fp_sp);
      ("mov sp, x29", A.mov_sp_fp);
      ("add sp, sp, #32", A.add_sp ~imm:32);
      ("sub sp, sp, #96", A.sub_sp ~imm:96);
      ("sub x1, x29, #96", A.sub_imm ~rd:1 ~rn:29 ~imm:96);
      ("add x11, x7, #4", A.add_imm ~rd:11 ~rn:7 ~imm:4);
      ("cmp x0, x2", A.cmp_reg ~rn:0 ~rm:2);
      ("cmp x19, #2", A.cmp_imm ~rn:19 ~imm:2);
      ("cset x0, eq", A.cset ~rd:0 ~cond:A.eq);
      ("cset x0, lo", A.cset ~rd:0 ~cond:A.lo);
      ("cset x1, lo", A.cset ~rd:1 ~cond:A.lo);
      ("cset x1, hs", A.cset ~rd:1 ~cond:A.hs);
      ("cset x0, hi", A.cset ~rd:0 ~cond:A.hi);
      ("cset x0, ls", A.cset ~rd:0 ~cond:A.ls);
      ("adds x0, x0, x2", A.adds ~rd:0 ~rn:0 ~rm:2);
      ("subs x0, x0, x2", A.subs ~rd:0 ~rn:0 ~rm:2);
      ("and x0, x0, x2", A.and_ ~rd:0 ~rn:0 ~rm:2);
      ("orr x0, x0, x2", A.orr ~rd:0 ~rn:0 ~rm:2);
      ("orr x20, x1, x0, lsl #8", A.orr_lsl ~rd:20 ~rn:1 ~rm:0 ~amount:8);
      ("eor x0, x0, #1", A.eor_one ~rd:0 ~rn:0);
      ("rev x0, x0", A.rev ~rd:0 ~rn:0);
      ("and x14, x14, #1", A.and_one ~rd:14 ~rn:14);
      ("and x0, x0, #0xff", A.and_ff ~rd:0 ~rn:0);
      ("and x0, x0, #0xffff", A.and_ffff ~rd:0 ~rn:0);
      ("mov w0, w2", A.mov_ww ~rd:0 ~rm:2);
      ("mul x0, x0, x2", A.mul ~rd:0 ~rn:0 ~rm:2);
      ("mvn x0, x0", A.mvn ~rd:0 ~rm:0);
      ("lsl x0, x0, #7", A.lsl_imm ~rd:0 ~rn:0 ~amount:7);
      ("lsl x2, x2, #63", A.lsl_imm ~rd:2 ~rn:2 ~amount:63);
      ("lsl x0, x0, #1", A.lsl_imm ~rd:0 ~rn:0 ~amount:1);
      ("lsr x0, x0, #31", A.lsr_imm ~rd:0 ~rn:0 ~amount:31);
      ("lsr x2, x2, #1", A.lsr_imm ~rd:2 ~rn:2 ~amount:1);
      ("lsr x0, x0, #63", A.lsr_imm ~rd:0 ~rn:0 ~amount:63);
      ("ror x0, x0, #28", A.ror_imm ~rd:0 ~rn:0 ~amount:28);
      ("ror x3, x3, #1", A.ror_imm ~rd:3 ~rn:3 ~amount:1);
      ("and x4, x4, #0x7f", A.and_7f ~rd:4 ~rn:4);
      ("eor x0, x0, x14", A.eor_reg ~rd:0 ~rn:0 ~rm:14);
      ("add x1, x26, x24, lsl #1", A.add_reg_lsl ~rd:1 ~rn:26 ~rm:24 ~amount:1);
      ("add x11, x11, x22", A.add_reg_lsl ~rd:11 ~rn:11 ~rm:22 ~amount:0);
      ("lsr w5, w4, #8", A.lsr_w ~rd:5 ~rn:4 ~amount:8);
      ("ldrh w12, [x11, #4]", A.ldrh_off ~rt:12 ~rn:11 ~imm:4);
      ("strh w10, [x1]", A.strh_off ~rt:10 ~rn:1 ~imm:0);
      ("sub x3, xzr, x1", A.sub_reg ~rd:3 ~rn:31 ~rm:1);
      ("ldr x4, [x2, #24]", A.ldr_off ~rt:4 ~rn:2 ~imm:24);
      ("str x0, [sp, #8]", A.str_off ~rt:0 ~rn:31 ~imm:8);
      ("str xzr, [x3, #16]", A.str_off ~rt:31 ~rn:3 ~imm:16);
      ("add x2, x29, #3200", A.add_imm ~rd:2 ~rn:29 ~imm:3200);
      ("stp x0, x1, [sp, #-16]!", A.stp_push ~rt:0 ~rt2:1);
      ("ldp x0, x1, [sp], #16", A.ldp_pop ~rt:0 ~rt2:1);
      ("ldp x0, x1, [x29, #-48]", A.ldp ~rt:0 ~rt2:1 ~rn:29 ~imm:(-48));
      ("ldp x0, x1, [x29, #128]", A.ldp ~rt:0 ~rt2:1 ~rn:29 ~imm:128);
      ("stp x29, x30, [sp, #-16]!", A.stp_fp_lr_push);
      ("ldp x29, x30, [sp], #16", A.ldp_fp_lr_pop);
      ("ldur x0, [x29, #-94]", A.ldur ~rt:0 ~rn:29 ~imm:(-94));
      ("stur x0, [x29, #-95]", A.stur ~rt:0 ~rn:29 ~imm:(-95));
      ("ldurb w0, [x29, #-96]", A.ldurb ~rt:0 ~rn:29 ~imm:(-96));
      ("sturb w2, [x29, #-96]", A.sturb ~rt:2 ~rn:29 ~imm:(-96));
      ("ldr x16, [x16, #16]", A.ldr_got ~rt:16 ~rn:16 ~slot:2);
      ("blr x16", A.blr ~rn:16);
      ("ret", A.ret);
      ("brk #0", A.brk) ];
  (* labelled forms: forward and backward targets of known distance *)
  let words =
    A.assemble
      [ A.B "f"; A.Bl "f"; A.Bcond (A.ne, "f"); A.Cbz (1, "f"); A.Cbnz (2, "f");
        A.I A.ret; A.Label "f"; A.Bcond (A.hs, "f"); A.B "f" ]
  in
  let texts =
    [ "b .+24"; "bl .+20"; "b.ne .+16"; "cbz x1, .+12"; "cbnz x2, .+8"; "ret"; "b.hs .+0"; "b .-4" ]
  in
  List.iteri (fun i t -> show t words.(i)) texts
