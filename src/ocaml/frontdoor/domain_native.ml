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
let max_slots = 30
let max_program_bytes = 47 * 1024
let max_image = 6 * 16384
let target = "aarch64-apple-darwin-domain-native-v1"
let identity = "rune.domain-native.v1"

let fail reason = P.refuse reason

let ordinal_of = function
  | P.Ir_invalid | P.Type_mismatch | P.Recursive_call | P.Subject_mismatch -> 6
  | P.Bound_exceeded -> 10
  | P.Unsupported_ir_head | P.Unsupported_construct -> 5
  | P.Name_invalid | P.Name_collision -> 8

(* ---- admission --------------------------------------------------------- *)

let newtype_of_u64 d n = R.find_newtype d n = Some R.U64

let scalar d = function
  | R.U64 | R.Bool -> true
  | R.Named n -> newtype_of_u64 d n
  | _ -> false

let value_type d = function R.Option t -> scalar d t | t -> scalar d t

let rec check_expr d env = function
  | R.Arg n -> if not (List.mem_assoc n env) then fail P.Ir_invalid
  | R.Bool_ _ | R.U64_ _ | R.None_ -> ()
  | R.Constant_ n ->
      (match R.find_constant d n with
       | Some R.U64 -> ()
       | _ -> fail P.Unsupported_construct)
  | R.Newtype_ (n, e) ->
      if not (newtype_of_u64 d n) then fail P.Unsupported_construct;
      check_expr d env e
  | R.Eq (a, b) ->
      if not (scalar d (R.infer d env a)) then fail P.Unsupported_construct;
      check_expr d env a; check_expr d env b
  | R.Order (_, a, b) | R.Checked (_, a, b) -> check_expr d env a; check_expr d env b
  | R.And es | R.Or es -> List.iter (check_expr d env) es
  | R.Not e | R.Some_ e -> check_expr d env e
  | R.If (c, y, n) -> check_expr d env c; check_expr d env y; check_expr d env n
  | R.Let (name, v, b) ->
      let t = R.infer d env v in
      if not (value_type d t) then fail P.Unsupported_construct;
      check_expr d env v; check_expr d ((name, t) :: env) b
  | R.Match (s, cases) ->
      let payload =
        match R.infer d env s with
        | R.Option t when scalar d t -> t
        | _ -> fail P.Unsupported_construct
      in
      check_expr d env s;
      let tags = List.map (fun (t, _, _) -> t) cases in
      if List.sort compare tags <> [ "None"; "Some" ] then fail P.Unsupported_construct;
      List.iter
        (fun (tag, binder, body) ->
          let env' =
            match (tag, binder) with
            | "Some", Some name -> (name, payload) :: env
            | "None", None -> env
            | _ -> fail P.Unsupported_construct
          in
          check_expr d env' body)
        cases
  | R.Call (name, args) ->
      (match R.find_function d None name with
       | Some _ -> List.iter (check_expr d env) args
       | None -> fail P.Ir_invalid)
  | _ -> fail P.Unsupported_construct

let admit ~entry ir =
  let d = R.load_domain ir in
  if not (String.equal d.R.dname entry) then fail P.Name_invalid;
  if d.R.ports <> [] || d.R.codecs <> [] then fail P.Unsupported_construct;
  List.iter
    (function
      | R.Newtype (_, R.U64) -> ()
      | R.Constant (_, R.U64, R.CU64 _) -> ()
      | _ -> fail P.Unsupported_construct)
    d.R.decls;
  if List.length d.R.funcs > max_functions then fail P.Bound_exceeded;
  List.iter
    (fun (f : R.func) ->
      if f.R.owner <> None then fail P.Unsupported_construct;
      if List.length f.R.args > max_arguments then fail P.Bound_exceeded;
      List.iter
        (fun (a : R.field) -> if not (scalar d a.R.ty) then fail P.Unsupported_construct)
        f.R.args;
      if not (value_type d f.R.returns) then fail P.Unsupported_construct;
      check_expr d (List.map (fun (a : R.field) -> (a.R.name, a.R.ty)) f.R.args) f.R.body)
    d.R.funcs;
  d

(* ---- code generation --------------------------------------------------- *)

type loc = Slot of int | Frame of int

type gen = {
  mutable items : A.item list;      (* reversed *)
  mutable pos : int;                (* instructions emitted so far *)
  mutable depth : int;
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

let push g =
  word g (A.stp_push ~rt:0 ~rt2:1);
  g.depth <- g.depth + 1;
  if g.depth > max_slots then fail P.Bound_exceeded

let pop g =
  word g (A.ldp_pop ~rt:0 ~rt2:1);
  g.depth <- g.depth - 1

let discard g =
  word g (A.add_sp ~imm:16);
  g.depth <- g.depth - 1

let offset_of = function Slot k -> -16 * (k + 1) | Frame off -> off

let call_got g slot =
  g.got_sites <- (g.pos, slot) :: g.got_sites;
  word g (A.adrp_placeholder ~rd:16);
  word g (A.ldr_got ~rt:16 ~rn:16 ~slot);
  word g (A.blr ~rn:16)

let rec gen_expr g d env e =
  let sub = gen_expr g d env in
  match e with
  | R.Arg n ->
      word g (A.ldp ~rt:0 ~rt2:1 ~rn:29 ~imm:(offset_of (List.assoc n env)))
  | R.Bool_ b -> word g (A.movz ~rd:0 ~imm:(if b then 1 else 0) ~shift:0)
  | R.U64_ v -> load_imm g 0 (u64_of v)
  | R.Constant_ n ->
      (match List.find_map (function R.Constant (m, _, R.CU64 v) when m = n -> Some v | _ -> None) d.R.decls with
       | Some v -> load_imm g 0 (u64_of v)
       | None -> fail P.Ir_invalid)
  | R.Newtype_ (_, x) -> sub x
  | R.Eq (a, b) -> binary g sub a b; word g (A.cmp_reg ~rn:0 ~rm:2); word g (A.cset ~rd:0 ~cond:A.eq)
  | R.Order (op, a, b) ->
      binary g sub a b;
      word g (A.cmp_reg ~rn:0 ~rm:2);
      let cond = match op with "<" -> A.lo | "<=" -> A.ls | ">" -> A.hi | _ -> A.hs in
      word g (A.cset ~rd:0 ~cond)
  | R.And es | R.Or es ->
      let combine = match e with R.And _ -> A.and_ | _ -> A.orr in
      (match es with
       | [] -> fail P.Ir_invalid
       | first :: rest ->
           sub first;
           List.iter
             (fun x ->
               push g; sub x;
               word g (A.mov ~rd:2 ~rm:0);
               pop g;
               word g (combine ~rd:0 ~rn:0 ~rm:2))
             rest)
  | R.Not x -> sub x; word g (A.eor_one ~rd:0 ~rn:0)
  | R.Checked (op, a, b) ->
      binary g sub a b;
      if String.equal op "checked_add" then begin
        word g (A.adds ~rd:0 ~rn:0 ~rm:2); word g (A.cset ~rd:1 ~cond:A.lo)
      end else begin
        word g (A.subs ~rd:0 ~rn:0 ~rm:2); word g (A.cset ~rd:1 ~cond:A.hs)
      end
  | R.Some_ x -> sub x; word g (A.movz ~rd:1 ~imm:1 ~shift:0)
  | R.None_ -> word g (A.movz ~rd:0 ~imm:0 ~shift:0); word g (A.movz ~rd:1 ~imm:0 ~shift:0)
  | R.If (c, y, n) ->
      let l_else = fresh g and l_end = fresh g in
      sub c;
      emit g (A.Cbz (0, l_else));
      let depth = g.depth in
      sub y; emit g (A.B l_end);
      g.depth <- depth;
      emit g (A.Label l_else); sub n;
      emit g (A.Label l_end)
  | R.Let (name, v, body) ->
      sub v; push g;
      gen_expr g d ((name, Slot (g.depth - 1)) :: env) body;
      discard g
  | R.Match (s, cases) ->
      sub s; push g;
      let slot = g.depth - 1 in
      let l_none = fresh g and l_end = fresh g in
      emit g (A.Cbz (1, l_none));
      let depth = g.depth in
      let find tag = List.find (fun (t, _, _) -> t = tag) cases in
      let _, binder, some_body = find "Some" in
      let env' = match binder with Some n -> (n, Slot slot) :: env | None -> env in
      gen_expr g d env' some_body; emit g (A.B l_end);
      g.depth <- depth;
      emit g (A.Label l_none);
      let _, _, none_body = find "None" in
      sub none_body;
      emit g (A.Label l_end);
      discard g
  | R.Call (name, args) ->
      List.iter (fun a -> sub a; push g) args;
      emit g (A.Bl ("f_" ^ name));
      word g (A.add_sp ~imm:(16 * List.length args));
      g.depth <- g.depth - List.length args
  | _ -> fail P.Unsupported_construct

and binary g sub a b =
  sub a; push g; sub b;
  word g (A.mov ~rd:2 ~rm:0);
  pop g

(* The request is u16be function index then one u64be per argument; the reply is a kind
   byte (0 scalar, 1 Some, 2 None) then a u64be value, then exit 0. A malformed request
   exits 64 with no output. *)
let compile d =
  let g = { items = []; pos = 0; depth = 0; labels = 0; got_sites = [] } in
  let funcs = d.R.funcs in
  (* main *)
  word g A.stp_fp_lr_push; word g A.mov_fp_sp; word g (A.sub_sp ~imm:96);
  word g (A.mov_w ~rd:0 ~imm:0); word g (A.sub_imm ~rd:1 ~rn:29 ~imm:96);
  word g (A.movz ~rd:2 ~imm:80 ~shift:0);
  call_got g 0;
  word g (A.mov ~rd:19 ~rm:0);
  word g (A.cmp_imm ~rn:19 ~imm:2); emit g (A.Bcond (A.lo, "bad"));
  word g (A.ldurb ~rt:0 ~rn:29 ~imm:(-96)); word g (A.ldurb ~rt:1 ~rn:29 ~imm:(-95));
  word g (A.orr_lsl ~rd:20 ~rn:1 ~rm:0 ~amount:8);
  List.iteri
    (fun i (f : R.func) ->
      emit g (A.Label (Printf.sprintf "d%d" i));
      let next = Printf.sprintf "d%d" (i + 1) in
      let argc = List.length f.R.args in
      word g (A.cmp_imm ~rn:20 ~imm:i); emit g (A.Bcond (A.ne, next));
      word g (A.cmp_imm ~rn:19 ~imm:(2 + (8 * argc))); emit g (A.Bcond (A.ne, "bad"));
      List.iteri
        (fun j (a : R.field) ->
          word g (A.ldur ~rt:0 ~rn:29 ~imm:(-96 + 2 + (8 * j)));
          word g (A.rev ~rd:0 ~rn:0);
          if a.R.ty = R.Bool then begin
            word g (A.cmp_imm ~rn:0 ~imm:1); emit g (A.Bcond (A.hi, "bad"))
          end;
          word g (A.movz ~rd:1 ~imm:0 ~shift:0);
          word g (A.stp_push ~rt:0 ~rt2:1))
        f.R.args;
      emit g (A.Bl ("f_" ^ f.R.fname));
      word g (A.add_sp ~imm:(16 * argc));
      (match f.R.returns with
       | R.Option _ ->
           let none = Printf.sprintf "n%d" i in
           word g (A.cmp_imm ~rn:1 ~imm:1); emit g (A.Bcond (A.ne, none));
           word g (A.movz ~rd:2 ~imm:1 ~shift:0); emit g (A.B "reply");
           emit g (A.Label none);
           word g (A.movz ~rd:2 ~imm:2 ~shift:0); word g (A.movz ~rd:0 ~imm:0 ~shift:0);
           emit g (A.B "reply")
       | _ -> word g (A.movz ~rd:2 ~imm:0 ~shift:0); emit g (A.B "reply")))
    funcs;
  emit g (A.Label (Printf.sprintf "d%d" (List.length funcs)));
  emit g (A.B "bad");
  emit g (A.Label "reply");
  word g (A.sturb ~rt:2 ~rn:29 ~imm:(-96)); word g (A.rev ~rd:0 ~rn:0);
  word g (A.stur ~rt:0 ~rn:29 ~imm:(-95));
  word g (A.sub_imm ~rd:1 ~rn:29 ~imm:96);
  word g (A.movz ~rd:0 ~imm:1 ~shift:0); word g (A.movz ~rd:2 ~imm:9 ~shift:0);
  call_got g 1;
  word g (A.movz ~rd:0 ~imm:0 ~shift:0);
  call_got g 2; word g A.brk;
  emit g (A.Label "bad");
  word g (A.movz ~rd:0 ~imm:64 ~shift:0);
  call_got g 2; word g A.brk;
  (* functions *)
  List.iter
    (fun (f : R.func) ->
      emit g (A.Label ("f_" ^ f.R.fname));
      word g A.stp_fp_lr_push; word g A.mov_fp_sp;
      g.depth <- 0;
      let n = List.length f.R.args in
      let env = List.mapi (fun i (a : R.field) -> (a.R.name, Frame (16 + (16 * (n - 1 - i))))) f.R.args in
      gen_expr g d env f.R.body;
      word g A.mov_sp_fp; word g A.ldp_fp_lr_pop; word g A.ret)
    funcs;
  let program = A.assemble (List.rev g.items) in
  if 4 * Array.length program > max_program_bytes then fail P.Bound_exceeded;
  (program, g.got_sites)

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
  "cad09a3912a635614674fa3cbaf4f7aefda40238240f63989bf9a9ecf2857cb4"
let engrave_digest_hex =
  "a726ce170ea02c1603a83ef2a89f6e3a6028ad5f8ad37b0b3b28603ca854cfb5"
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
