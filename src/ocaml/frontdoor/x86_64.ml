(* A closed x86-64 instruction subset for Rune's native encodings (data: fsm/rune-isa-subset-v1.config.rune).
   Pure OCaml: each function returns the bytes of one instruction. Registers are numbered
   0 to 15 (rax rcx rdx rbx rsp rbp rsi rdi r8 to r15). The encodings are verified byte for byte
   against the system assembler in run_x86_64_encoder_v1_tests.sh; the assembler is a test
   oracle only and never runs during emission. Memory operands are a base register plus a
   constant displacement, or the instruction pointer plus a constant; nothing else is encodable. *)

type bytes_ = string

let reg r = if r < 0 || r > 15 then invalid_arg "register" else r
let byte v = String.make 1 (Char.chr (v land 0xff))
let bytes l = String.concat "" (List.map byte l)

let le32 v =
  if v < -0x8000_0000 || v > 0x7fff_ffff then invalid_arg "displacement or immediate range";
  bytes [ v; v asr 8; v asr 16; v asr 24 ]

let le64 v = bytes [ v; v asr 8; v asr 16; v asr 24; v asr 32; v asr 40; v asr 48; v asr 56 ]
let fits8 v = v >= -128 && v <= 127

(* REX: w selects 64-bit operand size, r extends the reg field, b extends rm or base.
   [force] emits the prefix even when empty (needed to reach spl bpl sil dil). *)
let rex ~w ~r ~b ~force =
  let v = 0x40 lor (if w then 8 else 0) lor ((r lsr 3) lsl 2) lor (b lsr 3) in
  if v <> 0x40 || force then byte v else ""

let modrm_rr ~reg:r ~rm = byte (0xC0 lor ((r land 7) lsl 3) lor (rm land 7))

(* modrm, optional SIB and displacement for [base + disp] *)
let modrm_mem ~reg:r ~base ~disp =
  let b = base land 7 in
  let md = if disp = 0 && b <> 5 then 0 else if fits8 disp then 1 else 2 in
  let rm = if b = 4 then 4 else b in
  byte ((md lsl 6) lor ((r land 7) lsl 3) lor rm)
  ^ (if b = 4 then byte 0x24 else "")
  ^ (match md with 0 -> "" | 1 -> byte disp | _ -> le32 disp)

let modrm_rip ~reg:r ~disp = byte (((r land 7) lsl 3) lor 5) ^ le32 disp

(* 64-bit register to register: op rm64, r64 *)
let rr64 opcode ~reg:r ~rm =
  rex ~w:true ~r:(reg r) ~b:(reg rm) ~force:false ^ byte opcode ^ modrm_rr ~reg:r ~rm

let mov_reg ~rd ~rs = rr64 0x89 ~reg:rs ~rm:rd
let add_reg ~rd ~rs = rr64 0x01 ~reg:rs ~rm:rd
let and_reg ~rd ~rs = rr64 0x21 ~reg:rs ~rm:rd
let or_reg ~rd ~rs = rr64 0x09 ~reg:rs ~rm:rd
let xor_reg ~rd ~rs = rr64 0x31 ~reg:rs ~rm:rd
let cmp_reg ~rn ~rm = rr64 0x39 ~reg:rm ~rm:rn

(* group 1 with a constant: ext is the /digit; rax has a short form *)
let group1 ~ext ~short ~rd ~imm =
  if fits8 imm then
    rex ~w:true ~r:0 ~b:(reg rd) ~force:false ^ byte 0x83 ^ modrm_rr ~reg:ext ~rm:rd ^ byte imm
  else if rd = 0 then byte 0x48 ^ byte short ^ le32 imm
  else rex ~w:true ~r:0 ~b:(reg rd) ~force:false ^ byte 0x81 ^ modrm_rr ~reg:ext ~rm:rd ^ le32 imm

let add_imm ~rd ~imm = group1 ~ext:0 ~short:0x05 ~rd ~imm
let sub_imm ~rd ~imm = group1 ~ext:5 ~short:0x2D ~rd ~imm
let cmp_imm ~rn ~imm = group1 ~ext:7 ~short:0x3D ~rd:rn ~imm

