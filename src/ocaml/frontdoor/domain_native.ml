(* domain-native-v1: the scalar slice of the Rune domain language compiled to native
   aarch64 by Engrave, with no host compiler, assembler, or linker.

   One admission function serves Weave and Engrave: the domain parser, resolver, call
   graph check, and bidirectional type checker of rust-domain-v1, then a closed slice
   check. Anything outside the slice refuses and is never dropped. The code generator
   is a stack machine over 16 byte slots; every value is (x0 value, x1 tag), where the
   tag is 1 for Some and 0 for None. Differential qualification against the Rust
   projection of the same IR is in run_domain_native_v1_tests.sh. *)

module R = Rust_domain_projection
module P = Rust_machine_projection
module A = Aarch64

let profile_id = "domain-native-v1"
let payload_kind = "domain-ir"
let profile_version = 1
let max_object = 262_144 + 1024
let max_functions = 64
let max_arguments = 8
let max_program_bytes = 192 * 1024
let max_image = 16 * 16384
let target = "aarch64-apple-darwin-domain-native-v1"
let identity = "rune.domain-native.v1"

let fail reason = P.refuse reason

let ordinal_of = function
  | P.Ir_invalid | P.Type_mismatch | P.Recursive_call | P.Subject_mismatch -> 6
  | P.Bound_exceeded -> 10
  | P.Unsupported_ir_head | P.Unsupported_construct -> 5
  | P.Name_invalid | P.Name_collision -> 8

(* ---- layout ------------------------------------------------------------- *)

(* Every value is a sequence of 8 byte words. Scalars are one word. A record is its
   fields in order. A sum (option, result, enum) is a tag word then the payload padded
   with zero words to the widest variant, so equal values have equal words. *)

let variants d = function
  | R.Option t -> [ ("None", None); ("Some", Some t) ]
  | R.Result (a, b) -> [ ("Ok", Some a); ("Err", Some b) ]
  | R.Named n ->
      (match R.find_enum d n with
       | Some vs -> vs
       | None -> fail P.Unsupported_construct)
  | _ -> fail P.Unsupported_construct

let rec words_in d seen ty =
  match ty with
  | R.U8 | R.U16 | R.U32 | R.U64 | R.Bool -> 1
  | R.Named n ->
      if List.mem n seen then fail P.Unsupported_construct;
      let seen = n :: seen in
      (match (R.find_newtype d n, R.find_record d n, R.find_enum d n) with
       | Some R.U64, _, _ -> 1
       | None, Some fields, _ ->
           List.fold_left (fun acc (f : R.field) -> acc + words_in d seen f.R.ty) 0 fields
       | None, None, Some vs ->
           1 + List.fold_left
                 (fun acc (_, t) -> max acc (match t with None -> 0 | Some t -> words_in d seen t))
                 0 vs
       | _ -> fail P.Unsupported_construct)
  | R.Option t -> 1 + words_in d seen t
  | R.Result (a, b) -> 1 + max (words_in d seen a) (words_in d seen b)
  | R.Pair (a, b) -> words_in d seen a + words_in d seen b
  | _ -> fail P.Unsupported_construct

let words d ty = words_in d [] ty
let cells d ty = (words d ty + 1) / 2

let is_scalar d ty =
  match ty with
  | R.U8 | R.U16 | R.U32 | R.U64 | R.Bool -> true
  | R.Named n -> R.find_newtype d n = Some R.U64
  | _ -> false

let field_offset d record name =
  match R.find_record d record with
  | None -> fail P.Unsupported_construct
  | Some fields ->
      let rec go off = function
        | [] -> fail P.Ir_invalid
        | (f : R.field) :: rest ->
            if String.equal f.R.name name then (off, f.R.ty) else go (off + words d f.R.ty) rest
      in
      go 0 fields

let tag_of d ty name =
  let rec go i = function
    | [] -> fail P.Ir_invalid
    | (n, t) :: rest -> if String.equal n name then (i, t) else go (i + 1) rest
  in
  go 0 (variants d ty)

(* ---- code generation --------------------------------------------------- *)

type gen = {
  mutable items : A.item list;      (* reversed *)
  mutable pos : int;                (* instructions emitted so far *)
  mutable depth : int;              (* 16 byte cells below the frame pointer *)
  mutable labels : int;
  mutable got_sites : (int * int) list;  (* instruction index, GOT slot *)
}

let emit g item =
  g.items <- item :: g.items;
  (match item with A.Label _ -> () | _ -> g.pos <- g.pos + 1)

let word g w = emit g (A.I w)

