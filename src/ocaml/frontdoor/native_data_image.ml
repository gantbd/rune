(* Engrave cell for machine-data-v1 (fsm/rune-engrave-machine-data-v1): one signed aarch64 Mach-O executable whose only
   behavior is one attempt of the product step law over the table of one verified object. Pure: bytes in, bytes out. No host
   tool, compiler or fallback runs.

   The executable answers exactly what `rune invoke OBJ --state N --instance HEX [--symbol HEX | --end]` answers. Its request
   is read from stdin until end of input:
     u16be state, u8 mode (0 no input, 1 a symbol, 2 end of stream), u8 symbol length, the symbol bytes, the packed instance.
   Its reply is Machine_data.attempt's reply, written to stdout, and the exit status is the class byte of the reply. A
   request that is too short, whose mode is not 0, 1 or 2, or that gives a symbol length with mode 0 or 2, is a malformed
   codec (02 05), as is any request Invoke would call malformed.

   Atoms (fsm/rune-engrave-atoms-v1): an atom is engraved only through its native lowering, the straight-line sequence in
   Atom_native that a receipt qualified, and only when the object was woven on the aarch64 lowering. A write of kind 3
   carries the atom index and the operand count and points at operand records; the image loads the operands from the
   pre-step values into x0 and x1, runs the sequence inline, and takes the result from x3. An object without atoms gets
   exactly the image it got before: the atom code is emitted only when the table has atoms.

   The table is little endian, in the constant data of the image, reached from x24:
     header 96 bytes of u64: ncomp, nstate, nedge, symbol width (all ones when the machine reads no input), width in bits,
       instance bytes, then the offsets of the sections: components, states, edges, intervals, writes
     component 32 bytes: u64 bit offset, u64 bit width, u64 largest value, 8 bytes unused
     state 8 bytes: u16 scrutinee kind (0 none, 1 component, 2 symbol), u16 component
     edge 32 bytes: u16 source, u16 destination, u16 is-end, u16 interval count, u64 first interval, u64 write count, u64 first write
     interval 16 bytes: u64 low, u64 high
     write 16 bytes: u16 component, u16 kind (0 literal, 1 copy of a component, 2 the symbol, 3 an atom), u16 atom index, u16
       operand count, u64 argument (for an atom, the byte offset of its first operand in the operand section)
     operand 24 bytes: u16 kind (0 literal, 1 copy, 2 the symbol, 3 a view), four u16 component indexes (a copy uses the first,
       a view reads the four, first most significant), 6 unused, u64 literal; the section follows the writes, and its offset is
       the u64 at byte 88 of the header (0 without atoms)
   Output (fsm/rune-engrave-data-emit-v1): an object that emits has a header of 104 bytes, the u64 at byte 96 being the offset of
     the output section, which follows the writes (the operands follow it). The section is one 16 byte descriptor per edge (u64
     count, u64 index of the first record) and one 16 byte record per emitted byte (u16 kind: 0 literal, 1 copy of a u8
     component, 2 the symbol; u16 component; 4 unused; u64 literal). The image evaluates the bytes of the selected edge from the
     pre-step values into a frame buffer, and an advance reply is then the reply of an object that does not emit, a count byte and
     the bytes, as Machine_data.attempt returns it. An object that does not emit has the 96 byte header and the image it had.
   Register use (callee saved, none changes across a host call): x19 request length, x20 state, x21 mode, x22 symbol value,
   x23 instance in the request, x24 table, x25 current values, x26 next values, x27 reply buffer, x28 frame. *)
module A = Aarch64
module M = Machine_data

let target = "aarch64-apple-darwin-machine-data-v1"
let identity = "rune.machine-data.v1"

(* sha256 of fsm/rune-engrave-machine-data-v1.machine.rune; tests recompute it. *)
let fsm_digest_hex = "618e2ea02dd89205717a8f70224c7ac8b9a9f8abbe87329544b68ad03b3d6925"

(* the bounds of this image: the frame is on the stack, sized from the certificate *)
let max_width_bits = 32_768
let max_components = 1_024
(* derived, not guessed: the largest image measured is the SHA-256 stream machine (262,849 bytes: the unrolled block and the framing
   of sixty four reading states); the bound is the next strict binary over it, as rune-scry-limits-v3 did for the source limits. The
   first version, 4 pages and 1 KiB, was a chosen constant that the first real machine exceeded; the second, 262,144, was the next
   binary over the bare block (197,185 bytes) and the stream machine exceeded it by 705. *)
let max_image = 524_288

(* the two bounds the fixed-shape geometry machine (fsm/rune-fixed-geometry-v1) holds every product under 2^32 with: one symbol costs at most
   524,287 steps and writes at most 65,535 bytes. The steps are implied: a chain of compute steps visits each state once, so the certificate
   of a symbol is at most the states of the kernel, and the assertion below fails to load if the kernel limit ever outgrows the bound. The bytes
   are enforced here: Engrave refuses a symbol that writes more, so the machine and this engine agree on every object either accepts *)
let max_steps_per_symbol = 524_287
let max_emit_per_symbol = 65_535
let () = assert (M.max_states + 1 <= max_steps_per_symbol)

type refusal = Atoms | Too_wide | Too_many_components | Stream_frame | Symbol_bounds

let refusal_text = function
  | Atoms -> "an atom has no native lowering with a valid receipt: MissingLoweringImplementation"
  | Too_wide -> "the product is wider than this image's frame"
  | Too_many_components -> "more components than this image's frame"
  | Stream_frame -> "the output of one stream request would not fit this image's frame"
  | Symbol_bounds -> "one symbol writes more bytes than the compiled maximum"

let has_atoms (t : M.table) = Array.length t.M.atoms > 0

(* an object that emits carries the output section (fsm/rune-engrave-data-emit-v1); one that does not has the table it had *)
let emits (t : M.table) = Array.exists (fun (e : M.edge) -> e.M.output <> []) t.M.edges

(* the stream mode (fsm/rune-engrave-data-stream-v1): mode 3, a chunk of symbols per request, only for an object that reads input of
   at least one byte. The chunk of the image is the chunk bound of Invoke or the stream bound of the object, whichever is smaller;
   one request is at most chunk + 2 attempts that read, each followed by a chain of compute steps, and the output of one
   attempt is at most M.emit_per_symbol bytes (the most output along any chain). The frame holds that output;
   it is refused above 1 MiB, the next binary over what the 8 MiB stack of a process leaves one frame. *)
let streams (t : M.table) = match t.M.symbol_width with Some w -> w >= 1 | None -> false
let stream_chunk (t : M.table) = min M.max_chunk t.M.stream_max
let stream_emit_max (t : M.table) =
  (stream_chunk t + 2) * M.emit_per_symbol t
let max_stream_output = 1_048_576

(* an atom is engravable when the object names the aarch64 lowering and the native module has a sequence for the entry *)

(* the catalogue of the fixed-shape program: every atom the native module can lower, ascending by name; the position in this list is
   what a fixed-shape table stores in place of the index into its own atoms *)
let fixed_atoms =
  List.sort String.compare
    ([ "and32"; "xor32"; "add32"; "and1"; "xor1"; "not32"; "not1" ]
     @ List.map (Printf.sprintf "rotr32-%02d") Atom_builtins.rotr32_amounts
     @ List.map (Printf.sprintf "shr32-%02d") Atom_builtins.shr32_amounts)
let fixed_position name =
  let rec go i = function [] -> None | x :: r -> if x = name then Some i else go (i + 1) r in
  go 0 fixed_atoms

let atom_engravable (a : Atom_catalogue.resolved) =
  a.Atom_catalogue.lowering = "aarch64" && Atom_native.word_entry a.Atom_catalogue.atom <> None
  && fixed_position a.Atom_catalogue.atom <> None

let eligible (t : M.table) =
  if Array.exists (fun a -> not (atom_engravable a)) t.M.atoms then Some Atoms
  else if M.width_bits t > max_width_bits then Some Too_wide
  else if Array.length t.M.comps > max_components then Some Too_many_components
  else if streams t && M.emit_per_symbol t > max_emit_per_symbol then Some Symbol_bounds
  else if streams t && stream_emit_max t > max_stream_output then Some Stream_frame
  else None

(* ---- the table ---------------------------------------------------------------------------------------- *)