(* a constant that fits a sign-extended 32 bits uses mov r/m64, imm32; otherwise movabs *)
let move_imm ~rd ~imm =
  if imm >= -0x8000_0000 && imm <= 0x7fff_ffff then
    rex ~w:true ~r:0 ~b:(reg rd) ~force:false ^ byte 0xC7 ^ modrm_rr ~reg:0 ~rm:rd ^ le32 imm
  else rex ~w:true ~r:0 ~b:(reg rd) ~force:false ^ byte (0xB8 lor (rd land 7)) ^ le64 imm

let shift_right ~rd ~amount =
  if amount < 1 || amount > 63 then invalid_arg "shift amount";
  rex ~w:true ~r:0 ~b:(reg rd) ~force:false
  ^ (if amount = 1 then byte 0xD1 ^ modrm_rr ~reg:5 ~rm:rd else byte 0xC1 ^ modrm_rr ~reg:5 ~rm:rd ^ byte amount)

let byte_swap ~rd = rex ~w:true ~r:0 ~b:(reg rd) ~force:false ^ bytes [ 0x0F; 0xC8 lor (rd land 7) ]

(* loads and stores through base + displacement *)
let load_u64 ~rd ~base ~disp =
  rex ~w:true ~r:(reg rd) ~b:(reg base) ~force:false ^ byte 0x8B ^ modrm_mem ~reg:rd ~base ~disp

let load_zx opcode ~rd ~base ~disp =
  rex ~w:false ~r:(reg rd) ~b:(reg base) ~force:false ^ bytes [ 0x0F; opcode ] ^ modrm_mem ~reg:rd ~base ~disp

let load_u16 = load_zx 0xB7
let load_u8 = load_zx 0xB6

let store_u64 ~rs ~base ~disp =
  rex ~w:true ~r:(reg rs) ~b:(reg base) ~force:false ^ byte 0x89 ^ modrm_mem ~reg:rs ~base ~disp

let store_u16 ~rs ~base ~disp =
  byte 0x66 ^ rex ~w:false ~r:(reg rs) ~b:(reg base) ~force:false ^ byte 0x89 ^ modrm_mem ~reg:rs ~base ~disp

(* a byte register spl bpl sil dil (4 to 7) needs a REX prefix to be reachable *)
let store_u8 ~rs ~base ~disp =
  rex ~w:false ~r:(reg rs) ~b:(reg base) ~force:(rs >= 4) ^ byte 0x88 ^ modrm_mem ~reg:rs ~base ~disp

(* condition codes *)
let cc_b = 2 and cc_ae = 3 and cc_e = 4 and cc_ne = 5 and cc_be = 6 and cc_a = 7
let cc_l = 0xC and cc_ge = 0xD and cc_le = 0xE and cc_g = 0xF

let set_cond ~cond ~rd =
  if cond < 0 || cond > 15 then invalid_arg "condition";
  rex ~w:false ~r:0 ~b:(reg rd) ~force:(rd >= 4) ^ bytes [ 0x0F; 0x90 lor cond ] ^ modrm_rr ~reg:0 ~rm:rd

(* branches: a displacement is counted from the end of the branch *)
let jcc_short ~cond ~rel =
  if not (fits8 rel) then invalid_arg "short branch range";
  bytes [ 0x70 lor cond; rel ]

let jcc_near ~cond ~rel = bytes [ 0x0F; 0x80 lor cond ] ^ le32 rel
let jmp_short ~rel = if not (fits8 rel) then invalid_arg "short branch range" else bytes [ 0xEB; rel ]
let jmp_near ~rel = byte 0xE9 ^ le32 rel

let lea_rip ~rd ~disp = rex ~w:true ~r:(reg rd) ~b:0 ~force:false ^ byte 0x8D ^ modrm_rip ~reg:rd ~disp
let call_rip ~disp = byte 0xFF ^ modrm_rip ~reg:2 ~disp
let ud2 = bytes [ 0x0F; 0x0B ]
let ret = byte 0xC3