let fresh g =
  g.labels <- g.labels + 1;
  Printf.sprintf "L%d" g.labels

let load_imm g rd value =
  let chunk i = Int64.to_int (Int64.logand (Int64.shift_right_logical value (16 * i)) 0xffffL) in
  word g (A.movz ~rd ~imm:(chunk 0) ~shift:0);
  for i = 1 to 3 do
    if chunk i <> 0 then word g (A.movk ~rd ~imm:(chunk i) ~shift:(16 * i))
  done

let u64_of text = Int64.of_string ("0u" ^ text)
let max_depth = 200

(* frame offset of the value on top of the stack *)
let top_base g = -16 * g.depth

let reserve g c =
  if c > 0 then begin
    word g (A.sub_sp ~imm:(16 * c));
    g.depth <- g.depth + c;
    if g.depth > max_depth then fail P.Bound_exceeded
  end;
  top_base g

let release g c =
  if c > 0 then begin
    word g (A.add_sp ~imm:(16 * c));
    g.depth <- g.depth - c
  end

(* rd := address of frame offset [off] *)
let frame_addr g rd off =
  if off >= 0 then word g (A.add_imm ~rd ~rn:29 ~imm:off)
  else word g (A.sub_imm ~rd ~rn:29 ~imm:(-off))

(* Copy [n] words between frame offsets. The direction is chosen statically so an
   overlapping move is correct. *)
let copy g ~src ~dst ~n =
  if n > 0 && src <> dst then begin
    frame_addr g 2 src; frame_addr g 3 dst;
    let one k =
      word g (A.ldr_off ~rt:4 ~rn:2 ~imm:(8 * k)); word g (A.str_off ~rt:4 ~rn:3 ~imm:(8 * k))
    in
    if dst > src then for k = n - 1 downto 0 do one k done
    else for k = 0 to n - 1 do one k done
  end

let zero g ~dst ~n =
  if n > 0 then begin
    frame_addr g 3 dst;
    for k = 0 to n - 1 do word g (A.str_off ~rt:31 ~rn:3 ~imm:(8 * k)) done
  end

let store_imm g ~dst value =
  load_imm g 0 value; frame_addr g 3 dst; word g (A.str_off ~rt:0 ~rn:3 ~imm:0)

(* a value of a narrow integer type is held zero extended in a 64 bit word *)
let mask g = function
  | R.U8 -> word g (A.and_ff ~rd:0 ~rn:0)
  | R.U16 -> word g (A.and_ffff ~rd:0 ~rn:0)
  | R.U32 -> word g (A.mov_ww ~rd:0 ~rm:0)
  | _ -> ()

let call_got g slot =
  g.got_sites <- (g.pos, slot) :: g.got_sites;
  word g (A.adrp_placeholder ~rd:16);
  word g (A.ldr_got ~rt:16 ~rn:16 ~slot);
  word g (A.blr ~rn:16)

type binding = { bty : R.ty; boff : int }

let env_types env = List.map (fun (n, b) -> (n, b.bty)) env

(* Pop two scalar cells into x0 (earlier) and x2 (later). *)
let pop2 g =
  word g (A.ldr_off ~rt:2 ~rn:31 ~imm:0);
  word g (A.ldr_off ~rt:0 ~rn:31 ~imm:16);
  release g 2

let push_x0 g =
  let base = reserve g 1 in
  frame_addr g 3 base; word g (A.str_off ~rt:0 ~rn:3 ~imm:0)