let table_bytes ?(fixed = false) (t : M.table) =
  let b = Buffer.create 1024 in
  let u64 v = for i = 0 to 7 do Buffer.add_char b (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * i)) 0xffL))) done in
  let u16 v = Buffer.add_char b (Char.chr (v land 0xff)); Buffer.add_char b (Char.chr ((v lsr 8) land 0xff)) in
  let pad n = Buffer.add_string b (String.make n '\000') in
  let ncomp = Array.length t.M.comps and nstate = Array.length t.M.states and nedge = Array.length t.M.edges in
  let offsets, widths, total = M.layout t in
  let ivs = Array.to_list t.M.edges |> List.concat_map (fun e -> e.M.intervals) in
  let nwrites = Array.fold_left (fun n e -> n + List.length e.M.writes) 0 t.M.edges in
  let hdr = if emits t || fixed then 104 else 96 in
  let comps_off = hdr in
  let states_off = comps_off + (32 * ncomp) in
  let edges_off = states_off + (8 * nstate) in
  let ivs_off = edges_off + (32 * nedge) in
  let writes_off = ivs_off + (16 * List.length ivs) in
  let writes_end = writes_off + (16 * nwrites) in
  let operands = Buffer.create 64 in
  let nout = Array.fold_left (fun n (e : M.edge) -> n + List.length e.M.output) 0 t.M.edges in
  let outputs_off = if emits t then writes_end else 0 in
  let outputs_len = if emits t then (16 * nedge) + (16 * nout) else 0 in
  let operands_off = if has_atoms t then writes_end + outputs_len else 0 in
  u64 (Int64.of_int ncomp); u64 (Int64.of_int nstate); u64 (Int64.of_int nedge);
  u64 (match t.M.symbol_width with Some w -> Int64.of_int w | None -> -1L);
  u64 (Int64.of_int total); u64 (Int64.of_int (M.bytes_of_bits total));
  List.iter (fun o -> u64 (Int64.of_int o)) [ comps_off; states_off; edges_off; ivs_off; writes_off ];
  pad (88 - Buffer.length b);
  u64 (Int64.of_int operands_off);
  if emits t || fixed then u64 (Int64.of_int outputs_off);
  Array.iteri
    (fun i c ->
      u64 (Int64.of_int offsets.(i)); u64 (Int64.of_int widths.(i)); u64 (M.max_value c.M.cty); pad 8)
    t.M.comps;
  Array.iter
    (fun s -> match s with
       | M.No_scrut -> u16 0; u16 0; pad 4
       | M.Comp_scrut c -> u16 1; u16 c; pad 4
       | M.Symbol_scrut -> u16 2; u16 0; pad 4)
    t.M.scruts;
  let first_iv = ref 0 and first_w = ref 0 in
  Array.iter
    (fun e ->
      u16 e.M.src; u16 e.M.dst; u16 (if e.M.is_end then 1 else 0); u16 (List.length e.M.intervals);
      u64 (Int64.of_int !first_iv); u64 (Int64.of_int (List.length e.M.writes)); u64 (Int64.of_int !first_w);
      first_iv := !first_iv + List.length e.M.intervals;
      first_w := !first_w + List.length e.M.writes)
    t.M.edges;
  List.iter (fun (lo, hi) -> u64 lo; u64 hi) ivs;
  Array.iter
    (fun e ->
      List.iter
        (fun w ->
          u16 w.M.wcomp;
          (match w.M.source with
           | M.Lit v -> u16 0; pad 4; u64 v
           | M.Copy c -> u16 1; pad 4; u64 (Int64.of_int c)
           | M.Symbol -> u16 2; pad 4; u64 0L
           | M.Atom (ai, ops) ->
               let ai = if fixed then (match fixed_position t.M.atoms.(ai).Atom_catalogue.atom with Some p -> p | None -> invalid_arg "atom outside the fixed catalogue") else ai in
               u16 3; u16 ai; u16 (List.length ops); u64 (Int64.of_int (Buffer.length operands));
               List.iter
                 (fun op ->
                   let rec16 v = Buffer.add_char operands (Char.chr (v land 0xff)); Buffer.add_char operands (Char.chr ((v lsr 8) land 0xff)) in
                   let kind, comps, lit =
                     match op with
                     | M.Op_lit v -> (0, [| 0; 0; 0; 0 |], v)
                     | M.Op_copy c -> (1, [| c; 0; 0; 0 |], 0L)
                     | M.Op_symbol -> (2, [| 0; 0; 0; 0 |], 0L)
                     | M.Op_view cs -> (3, cs, 0L)
                   in
                   rec16 kind; Array.iter rec16 comps; Buffer.add_string operands (String.make 6 '\000');
                   for i = 0 to 7 do Buffer.add_char operands (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical lit (8 * i)) 0xffL))) done)
                 ops))
        e.M.writes)
    t.M.edges;
  if emits t then begin
    (* one descriptor per edge (count, index of the first record), then one record per byte (kind, component, literal) *)
    let first = ref 0 in
    Array.iter (fun (e : M.edge) -> u64 (Int64.of_int (List.length e.M.output)); u64 (Int64.of_int !first); first := !first + List.length e.M.output) t.M.edges;
    Array.iter
      (fun (e : M.edge) ->
        List.iter
          (function
            | M.Out_lit v -> u16 0; u16 0; pad 4; u64 (Int64.of_int v)
            | M.Out_copy c -> u16 1; u16 c; pad 4; u64 0L
            | M.Out_symbol -> u16 2; u16 0; pad 4; u64 0L
            | M.Out_byte (c, k) -> u16 3; u16 c; pad 4; u64 (Int64.of_int ((match t.M.comps.(c).M.cty with M.U n -> n / 8 | M.Enum _ -> 1) - 1 - k)))
          e.M.output)
      t.M.edges
  end;
  Buffer.add_buffer b operands;
  Buffer.contents b

(* ---- the program ---------------------------------------------------------------------------------------- *)

(* lsr xd, xn, #amount, the 64 bit shift. It is defined here and not in aarch64.ml because the aarch64 receipts of the atoms are bound to the source of
   aarch64.ml (Atom_bindings.native_digest): an edit there stales every receipt, and no atom lowering uses this instruction. *)
let lsr_x ~rd ~rn ~amount = A.w (0xD340FC00 lor (amount lsl 16) lor (A.reg rn lsl 5) lor A.reg rd)

(* The entry lattice of the fixed-shape program (req/machine-compose-v1.md 8.1): the compiled maxima. A record of geometry or a table header above them is refused at entry,
   before the frame is taken and before anything is read: the process exits with class 3 and writes no reply. The maxima are constants of the generator, so the program stays
   the same bytes for every table. *)
let max_frame = 2_097_152
let max_inst_bytes = max_width_bits / 8

let geom_size = 112   (* the record of geometry that heads the constant of a fixed-shape image: fourteen u64 *)

let round16 n = (n + 15) / 16 * 16

(* what a caller of an engine routine needs of its frame: the request is built at the frame (state u16, 3, 0, count u16, end u8, the instance, the symbols), x19 is its length, the
   reply is read at the frame plus reply_off, its length is returned in x3 *)
type geometry = { frame : int; reply_off : int; capacity : int; chunk : int; inst_bytes : int; emitted_max : int; streams : int; emits : int; values_off : int; next_off : int; out_off : int; slots_off : int; fuel0 : int; sw : int }

(* The engine as items. An image reads its request on its own and writes its reply (routine = false: the bytes every image has had). A routine is the same engine entered with
   x24 the table, x28 a frame of geometry.frame bytes holding the request, x19 its length, and returns with x3 the length of the reply at x28 + reply_off; it clobbers x0 to x30
   except x28, and does no host call. Labels are the same in both and are prefixed by the caller that links several routines. *)
