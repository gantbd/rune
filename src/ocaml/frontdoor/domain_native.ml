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
  | R.BSeq (t, _) ->
      (* items are scalars, one word each, so a block is [len][item]... *)
      (match t with
       | R.U8 | R.U16 | R.U32 | R.U64 | R.Bool -> 1
       | R.Named n when R.find_newtype d n = Some R.U64 -> 1
       | _ -> fail P.Unsupported_construct)
  | R.Option t -> 1 + words_in d seen t
  | R.Result (a, b) -> 1 + max (words_in d seen a) (words_in d seen b)
  | R.Pair (a, b) -> words_in d seen a + words_in d seen b
  | _ -> fail P.Unsupported_construct

let words d ty = words_in d [] ty
let cells d ty = (words d ty + 1) / 2

(* A value that owns a block in the arena: reading it again must not alias it. *)
let rec noncopy d = function
  | R.BSeq _ -> true
  | R.Option t -> noncopy d t
  | R.Result (a, b) | R.Pair (a, b) -> noncopy d a || noncopy d b
  | R.Named n ->
      (match (R.find_record d n, R.find_enum d n) with
       | Some fs, _ -> List.exists (fun (f : R.field) -> noncopy d f.R.ty) fs
       | None, Some vs -> List.exists (fun (_, t) -> match t with Some t -> noncopy d t | None -> false) vs
       | _ -> false)
  | _ -> false

(* The words a sequence takes on the wire: its length, then a fixed capacity of items. *)
let req_words d ty = match ty with R.BSeq (t, n) -> 1 + (n * words d t) | _ -> words d ty
let block_bytes n = 8 * (1 + n)