let rec gen_expr g d env ty e =
  let sub = gen_expr g d env in
  match e with
  | R.Arg n ->
      let b = List.assoc n env in
      let base = reserve g (cells d b.bty) in
      copy g ~src:b.boff ~dst:base ~n:(words d b.bty)
  | R.Bool_ v -> load_imm g 0 (if v then 1L else 0L); push_x0 g
  | R.U64_ v -> load_imm g 0 (u64_of v); push_x0 g
  | R.Constant_ n ->
      (match List.find_map (function R.Constant (m, _, R.CU64 v) when m = n -> Some v | _ -> None) d.R.decls with
       | Some v -> load_imm g 0 (u64_of v); push_x0 g
       | None -> fail P.Ir_invalid)
  | R.Newtype_ (n, x) ->
      (match R.find_newtype d n with Some t -> sub t x | None -> fail P.Ir_invalid)
  | R.Eq (a, b) ->
      let t = R.infer d (env_types env) a in
      if not (is_scalar d t) then fail P.Unsupported_construct;
      sub t a; sub t b; pop2 g;
      word g (A.cmp_reg ~rn:0 ~rm:2); word g (A.cset ~rd:0 ~cond:A.eq); push_x0 g
  | R.Int_ (_, v) -> load_imm g 0 (u64_of v); push_x0 g
  | R.Arith (op, a, b) ->
      let t = R.infer d (env_types env) e in
      sub t a; sub t b; pop2 g;
      (match op with
       | "wrapping_add" -> word g (A.adds ~rd:0 ~rn:0 ~rm:2)
       | "wrapping_sub" -> word g (A.subs ~rd:0 ~rn:0 ~rm:2)
       | _ -> word g (A.mul ~rd:0 ~rn:0 ~rm:2));
      mask g t; push_x0 g
  | R.Bitop (op, a, b) ->
      let t = R.infer d (env_types env) e in
      sub t a; sub t b; pop2 g;
      (match op with
       | "&" -> word g (A.and_ ~rd:0 ~rn:0 ~rm:2)
       | "|" -> word g (A.orr ~rd:0 ~rn:0 ~rm:2)
       | _ -> word g (A.eor_reg ~rd:0 ~rn:0 ~rm:2));
      push_x0 g
  | R.Bitnot a ->
      let t = R.infer d (env_types env) e in
      sub t a;
      word g (A.ldr_off ~rt:0 ~rn:31 ~imm:0); word g (A.mvn ~rd:0 ~rm:0); mask g t;
      word g (A.str_off ~rt:0 ~rn:31 ~imm:0)
  | R.Shift (op, a, n) ->
      let t = R.infer d (env_types env) e in
      sub t a;
      word g (A.ldr_off ~rt:0 ~rn:31 ~imm:0);
      let bits = match t with R.U8 -> 8 | R.U16 -> 16 | R.U32 -> 32 | _ -> 64 in
      (match op with
       | "shl" -> word g (A.lsl_imm ~rd:0 ~rn:0 ~amount:n); mask g t
       | "shr" -> word g (A.lsr_imm ~rd:0 ~rn:0 ~amount:n)
       | _ ->
           (* a rotation of a zero extended value by a constant: (x >> r) | (x << (bits - r)) *)
           let r = if String.equal op "rotr" then n else (bits - n) mod bits in
           if r <> 0 then
             if bits = 64 then word g (A.ror_imm ~rd:0 ~rn:0 ~amount:r)
             else begin
               word g (A.mov ~rd:2 ~rm:0);
               word g (A.lsr_imm ~rd:0 ~rn:0 ~amount:r);
               word g (A.lsl_imm ~rd:2 ~rn:2 ~amount:(bits - r));
               word g (A.orr ~rd:0 ~rn:0 ~rm:2);
               mask g t
             end);
      word g (A.str_off ~rt:0 ~rn:31 ~imm:0)
  | R.Cast (t, a) ->
      let from = R.infer d (env_types env) a in
      sub from a;
      word g (A.ldr_off ~rt:0 ~rn:31 ~imm:0); mask g t;
      word g (A.str_off ~rt:0 ~rn:31 ~imm:0)
  | R.Order (op, a, b) ->
      let t = R.infer d (env_types env) a in
      sub t a; sub t b; pop2 g;
      word g (A.cmp_reg ~rn:0 ~rm:2);
      let cond = match op with "<" -> A.lo | "<=" -> A.ls | ">" -> A.hi | _ -> A.hs in
      word g (A.cset ~rd:0 ~cond); push_x0 g
  | R.And es | R.Or es ->
      let combine = match e with R.And _ -> A.and_ | _ -> A.orr in
      (match es with
       | [] -> fail P.Ir_invalid
       | first :: rest ->
           sub R.Bool first;
           List.iter
             (fun x -> sub R.Bool x; pop2 g; word g (combine ~rd:0 ~rn:0 ~rm:2); push_x0 g)
             rest)
  | R.Not x ->
      sub R.Bool x; word g (A.ldr_off ~rt:0 ~rn:31 ~imm:0); word g (A.eor_one ~rd:0 ~rn:0);
      word g (A.str_off ~rt:0 ~rn:31 ~imm:0)
  | R.Checked (op, a, b) ->
      sub R.U64 a; sub R.U64 b; pop2 g;
      if String.equal op "checked_add" then begin
        word g (A.adds ~rd:0 ~rn:0 ~rm:2); word g (A.cset ~rd:1 ~cond:A.lo)
      end else begin
        word g (A.subs ~rd:0 ~rn:0 ~rm:2); word g (A.cset ~rd:1 ~cond:A.hs)
      end;
      (* None carries a zero payload so equal values have equal words *)
      word g (A.sub_reg ~rd:3 ~rn:31 ~rm:1); word g (A.and_ ~rd:0 ~rn:0 ~rm:3);
      let base = reserve g 1 in
      frame_addr g 3 base;
      word g (A.str_off ~rt:1 ~rn:3 ~imm:0); word g (A.str_off ~rt:0 ~rn:3 ~imm:8)
  | R.None_ ->
      let base = reserve g (cells d ty) in
      zero g ~dst:base ~n:(words d ty)
  | R.Some_ x ->
      (match ty with
       | R.Option t -> inject g d env ty ~tag:1 ~payload:(Some (t, x))
       | _ -> fail P.Type_mismatch)
  | R.Ok_ x ->
      (match ty with
       | R.Result (a, _) -> inject g d env ty ~tag:0 ~payload:(Some (a, x))
       | _ -> fail P.Type_mismatch)
  | R.Err_ x ->
      (match ty with
       | R.Result (_, b) -> inject g d env ty ~tag:1 ~payload:(Some (b, x))
       | _ -> fail P.Type_mismatch)
  | R.Variant (tname, vname, payload) ->
      let tag, pty = tag_of d (R.Named tname) vname in
      let payload =
        match (pty, payload) with
        | Some t, Some x -> Some (t, x)
        | None, None -> None
        | _ -> fail P.Type_mismatch
      in
      inject g d env (R.Named tname) ~tag ~payload
  | R.Construct (name, fields) ->
      let base = reserve g (cells d (R.Named name)) in
      zero g ~dst:base ~n:(words d (R.Named name));
      List.iter
        (fun (fname, x) ->
          let off, fty = field_offset d name fname in
          sub fty x;
          copy g ~src:(top_base g) ~dst:(base + (8 * off)) ~n:(words d fty);
          release g (cells d fty))
        fields
  | R.Pair_ (a, b) ->
      (match ty with
       | R.Pair (ta, tb) ->
           let base = reserve g (cells d ty) in
           zero g ~dst:base ~n:(words d ty);
           sub ta a;
           copy g ~src:(top_base g) ~dst:base ~n:(words d ta);
           release g (cells d ta);
           sub tb b;
           copy g ~src:(top_base g) ~dst:(base + (8 * words d ta)) ~n:(words d tb);
           release g (cells d tb)
       | _ -> fail P.Type_mismatch)
  | R.Get (x, f) ->
      let rt = R.infer d (env_types env) x in
      (match rt with
       | R.Named name ->
           let off, fty = field_offset d name f in
           sub rt x; project g d ~rt ~off ~fty
       | _ -> fail P.Type_mismatch)
  | R.First p ->
      (match R.infer d (env_types env) p with
       | R.Pair (ta, _) as pt -> sub pt p; project g d ~rt:pt ~off:0 ~fty:ta
       | _ -> fail P.Type_mismatch)
  | R.Second p ->
      (match R.infer d (env_types env) p with
       | R.Pair (ta, tb) as pt -> sub pt p; project g d ~rt:pt ~off:(words d ta) ~fty:tb
       | _ -> fail P.Type_mismatch)
  | R.If (c, y, n) ->
      let l_else = fresh g and l_end = fresh g in
      sub R.Bool c; word g (A.ldr_off ~rt:0 ~rn:31 ~imm:0); release g 1;
      emit g (A.Cbz (0, l_else));
      let depth = g.depth in
      sub ty y; emit g (A.B l_end);
      g.depth <- depth;
      emit g (A.Label l_else); sub ty n;
      emit g (A.Label l_end)
  | R.Let (name, v, body) ->
      let vt = R.infer d (env_types env) v in
      let d0 = g.depth in
      sub vt v;
      let vbase = top_base g in
      gen_expr g d ((name, { bty = vt; boff = vbase }) :: env) ty body;
      slide g d ~below:(g.depth - d0 - cells d ty) ~ty
  | R.Match (s, cases) ->
      let st = R.infer d (env_types env) s in
      let d0 = g.depth in
      sub st s;
      let sbase = top_base g in
      let scells = g.depth - d0 in
      let l_end = fresh g in
      let n = List.length cases in
      List.iteri
        (fun i (tname, binder, body) ->
          let tag, pty = tag_of d st tname in
          let l_next = fresh g in
          if i < n - 1 then begin
            frame_addr g 2 sbase; word g (A.ldr_off ~rt:0 ~rn:2 ~imm:0);
            word g (A.cmp_imm ~rn:0 ~imm:tag); emit g (A.Bcond (A.ne, l_next))
          end;
          let env' =
            match (binder, pty) with
            | Some name, Some t -> (name, { bty = t; boff = sbase + 8 }) :: env
            | None, None -> env
            | _ -> fail P.Type_mismatch
          in
          g.depth <- d0 + scells;
          gen_expr g d env' ty body;
          slide g d ~below:scells ~ty;
          emit g (A.B l_end);
          emit g (A.Label l_next))
        cases;
      g.depth <- d0 + cells d ty;
      emit g (A.Label l_end)
  | R.Call (name, args) ->
      (match R.find_function d None name with
       | None -> fail P.Ir_invalid
       | Some f ->
           ignore (reserve g (cells d f.R.returns));
           let arg_cells =
             List.fold_left2
               (fun acc (p : R.field) a -> sub p.R.ty a; acc + cells d p.R.ty)
               0 f.R.args args
           in
           emit g (A.Bl ("f_" ^ name));
           release g arg_cells)
  | _ -> fail P.Unsupported_construct

