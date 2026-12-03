(* A closed aarch64 instruction subset for Rune's native encodings. Pure OCaml: each
   function returns one 32-bit word. Labels resolve in two passes with range checks.
   The encodings are verified word for word against the system assembler in
   run_domain_native_v1_tests.sh; the assembler is a test oracle only and never runs
   during emission. *)

type word = int32

let w v = Int32.of_int v
let ( ||| ) = Int32.logor
let reg r = if r < 0 || r > 31 then invalid_arg "register" else r

(* condition codes *)
let eq = 0 and ne = 1 and hs = 2 and lo = 3 and hi = 8 and ls = 9

let movz ~rd ~imm ~shift = w (0xD2800000 lor ((shift / 16) lsl 21) lor (imm lsl 5) lor reg rd)
let movk ~rd ~imm ~shift = w (0xF2800000 lor ((shift / 16) lsl 21) lor (imm lsl 5) lor reg rd)
let mov_w ~rd ~imm = w (0x52800000 lor (imm lsl 5) lor reg rd)
let mov ~rd ~rm = w (0xAA0003E0 lor (reg rm lsl 16) lor reg rd)
let mov_fp_sp = w 0x910003FD
let mov_sp_fp = w 0x910003BF
let add_sp ~imm = w (0x910003FF lor (imm lsl 10))
let cmp_reg ~rn ~rm = w (0xEB00001F lor (reg rm lsl 16) lor (reg rn lsl 5))
let cmp_imm ~rn ~imm = w (0xF100001F lor (imm lsl 10) lor (reg rn lsl 5))
let cset ~rd ~cond = w (0x9A9F07E0 lor ((cond lxor 1) lsl 12) lor reg rd)
let adds ~rd ~rn ~rm = w (0xAB000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let subs ~rd ~rn ~rm = w (0xEB000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let and_ ~rd ~rn ~rm = w (0x8A000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let orr ~rd ~rn ~rm = w (0xAA000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let eor_one ~rd ~rn = w (0xD2400000 lor (reg rn lsl 5) lor reg rd)
let sub_imm ~rd ~rn ~imm = w (0xD1000000 lor (imm lsl 10) lor (reg rn lsl 5) lor reg rd)
let sub_sp ~imm = w (0xD10003FF lor (imm lsl 10))
let orr_lsl ~rd ~rn ~rm ~amount = w (0xAA000000 lor (reg rm lsl 16) lor (amount lsl 10) lor (reg rn lsl 5) lor reg rd)
let sub_reg ~rd ~rn ~rm = w (0xCB000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let ldr_off ~rt ~rn ~imm =
  if imm mod 8 <> 0 || imm < 0 || imm > 32760 then invalid_arg "ldr offset";
  w (0xF9400000 lor ((imm / 8) lsl 10) lor (reg rn lsl 5) lor reg rt)
let str_off ~rt ~rn ~imm =
  if imm mod 8 <> 0 || imm < 0 || imm > 32760 then invalid_arg "str offset";
  w (0xF9000000 lor ((imm / 8) lsl 10) lor (reg rn lsl 5) lor reg rt)
let add_reg_lsl ~rd ~rn ~rm ~amount = w (0x8B000000 lor (reg rm lsl 16) lor (amount lsl 10) lor (reg rn lsl 5) lor reg rd)
let lsr_w ~rd ~rn ~amount = w (0x53007C00 lor (amount lsl 16) lor (reg rn lsl 5) lor reg rd)
let ldrh_off ~rt ~rn ~imm =
  if imm mod 2 <> 0 || imm < 0 || imm > 8190 then invalid_arg "ldrh offset";
  w (0x79400000 lor ((imm / 2) lsl 10) lor (reg rn lsl 5) lor reg rt)
let strh_off ~rt ~rn ~imm =
  if imm mod 2 <> 0 || imm < 0 || imm > 8190 then invalid_arg "strh offset";
  w (0x79000000 lor ((imm / 2) lsl 10) lor (reg rn lsl 5) lor reg rt)
let and_7f ~rd ~rn = w (0x92401800 lor (reg rn lsl 5) lor reg rd)
let eor_reg ~rd ~rn ~rm = w (0xCA000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let and_one ~rd ~rn = w (0x92400000 lor (reg rn lsl 5) lor reg rd)
let rev ~rd ~rn = w (0xDAC00C00 lor (reg rn lsl 5) lor reg rd)

(* 32 bit register forms (the word atoms of the catalogue); a result is zero extended into the x register *)
let add_w ~rd ~rn ~rm = w (0x0B000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let sub_w ~rd ~rn ~rm = w (0x4B000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let and_w ~rd ~rn ~rm = w (0x0A000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let orr_w ~rd ~rn ~rm = w (0x2A000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let eor_w ~rd ~rn ~rm = w (0x4A000000 lor (reg rm lsl 16) lor (reg rn lsl 5) lor reg rd)
let mov_w_reg ~rd ~rm = w (0x2A0003E0 lor (reg rm lsl 16) lor reg rd)                         (* orr wd, wzr, wm *)
let mvn_w ~rd ~rm = w (0x2A2003E0 lor (reg rm lsl 16) lor reg rd)                             (* orn wd, wzr, wm *)
let ror_w ~rd ~rn ~amount = w (0x13800000 lor (reg rn lsl 16) lor ((amount land 31) lsl 10) lor (reg rn lsl 5) lor reg rd)   (* extr wd, wn, wn, #amount *)

(* pair loads and stores *)
let stp_push ~rt ~rt2 = w (0xA9BF0000 lor (reg rt2 lsl 10) lor (31 lsl 5) lor reg rt)
let ldp_pop ~rt ~rt2 = w (0xA8C10000 lor (reg rt2 lsl 10) lor (31 lsl 5) lor reg rt)
let ldp ~rt ~rt2 ~rn ~imm =
  if imm mod 8 <> 0 || imm < -512 || imm > 504 then invalid_arg "ldp offset";
  w (0xA9400000 lor (((imm / 8) land 0x7f) lsl 15) lor (reg rt2 lsl 10) lor (reg rn lsl 5) lor reg rt)
let stp_fp_lr_push = w 0xA9BF7BFD
let ldp_fp_lr_pop = w 0xA8C17BFD

(* unscaled single loads and stores, offsets -256..255 *)
let unscaled base ~rt ~rn ~imm =
  if imm < -256 || imm > 255 then invalid_arg "unscaled offset";
  w (base lor ((imm land 0x1ff) lsl 12) lor (reg rn lsl 5) lor reg rt)
let ldur ~rt ~rn ~imm = unscaled 0xF8400000 ~rt ~rn ~imm
let stur ~rt ~rn ~imm = unscaled 0xF8000000 ~rt ~rn ~imm
let ldurb ~rt ~rn ~imm = unscaled 0x38400000 ~rt ~rn ~imm
let sturb ~rt ~rn ~imm = unscaled 0x38000000 ~rt ~rn ~imm

let ldr_got ~rt ~rn ~slot = w (0xF9400000 lor (slot lsl 10) lor (reg rn lsl 5) lor reg rt)
let blr ~rn = w (0xD63F0000 lor (reg rn lsl 5))
let ret = w 0xD65F03C0
let brk = w 0xD4200000
let add_imm ~rd ~rn ~imm = w (0x91000000 lor (imm lsl 10) lor (reg rn lsl 5) lor reg rd)
let adrp_placeholder ~rd = w (0x90000000 lor reg rd)

(* ---- labelled assembly ---- *)

type item =
  | I of word
  | Label of string
  | B of string
  | Bl of string
  | Bcond of int * string
  | Cbz of int * string
  | Cbnz of int * string

let assemble items =
  let sizes = List.filter (function Label _ -> false | _ -> true) items in
  let table = Hashtbl.create 16 in
  let index = ref 0 in
  List.iter
    (function
      | Label name ->
          if Hashtbl.mem table name then invalid_arg ("duplicate label " ^ name);
          Hashtbl.add table name !index
      | _ -> incr index)
    items;
  let out = Array.make (List.length sizes) 0l in
  let position = ref 0 in
  let target name =
    match Hashtbl.find_opt table name with Some t -> t - !position | None -> invalid_arg ("label " ^ name)
  in
  let imm bits delta =
    let limit = 1 lsl (bits - 1) in
    if delta < -limit || delta >= limit then invalid_arg "branch range";
    delta land ((1 lsl bits) - 1)
  in
  List.iter
    (fun item ->
      (match item with
       | Label _ -> ()
       | I word -> out.(!position) <- word
       | B name -> out.(!position) <- w (0x14000000 lor imm 26 (target name))
       | Bl name -> out.(!position) <- w (0x94000000 lor imm 26 (target name))
       | Bcond (cond, name) -> out.(!position) <- w (0x54000000 lor (imm 19 (target name) lsl 5) lor cond)
       | Cbz (r, name) -> out.(!position) <- w (0xB4000000 lor (imm 19 (target name) lsl 5) lor reg r)
       | Cbnz (r, name) -> out.(!position) <- w (0xB5000000 lor (imm 19 (target name) lsl 5) lor reg r));
      match item with Label _ -> () | _ -> incr position)
    items;
  out