let engine_items ?(fixed = false) ~routine (t : M.table) =
  if fixed && routine then invalid_arg "fixed routine";
  let ncomp = Array.length t.M.comps in
  let inst_bytes = M.bytes_of_bits (M.width_bits t) in
  let streaming = streams t in
  let sw = match t.M.symbol_width with Some w -> w | None -> 0 in
  let chunk = if streaming then stream_chunk t else 0 in
  let cap = max (inst_bytes + 4 + 8 + 1) (if streaming then 7 + inst_bytes + (chunk * sw) + 1 else 0) in   (* the request, and one byte more to see an excess *)
  let req_size = round16 cap in
  let values_off = req_size in
  let next_off = values_off + round16 (8 * ncomp) in
  let reply_off = next_off + round16 (8 * ncomp) in
  let emitting = emits t in
  let lay_emit = emitting || fixed and lay_slots = streaming || fixed in   (* a fixed-shape frame holds the output buffer and the stream slots whether or not the table uses them *)
  let stream_out = if streaming then stream_emit_max t else 0 in
  let reply_size = round16 (max (5 + inst_bytes + if lay_emit then 1 + M.max_output else 0) (if streaming then 9 + inst_bytes + stream_out else 0)) in
  let out_off = reply_off + reply_size in                  (* the output buffer: the count, then at most max_output bytes *)
  let slots_off = out_off + (if lay_emit then round16 (1 + M.max_output) else 0) in   (* the stream slots: count, used, end, sent, emitted, fuel, flag *)
  let fuel0 = if streaming then ((chunk + 2) * (M.certificate t).M.c_steps_per_symbol) + 1 else 0 in
  let frame = round16 (slots_off + (if lay_slots then 64 else 0) + 16) in
  let items = ref [] and pos = ref 0 and got = ref [] and table_site = ref (-1) in
  let emit i = items := i :: !items; (match i with A.Label _ -> () | _ -> incr pos) in
  let w x = emit (A.I x) in
  let lbl n = emit (A.Label n) in
  let got_call slot =
    got := !pos :: !got;
    w (A.adrp_placeholder ~rd:16); w (A.ldr_got ~rt:16 ~rn:16 ~slot); w (A.blr ~rn:16)
  in
  (* a constant of up to 32 bits *)
  let imm ~rd v =
    if v < 0 || v > 0xFFFFFFFF then invalid_arg "imm";
    w (A.movz ~rd ~imm:(v land 0xFFFF) ~shift:0);
    if v > 0xFFFF then w (A.movk ~rd ~imm:(v lsr 16) ~shift:16)
  in
  let add_big ~rd ~rn n =
    (* rd = rn + n for a constant n, in steps of at most 4080 *)
    let first = ref true in
    let rest = ref n in
    if n = 0 then w (A.add_imm ~rd ~rn ~imm:0);
    while !rest > 0 do
      let step = min !rest 4080 in
      w (A.add_imm ~rd ~rn:(if !first then rn else rd) ~imm:step);
      first := false; rest := !rest - step
    done
  in
  let times n ~rd ~rn =   (* rd = rn * 2^n by doubling *)
    w (A.add_reg_lsl ~rd ~rn ~rm:rn ~amount:0);
    for _ = 2 to n do w (A.add_reg_lsl ~rd ~rn:rd ~rm:rd ~amount:0) done
  in
  let ldtab ~rt ~off = w (A.ldur ~rt ~rn:24 ~imm:off) in
  (* the geometry: a constant of the generator, or (fixed) a u64 of the record that precedes the table, read where it is used *)
  let gk = function "frame" -> 0 | "cap" -> 1 | "values" -> 2 | "next" -> 3 | "reply" -> 4 | "out" -> 5 | "slots" -> 6 | "fuel0" -> 7 | "chunk" -> 8 | "sw" -> 9 | "inst" -> 10 | "streams" -> 12 | "emits" -> 13 | _ -> 11 in
  let gld ~rt name v = if fixed then w (A.ldur ~rt ~rn:24 ~imm:(- geom_size + (8 * gk name))) else imm ~rd:rt v in
  (* rd = rn + the quantity + plus *)
  let gadd ~rd ~rn name v plus =
    if not fixed then add_big ~rd ~rn (v + plus)
    else begin
      let tmp = if rd = rn then 16 else rd in
      w (A.ldur ~rt:tmp ~rn:24 ~imm:(- geom_size + (8 * gk name))); w (A.add_reg_lsl ~rd ~rn ~rm:tmp ~amount:0);
      if plus > 0 then add_big ~rd ~rn:rd plus
    end
  in
  let reply_byte ~off v = imm ~rd:0 v; w (A.sturb ~rt:0 ~rn:27 ~imm:off) in
  let finish ~len = imm ~rd:3 len; emit (A.B "send") in
  (* (fixed) acc = rm * the symbol width, by a loop bounded by the width of the header; x16 counts, and acc starts as rm *)
  let times_sw ~rd ~acc ~rm tag =
    ignore acc; w (A.mov ~rd ~rm); gld ~rt:16 "sw" sw; w (A.sub_imm ~rd:16 ~rn:16 ~imm:1);
    lbl ("sw_" ^ tag); emit (A.Cbz (16, "sw_" ^ tag ^ "_done"));
    w (A.add_reg_lsl ~rd ~rn:rd ~rm ~amount:0); w (A.sub_imm ~rd:16 ~rn:16 ~imm:1); emit (A.B ("sw_" ^ tag));
    lbl ("sw_" ^ tag ^ "_done")
  in
  let slot_addr k = gadd ~rd:14 ~rn:28 "slots" slots_off (8 * k) in
  let ldslot ~rt k = slot_addr k; w (A.ldur ~rt ~rn:14 ~imm:0) in           (* x14 is the scratch of a slot access *)
  let stslot ~rt k = slot_addr k; w (A.stur ~rt ~rn:14 ~imm:0) in
  let s_count = 0 and s_used = 1 and s_end = 2 and s_sent = 3 and s_emitlen = 4 and s_fuel = 5 and s_flag = 6 in
  let in_stream target = if streaming || fixed then (ldslot ~rt:0 s_flag; emit (A.Cbnz (0, target))) in
  (* ---- main ---- *)
  if not routine then begin
    w A.stp_fp_lr_push; w A.mov_fp_sp;
    if not fixed then begin
      let q = frame / 4080 and r = frame mod 4080 in
      for _ = 1 to q do w (A.sub_sp ~imm:4080) done;
      if r > 0 then w (A.sub_sp ~imm:r);
      w (A.add_imm ~rd:28 ~rn:31 ~imm:0)
    end;
    table_site := !pos;
    (* the container patches the pair that addresses the table, and it does so in x7 *)
    w (A.adrp_placeholder ~rd:7); w (A.add_imm ~rd:7 ~rn:7 ~imm:0);
    if fixed then begin
      (* the record of geometry (geom_size bytes) is the head of the constant, and the table follows it *)
      w (A.add_imm ~rd:7 ~rn:7 ~imm:geom_size); w (A.mov ~rd:24 ~rm:7);
      (* entry: every size of the record and the header is within the compiled maxima, and every offset of the record is within the frame *)
      let goff name = - geom_size + (8 * gk name) in
      let le_const ~off ~bound = w (A.ldur ~rt:16 ~rn:24 ~imm:off); imm ~rd:17 bound; w (A.cmp_reg ~rn:16 ~rm:17); emit (A.Bcond (A.hi, "entry_refused")) in
      le_const ~off:(goff "frame") ~bound:max_frame;
      List.iter (fun n ->
        w (A.ldur ~rt:16 ~rn:24 ~imm:(goff n)); w (A.ldur ~rt:17 ~rn:24 ~imm:(goff "frame")); w (A.cmp_reg ~rn:16 ~rm:17); emit (A.Bcond (A.hs, "entry_refused")))
        [ "cap"; "values"; "next"; "reply"; "out"; "slots" ];
      le_const ~off:(goff "chunk") ~bound:M.max_chunk;
      le_const ~off:(goff "sw") ~bound:M.max_symbol_bytes;
      le_const ~off:(goff "inst") ~bound:max_inst_bytes;
      le_const ~off:(goff "streams") ~bound:1;
      le_const ~off:(goff "emits") ~bound:1;
      le_const ~off:0 ~bound:max_components;      (* the components of the table *)
      le_const ~off:32 ~bound:max_width_bits;     (* the bits of an instance *)
      w (A.ldur ~rt:0 ~rn:24 ~imm:(- geom_size)); w (Int32.of_int 0xCB2063FF);   (* sub sp, sp, x0 *)
      w (A.add_imm ~rd:28 ~rn:31 ~imm:0)
    end else w (A.mov ~rd:24 ~rm:7)
  end;
  gadd ~rd:25 ~rn:28 "values" values_off 0; gadd ~rd:26 ~rn:28 "next" next_off 0; gadd ~rd:27 ~rn:28 "reply" reply_off 0;
  if streaming || fixed then (imm ~rd:0 0; stslot ~rt:0 s_flag);
  (* read the request until end of input or a full buffer (a routine is handed it) *)
  if not routine then begin
    imm ~rd:19 0;
    lbl "rd";
    gld ~rt:2 "cap" cap; w (A.sub_reg ~rd:2 ~rn:2 ~rm:19); emit (A.Cbz (2, "rd_done"));
    w (A.add_reg_lsl ~rd:1 ~rn:28 ~rm:19 ~amount:0); imm ~rd:0 0;
    got_call 0;
    emit (A.Cbz (0, "rd_done"));
    gld ~rt:2 "cap" cap; w (A.sub_reg ~rd:2 ~rn:2 ~rm:19); w (A.cmp_reg ~rn:0 ~rm:2); emit (A.Bcond (A.hi, "malformed"));
    w (A.add_reg_lsl ~rd:19 ~rn:19 ~rm:0 ~amount:0); emit (A.B "rd")
  end;
  lbl "rd_done";
  (* parse: state, mode, symbol length *)
  w (A.cmp_imm ~rn:19 ~imm:4); emit (A.Bcond (A.lo, "malformed"));
  w (A.ldurb ~rt:3 ~rn:28 ~imm:0); w (A.ldurb ~rt:4 ~rn:28 ~imm:1); w (A.orr_lsl ~rd:20 ~rn:4 ~rm:3 ~amount:8);
  w (A.ldurb ~rt:21 ~rn:28 ~imm:2); w (A.ldurb ~rt:5 ~rn:28 ~imm:3);
  if streaming || fixed then (w (A.cmp_imm ~rn:21 ~imm:3); emit (A.Bcond (A.eq, "s_entry")));
  ldtab ~rt:6 ~off:8; w (A.cmp_reg ~rn:20 ~rm:6); emit (A.Bcond (A.hs, "malformed"));
  w (A.cmp_imm ~rn:21 ~imm:2); emit (A.Bcond (A.hi, "malformed"));
  w (A.cmp_imm ~rn:21 ~imm:1); emit (A.Bcond (A.eq, "has_symbol")); emit (A.Cbnz (5, "malformed"));
  lbl "has_symbol";
  w (A.add_imm ~rd:6 ~rn:5 ~imm:4); w (A.cmp_reg ~rn:19 ~rm:6); emit (A.Bcond (A.lo, "malformed"));
  w (A.add_reg_lsl ~rd:23 ~rn:28 ~rm:6 ~amount:0);
  w (A.sub_reg ~rd:7 ~rn:19 ~rm:6); ldtab ~rt:8 ~off:40; w (A.cmp_reg ~rn:7 ~rm:8); emit (A.Bcond (A.ne, "malformed"));
  (* the symbol, big endian *)
  imm ~rd:22 0;
  w (A.cmp_imm ~rn:21 ~imm:1); emit (A.Bcond (A.ne, "padding"));
  imm ~rd:9 0;
  lbl "sym_loop";
  w (A.cmp_reg ~rn:9 ~rm:5); emit (A.Bcond (A.hs, "padding"));
  w (A.add_reg_lsl ~rd:11 ~rn:28 ~rm:9 ~amount:0); w (A.ldurb ~rt:10 ~rn:11 ~imm:4);
  w (A.orr_lsl ~rd:22 ~rn:10 ~rm:22 ~amount:8);
  w (A.add_imm ~rd:9 ~rn:9 ~imm:1); emit (A.B "sym_loop");
  (* the padding bits of the last byte are clear *)
  lbl "padding";
  ldtab ~rt:8 ~off:40; ldtab ~rt:9 ~off:32; emit (A.Cbz (8, "pad_ok"));
  times 3 ~rd:10 ~rn:8; w (A.sub_reg ~rd:10 ~rn:10 ~rm:9); emit (A.Cbz (10, "pad_ok"));
  imm ~rd:11 0;
  lbl "mask_loop";
  w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:11 ~amount:0); w (A.add_imm ~rd:11 ~rn:11 ~imm:1);
  w (A.sub_imm ~rd:10 ~rn:10 ~imm:1); emit (A.Cbnz (10, "mask_loop"));
  w (A.sub_imm ~rd:13 ~rn:8 ~imm:1); w (A.add_reg_lsl ~rd:13 ~rn:23 ~rm:13 ~amount:0);
  w (A.ldurb ~rt:14 ~rn:13 ~imm:0); w (A.and_ ~rd:14 ~rn:14 ~rm:11); emit (A.Cbnz (14, "malformed"));
  lbl "pad_ok";
  (* unpack every component into x25, refusing a value above its largest *)
  imm ~rd:9 0; ldtab ~rt:10 ~off:0;
  lbl "uloop";
  w (A.cmp_reg ~rn:9 ~rm:10); emit (A.Bcond (A.hs, "unpacked"));
  ldtab ~rt:11 ~off:48; w (A.add_reg_lsl ~rd:11 ~rn:24 ~rm:11 ~amount:0);
  times 5 ~rd:12 ~rn:9; w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:12 ~amount:0);
  w (A.ldur ~rt:12 ~rn:11 ~imm:0); w (A.ldur ~rt:13 ~rn:11 ~imm:8); w (A.ldur ~rt:14 ~rn:11 ~imm:16);
  w (A.lsr_w ~rd:1 ~rn:12 ~amount:3);                       (* x1 = byte index of the first bit *)
  times 3 ~rd:2 ~rn:1; w (A.sub_reg ~rd:2 ~rn:12 ~rm:2);     (* x2 = bit index within the byte *)
  imm ~rd:3 0x80;                                          (* x3 = mask of the first bit *)
  lbl "mask_shift"; emit (A.Cbz (2, "mask_done"));
  w (A.lsr_w ~rd:3 ~rn:3 ~amount:1); w (A.sub_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "mask_shift");
  lbl "mask_done";
  imm ~rd:15 0; imm ~rd:2 0;                               (* x15 = value, x2 = bits read *)
  lbl "bit_loop";
  w (A.cmp_reg ~rn:2 ~rm:13); emit (A.Bcond (A.hs, "bits_done"));
  w (A.add_reg_lsl ~rd:4 ~rn:23 ~rm:1 ~amount:0); w (A.ldurb ~rt:5 ~rn:4 ~imm:0);
  w (A.and_ ~rd:5 ~rn:5 ~rm:3); w (A.cmp_imm ~rn:5 ~imm:0); w (A.cset ~rd:5 ~cond:A.ne);
  w (A.add_reg_lsl ~rd:15 ~rn:15 ~rm:15 ~amount:0); w (A.orr ~rd:15 ~rn:15 ~rm:5);
  w (A.lsr_w ~rd:3 ~rn:3 ~amount:1); emit (A.Cbnz (3, "bit_next"));
  imm ~rd:3 0x80; w (A.add_imm ~rd:1 ~rn:1 ~imm:1);
  lbl "bit_next";
  w (A.add_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "bit_loop");
  lbl "bits_done";
  w (A.cmp_reg ~rn:15 ~rm:14); emit (A.Bcond (A.hi, "malformed"));
  times 3 ~rd:4 ~rn:9; w (A.add_reg_lsl ~rd:4 ~rn:25 ~rm:4 ~amount:0); w (A.stur ~rt:15 ~rn:4 ~imm:0);
  w (A.add_imm ~rd:9 ~rn:9 ~imm:1); emit (A.B "uloop");
  lbl "unpacked";
  (* the scrutinee of the state *)
  ldtab ~rt:11 ~off:56; w (A.add_reg_lsl ~rd:11 ~rn:24 ~rm:11 ~amount:0);
  times 3 ~rd:12 ~rn:20; w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:12 ~amount:0);
  w (A.ldrh_off ~rt:13 ~rn:11 ~imm:0); w (A.ldrh_off ~rt:14 ~rn:11 ~imm:2);   (* x13 kind, x14 component *)
  emit (A.Cbnz (21, "has_input"));
  w (A.cmp_imm ~rn:13 ~imm:2); emit (A.Bcond (A.eq, "question")); emit (A.B "input_ok");
  lbl "has_input";
  w (A.cmp_imm ~rn:13 ~imm:2); emit (A.Bcond (A.ne, "surplus"));
  lbl "input_ok";
  w (A.cmp_imm ~rn:21 ~imm:1); emit (A.Bcond (A.ne, "scan"));
  ldtab ~rt:6 ~off:24; w (A.ldurb ~rt:5 ~rn:28 ~imm:3); w (A.cmp_reg ~rn:5 ~rm:6); emit (A.Bcond (A.ne, "malformed"));
  (* the value the intervals are tested against *)
  lbl "scan";
  imm ~rd:16 0;                                            (* x16 = value tested (none: unused) *)
  w (A.cmp_imm ~rn:13 ~imm:1); emit (A.Bcond (A.ne, "scan_value_symbol"));
  times 3 ~rd:4 ~rn:14; w (A.add_reg_lsl ~rd:4 ~rn:25 ~rm:4 ~amount:0); w (A.ldur ~rt:16 ~rn:4 ~imm:0);
  emit (A.B "scan_edges");
  lbl "scan_value_symbol"; w (A.mov ~rd:16 ~rm:22);
  lbl "scan_edges";
  ldtab ~rt:15 ~off:64; w (A.add_reg_lsl ~rd:15 ~rn:24 ~rm:15 ~amount:0);   (* x15 edges *)
  ldtab ~rt:6 ~off:72; w (A.add_reg_lsl ~rd:6 ~rn:24 ~rm:6 ~amount:0);      (* x6 intervals *)
  ldtab ~rt:10 ~off:16; imm ~rd:9 0;                                         (* x10 nedge, x9 e *)
  lbl "escan";
  w (A.cmp_reg ~rn:9 ~rm:10); emit (A.Bcond (A.hs, "no_edge"));
  times 5 ~rd:1 ~rn:9; w (A.add_reg_lsl ~rd:1 ~rn:15 ~rm:1 ~amount:0);        (* x1 = edge record *)
  w (A.ldrh_off ~rt:2 ~rn:1 ~imm:0); w (A.cmp_reg ~rn:2 ~rm:20); emit (A.Bcond (A.ne, "enext"));
  w (A.ldrh_off ~rt:7 ~rn:1 ~imm:4);                                         (* x7 is-end *)
  w (A.cmp_imm ~rn:13 ~imm:0); emit (A.Bcond (A.eq, "selected"));
  w (A.cmp_imm ~rn:13 ~imm:2); emit (A.Bcond (A.ne, "test_intervals"));
  w (A.cmp_imm ~rn:21 ~imm:2); emit (A.Bcond (A.ne, "test_symbol_edge"));
  emit (A.Cbnz (7, "selected")); emit (A.B "enext");
  lbl "test_symbol_edge"; emit (A.Cbnz (7, "enext"));
  lbl "test_intervals";
  w (A.ldrh_off ~rt:2 ~rn:1 ~imm:6); w (A.ldur ~rt:3 ~rn:1 ~imm:8); imm ~rd:4 0;   (* x2 count, x3 first, x4 j *)
  lbl "iloop";
  w (A.cmp_reg ~rn:4 ~rm:2); emit (A.Bcond (A.hs, "enext"));
  w (A.add_reg_lsl ~rd:5 ~rn:3 ~rm:4 ~amount:0); times 4 ~rd:5 ~rn:5; w (A.add_reg_lsl ~rd:5 ~rn:6 ~rm:5 ~amount:0);
  w (A.ldur ~rt:7 ~rn:5 ~imm:0); w (A.ldur ~rt:8 ~rn:5 ~imm:8);
  w (A.cmp_reg ~rn:16 ~rm:7); emit (A.Bcond (A.lo, "inext"));
  w (A.cmp_reg ~rn:8 ~rm:16); emit (A.Bcond (A.lo, "inext"));
  emit (A.B "selected");
  lbl "inext"; w (A.add_imm ~rd:4 ~rn:4 ~imm:1); emit (A.B "iloop");
  lbl "enext"; w (A.add_imm ~rd:9 ~rn:9 ~imm:1); emit (A.B "escan");
  (* no edge: a state with no scrutinee, or the end of the stream, has no transition; otherwise the table is not tiled *)
  lbl "no_edge";
  w (A.cmp_imm ~rn:13 ~imm:0); emit (A.Bcond (A.eq, "no_transition"));
  w (A.cmp_imm ~rn:13 ~imm:2); emit (A.Bcond (A.ne, "malformed"));
  w (A.cmp_imm ~rn:21 ~imm:2); emit (A.Bcond (A.ne, "malformed"));
  lbl "no_transition";
  in_stream "s_nt";
  reply_byte ~off:0 1; reply_byte ~off:1 0; finish ~len:2;
  (* the selected edge x1, number x9: the next values read from the pre-step values *)
  lbl "selected";
  ldtab ~rt:10 ~off:0; imm ~rd:2 0;
  lbl "copy_loop";
  w (A.cmp_reg ~rn:2 ~rm:10); emit (A.Bcond (A.hs, "copied"));
  times 3 ~rd:3 ~rn:2; w (A.add_reg_lsl ~rd:4 ~rn:25 ~rm:3 ~amount:0); w (A.ldur ~rt:5 ~rn:4 ~imm:0);
  w (A.add_reg_lsl ~rd:4 ~rn:26 ~rm:3 ~amount:0); w (A.stur ~rt:5 ~rn:4 ~imm:0);
  w (A.add_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "copy_loop");
  lbl "copied";
  w (A.ldur ~rt:2 ~rn:1 ~imm:16); w (A.ldur ~rt:3 ~rn:1 ~imm:24); imm ~rd:4 0;     (* x2 writes, x3 first, x4 j *)
  ldtab ~rt:7 ~off:80; w (A.add_reg_lsl ~rd:7 ~rn:24 ~rm:7 ~amount:0);              (* x7 writes *)
  lbl "wloop";
  w (A.cmp_reg ~rn:4 ~rm:2); emit (A.Bcond (A.hs, "written"));
  w (A.add_reg_lsl ~rd:5 ~rn:3 ~rm:4 ~amount:0); times 4 ~rd:5 ~rn:5; w (A.add_reg_lsl ~rd:5 ~rn:7 ~rm:5 ~amount:0);
  w (A.ldrh_off ~rt:11 ~rn:5 ~imm:0); w (A.ldrh_off ~rt:12 ~rn:5 ~imm:2); w (A.ldur ~rt:13 ~rn:5 ~imm:8);
  w (A.cmp_imm ~rn:12 ~imm:0); emit (A.Bcond (A.eq, "w_value"));
  w (A.cmp_imm ~rn:12 ~imm:1); emit (A.Bcond (A.ne, "w_symbol"));
  times 3 ~rd:14 ~rn:13; w (A.add_reg_lsl ~rd:14 ~rn:25 ~rm:14 ~amount:0); w (A.ldur ~rt:13 ~rn:14 ~imm:0); emit (A.B "w_value");
  lbl "w_symbol";
  if has_atoms t || fixed then (w (A.cmp_imm ~rn:12 ~imm:2); emit (A.Bcond (A.ne, "w_atom")));
  w (A.mov ~rd:13 ~rm:22);
  lbl "w_value";
  times 3 ~rd:14 ~rn:11; w (A.add_reg_lsl ~rd:14 ~rn:26 ~rm:14 ~amount:0); w (A.stur ~rt:13 ~rn:14 ~imm:0);
  w (A.add_imm ~rd:4 ~rn:4 ~imm:1); emit (A.B "wloop");
  if has_atoms t || fixed then begin
    (* an atom write: x5 the write record, x13 the offset of its operands. x1 and x3 are held in x17 and x16 around the
       sequence, which reads x0 and x1 and writes x3 only (the straight-line proof). Operands are read from the PRE-step
       values at x25 and never from the next values at x26. *)
    lbl "w_atom";
    w (A.mov ~rd:17 ~rm:1); w (A.mov ~rd:16 ~rm:3);
    ldtab ~rt:6 ~off:88; w (A.add_reg_lsl ~rd:6 ~rn:24 ~rm:6 ~amount:0); w (A.add_reg_lsl ~rd:6 ~rn:6 ~rm:13 ~amount:0);   (* x6 = first operand *)
    let operand ~rd ~tag =
      let l n = tag ^ n in
      w (A.ldrh_off ~rt:8 ~rn:6 ~imm:0);
      w (A.cmp_imm ~rn:8 ~imm:0); emit (A.Bcond (A.ne, l "_c")); w (A.ldur ~rt:rd ~rn:6 ~imm:16); emit (A.B (l "_d"));
      lbl (l "_c"); w (A.cmp_imm ~rn:8 ~imm:1); emit (A.Bcond (A.ne, l "_s"));
      w (A.ldrh_off ~rt:8 ~rn:6 ~imm:2); times 3 ~rd:10 ~rn:8; w (A.add_reg_lsl ~rd:10 ~rn:25 ~rm:10 ~amount:0); w (A.ldur ~rt:rd ~rn:10 ~imm:0); emit (A.B (l "_d"));
      lbl (l "_s"); w (A.cmp_imm ~rn:8 ~imm:2); emit (A.Bcond (A.ne, l "_v")); w (A.mov ~rd ~rm:22); emit (A.B (l "_d"));
      lbl (l "_v"); imm ~rd 0;
      for k = 0 to 3 do
        w (A.ldrh_off ~rt:8 ~rn:6 ~imm:(2 + (2 * k))); times 3 ~rd:10 ~rn:8; w (A.add_reg_lsl ~rd:10 ~rn:25 ~rm:10 ~amount:0);
        w (A.ldur ~rt:10 ~rn:10 ~imm:0); w (A.orr_lsl ~rd ~rn:10 ~rm:rd ~amount:8)
      done;
      lbl (l "_d")
    in
    operand ~rd:0 ~tag:"op0";
    w (A.ldrh_off ~rt:10 ~rn:5 ~imm:6); w (A.cmp_imm ~rn:10 ~imm:2); emit (A.Bcond (A.lo, "op_done"));
    w (A.add_imm ~rd:6 ~rn:6 ~imm:24);
    operand ~rd:1 ~tag:"op1";
    lbl "op_done";
    w (A.ldrh_off ~rt:10 ~rn:5 ~imm:4);                                              (* x10 = the atom index *)
    let names = if fixed then Array.of_list fixed_atoms else Array.map (fun (a : Atom_catalogue.resolved) -> a.Atom_catalogue.atom) t.M.atoms in
    Array.iteri
      (fun ai name ->
        let next = Printf.sprintf "atom_next_%d" ai in
        w (A.cmp_imm ~rn:10 ~imm:ai); emit (A.Bcond (A.ne, next));
        Array.iter w (Atom_native.word_lowering name).Atom_native.words;
        emit (A.B "atom_done");
        lbl next)
      names;
    emit (A.B "malformed");                                                          (* an index outside the table: unreachable for a verified object *)
    lbl "atom_done";
    w (A.mov ~rd:13 ~rm:3); w (A.mov ~rd:3 ~rm:16); w (A.mov ~rd:1 ~rm:17); emit (A.B "w_value")
  end;
  lbl "written";
  if emitting || fixed then begin
    if fixed then (gld ~rt:16 "emits" 0; emit (A.Cbz (16, "emit_skip_a")));
    (* the output bytes of the selected edge x9, from the pre-step values at x25 and the symbol, into the buffer at out_off; the
       edge x1 and its number x9 are kept for the reply *)
    ldtab ~rt:5 ~off:96; w (A.add_reg_lsl ~rd:5 ~rn:24 ~rm:5 ~amount:0);                 (* x5 descriptors *)
    times 4 ~rd:6 ~rn:9; w (A.add_reg_lsl ~rd:6 ~rn:5 ~rm:6 ~amount:0);                  (* x6 the descriptor of this edge *)
    w (A.ldur ~rt:7 ~rn:6 ~imm:0); w (A.ldur ~rt:8 ~rn:6 ~imm:8);                        (* x7 count, x8 first record *)
    ldtab ~rt:10 ~off:16; times 4 ~rd:10 ~rn:10; w (A.add_reg_lsl ~rd:10 ~rn:5 ~rm:10 ~amount:0);   (* x10 records *)
    gadd ~rd:11 ~rn:28 "out" out_off 0;
    w (A.sturb ~rt:7 ~rn:11 ~imm:0);
    imm ~rd:2 0;
    lbl "out_loop";
    w (A.cmp_reg ~rn:2 ~rm:7); emit (A.Bcond (A.hs, "out_done"));
    w (A.add_reg_lsl ~rd:3 ~rn:8 ~rm:2 ~amount:0); times 4 ~rd:3 ~rn:3; w (A.add_reg_lsl ~rd:3 ~rn:10 ~rm:3 ~amount:0);
    w (A.ldrh_off ~rt:12 ~rn:3 ~imm:0); w (A.ldrh_off ~rt:13 ~rn:3 ~imm:2); w (A.ldur ~rt:14 ~rn:3 ~imm:8);
    w (A.cmp_imm ~rn:12 ~imm:0); emit (A.Bcond (A.eq, "out_val"));
    w (A.cmp_imm ~rn:12 ~imm:3); emit (A.Bcond (A.ne, "out_k1"));
    (* a selected byte: the pre-step value of the component, shifted right by eight times its distance from the last byte; the low byte is stored *)
    w (A.mov ~rd:17 ~rm:14);
    times 3 ~rd:15 ~rn:13; w (A.add_reg_lsl ~rd:15 ~rn:25 ~rm:15 ~amount:0); w (A.ldur ~rt:14 ~rn:15 ~imm:0);
    lbl "out_shift"; emit (A.Cbz (17, "out_val")); w (lsr_x ~rd:14 ~rn:14 ~amount:8); w (A.sub_imm ~rd:17 ~rn:17 ~imm:1); emit (A.B "out_shift");
    lbl "out_k1";
    w (A.cmp_imm ~rn:12 ~imm:1); emit (A.Bcond (A.ne, "out_sym"));
    times 3 ~rd:15 ~rn:13; w (A.add_reg_lsl ~rd:15 ~rn:25 ~rm:15 ~amount:0); w (A.ldur ~rt:14 ~rn:15 ~imm:0); emit (A.B "out_val");
    lbl "out_sym";
    w (A.cmp_imm ~rn:21 ~imm:1); emit (A.Bcond (A.ne, "malformed"));                    (* the symbol is output only on an edge that has one: Scry refuses the rest, so this guards a forged object and has no mutant *)
    w (A.mov ~rd:14 ~rm:22);
    lbl "out_val";
    w (A.add_reg_lsl ~rd:15 ~rn:11 ~rm:2 ~amount:0); w (A.sturb ~rt:14 ~rn:15 ~imm:1);
    w (A.add_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "out_loop");
    lbl "out_done";
    if fixed then lbl "emit_skip_a"
  end;
  (* the reply: 00, the edge number, the destination, then the packed next values *)
  ldtab ~rt:8 ~off:40; add_big ~rd:8 ~rn:8 5; imm ~rd:2 0;
  lbl "zero_loop";
  w (A.cmp_reg ~rn:2 ~rm:8); emit (A.Bcond (A.hs, "zeroed"));
  w (A.add_reg_lsl ~rd:3 ~rn:27 ~rm:2 ~amount:0); w (A.sturb ~rt:31 ~rn:3 ~imm:0);
  w (A.add_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "zero_loop");
  lbl "zeroed";
  w (A.sturb ~rt:31 ~rn:27 ~imm:0);
  w (A.lsr_w ~rd:3 ~rn:9 ~amount:8); w (A.sturb ~rt:3 ~rn:27 ~imm:1); w (A.sturb ~rt:9 ~rn:27 ~imm:2);
  w (A.ldrh_off ~rt:4 ~rn:1 ~imm:2); w (A.lsr_w ~rd:3 ~rn:4 ~amount:8); w (A.sturb ~rt:3 ~rn:27 ~imm:3); w (A.sturb ~rt:4 ~rn:27 ~imm:4);
  (* pack component by component, from the last bit of each to the first *)
  imm ~rd:9 0; ldtab ~rt:10 ~off:0;
  lbl "ploop";
  w (A.cmp_reg ~rn:9 ~rm:10); emit (A.Bcond (A.hs, "packed"));
  ldtab ~rt:11 ~off:48; w (A.add_reg_lsl ~rd:11 ~rn:24 ~rm:11 ~amount:0);
  times 5 ~rd:12 ~rn:9; w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:12 ~amount:0);
  w (A.ldur ~rt:12 ~rn:11 ~imm:0); w (A.ldur ~rt:13 ~rn:11 ~imm:8);                 (* x12 offset, x13 width *)
  times 3 ~rd:4 ~rn:9; w (A.add_reg_lsl ~rd:4 ~rn:26 ~rm:4 ~amount:0); w (A.ldur ~rt:14 ~rn:4 ~imm:0);   (* x14 value *)
  emit (A.Cbz (13, "pnext"));
  w (A.add_reg_lsl ~rd:5 ~rn:12 ~rm:13 ~amount:0); w (A.sub_imm ~rd:5 ~rn:5 ~imm:1);   (* x5 = last bit position *)
  w (A.lsr_w ~rd:1 ~rn:5 ~amount:3); times 3 ~rd:2 ~rn:1; w (A.sub_reg ~rd:2 ~rn:5 ~rm:2);   (* x1 byte, x2 bit in byte *)
  imm ~rd:3 0x80;
  lbl "pmask"; emit (A.Cbz (2, "pmask_done"));
  w (A.lsr_w ~rd:3 ~rn:3 ~amount:1); w (A.sub_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "pmask");
  lbl "pmask_done";
  imm ~rd:6 1; imm ~rd:2 0;                                                         (* x6 = value bit mask, x2 = bits done *)
  lbl "pbit";
  w (A.cmp_reg ~rn:2 ~rm:13); emit (A.Bcond (A.hs, "pnext"));
  w (A.and_ ~rd:7 ~rn:14 ~rm:6); emit (A.Cbz (7, "pzero"));
  w (A.add_reg_lsl ~rd:4 ~rn:27 ~rm:1 ~amount:0); w (A.ldurb ~rt:8 ~rn:4 ~imm:5); w (A.orr ~rd:8 ~rn:8 ~rm:3); w (A.sturb ~rt:8 ~rn:4 ~imm:5);
  lbl "pzero";
  w (A.add_reg_lsl ~rd:6 ~rn:6 ~rm:6 ~amount:0);
  w (A.add_reg_lsl ~rd:3 ~rn:3 ~rm:3 ~amount:0); w (A.cmp_imm ~rn:3 ~imm:0x100 ); emit (A.Bcond (A.ne, "pstep"));
  imm ~rd:3 1; w (A.sub_imm ~rd:1 ~rn:1 ~imm:1);
  lbl "pstep"; w (A.add_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "pbit");
  lbl "pnext"; w (A.add_imm ~rd:9 ~rn:9 ~imm:1); emit (A.B "ploop");
  lbl "packed";
  ldtab ~rt:3 ~off:40; add_big ~rd:3 ~rn:3 5;
  in_stream "s_adv";
  if emitting || fixed then begin
    if fixed then (gld ~rt:16 "emits" 0; emit (A.Cbz (16, "emit_skip_b")));
    (* the count byte and the bytes follow the instance *)
    gadd ~rd:11 ~rn:28 "out" out_off 0;
    w (A.ldurb ~rt:4 ~rn:11 ~imm:0); w (A.add_imm ~rd:4 ~rn:4 ~imm:1);
    imm ~rd:2 0;
    lbl "app_loop";
    w (A.cmp_reg ~rn:2 ~rm:4); emit (A.Bcond (A.hs, "app_done"));
    w (A.add_reg_lsl ~rd:5 ~rn:11 ~rm:2 ~amount:0); w (A.ldurb ~rt:6 ~rn:5 ~imm:0);
    w (A.add_reg_lsl ~rd:5 ~rn:27 ~rm:3 ~amount:0); w (A.add_reg_lsl ~rd:5 ~rn:5 ~rm:2 ~amount:0); w (A.sturb ~rt:6 ~rn:5 ~imm:0);
    w (A.add_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "app_loop");
    lbl "app_done";
    w (A.add_reg_lsl ~rd:3 ~rn:3 ~rm:4 ~amount:0);
    if fixed then lbl "emit_skip_b"
  end;
  emit (A.B "send");
  (* the fixed replies *)
  lbl "malformed";
  in_stream "s_mal";
  reply_byte ~off:0 2; reply_byte ~off:1 5; finish ~len:2;
  lbl "surplus"; reply_byte ~off:0 2; reply_byte ~off:1 1; finish ~len:2;
  lbl "question";
  reply_byte ~off:0 2; reply_byte ~off:1 0; reply_byte ~off:2 6; reply_byte ~off:3 0; reply_byte ~off:4 0; reply_byte ~off:5 0;
  finish ~len:6;
  if streaming || fixed then begin
    (* the request: state, 3, 0, count u16, end flag, the instance, the symbols. Its length is the framing exactly. *)
    lbl "s_entry";
    if fixed then (gld ~rt:16 "streams" 0; emit (A.Cbz (16, "malformed")));   (* a table that does not stream refuses the mode *)
    emit (A.Cbnz (5, "malformed"));
    w (A.cmp_imm ~rn:19 ~imm:7); emit (A.Bcond (A.lo, "malformed"));
    w (A.ldurb ~rt:3 ~rn:28 ~imm:4); w (A.ldurb ~rt:4 ~rn:28 ~imm:5); w (A.orr_lsl ~rd:7 ~rn:4 ~rm:3 ~amount:8);   (* x7 count *)
    w (A.ldurb ~rt:8 ~rn:28 ~imm:6); w (A.cmp_imm ~rn:8 ~imm:1); emit (A.Bcond (A.hi, "malformed"));              (* x8 end flag *)
    gld ~rt:9 "chunk" chunk; w (A.cmp_reg ~rn:7 ~rm:9); emit (A.Bcond (A.hi, "malformed"));
    w (A.mov ~rd:10 ~rm:7);
    (if fixed then times_sw ~rd:10 ~acc:10 ~rm:7 "mul_a" else for _ = 2 to sw do w (A.add_reg_lsl ~rd:10 ~rn:10 ~rm:7 ~amount:0) done);                                      (* x10 = count x symbol width *)
    gadd ~rd:10 ~rn:10 "inst" inst_bytes 7;
    w (A.cmp_reg ~rn:19 ~rm:10); emit (A.Bcond (A.ne, "malformed"));
    stslot ~rt:7 s_count; stslot ~rt:8 s_end;
    imm ~rd:0 0; stslot ~rt:0 s_used; stslot ~rt:0 s_sent; stslot ~rt:0 s_emitlen;
    gld ~rt:0 "fuel0" fuel0; stslot ~rt:0 s_fuel;
    imm ~rd:0 1; stslot ~rt:0 s_flag;
    gld ~rt:3 "sw" sw; w (A.sturb ~rt:3 ~rn:28 ~imm:3);          (* the symbol width, where the width check of a single attempt reads it *)
    add_big ~rd:23 ~rn:28 7;
    (* one iteration: the input of the state, then one attempt *)
    lbl "s_iter";
    ldslot ~rt:0 s_fuel; emit (A.Cbz (0, "s_mal")); w (A.sub_imm ~rd:0 ~rn:0 ~imm:1); stslot ~rt:0 s_fuel;
    ldtab ~rt:6 ~off:8; w (A.cmp_reg ~rn:20 ~rm:6); emit (A.Bcond (A.hs, "s_mal"));
    ldtab ~rt:11 ~off:56; w (A.add_reg_lsl ~rd:11 ~rn:24 ~rm:11 ~amount:0);
    times 3 ~rd:12 ~rn:20; w (A.add_reg_lsl ~rd:11 ~rn:11 ~rm:12 ~amount:0);
    w (A.ldrh_off ~rt:13 ~rn:11 ~imm:0);
    w (A.cmp_imm ~rn:13 ~imm:2); emit (A.Bcond (A.ne, "s_noinput"));
    ldslot ~rt:2 s_used; ldslot ~rt:3 s_count; w (A.cmp_reg ~rn:2 ~rm:3); emit (A.Bcond (A.hs, "s_last"));
    w (A.mov ~rd:4 ~rm:2);
    (if fixed then times_sw ~rd:4 ~acc:4 ~rm:2 "mul_b" else for _ = 2 to sw do w (A.add_reg_lsl ~rd:4 ~rn:4 ~rm:2 ~amount:0) done);                                          (* x4 = used x symbol width *)
    w (A.add_reg_lsl ~rd:4 ~rn:28 ~rm:4 ~amount:0); gadd ~rd:4 ~rn:4 "inst" inst_bytes 7;
    imm ~rd:22 0;
    if fixed then begin
      (* the symbol, big endian, a loop bounded by the width of the header *)
      w (A.mov ~rd:17 ~rm:4); gld ~rt:16 "sw" sw;
      lbl "sym_rd"; emit (A.Cbz (16, "sym_rd_done"));
      w (A.ldurb ~rt:5 ~rn:17 ~imm:0); w (A.orr_lsl ~rd:22 ~rn:5 ~rm:22 ~amount:8); w (A.add_imm ~rd:17 ~rn:17 ~imm:1); w (A.sub_imm ~rd:16 ~rn:16 ~imm:1); emit (A.B "sym_rd");
      lbl "sym_rd_done"
    end else
      for k = 0 to sw - 1 do w (A.ldurb ~rt:5 ~rn:4 ~imm:k); w (A.orr_lsl ~rd:22 ~rn:5 ~rm:22 ~amount:8) done;
    imm ~rd:21 1; emit (A.B "padding");
    lbl "s_last";
    ldslot ~rt:2 s_end; emit (A.Cbz (2, "s_wait")); ldslot ~rt:2 s_sent; emit (A.Cbnz (2, "s_wait"));
    imm ~rd:21 2; imm ~rd:22 0; emit (A.B "padding");
    lbl "s_noinput"; imm ~rd:21 0; imm ~rd:22 0; emit (A.B "padding");
    lbl "s_wait"; imm ~rd:0 0; emit (A.B "s_fin");
    lbl "s_nt"; imm ~rd:0 1; w (A.cmp_imm ~rn:13 ~imm:2); emit (A.Bcond (A.ne, "s_fin")); imm ~rd:0 2; emit (A.B "s_fin");
    lbl "s_mal"; imm ~rd:0 3; emit (A.B "s_fin");
    (* an attempt advanced: the destination, the symbol or end taken, the output gathered, the next instance in the reply *)
    lbl "s_adv";
    w (A.ldurb ~rt:1 ~rn:27 ~imm:3); w (A.ldurb ~rt:2 ~rn:27 ~imm:4); w (A.orr_lsl ~rd:20 ~rn:2 ~rm:1 ~amount:8);
    w (A.cmp_imm ~rn:21 ~imm:1); emit (A.Bcond (A.ne, "s_a1"));
    ldslot ~rt:0 s_used; w (A.add_imm ~rd:0 ~rn:0 ~imm:1); stslot ~rt:0 s_used;
    lbl "s_a1";
    w (A.cmp_imm ~rn:21 ~imm:2); emit (A.Bcond (A.ne, "s_a2"));
    imm ~rd:0 1; stslot ~rt:0 s_sent;
    lbl "s_a2";
    if emitting || fixed then begin
      if fixed then (gld ~rt:16 "emits" 0; emit (A.Cbz (16, "emit_skip_c")));
      gadd ~rd:11 ~rn:28 "out" out_off 0; w (A.ldurb ~rt:4 ~rn:11 ~imm:0);                 (* x4 the count of this attempt *)
      ldslot ~rt:5 s_emitlen;
      gadd ~rd:6 ~rn:27 "inst" inst_bytes 9; w (A.add_reg_lsl ~rd:6 ~rn:6 ~rm:5 ~amount:0);
      imm ~rd:8 0;
      lbl "s_copy";
      w (A.cmp_reg ~rn:8 ~rm:4); emit (A.Bcond (A.hs, "s_copied"));
      w (A.add_reg_lsl ~rd:9 ~rn:11 ~rm:8 ~amount:0); w (A.ldurb ~rt:7 ~rn:9 ~imm:1);
      w (A.add_reg_lsl ~rd:9 ~rn:6 ~rm:8 ~amount:0); w (A.sturb ~rt:7 ~rn:9 ~imm:0);
      w (A.add_imm ~rd:8 ~rn:8 ~imm:1); emit (A.B "s_copy");
      lbl "s_copied";
      w (A.add_reg_lsl ~rd:5 ~rn:5 ~rm:4 ~amount:0); stslot ~rt:5 s_emitlen;
      if fixed then lbl "emit_skip_c"
    end;
    w (A.add_imm ~rd:23 ~rn:27 ~imm:5);
    emit (A.B "s_iter");
    (* the stream reply, class in x0: class, state, consumed, the last advanced instance, the emitted length u32, the bytes *)
    lbl "s_fin";
    w (A.mov ~rd:15 ~rm:0);
    imm ~rd:2 0;
    lbl "s_inst";
    gld ~rt:3 "inst" inst_bytes; w (A.cmp_reg ~rn:2 ~rm:3); emit (A.Bcond (A.hs, "s_inst_done"));
    w (A.add_reg_lsl ~rd:3 ~rn:23 ~rm:2 ~amount:0); w (A.ldurb ~rt:4 ~rn:3 ~imm:0);
    w (A.add_reg_lsl ~rd:3 ~rn:27 ~rm:2 ~amount:0); w (A.sturb ~rt:4 ~rn:3 ~imm:5);
    w (A.add_imm ~rd:2 ~rn:2 ~imm:1); emit (A.B "s_inst");
    lbl "s_inst_done";
    w (A.sturb ~rt:15 ~rn:27 ~imm:0);
    w (A.lsr_w ~rd:3 ~rn:20 ~amount:8); w (A.sturb ~rt:3 ~rn:27 ~imm:1); w (A.sturb ~rt:20 ~rn:27 ~imm:2);
    ldslot ~rt:5 s_used; w (A.lsr_w ~rd:3 ~rn:5 ~amount:8); w (A.sturb ~rt:3 ~rn:27 ~imm:3); w (A.sturb ~rt:5 ~rn:27 ~imm:4);
    ldslot ~rt:6 s_emitlen; gadd ~rd:7 ~rn:27 "inst" inst_bytes 5;
    w (A.lsr_w ~rd:3 ~rn:6 ~amount:24); w (A.sturb ~rt:3 ~rn:7 ~imm:0);
    w (A.lsr_w ~rd:3 ~rn:6 ~amount:16); w (A.sturb ~rt:3 ~rn:7 ~imm:1);
    w (A.lsr_w ~rd:3 ~rn:6 ~amount:8); w (A.sturb ~rt:3 ~rn:7 ~imm:2); w (A.sturb ~rt:6 ~rn:7 ~imm:3);
    (if fixed then (gld ~rt:3 "inst" inst_bytes; add_big ~rd:3 ~rn:3 9) else imm ~rd:3 (9 + inst_bytes)); w (A.add_reg_lsl ~rd:3 ~rn:3 ~rm:6 ~amount:0);
    emit (A.B "send")
  end;
  (* write the reply (x3 bytes at x27), then exit with its class; a routine returns it *)
  lbl "send";
  if routine then w A.ret
  else begin
    w (A.mov ~rd:13 ~rm:27); w (A.mov ~rd:14 ~rm:3);
    lbl "wr";
    emit (A.Cbz (14, "wr_done"));
    imm ~rd:0 1; w (A.mov ~rd:1 ~rm:13); w (A.mov ~rd:2 ~rm:14);
    got_call 1;
    w (A.cmp_imm ~rn:0 ~imm:0); emit (A.Bcond (A.eq, "wr_bad"));
    w (A.cmp_reg ~rn:0 ~rm:14); emit (A.Bcond (A.hi, "wr_bad"));
    w (A.add_reg_lsl ~rd:13 ~rn:13 ~rm:0 ~amount:0); w (A.sub_reg ~rd:14 ~rn:14 ~rm:0); emit (A.B "wr");
    lbl "wr_bad"; imm ~rd:0 64; got_call 2; w A.brk;
    if fixed then (lbl "entry_refused"; imm ~rd:0 3; got_call 2; w A.brk);
    lbl "wr_done";
    w (A.ldurb ~rt:0 ~rn:27 ~imm:0);
    got_call 2; w A.brk;
  end;
  (List.rev !items, List.rev !got, !table_site, { frame; reply_off; capacity = cap; chunk; inst_bytes; emitted_max = stream_out; streams = (if streaming then 1 else 0); emits = (if emitting then 1 else 0); values_off; next_off; out_off; slots_off; fuel0; sw })