(* Build a sum value: zeroed area, tag, then the payload words. *)
and inject g d env ty ~tag ~payload =
  let base = reserve g (cells d ty) in
  zero g ~dst:base ~n:(words d ty);
  store_imm g ~dst:base (Int64.of_int tag);
  match payload with
  | None -> ()
  | Some (pty, x) ->
      gen_expr g d env pty x;
      copy g ~src:(top_base g) ~dst:(base + 8) ~n:(words d pty);
      release g (cells d pty)

(* The aggregate [rt] is on top; replace it by its member of type [fty] at word [off]. *)
and project g d ~rt ~off ~fty =
  let cr = cells d rt and cf = cells d fty in
  let src = top_base g + (8 * off) in
  let dst = top_base g + (16 * (cr - cf)) in
  copy g ~src ~dst ~n:(words d fty);
  release g (cr - cf)

(* A value of type [ty] is on top of [below] dead cells: move it down over them. *)
and slide g d ~below ~ty =
  let src = top_base g and dst = top_base g + (16 * below) in
  copy g ~src ~dst ~n:(words d ty);
  release g below

(* ---- the entry point -------------------------------------------------- *)

let max_words = 64
let buffer = 528

(* Validate a request value in place so the program only sees canonical values:
   booleans are 0 or 1, tags are in range, and every unused payload word is zero. *)