(* ---- last use of each variable: a read of a non-Copy variable moves when nothing reads it
   afterwards and clones otherwise, which is the Rust projection's own value semantics ---- *)

module S = Set.Make (String)

let rec free_vars e =
  match e with
  | R.Arg n -> S.singleton n
  | R.Bool_ _ | R.U64_ _ | R.Int_ _ | R.Constant_ _ | R.None_ | R.Empty -> S.empty
  | R.Variant (_, _, None) -> S.empty
  | R.Variant (_, _, Some x) | R.Newtype_ (_, x) | R.Not x | R.Some_ x | R.Ok_ x | R.Err_ x
  | R.Bitnot x | R.Shift (_, x, _) | R.Cast (_, x) | R.Get (x, _) | R.First x | R.Second x | R.Len x -> free_vars x
  | R.Eq (a, b) | R.Order (_, a, b) | R.Checked (_, a, b) | R.Arith (_, a, b) | R.Bitop (_, a, b)
  | R.Pair_ (a, b) | R.Seq_push (a, b) | R.Seq_get (a, b) | R.Contains (a, b) | R.Set_insert (a, b)
  | R.Set_remove (a, b) | R.Map_get (a, b) | R.Map_remove (a, b) -> S.union (free_vars a) (free_vars b)
  | R.Map_insert (a, b, c) | R.If (a, b, c) -> S.union (free_vars a) (S.union (free_vars b) (free_vars c))
  | R.And es | R.Or es | R.Call (_, es) -> List.fold_left (fun a x -> S.union a (free_vars x)) S.empty es
  | R.Construct (_, fs) -> List.fold_left (fun a (_, x) -> S.union a (free_vars x)) S.empty fs
  | R.Let (n, v, b) -> S.union (free_vars v) (S.remove n (free_vars b))
  | R.Match (sc, cases) ->
      List.fold_left
        (fun a (_, binder, body) ->
          let fv = free_vars body in
          S.union a (match binder with Some n -> S.remove n fv | None -> fv))
        (free_vars sc) cases
  | R.Fold (c, acc, init, item, body) ->
      S.union (free_vars c) (S.union (free_vars init) (S.remove acc (S.remove item (free_vars body))))
  | R.Call_method (_, _, es) | R.Request (_, _, es) -> List.fold_left (fun a x -> S.union a (free_vars x)) S.empty es

(* [back e live] is the set live before [e] given the set live after it, and records in
   [lasts] every variable read that nothing reads afterwards. *)
let rec back lasts e live =
  let b = back lasts in
  match e with
  | R.Arg n -> if not (S.mem n live) then lasts := e :: !lasts; S.add n live
  | R.Bool_ _ | R.U64_ _ | R.Int_ _ | R.Constant_ _ | R.None_ | R.Empty | R.Variant (_, _, None) -> live
  | R.Variant (_, _, Some x) | R.Newtype_ (_, x) | R.Not x | R.Some_ x | R.Ok_ x | R.Err_ x
  | R.Bitnot x | R.Shift (_, x, _) | R.Cast (_, x) | R.Get (x, _) | R.First x | R.Second x | R.Len x -> b x live
  | R.Eq (x, y) | R.Order (_, x, y) | R.Checked (_, x, y) | R.Arith (_, x, y) | R.Bitop (_, x, y)
  | R.Pair_ (x, y) | R.Seq_push (x, y) | R.Seq_get (x, y) | R.Contains (x, y) | R.Set_insert (x, y)
  | R.Set_remove (x, y) | R.Map_get (x, y) | R.Map_remove (x, y) -> b x (b y live)
  | R.Map_insert (x, y, z) -> b x (b y (b z live))
  | R.And es | R.Or es | R.Call (_, es) | R.Call_method (_, _, es) | R.Request (_, _, es) ->
      List.fold_right (fun x l -> b x l) es live
  | R.Construct (_, fs) -> List.fold_right (fun (_, x) l -> b x l) fs live
  | R.If (c, y, n) -> b c (S.union (b y live) (b n live))
  | R.Let (name, v, body) -> b v (S.remove name (b body live))
  | R.Match (sc, cases) ->
      let after =
        List.fold_left
          (fun a (_, binder, body) ->
            let l = b body live in
            S.union a (match binder with Some n -> S.remove n l | None -> l))
          S.empty cases
      in
      b sc after
  | R.Fold (c, acc, init, item, body) ->
      (* the body runs again and again: whatever it reads from outside stays live inside it *)
      let outer = S.remove acc (S.remove item (free_vars body)) in
      let kept = S.union live outer in
      ignore (b body kept);
      b c (b init kept)

let last_uses body =
  let lasts = ref [] in
  ignore (back lasts body S.empty);
  !lasts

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

let lasts : R.expr list ref = ref []
let is_last e = List.memq e !lasts

(* the frame offset and type of a place: a variable, or a field of a place *)
let rec place_of d env e =
  match e with
  | R.Arg n -> (match List.assoc_opt n env with Some b -> Some (b.boff, b.bty) | None -> None)
  | R.Get (x, f) ->
      (match place_of d env x with
       | Some (off, R.Named r) when R.find_record d r <> None ->
           let o, fty = field_offset d r f in Some (off + (8 * o), fty)
       | _ -> None)
  | _ -> None

let rec place_root e = match e with R.Arg _ -> Some e | R.Get (x, _) -> place_root x | _ -> None
let root_last e = match place_root e with Some r -> is_last r | None -> false

(* Give a freshly copied value of a non-Copy type its own blocks. Static recursion over
   the type; every sequence leaf is cloned by the runtime. *)
let rec clone_leaves g d ty ~base =
  let guarded tag f =
    let l = fresh g in
    frame_addr g 2 base; word g (A.ldr_off ~rt:0 ~rn:2 ~imm:0);
    word g (A.cmp_imm ~rn:0 ~imm:tag); emit g (A.Bcond (A.ne, l));
    f (); emit g (A.Label l)
  in
  match ty with
  | R.BSeq (_, n) ->
      frame_addr g 3 base; word g (A.ldr_off ~rt:0 ~rn:3 ~imm:0);
      load_imm g 1 (Int64.of_int (block_bytes n)); word g (A.movz ~rd:2 ~imm:1 ~shift:0);
      emit g (A.Bl "seq_clone");
      frame_addr g 3 base; word g (A.str_off ~rt:0 ~rn:3 ~imm:0)
  | R.Pair (a, b) ->
      clone_leaves g d a ~base; clone_leaves g d b ~base:(base + (8 * words d a))
  | R.Option t -> if noncopy d t then guarded 1 (fun () -> clone_leaves g d t ~base:(base + 8))
  | R.Result (a, b) ->
      if noncopy d a then guarded 0 (fun () -> clone_leaves g d a ~base:(base + 8));
      if noncopy d b then guarded 1 (fun () -> clone_leaves g d b ~base:(base + 8))
  | R.Named n ->
      (match (R.find_record d n, R.find_enum d n) with
       | Some fields, _ ->
           let off = ref base in
           List.iter
             (fun (f : R.field) ->
               if noncopy d f.R.ty then clone_leaves g d f.R.ty ~base:!off;
               off := !off + (8 * words d f.R.ty))
             fields
       | None, Some variants ->
           List.iteri
             (fun i (_, payload) ->
               match payload with
               | Some t when noncopy d t -> guarded i (fun () -> clone_leaves g d t ~base:(base + 8))
               | _ -> ())
             variants
       | _ -> ())
  | _ -> ()

let rec gen_expr g d env ty e =
  let sub = gen_expr g d env in
  match e with
  | R.Arg n ->
      let b = List.assoc n env in
      let base = reserve g (cells d b.bty) in
      copy g ~src:b.boff ~dst:base ~n:(words d b.bty);
      if noncopy d b.bty && not (is_last e) then clone_leaves g d b.bty ~base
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
  | R.Get (x, f) when place_of d env x <> None ->
      (match place_of d env x with
       | Some (off, R.Named r) ->
           let o, fty = field_offset d r f in
           let base = reserve g (cells d fty) in
           copy g ~src:(off + (8 * o)) ~dst:base ~n:(words d fty);
           if noncopy d fty && not (root_last x) then clone_leaves g d fty ~base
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
  | R.Empty ->
      (match ty with
       | R.BSeq (_, n) ->
           load_imm g 0 (Int64.of_int (block_bytes n)); emit g (A.Bl "arena_alloc"); push_x0 g
       | _ -> fail P.Unsupported_construct)
  | R.Len c ->
      borrow g d env c;
      word g (A.ldr_off ~rt:0 ~rn:0 ~imm:0); push_x0 g
  | R.Seq_push (c, v) ->
      (match ty with
       | R.Option (R.BSeq (it, n) as st) ->
           sub st c; sub it v; pop2 g;
           let l_full = fresh g and l_done = fresh g in
           word g (A.ldr_off ~rt:3 ~rn:0 ~imm:0);
           load_imm g 4 (Int64.of_int n); word g (A.cmp_reg ~rn:3 ~rm:4); emit g (A.Bcond (A.hs, l_full));
           word g (A.add_reg_lsl ~rd:5 ~rn:0 ~rm:3 ~amount:3); word g (A.str_off ~rt:2 ~rn:5 ~imm:8);
           word g (A.add_imm ~rd:3 ~rn:3 ~imm:1); word g (A.str_off ~rt:3 ~rn:0 ~imm:0);
           word g (A.movz ~rd:1 ~imm:1 ~shift:0); emit g (A.B l_done);
           emit g (A.Label l_full);
           word g (A.movz ~rd:1 ~imm:0 ~shift:0); word g (A.movz ~rd:0 ~imm:0 ~shift:0);
           emit g (A.Label l_done);
           let base = reserve g 1 in
           frame_addr g 3 base; word g (A.str_off ~rt:1 ~rn:3 ~imm:0); word g (A.str_off ~rt:0 ~rn:3 ~imm:8)
       | _ -> fail P.Unsupported_construct)
  | R.Seq_get (c, i) ->
      (match place_of d env c with
       | Some (off, _) ->
           sub R.U64 i; word g (A.ldr_off ~rt:2 ~rn:31 ~imm:0); release g 1;
           frame_addr g 3 off; word g (A.ldr_off ~rt:0 ~rn:3 ~imm:0)
       | None ->
           sub (R.infer d (env_types env) c) c; sub R.U64 i; pop2 g);
      let l_none = fresh g and l_done = fresh g in
      word g (A.ldr_off ~rt:3 ~rn:0 ~imm:0); word g (A.cmp_reg ~rn:2 ~rm:3); emit g (A.Bcond (A.hs, l_none));
      word g (A.add_reg_lsl ~rd:4 ~rn:0 ~rm:2 ~amount:3); word g (A.ldr_off ~rt:5 ~rn:4 ~imm:8);
      word g (A.movz ~rd:1 ~imm:1 ~shift:0); emit g (A.B l_done);
      emit g (A.Label l_none);
      word g (A.movz ~rd:1 ~imm:0 ~shift:0); word g (A.movz ~rd:5 ~imm:0 ~shift:0);
      emit g (A.Label l_done);
      let base = reserve g 1 in
      frame_addr g 3 base; word g (A.str_off ~rt:1 ~rn:3 ~imm:0); word g (A.str_off ~rt:5 ~rn:3 ~imm:8)
  | R.Fold (c, acc, init, item, body) ->
      let item_ty = match R.infer d (env_types env) c with R.BSeq (t, _) -> t | _ -> fail P.Unsupported_construct in
      borrow g d env c;
      let lf = reserve g 1 in
      frame_addr g 3 lf; word g (A.str_off ~rt:0 ~rn:3 ~imm:0); word g (A.str_off ~rt:31 ~rn:3 ~imm:8);
      sub ty init;
      let abase = top_base g in
      let l_loop = fresh g and l_done = fresh g in
      emit g (A.Label l_loop);
      frame_addr g 3 lf;
      word g (A.ldr_off ~rt:4 ~rn:3 ~imm:0); word g (A.ldr_off ~rt:5 ~rn:3 ~imm:8);
      word g (A.ldr_off ~rt:6 ~rn:4 ~imm:0); word g (A.cmp_reg ~rn:5 ~rm:6); emit g (A.Bcond (A.hs, l_done));
      let ibase = reserve g (cells d item_ty) in
      word g (A.add_reg_lsl ~rd:7 ~rn:4 ~rm:5 ~amount:3); word g (A.ldr_off ~rt:7 ~rn:7 ~imm:8);
      frame_addr g 3 ibase; word g (A.str_off ~rt:7 ~rn:3 ~imm:0);
      let env' = (acc, { bty = ty; boff = abase }) :: (item, { bty = item_ty; boff = ibase }) :: env in
      gen_expr g d env' ty body;
      copy g ~src:(top_base g) ~dst:abase ~n:(words d ty);
      release g (cells d ty); release g (cells d item_ty);
      frame_addr g 3 lf; word g (A.ldr_off ~rt:5 ~rn:3 ~imm:8); word g (A.add_imm ~rd:5 ~rn:5 ~imm:1);
      word g (A.str_off ~rt:5 ~rn:3 ~imm:8); emit g (A.B l_loop);
      emit g (A.Label l_done);
      slide g d ~below:1 ~ty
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

(* Leave the pointer of a sequence in x0 without cloning it: a place is read where it
   lives, anything else is evaluated (a fresh value) and read from the stack. *)
and borrow g d env c =
  match place_of d env c with
  | Some (off, _) -> frame_addr g 3 off; word g (A.ldr_off ~rt:0 ~rn:3 ~imm:0)
  | None ->
      gen_expr g d env (R.infer d (env_types env) c) c;
      word g (A.ldr_off ~rt:0 ~rn:31 ~imm:0); release g 1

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

let max_words = 1 lsl 20
let arena_bytes = 1 lsl 28

(* Validate a request value in place so the program only sees canonical values:
   booleans are 0 or 1, tags are in range, and every unused payload word is zero. *)
let rec validate g d ty ~off =
  match ty with
  | R.U64 | R.BSeq _ -> ()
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
   output. Memory is one anonymous mapping taken at start: the request and reply buffers
   come first, and values that are not words (sequences) are allocated after them by a
   bump pointer that never frees. Running out is the deterministic exit 66. Registers:
   x19 request length, x20 function index, x21 bump pointer, x22 arena end, x23 request,
   x24 reply, x25 and x26 the write loop. *)
let compile d =
  let g = { items = []; pos = 0; depth = 0; labels = 0; got_sites = [] } in
  let funcs = d.R.funcs in
  let total_words (f : R.func) =
    List.fold_left (fun a (x : R.field) -> a + req_words d x.R.ty) 0 f.R.args
  in
  let reply_words (f : R.func) =
    match f.R.returns with
    | R.Option (R.BSeq _ as t) -> 1 + req_words d t
    | t -> req_words d t
  in
  (* a sequence crosses the wire only whole and on its own: as an argument, or as a result or an
     optional result; inside, it may be anywhere a value may be *)
  List.iter
    (fun (f : R.func) ->
      List.iter
        (fun (a : R.field) ->
          match a.R.ty with
          | R.BSeq _ -> ()
          | t -> if noncopy d t then fail P.Unsupported_construct)
        f.R.args;
      (match f.R.returns with
       | R.BSeq _ | R.Option (R.BSeq _) -> ()
       | t -> if noncopy d t then fail P.Unsupported_construct);
      if total_words f > max_words || reply_words f > max_words then fail P.Bound_exceeded)
    funcs;
  let max_request = List.fold_left (fun a f -> max a (total_words f)) 0 funcs in
  let max_reply = List.fold_left (fun a f -> max a (reply_words f)) 0 funcs in
  let request_bytes = ((8 * (max_request + 2)) + 8 + 15) / 16 * 16 in
  let reply_bytes = ((8 * max_reply) + 16 + 15) / 16 * 16 in
  if request_bytes + reply_bytes >= arena_bytes / 2 then fail P.Bound_exceeded;
  let cmp_big g rn value =
    if value <= 4095 then word g (A.cmp_imm ~rn ~imm:value)
    else (load_imm g 4 (Int64.of_int value); word g (A.cmp_reg ~rn ~rm:4))
  in
  (* the address of byte [off] of the request, in x2 *)
  let request_addr g off =
    if off <= 4095 then word g (A.add_imm ~rd:2 ~rn:23 ~imm:off)
    else (load_imm g 2 (Int64.of_int off); word g (A.add_reg_lsl ~rd:2 ~rn:23 ~rm:2 ~amount:0))
  in
  word g A.stp_fp_lr_push; word g A.mov_fp_sp;
  (* the arena: one anonymous private read write mapping *)
  word g (A.movz ~rd:0 ~imm:0 ~shift:0); load_imm g 1 (Int64.of_int arena_bytes);
  word g (A.movz ~rd:2 ~imm:3 ~shift:0); load_imm g 3 0x1002L; word g (A.mvn ~rd:4 ~rm:31);
  word g (A.movz ~rd:5 ~imm:0 ~shift:0);
  call_got g 3;
  word g (A.mvn ~rd:4 ~rm:31); word g (A.cmp_reg ~rn:0 ~rm:4); emit g (A.Bcond (A.eq, "arena_fail"));
  word g (A.mov ~rd:21 ~rm:0);
  load_imm g 1 (Int64.of_int arena_bytes); word g (A.add_reg_lsl ~rd:22 ~rn:21 ~rm:1 ~amount:0);
  word g (A.mov ~rd:23 ~rm:21); load_imm g 1 (Int64.of_int request_bytes);
  word g (A.add_reg_lsl ~rd:21 ~rn:21 ~rm:1 ~amount:0);
  word g (A.mov ~rd:24 ~rm:21); load_imm g 1 (Int64.of_int reply_bytes);
  word g (A.add_reg_lsl ~rd:21 ~rn:21 ~rm:1 ~amount:0);
  (* read the whole request: until end of input; a full buffer is an oversize request *)
  word g (A.movz ~rd:19 ~imm:0 ~shift:0);
  emit g (A.Label "read_more");
  load_imm g 2 (Int64.of_int request_bytes); word g (A.sub_reg ~rd:2 ~rn:2 ~rm:19);
  emit g (A.Cbz (2, "bad"));
  word g (A.movz ~rd:0 ~imm:0 ~shift:0); word g (A.add_reg_lsl ~rd:1 ~rn:23 ~rm:19 ~amount:0);
  call_got g 0;
  word g (A.cmp_imm ~rn:0 ~imm:0); emit g (A.Bcond (A.le, "read_done"));
  word g (A.add_reg_lsl ~rd:19 ~rn:19 ~rm:0 ~amount:0); emit g (A.B "read_more");
  emit g (A.Label "read_done");
  word g (A.cmp_imm ~rn:19 ~imm:2); emit g (A.Bcond (A.lo, "bad"));
  word g (A.ldurb ~rt:0 ~rn:23 ~imm:0); word g (A.ldurb ~rt:1 ~rn:23 ~imm:1);
  word g (A.orr_lsl ~rd:20 ~rn:1 ~rm:0 ~amount:8);
  List.iteri
    (fun i (f : R.func) ->
      emit g (A.Label (Printf.sprintf "d%d" i));
      let next = Printf.sprintf "d%d" (i + 1) in
      word g (A.cmp_imm ~rn:20 ~imm:i); emit g (A.Bcond (A.ne, next));
      cmp_big g 19 (2 + (8 * total_words f)); emit g (A.Bcond (A.ne, "bad"));
      g.depth <- 0;
      let result_base = reserve g (cells d f.R.returns) in
      let consumed = ref 0 in
      List.iter
        (fun (a : R.field) ->
          match a.R.ty with
          | R.BSeq (it, n) ->
              let base = reserve g 1 in
              request_addr g (2 + (8 * !consumed));
              word g (A.mov ~rd:0 ~rm:2); load_imm g 1 (Int64.of_int n);
              load_imm g 3 (match it with R.Bool -> 1L | R.U8 -> 255L | R.U16 -> 65535L | R.U32 -> 4294967295L | _ -> -1L);
              emit g (A.Bl "seq_load");
              frame_addr g 3 base; word g (A.str_off ~rt:0 ~rn:3 ~imm:0);
              consumed := !consumed + req_words d a.R.ty
          | _ ->
              let w = words d a.R.ty in
              let base = reserve g (cells d a.R.ty) in
              for k = 0 to w - 1 do
                request_addr g (2 + (8 * (!consumed + k)));
                word g (A.ldr_off ~rt:0 ~rn:2 ~imm:0);
                word g (A.rev ~rd:0 ~rn:0);
                frame_addr g 3 (base + (8 * k)); word g (A.str_off ~rt:0 ~rn:3 ~imm:0)
              done;
              consumed := !consumed + w;
              validate g d a.R.ty ~off:base)
        f.R.args;
      emit g (A.Bl ("f_" ^ f.R.fname));
      let wr = reply_words f in
      (match f.R.returns with
       | R.BSeq (_, n) ->
           frame_addr g 3 result_base; word g (A.ldr_off ~rt:0 ~rn:3 ~imm:0);
           word g (A.mov ~rd:1 ~rm:24); load_imm g 2 (Int64.of_int n); emit g (A.Bl "seq_store")
       | R.Option (R.BSeq (_, n)) ->
           frame_addr g 3 result_base;
           word g (A.ldr_off ~rt:4 ~rn:3 ~imm:0); word g (A.rev ~rd:4 ~rn:4); word g (A.str_off ~rt:4 ~rn:24 ~imm:0);
           word g (A.ldr_off ~rt:0 ~rn:3 ~imm:8);
           word g (A.add_imm ~rd:1 ~rn:24 ~imm:8); load_imm g 2 (Int64.of_int n); emit g (A.Bl "seq_store")
       | _ ->
           for k = 0 to wr - 1 do
             frame_addr g 3 (result_base + (8 * k)); word g (A.ldr_off ~rt:0 ~rn:3 ~imm:0);
             word g (A.rev ~rd:0 ~rn:0);
             if 8 * k <= 32760 then word g (A.str_off ~rt:0 ~rn:24 ~imm:(8 * k))
             else (load_imm g 2 (Int64.of_int (8 * k)); word g (A.add_reg_lsl ~rd:2 ~rn:24 ~rm:2 ~amount:0);
                   word g (A.str_off ~rt:0 ~rn:2 ~imm:0))
           done);
      load_imm g 25 (Int64.of_int (8 * wr));
      emit g (A.B "reply"))
    funcs;
  emit g (A.Label (Printf.sprintf "d%d" (List.length funcs)));
  emit g (A.B "bad");
  (* reply: write x25 bytes from the reply buffer, looping over short writes *)
  emit g (A.Label "reply");
  word g (A.movz ~rd:26 ~imm:0 ~shift:0);
  emit g (A.Label "write_more");
  emit g (A.Cbz (25, "write_done"));
  word g (A.movz ~rd:0 ~imm:1 ~shift:0); word g (A.add_reg_lsl ~rd:1 ~rn:24 ~rm:26 ~amount:0);
  word g (A.mov ~rd:2 ~rm:25);
  call_got g 1;
  word g (A.cmp_imm ~rn:0 ~imm:0); emit g (A.Bcond (A.le, "write_failed"));
  word g (A.add_reg_lsl ~rd:26 ~rn:26 ~rm:0 ~amount:0); word g (A.sub_reg ~rd:25 ~rn:25 ~rm:0);
  emit g (A.B "write_more");
  emit g (A.Label "write_done");
  word g (A.movz ~rd:0 ~imm:0 ~shift:0);
  call_got g 2; word g A.brk;
  emit g (A.Label "write_failed");
  word g (A.movz ~rd:0 ~imm:65 ~shift:0);
  call_got g 2; word g A.brk;
  emit g (A.Label "arena_fail");
  word g (A.movz ~rd:0 ~imm:66 ~shift:0);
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
      lasts := last_uses f.R.body;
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
  (* runtime. arena_alloc: x0 bytes -> x0 block (zeroed: the mapping is fresh and never reused). *)
  emit g (A.Label "arena_alloc");
  word g (A.add_reg_lsl ~rd:15 ~rn:21 ~rm:0 ~amount:0); word g (A.cmp_reg ~rn:15 ~rm:22);
  emit g (A.Bcond (A.hi, "arena_fail"));
  word g (A.mov ~rd:0 ~rm:21); word g (A.mov ~rd:21 ~rm:15); word g A.ret;
  (* seq_clone: x0 source block, x1 block bytes -> x0 a copy of the used part (len, items) *)
  emit g (A.Label "seq_clone");
  word g (A.stp_push ~rt:30 ~rt2:31);
  word g (A.mov ~rd:4 ~rm:0); word g (A.mov ~rd:0 ~rm:1); emit g (A.Bl "arena_alloc");
  word g (A.ldr_off ~rt:5 ~rn:4 ~imm:0); word g (A.add_imm ~rd:6 ~rn:5 ~imm:1); word g (A.movz ~rd:7 ~imm:0 ~shift:0);
  emit g (A.Label "sc_loop");
  word g (A.cmp_reg ~rn:7 ~rm:6); emit g (A.Bcond (A.hs, "sc_done"));
  word g (A.add_reg_lsl ~rd:8 ~rn:4 ~rm:7 ~amount:3); word g (A.ldr_off ~rt:8 ~rn:8 ~imm:0);
  word g (A.add_reg_lsl ~rd:10 ~rn:0 ~rm:7 ~amount:3); word g (A.str_off ~rt:8 ~rn:10 ~imm:0);
  word g (A.add_imm ~rd:7 ~rn:7 ~imm:1); emit g (A.B "sc_loop");
  emit g (A.Label "sc_done");
  word g (A.ldp_pop ~rt:30 ~rt2:31); word g A.ret;
  (* seq_load: x0 request address, x1 capacity, x3 largest item -> x0 a block holding the
     length and the items; a length over the capacity, an item over its maximum, or a
     nonzero padding word is a malformed request *)
  emit g (A.Label "seq_load");
  word g (A.stp_push ~rt:30 ~rt2:31);
  word g (A.mov ~rd:4 ~rm:0); word g (A.mov ~rd:9 ~rm:1);
  word g (A.ldr_off ~rt:5 ~rn:4 ~imm:0); word g (A.rev ~rd:5 ~rn:5);
  word g (A.cmp_reg ~rn:5 ~rm:9); emit g (A.Bcond (A.hi, "bad"));
  word g (A.add_imm ~rd:0 ~rn:9 ~imm:1); word g (A.lsl_imm ~rd:0 ~rn:0 ~amount:3);
  word g (A.mov ~rd:12 ~rm:3);
  emit g (A.Bl "arena_alloc"); word g (A.mov ~rd:10 ~rm:0);
  word g (A.str_off ~rt:5 ~rn:10 ~imm:0); word g (A.movz ~rd:7 ~imm:0 ~shift:0);
  emit g (A.Label "sl_copy");
  word g (A.cmp_reg ~rn:7 ~rm:5); emit g (A.Bcond (A.hs, "sl_pad"));
  word g (A.add_reg_lsl ~rd:8 ~rn:4 ~rm:7 ~amount:3); word g (A.ldr_off ~rt:8 ~rn:8 ~imm:8); word g (A.rev ~rd:8 ~rn:8);
  word g (A.cmp_reg ~rn:8 ~rm:12); emit g (A.Bcond (A.hi, "bad"));
  word g (A.add_reg_lsl ~rd:11 ~rn:10 ~rm:7 ~amount:3); word g (A.str_off ~rt:8 ~rn:11 ~imm:8);
  word g (A.add_imm ~rd:7 ~rn:7 ~imm:1); emit g (A.B "sl_copy");
  emit g (A.Label "sl_pad");
  word g (A.cmp_reg ~rn:7 ~rm:9); emit g (A.Bcond (A.hs, "sl_done"));
  word g (A.add_reg_lsl ~rd:8 ~rn:4 ~rm:7 ~amount:3); word g (A.ldr_off ~rt:8 ~rn:8 ~imm:8);
  emit g (A.Cbnz (8, "bad")); word g (A.add_imm ~rd:7 ~rn:7 ~imm:1); emit g (A.B "sl_pad");
  emit g (A.Label "sl_done");
  word g (A.mov ~rd:0 ~rm:10); word g (A.ldp_pop ~rt:30 ~rt2:31); word g A.ret;
  (* seq_store: x0 block (or 0), x1 reply address, x2 capacity: the length, the items, then
     zero padding up to the capacity, all big endian *)
  emit g (A.Label "seq_store");
  emit g (A.Cbz (0, "ss_none"));
  word g (A.ldr_off ~rt:5 ~rn:0 ~imm:0); word g (A.rev ~rd:6 ~rn:5); word g (A.str_off ~rt:6 ~rn:1 ~imm:0);
  word g (A.movz ~rd:7 ~imm:0 ~shift:0);
  emit g (A.Label "ss_copy");
  word g (A.cmp_reg ~rn:7 ~rm:5); emit g (A.Bcond (A.hs, "ss_pad"));
  word g (A.add_reg_lsl ~rd:8 ~rn:0 ~rm:7 ~amount:3); word g (A.ldr_off ~rt:8 ~rn:8 ~imm:8); word g (A.rev ~rd:8 ~rn:8);
  word g (A.add_reg_lsl ~rd:11 ~rn:1 ~rm:7 ~amount:3); word g (A.str_off ~rt:8 ~rn:11 ~imm:8);
  word g (A.add_imm ~rd:7 ~rn:7 ~imm:1); emit g (A.B "ss_copy");
  emit g (A.Label "ss_none");
  word g (A.str_off ~rt:31 ~rn:1 ~imm:0); word g (A.movz ~rd:7 ~imm:0 ~shift:0);
  emit g (A.Label "ss_pad");
  word g (A.cmp_reg ~rn:7 ~rm:2); emit g (A.Bcond (A.hs, "ss_done"));
  word g (A.add_reg_lsl ~rd:11 ~rn:1 ~rm:7 ~amount:3); word g (A.str_off ~rt:31 ~rn:11 ~imm:8);
  word g (A.add_imm ~rd:7 ~rn:7 ~imm:1); emit g (A.B "ss_pad");
  emit g (A.Label "ss_done"); word g A.ret;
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
  Native_machine_image.build ~symbols:[ "read"; "write"; "exit"; "mmap" ] ~identity ~program
    ~got_adrps:adrps ~table_patch:None ~const:(lineage ~object_sha ~fsm_digest) ()

(* ---- the Weave route: a neutral object holding the admitted canonical IR ---- *)

(* sha256 of fsm/rune-weave-domain-native-v1.machine.rune and of
   fsm/rune-engrave-domain-native-v1.machine.rune; tests recompute both. *)
let profile_digest_hex =
  "da0f3e9798c92f535298c0ef021a3eddf58d71313386d09e1f4ed2636851d047"
let engrave_digest_hex =
  "0c3e6bfb9c0d0a4b3737b1d89ddb7e0973eb5591dc5f8157e4043b6433b27435"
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