let program_sites ?(fixed = false) (t : M.table) =
  let items, got, site, geo = engine_items ~fixed ~routine:false t in
  (A.assemble items, got, site, geo)

(* the record of geometry that heads the constant of a fixed-shape image: fourteen u64, little endian, in the order engine_items reads them *)
let geometry_bytes (g : geometry) =
  let b = Buffer.create geom_size in
  List.iter (fun v -> for i = 0 to 7 do Buffer.add_char b (Char.chr ((v lsr (8 * i)) land 0xff)) done)
    [ g.frame; g.capacity; g.values_off; g.next_off; g.reply_off; g.out_off; g.slots_off; g.fuel0; g.chunk; g.sw; g.inst_bytes; g.emitted_max; g.streams; g.emits ];
  Buffer.contents b

let encode (t : M.table) ~object_sha ~fsm_digest =
  (match eligible t with Some r -> invalid_arg (refusal_text r) | None -> ());
  let program, got_adrps, table_site, _ = program_sites t in
  Macho_container.build ~identity ~program ~got_adrps ~table_patch:(Some (table_site, table_site + 1))
    ~const:(table_bytes t ^ "rune machine-data engrave\000" ^ object_sha ^ fsm_digest)

(* The fixed-shape target (fsm/rune-engrave-machine-data-fixed-v1, req/machine-compose-v1.md 8.1): the same engine, whose geometry is a record that heads the constant and is
   read where it is used. Slice 1: the code shape still follows the table; later slices make the program the same bytes for every table. *)
let target_fixed = "aarch64-apple-darwin-machine-data-fixed-v1"
let identity_fixed = "rune.machine-data-fixed.v1"
let fsm_digest_fixed_hex = "65f7ca9712b697e02bbd82f8be403d9c867e0ea615cc9ce964eaf927ab083208"

let encode_fixed (t : M.table) ~object_sha ~fsm_digest =
  (match eligible t with Some r -> invalid_arg (refusal_text r) | None -> ());
  let program, got_adrps, table_site, geo = program_sites ~fixed:true t in
  if geo.frame > max_frame then invalid_arg "the frame of the table is above the compiled maximum of the fixed-shape image";
  Macho_container.build ~identity:identity_fixed ~program ~got_adrps ~table_patch:(Some (table_site, table_site + 1))
    ~const:(geometry_bytes geo ^ table_bytes ~fixed:true t ^ "rune machine-data engrave\000" ^ object_sha ^ fsm_digest)