let rec validate g d ty ~off =
  match ty with
  | R.U64 -> ()
  | R.U8 | R.U16 | R.U32 ->
      let maximum = match ty with R.U8 -> 255L | R.U16 -> 65535L | _ -> 4294967295L in
      frame_addr g 2 off; word g (A.ldr_off ~rt:0 ~rn:2 ~imm:0);
      load_imm g 1 maximum; word g (A.cmp_reg ~rn:0 ~rm:1); emit g (A.Bcond (A.hi, "bad"))
  | R.Bool ->
      frame_addr g 2 off; word g (A.ldr_off ~rt:0 ~rn:2 ~imm:0);
      word g (A.cmp_imm ~rn:0 ~imm:1); emit g (A.Bcond (A.hi, "bad"))
  | R.Named n when R.find_newtype d n <> None -> ()
  | R.Named n when R.find_record d n <> None ->
      let o = ref off in
      List.iter
        (fun (f : R.field) -> validate g d f.R.ty ~off:!o; o := !o + (8 * words d f.R.ty))
        (Option.get (R.find_record d n))
  | R.Pair (a, b) -> validate g d a ~off; validate g d b ~off:(off + (8 * words d a))
  | R.Option _ | R.Result _ | R.Named _ ->
      let vs = variants d ty in
      let total = words d ty in
      frame_addr g 2 off; word g (A.ldr_off ~rt:0 ~rn:2 ~imm:0);
      word g (A.cmp_imm ~rn:0 ~imm:(List.length vs)); emit g (A.Bcond (A.hs, "bad"));
      List.iteri
        (fun i (_, payload) ->
          let l_skip = fresh g in
          frame_addr g 2 off; word g (A.ldr_off ~rt:0 ~rn:2 ~imm:0);
          word g (A.cmp_imm ~rn:0 ~imm:i); emit g (A.Bcond (A.ne, l_skip));
          let used = match payload with None -> 0 | Some t -> words d t in
          (match payload with Some t -> validate g d t ~off:(off + 8) | None -> ());
          frame_addr g 2 off;
          for k = 1 + used to total - 1 do
            word g (A.ldr_off ~rt:0 ~rn:2 ~imm:(8 * k)); emit g (A.Cbnz (0, "bad"))
          done;
          emit g (A.Label l_skip))
        vs
  | _ -> fail P.Unsupported_construct

(* The request is u16be function index then each argument's words as u64be; the reply
   is the result's words as u64be, then exit 0. A malformed request exits 64 with no
   output. *)
let compile d =
  let g = { items = []; pos = 0; depth = 0; labels = 0; got_sites = [] } in
  let funcs = d.R.funcs in
  let total_words (f : R.func) =
    List.fold_left (fun a (x : R.field) -> a + words d x.R.ty) 0 f.R.args
  in
  List.iter
    (fun (f : R.func) ->
      if total_words f > max_words || words d f.R.returns > max_words then fail P.Bound_exceeded)
    funcs;
  (* main: the request buffer is at x29 - buffer *)
  word g A.stp_fp_lr_push; word g A.mov_fp_sp; word g (A.sub_sp ~imm:buffer);
  word g (A.mov_w ~rd:0 ~imm:0); word g (A.sub_imm ~rd:1 ~rn:29 ~imm:buffer);
  word g (A.movz ~rd:2 ~imm:(2 + (8 * max_words)) ~shift:0);
  call_got g 0;
  word g (A.mov ~rd:19 ~rm:0);
  word g (A.cmp_imm ~rn:19 ~imm:2); emit g (A.Bcond (A.lo, "bad"));
  word g (A.sub_imm ~rd:2 ~rn:29 ~imm:buffer);
  word g (A.ldurb ~rt:0 ~rn:2 ~imm:0); word g (A.ldurb ~rt:1 ~rn:2 ~imm:1);
  word g (A.orr_lsl ~rd:20 ~rn:1 ~rm:0 ~amount:8);
  List.iteri
    (fun i (f : R.func) ->
      emit g (A.Label (Printf.sprintf "d%d" i));
      let next = Printf.sprintf "d%d" (i + 1) in
      word g (A.cmp_imm ~rn:20 ~imm:i); emit g (A.Bcond (A.ne, next));
      word g (A.cmp_imm ~rn:19 ~imm:(2 + (8 * total_words f))); emit g (A.Bcond (A.ne, "bad"));
      g.depth <- buffer / 16;
      let result_base = reserve g (cells d f.R.returns) in
      let consumed = ref 0 in
      List.iter
        (fun (a : R.field) ->
          let w = words d a.R.ty in
          let base = reserve g (cells d a.R.ty) in
          for k = 0 to w - 1 do
            word g (A.sub_imm ~rd:2 ~rn:29 ~imm:buffer);
            word g (A.add_imm ~rd:2 ~rn:2 ~imm:(2 + (8 * (!consumed + k))));
            word g (A.ldr_off ~rt:0 ~rn:2 ~imm:0);
            word g (A.rev ~rd:0 ~rn:0);
            frame_addr g 3 (base + (8 * k)); word g (A.str_off ~rt:0 ~rn:3 ~imm:0)
          done;
          consumed := !consumed + w;
          validate g d a.R.ty ~off:base)
        f.R.args;
      emit g (A.Bl ("f_" ^ f.R.fname));
      let wr = words d f.R.returns in
      for k = 0 to wr - 1 do
        frame_addr g 3 (result_base + (8 * k)); word g (A.ldr_off ~rt:0 ~rn:3 ~imm:0);
        word g (A.rev ~rd:0 ~rn:0);
        word g (A.sub_imm ~rd:2 ~rn:29 ~imm:buffer); word g (A.str_off ~rt:0 ~rn:2 ~imm:(8 * k))
      done;
      word g (A.movz ~rd:2 ~imm:(8 * wr) ~shift:0);
      emit g (A.B "reply"))
    funcs;
  emit g (A.Label (Printf.sprintf "d%d" (List.length funcs)));
  emit g (A.B "bad");
  (* reply: x2 = byte count; the buffer holds the words *)
  emit g (A.Label "reply");
  word g (A.sub_imm ~rd:1 ~rn:29 ~imm:buffer);
  word g (A.movz ~rd:0 ~imm:1 ~shift:0);
  call_got g 1;
  word g (A.movz ~rd:0 ~imm:0 ~shift:0);
  call_got g 2; word g A.brk;
  emit g (A.Label "bad");
  word g (A.movz ~rd:0 ~imm:64 ~shift:0);
  call_got g 2; word g A.brk;
  (* functions: arguments sit above the frame, then the caller's result area *)
  List.iter
    (fun (f : R.func) ->
      emit g (A.Label ("f_" ^ f.R.fname));
      word g A.stp_fp_lr_push; word g A.mov_fp_sp;
      g.depth <- 0;
      let sizes = List.map (fun (a : R.field) -> cells d a.R.ty) f.R.args in
      let total_cells = List.fold_left ( + ) 0 sizes in
      (* argument i sits above all later arguments *)
      let env =
        let rec go = function
          | [], _ -> []
          | (a : R.field) :: rest, _ :: cs ->
              let after = List.fold_left ( + ) 0 cs in
              (a.R.name, { bty = a.R.ty; boff = 16 + (16 * after) }) :: go (rest, cs)
          | _ -> []
        in
        go (f.R.args, sizes)
      in
      gen_expr g d env f.R.returns f.R.body;
      copy g ~src:(top_base g) ~dst:(16 + (16 * total_cells)) ~n:(words d f.R.returns);
      word g A.mov_sp_fp; word g A.ldp_fp_lr_pop; word g A.ret)
    funcs;
  let program = A.assemble (List.rev g.items) in
  if 4 * Array.length program > max_program_bytes then fail P.Bound_exceeded;
  (program, g.got_sites)

let admit ~entry ir =
  let d = R.load_domain ir in
  if not (String.equal d.R.dname entry) then fail P.Name_invalid;
  if d.R.ports <> [] || d.R.codecs <> [] then fail P.Unsupported_construct;
  List.iter
    (function
      | R.Newtype (_, R.U64) | R.Record _ | R.Enum _ -> ()
      | R.Constant (_, R.U64, R.CU64 _) -> ()
      | _ -> fail P.Unsupported_construct)
    d.R.decls;
  if List.length d.R.funcs > max_functions then fail P.Bound_exceeded;
  List.iter
    (fun (f : R.func) ->
      if f.R.owner <> None then fail P.Unsupported_construct;
      if List.length f.R.args > max_arguments then fail P.Bound_exceeded)
    d.R.funcs;
  (* admission is compilation: whatever cannot be compiled is refused, never dropped *)
  ignore (compile d);
  d

let lineage ~object_sha ~fsm_digest = "RUNEDN01" ^ object_sha ^ fsm_digest

(* GOT slot of each load site is fixed by the instruction itself (ldr offset), so the
   image builder only needs the adrp indices. *)
let image ~domain ~object_sha ~fsm_digest =
  let program, sites = compile domain in
  let adrps = List.sort compare (List.map fst sites) in
  Native_machine_image.build ~identity ~program ~got_adrps:adrps ~table_patch:None
    ~const:(lineage ~object_sha ~fsm_digest)

(* ---- the Weave route: a neutral object holding the admitted canonical IR ---- *)

(* sha256 of fsm/rune-weave-domain-native-v1.machine.rune and of
   fsm/rune-engrave-domain-native-v1.machine.rune; tests recompute both. *)
let profile_digest_hex =
  "3ec7998c783ff2686c4a64ea8b47258bd2109eebe90086a394906533e0c0305a"
let engrave_digest_hex =
  "d3294f778976252868dd861a48ff796a541541c48b0ea60701ff0bbc97d75b98"
let profile_digest = Weave_core.digest_of_hex profile_digest_hex
let engrave_digest = Weave_core.digest_of_hex engrave_digest_hex

let encode_object ~entry ~ir =
  let b = Buffer.create (256 + String.length ir) in
  Buffer.add_string b Weave_core.object_magic;
  Weave_core.add_u16 b 1; Weave_core.add_identifier b "rune";
  Weave_core.add_u16 b 1; Weave_core.add_identifier b profile_id;
  Weave_core.add_u16 b profile_version; Buffer.add_string b profile_digest;
  Weave_core.add_identifier b payload_kind; Weave_core.add_u16 b 1;
  Weave_core.add_identifier b entry;
  Weave_core.add_u32 b (Int32.of_int (String.length ir));
  Buffer.add_string b (Weave_core.digest ir);
  Buffer.add_string b ir;
  Buffer.contents b

(* Inspection admits the payload again, so an object that could not have been woven
   never reaches Engrave. Returns (domain, ir). *)
let inspect_object bytes =
  let length = String.length bytes in
  let ( let* ) r f = match r with Ok v -> f v | Error o -> Error o in
  let identifier offset =
    if offset + 2 > length then Error ()
    else
      let size = Weave_core.get_u16 bytes offset in
      if size < 1 || size > 64 || offset + 2 + size > length then Error ()
      else
        let v = String.sub bytes (offset + 2) size in
        if Machine_kernel.legal_identifier v then Ok (v, offset + 2 + size) else Error ()
  in
  if length > max_object || length < 10 then Error 2
  else if String.sub bytes 0 8 <> Weave_core.object_magic || Weave_core.get_u16 bytes 8 <> 1
  then Error 2
  else
    let* language, offset = Result.map_error (fun () -> 3) (identifier 10) in
    if language <> "rune" || offset + 2 > length || Weave_core.get_u16 bytes offset <> 1 then Error 3
    else
      let* profile, offset = Result.map_error (fun () -> 4) (identifier (offset + 2)) in
      if profile <> profile_id || offset + 34 > length
         || Weave_core.get_u16 bytes offset <> profile_version
      then Error 4
      else if String.sub bytes (offset + 2) 32 <> profile_digest then Error 9
      else
        let* kind, offset = Result.map_error (fun () -> 5) (identifier (offset + 34)) in
        if kind <> payload_kind || offset + 2 > length || Weave_core.get_u16 bytes offset <> 1
        then Error 5
        else
          let* entry, offset = Result.map_error (fun () -> 8) (identifier (offset + 2)) in
          if offset + 4 + 32 > length then Error 14
          else
            let size =
              Int64.to_int (Int64.logand (Int64.of_int32 (Weave_core.get_u32 bytes offset)) 0xffffffffL)
            in
            let start = offset + 36 in
            if size > Weave_core.max_input then Error 10
            else if start + size <> length then Error 14
            else
              let ir = String.sub bytes start size in
              if String.sub bytes (offset + 4) 32 <> Weave_core.digest ir then Error 14
              else if Weave_core.canonical_typed_ir ir <> Ok () then Error 6
              else
                (match admit ~entry ir with
                 | domain -> Ok (domain, ir)
                 | exception P.Refuse reason -> Error (ordinal_of reason))

let execute arguments =
  try
    let tool = Weave_core.tool_context (Weave_core.executable_digest ()) in
    let context =
      ref (match tool with Ok c | Error (c, _) -> { c with Weave_core.profile = profile_digest })
    in
    let refuse ordinal = Weave_core.settle !context ~result:1 ~ordinal ~status:2 ~stdout_bytes:"" in
    (match tool with Ok _ -> () | Error (_, ordinal) -> refuse ordinal);
    match arguments with
    | [ "--profile"; profile; "--entry"; entry; "-o"; destination; input ]
      when profile = profile_id && destination <> "" && destination <> "-"
           && String.length destination <= Weave_core.max_path ->
        Observation.advance "profile-resolved";
        if Weave_core.preflight_destination destination <> Ok () then refuse 1;
        if not (Machine_kernel.legal_identifier entry) then refuse 8;
        let ir =
          match Weave_core.read_file ~maximum:Weave_core.max_input input with
          | Ok bytes -> bytes
          | Error `Bound -> refuse 10
          | exception _ -> refuse 1
        in
        if Weave_core.canonical_typed_ir ir <> Ok () then refuse 6;
        let ir_sha = Weave_core.digest ir in
        context := { !context with Weave_core.typed_ir = ir_sha; payload = ir_sha };
        Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex ir_sha);
        (match R.load_domain ir with
         | exception P.Refuse reason -> refuse (ordinal_of reason)
         | d -> if not (String.equal d.R.dname entry) then refuse 7);
        (match admit ~entry ir with
         | exception P.Refuse reason -> refuse (ordinal_of reason)
         | d ->
             Observation.advance "domain-admitted";
             Observation.use ~name:"functions" ~used:(List.length d.R.funcs) ~maximum:max_functions;
             (* admission includes code generation, so a program that cannot be
                compiled never becomes an object *)
             (try ignore (compile d) with P.Refuse reason -> refuse (ordinal_of reason)));
        let bytes = encode_object ~entry ~ir in
        if String.length bytes > max_object then refuse 10;
        (match inspect_object bytes with Ok _ -> () | Error ordinal -> refuse ordinal);
        let work, memory =
          match
            Weave_core.classify_resources
              ~typed_ir_length:(Int64.of_int (String.length ir))
              ~payload_length:(Int64.of_int (String.length ir))
              ~object_length:(Int64.of_int (String.length bytes))
          with
          | Ok values -> values
          | Error ordinal -> refuse ordinal
        in
        context :=
          { !context with Weave_core.fabric = Weave_core.digest bytes; work_used = work;
                          memory_used = memory };
        Observation.advance "object-emitted";
        (try Weave_core.atomic_publish destination bytes with _ -> refuse 1);
        Observation.advance "object-settled";
        Weave_core.settle !context ~result:0 ~ordinal:0 ~status:0 ~stdout_bytes:""
    | [ "--profile"; profile; _; _; _; _; _ ] when profile <> profile_id -> refuse 4
    | _ -> refuse 1
  with Weave_core.Settled result -> result
