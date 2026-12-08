(* The machine-compose-v1 profile, slice 3: its Weave, object and inspector (req/machine-compose-v1.md, fsm/rune-weave-machine-compose-v1).

   A composition is a straight-line list of statements over byte strings. Weave takes the typed IR Scry wrote (the canonical form of the source) and the stage
   objects the caller names, and checks what the source alone could not: that every declared stage was supplied once and is a machine of machine-data-v1
   with the name the source gives, that a stage fed a stream reads symbols of one byte, that an instance is not wider than the stage, that a slice lies inside its
   bytes, that a product stream fits its cut times its maximum. It derives the certificate, the bound of every statement and the steps of every run, from the plans
   of the stages, and seals it in an object together with the digest of every stage object, so that the object that runs is the object that was certified.

   A refusal carries a Weave receipt ordinal of the existing vocabulary and a reason that only the tests read. *)

module Sexp = Sexplib0.Sexp

let profile_id = "machine-compose-v1"
let profile_version = 2   (* 2: a stage that reads no symbols is walked on its instance and fed no stream *)
let payload_kind = "machine-compose-plan"

let max_ir = 16_777_216
let max_object = 16_777_216
let max_stages = 64
let max_values = 4096
let max_number = 1 lsl 40     (* every length and step count is below this, so the arithmetic of the certificate cannot overflow *)
let max_identifier = 256

let ord_object = 2
let ord_profile = 4
let ord_kind = 5
let ord_ir = 6
let ord_entry = 7
let ord_identity = 8
let ord_profile_digest = 9
let ord_bound = 10
let ord_digest = 14

exception Refuse of int * string
let refuse ordinal reason = raise (Refuse (ordinal, reason))

let digest = Weave_core.digest

(* Digest of fsm/rune-weave-machine-compose-v1.machine.rune; the tests recompute it. *)
let profile_digest_hex = "7050a5baaf4ff864bbf7ca254778990e81cd31c96b9af103278e9b9bbac324aa"
let profile_digest = Weave_core.digest_of_hex profile_digest_hex

type expr =
  | Name of int                 (* the index among the values: the inputs first, then the lets *)
  | Bytes of string
  | Zeros of int
  | Cat of expr list
  | Slice of expr * int * int

type stmt =
  | Value of expr
  | Run of { stage : int; instance : expr option; stream : expr option; bound : int option }
  | Product of { stage : int; cut : int; max : int; instance : expr option; stream : expr option; bound : int option }

(* what the composition keeps of a stage: its plan and the digest of its object *)
type stage = { local : string; machine : string; object_digest : string; steps : int; emit : int; width : int; symbol : int; initial : int }

type t = {
  name : string;
  stages : stage array;
  inputs : (string * int) array;
  lets : (string * stmt) array;
  output : expr;
}

(* the certificate: the bound of every value (inputs first, then the lets), the steps of every let, the total and the bound of the output *)
type certificate = { value_bound : int array; step_bound : int array; total_steps : int; output_bound : int }

let legal_identifier = Machine_data.legal_identifier

(* ---- the certificate, from the plans of the stages -------------------------------------------------------------------------- *)

let rec expr_bound t (values : int array) = function
  | Name i -> if i < 0 || i >= Array.length values then refuse ord_ir "a name outside the values" else values.(i)
  | Bytes s -> String.length s
  | Zeros n -> n
  | Cat es -> List.fold_left (fun a e -> a + expr_bound t values e) 0 es
  | Slice (e, o, l) -> if o + l > expr_bound t values e then refuse ord_bound "a slice outside its bytes" else l

let check_number n = if n < 0 || n > max_number then refuse ord_bound "a number above the bound of the profile" else n

let certify t =
  let ni = Array.length t.inputs and nl = Array.length t.lets in
  let values = Array.make (ni + nl) 0 and steps = Array.make nl 0 in
  Array.iteri (fun i (_, n) -> values.(i) <- check_number n) t.inputs;
  let defined = ref ni in
  Array.iteri
    (fun j (_, s) ->
      let eb = function None -> 0 | Some e -> check_number (expr_bound t (Array.sub values 0 !defined) e) in
      (match s with
       | Value e -> values.(ni + j) <- check_number (expr_bound t (Array.sub values 0 !defined) e)
       | Run { stage; instance; stream; bound } ->
           let st = t.stages.(stage) in
           (* a stage that reads no symbols is walked from its initial state on its instance: it takes no stream, and one chain is all it can do *)
           if st.symbol = 0 && stream <> None then refuse ord_ir "a stream into a stage that reads no symbols";
           if st.symbol <> 0 && st.symbol <> 1 then refuse ord_ir "a stage that does not read symbols of one byte";
           if eb instance > st.width then refuse ord_bound "an instance wider than the stage";
           let n = eb stream in
           let emit = if st.symbol = 0 then st.emit else check_number (st.emit * (n + 2)) in
           steps.(j) <- (if st.symbol = 0 then st.steps else check_number (st.steps * (n + 2)));
           values.(ni + j) <- (match bound with Some b -> min emit (check_number b) | None -> emit)
       | Product { stage; cut; max; instance; stream; bound } ->
           let st = t.stages.(stage) in
           if st.symbol <> 1 then refuse ord_ir "a stage that does not read symbols of one byte";
           if cut < 1 || max < 1 then refuse ord_ir "a cut or a maximum that is not positive";
           if eb instance > st.width then refuse ord_bound "an instance wider than the stage";
           if eb stream > check_number (cut * max) then refuse ord_bound "a stream longer than the cut times the maximum";
           let emit = check_number (max * check_number (st.emit * (cut + 2))) in
           steps.(j) <- check_number (max * check_number (st.steps * (cut + 2)));
           values.(ni + j) <- (match bound with Some b -> min emit (check_number b) | None -> emit));
      incr defined)
    t.lets;
  let total = Array.fold_left ( + ) 0 steps in
  let out = check_number (expr_bound t values t.output) in
  { value_bound = values; step_bound = steps; total_steps = check_number total; output_bound = out }

(* ---- the typed IR to a composition ------------------------------------------------------------------------------------------ *)

let number text =
  if String.length text = 0 || String.length text > 12 || not (String.for_all (fun c -> c >= '0' && c <= '9') text) then refuse ord_ir "a number is expected"
  else check_number (int_of_string text)

let admit ~entry ~(supplied : (string * (string * Machine_data.table)) list) ir =
  if String.length ir > max_ir then refuse ord_bound "the IR exceeds the profile bound";
  let sexp = match Parsexp.Single.parse_string ir with Ok v -> v | Error _ -> refuse ord_ir "the IR is not an S-expression" in
  let name, body =
    match sexp with
    | Sexp.List (Sexp.Atom "composition" :: Sexp.Atom name :: body) -> (name, body)
    | _ -> refuse ord_kind "the IR is not a composition"
  in
  if not (legal_identifier name) then refuse ord_identity "the composition name is not a legal identifier";
  if not (String.equal entry name) then refuse ord_entry "the entry names no composition of the IR";
  let stage_decls = ref [] and inputs = ref [] and lets = ref [] and output = ref None in
  let values = ref [] in   (* name -> index, in the order defined *)
  let count = ref 0 in
  let define n =
    if List.mem_assoc n !values || List.exists (fun (l, _) -> l = n) !stage_decls then refuse ord_ir "a name is defined twice";
    if not (legal_identifier n) then refuse ord_identity "a name is not a legal identifier";
    values := (n, !count) :: !values; incr count
  in
  let stage_index st =
    let rec go i = function [] -> refuse ord_ir "a stage that is not declared" | (l, _) :: r -> if l = st then i else go (i + 1) r in
    go 0 (List.rev !stage_decls)
  in
  let rec expr = function
    | Sexp.Atom n -> (match List.assoc_opt n !values with Some i -> Name i | None -> refuse ord_ir "a name used before it is defined")
    | Sexp.List (Sexp.Atom "bytes" :: bs) ->
        Bytes (String.concat "" (List.map (function Sexp.Atom b -> let v = number b in if v > 255 then refuse ord_ir "a byte above 255" else String.make 1 (Char.chr v) | _ -> refuse ord_ir "a byte is a number") bs))
    | Sexp.List [ Sexp.Atom "zeros"; Sexp.Atom n ] -> Zeros (number n)
    | Sexp.List (Sexp.Atom "cat" :: (_ :: _ as es)) -> Cat (List.map expr es)
    | Sexp.List [ Sexp.Atom "slice"; e; Sexp.Atom o; Sexp.Atom l ] -> Slice (expr e, number o, number l)
    | _ -> refuse ord_ir "a byte expression"
  in
  let clause opts key = List.find_map (function Sexp.List [ Sexp.Atom k; v ] when k = key -> Some v | _ -> None) opts in
  let after_output = ref false in
  List.iter
    (fun c ->
      if !after_output && (match c with Sexp.List (Sexp.Atom ("stage" | "input" | "let" | "output") :: _) -> true | _ -> false) then refuse ord_ir "a statement after the output";
      match c with
      | Sexp.List (Sexp.Atom "rosetta" :: _) -> ()
      | Sexp.List [ Sexp.Atom "stage"; Sexp.Atom l; Sexp.Atom m ] ->
          if List.mem_assoc l !values || List.exists (fun (x, _) -> x = l) !stage_decls then refuse ord_ir "a stage is declared twice";
          if not (legal_identifier l && legal_identifier m) then refuse ord_identity "a stage name is not a legal identifier";
          stage_decls := (l, m) :: !stage_decls
      | Sexp.List [ Sexp.Atom "input"; Sexp.Atom n; Sexp.List [ Sexp.Atom "bytes"; Sexp.Atom l ] ] -> define n; inputs := (n, number l) :: !inputs
      | Sexp.List [ Sexp.Atom "let"; Sexp.Atom n; (Sexp.List (Sexp.Atom (("run" | "product") as k) :: Sexp.Atom st :: opts)) ] ->
          let stage = stage_index st in
          let instance = Option.map expr (clause opts "instance") and stream = Option.map expr (clause opts "stream") in
          let bound = Option.map (function Sexp.Atom a -> number a | _ -> refuse ord_ir "a bound is a constant") (clause opts "bound") in
          let s =
            if k = "run" then Run { stage; instance; stream; bound }
            else
              let c = function Some (Sexp.Atom a) -> number a | _ -> refuse ord_ir "a product needs its cut and its maximum" in
              Product { stage; cut = c (clause opts "cut"); max = c (clause opts "max"); instance; stream; bound }
          in
          define n; lets := (n, s) :: !lets
      | Sexp.List [ Sexp.Atom "let"; Sexp.Atom n; e ] -> let v = expr e in define n; lets := (n, Value v) :: !lets
      | Sexp.List [ Sexp.Atom "output"; e ] -> if !output <> None then refuse ord_ir "two outputs"; output := Some (expr e); after_output := true
      | _ -> refuse ord_ir "a clause outside the closed vocabulary of this profile")
    body;
  let output = match !output with Some e -> e | None -> refuse ord_ir "no output" in
  let decls = List.rev !stage_decls in
  if List.length decls > max_stages || !count > max_values then refuse ord_bound "too many stages or values";
  (* every declared stage is supplied once and no other is *)
  List.iter (fun (l, _) -> if not (List.mem_assoc l supplied) then refuse ord_object "a declared stage was not supplied") decls;
  List.iter (fun (l, _) -> if not (List.exists (fun (x, _) -> x = l) decls) then refuse ord_object "a stage was supplied that is not declared") supplied;
  let stages =
    Array.of_list
      (List.map
         (fun (l, m) ->
           let bytes, table = List.assoc l supplied in
           if not (String.equal table.Machine_data.name m) then refuse ord_identity "a stage object is not the machine the source names";
           let c = Machine_data.certificate table in
           { local = l; machine = m; object_digest = digest bytes; steps = c.Machine_data.c_steps_per_symbol; emit = Machine_data.emit_per_symbol table;
             width = Machine_data.instance_bytes table; symbol = (match table.Machine_data.symbol_width with Some w -> w | None -> 0);
             initial = table.Machine_data.initial })
         decls)
  in
  let t = { name; stages; inputs = Array.of_list (List.rev !inputs); lets = Array.of_list (List.rev !lets); output } in
  ignore (certify t);
  t

(* ---- the payload and the object ---------------------------------------------------------------------------------------------- *)

let add_u64 b v = Weave_core.add_u32 b (Int32.of_int (v lsr 32)); Weave_core.add_u32 b (Int32.of_int (v land 0xffffffff))
let add_u32i b v = Weave_core.add_u32 b (Int32.of_int v)

let rec add_expr b = function
  | Name i -> Weave_core.add_u8 b 0; Weave_core.add_u16 b i
  | Bytes s -> Weave_core.add_u8 b 1; add_u32i b (String.length s); Buffer.add_string b s
  | Zeros n -> Weave_core.add_u8 b 2; add_u32i b n
  | Cat es -> Weave_core.add_u8 b 3; Weave_core.add_u16 b (List.length es); List.iter (add_expr b) es
  | Slice (e, o, l) -> Weave_core.add_u8 b 4; add_expr b e; add_u32i b o; add_u32i b l

let add_opt_expr b = function None -> Weave_core.add_u8 b 0 | Some e -> Weave_core.add_u8 b 1; add_expr b e
let add_opt_int b = function None -> Weave_core.add_u8 b 0 | Some n -> Weave_core.add_u8 b 1; add_u32i b n

let certificate_digest t c =
  let b = Buffer.create 256 in
  Buffer.add_string b "machine-compose-v1 certificate";
  Array.iter (fun v -> add_u64 b v) c.value_bound;
  Array.iter (fun v -> add_u64 b v) c.step_bound;
  add_u64 b c.total_steps; add_u64 b c.output_bound;
  Array.iter (fun s -> Buffer.add_string b s.object_digest) t.stages;
  digest (Buffer.contents b)

let encode_payload ?seal t =
  let c = certify t in
  let b = Buffer.create 1024 in
  Weave_core.add_u16 b (Array.length t.stages);
  Array.iter
    (fun s ->
      Weave_core.add_identifier b s.local; Weave_core.add_identifier b s.machine; Buffer.add_string b s.object_digest;
      add_u32i b s.steps; add_u32i b s.emit; add_u32i b s.width; Weave_core.add_u8 b s.symbol; Weave_core.add_u16 b s.initial)
    t.stages;
  Weave_core.add_u16 b (Array.length t.inputs);
  Array.iter (fun (n, l) -> Weave_core.add_identifier b n; add_u32i b l) t.inputs;
  Weave_core.add_u16 b (Array.length t.lets);
  Array.iter
    (fun (n, s) ->
      Weave_core.add_identifier b n;
      (match s with
       | Value e -> Weave_core.add_u8 b 0; add_expr b e
       | Run { stage; instance; stream; bound } ->
           Weave_core.add_u8 b 1; Weave_core.add_u16 b stage; add_opt_expr b instance; add_opt_expr b stream; add_opt_int b bound
       | Product { stage; cut; max; instance; stream; bound } ->
           Weave_core.add_u8 b 2; Weave_core.add_u16 b stage; add_u32i b cut; add_u32i b max; add_opt_expr b instance; add_opt_expr b stream; add_opt_int b bound))
    t.lets;
  add_expr b t.output;
  Array.iter (fun v -> add_u64 b v) c.value_bound;
  Array.iter (fun v -> add_u64 b v) c.step_bound;
  add_u64 b c.total_steps; add_u64 b c.output_bound;
  Buffer.add_string b (match seal with Some d -> d | None -> certificate_digest t c);
  Buffer.contents b

let encode_object ?seal ~source_sha t =
  let payload = encode_payload ?seal t in
  let b = Buffer.create (256 + String.length payload) in
  Buffer.add_string b Weave_core.object_magic;
  Weave_core.add_u16 b 1; Weave_core.add_identifier b "rune";
  Weave_core.add_u16 b 1; Weave_core.add_identifier b profile_id;
  Weave_core.add_u16 b profile_version; Buffer.add_string b profile_digest;
  Weave_core.add_identifier b payload_kind;
  Weave_core.add_u16 b 1; Weave_core.add_identifier b t.name;
  Buffer.add_string b source_sha;
  add_u32i b (String.length payload);
  Buffer.add_string b (digest payload);
  Buffer.add_string b payload;
  Buffer.contents b

exception Malformed

let decode_payload ~name payload =
  let length = String.length payload in
  let pos = ref 0 in
  let need n = if n < 0 || !pos + n > length then raise Malformed in
  let u8 () = need 1; let v = Char.code payload.[!pos] in incr pos; v in
  let u16 () = need 2; let v = Weave_core.get_u16 payload !pos in pos := !pos + 2; v in
  let u32 () = need 4; let v = Int64.to_int (Int64.logand (Int64.of_int32 (Weave_core.get_u32 payload !pos)) 0xffffffffL) in pos := !pos + 4; v in
  let u64 () = let hi = u32 () in let lo = u32 () in (hi lsl 32) lor lo in
  let ident () =
    let n = u16 () in
    if n < 1 || n > max_identifier then raise Malformed;
    need n; let v = String.sub payload !pos n in pos := !pos + n;
    if not (legal_identifier v) then raise Malformed; v
  in
  let raw n = need n; let v = String.sub payload !pos n in pos := !pos + n; v in
  let repeat n f = let acc = ref [] in for _ = 1 to n do acc := f () :: !acc done; List.rev !acc in
  let rec expr depth =
    if depth > 64 then raise Malformed;
    match u8 () with
    | 0 -> Name (u16 ())
    | 1 -> let n = u32 () in Bytes (raw n)
    | 2 -> Zeros (u32 ())
    | 3 -> let n = u16 () in Cat (repeat n (fun () -> expr (depth + 1)))
    | 4 -> let e = expr (depth + 1) in let o = u32 () in let l = u32 () in Slice (e, o, l)
    | _ -> raise Malformed
  in
  let opt f = match u8 () with 0 -> None | 1 -> Some (f ()) | _ -> raise Malformed in
  let nstages = u16 () in
  let stages = repeat nstages (fun () ->
    let local = ident () in let machine = ident () in let object_digest = raw 32 in
    let steps = u32 () in let emit = u32 () in let width = u32 () in let symbol = u8 () in let initial = u16 () in
    { local; machine; object_digest; steps; emit; width; symbol; initial }) in
  let ninputs = u16 () in
  let inputs = repeat ninputs (fun () -> let n = ident () in let l = u32 () in (n, l)) in
  let nlets = u16 () in
  let lets = repeat nlets (fun () ->
    let n = ident () in
    match u8 () with
    | 0 -> (n, Value (expr 0))
    | 1 -> let stage = u16 () in let instance = opt (fun () -> expr 0) in let stream = opt (fun () -> expr 0) in let bound = opt u32 in (n, Run { stage; instance; stream; bound })
    | 2 -> let stage = u16 () in let cut = u32 () in let max = u32 () in let instance = opt (fun () -> expr 0) in let stream = opt (fun () -> expr 0) in let bound = opt u32 in
           (n, Product { stage; cut; max; instance; stream; bound })
    | _ -> raise Malformed) in
  let output = expr 0 in
  let values = repeat (ninputs + nlets) u64 in
  let steps = repeat nlets u64 in
  let total = u64 () in
  let out = u64 () in
  let seal = raw 32 in
  if !pos <> length then raise Malformed;
  ({ name; stages = Array.of_list stages; inputs = Array.of_list inputs; lets = Array.of_list lets; output },
   { value_bound = Array.of_list values; step_bound = Array.of_list steps; total_steps = total; output_bound = out }, seal)

(* an inspector recomputes the certificate from the composition and the plans of its stages that the object keeps, and refuses any mismatch *)
let inspect_object bytes =
  let length = String.length bytes in
  let ( let* ) result f = match result with Ok v -> f v | Error o -> Error o in
  let identifier offset =
    if offset + 2 > length then Error ()
    else
      let size = Weave_core.get_u16 bytes offset in
      if size < 1 || size > max_identifier || offset + 2 + size > length then Error ()
      else let value = String.sub bytes (offset + 2) size in if legal_identifier value then Ok (value, offset + 2 + size) else Error ()
  in
  if length > max_object || length < 10 then Error ord_object
  else if String.sub bytes 0 8 <> Weave_core.object_magic || Weave_core.get_u16 bytes 8 <> 1 then Error ord_object
  else
    let* language, offset = Result.map_error (fun () -> 3) (identifier 10) in
    if language <> "rune" || offset + 2 > length || Weave_core.get_u16 bytes offset <> 1 then Error 3
    else
      let* profile, offset = Result.map_error (fun () -> ord_profile) (identifier (offset + 2)) in
      if profile <> profile_id || offset + 34 > length || Weave_core.get_u16 bytes offset <> profile_version then Error ord_profile
      else if String.sub bytes (offset + 2) 32 <> profile_digest then Error ord_profile_digest
      else
        let* kind, offset = Result.map_error (fun () -> ord_kind) (identifier (offset + 34)) in
        if kind <> payload_kind || offset + 2 > length || Weave_core.get_u16 bytes offset <> 1 then Error ord_kind
        else
          let* name, offset = Result.map_error (fun () -> ord_identity) (identifier (offset + 2)) in
          if offset + 32 + 4 + 32 > length then Error ord_digest
          else
            let source_sha = String.sub bytes offset 32 in
            let payload_length = Int64.to_int (Int64.logand (Int64.of_int32 (Weave_core.get_u32 bytes (offset + 32))) 0xffffffffL) in
            let payload_offset = offset + 32 + 4 + 32 in
            if payload_length > max_object then Error ord_bound
            else if payload_offset + payload_length <> length then Error ord_digest
            else
              let payload = String.sub bytes payload_offset payload_length in
              if String.sub bytes (offset + 36) 32 <> digest payload then Error ord_digest
              else
                (match decode_payload ~name payload with
                 | exception Malformed -> Error ord_kind
                 | t, c, seal -> (
                     match certify t with
                     | exception Refuse (o, _) -> Error o
                     | exception Invalid_argument _ -> Error ord_kind
                     | c' ->
                         if c'.value_bound <> c.value_bound || c'.step_bound <> c.step_bound || c'.total_steps <> c.total_steps || c'.output_bound <> c.output_bound then Error ord_digest
                         else if seal <> certificate_digest t c' then Error ord_digest
                         else Ok (t, c', source_sha)))

let plan_text t c =
  let b = Buffer.create 512 in
  Buffer.add_string b (Printf.sprintf "machine-compose-v1 %s\n" t.name);
  Buffer.add_string b (Printf.sprintf "certificate stages=%d inputs=%d statements=%d total_steps=%d output_bound=%d\n"
    (Array.length t.stages) (Array.length t.inputs) (Array.length t.lets) c.total_steps c.output_bound);
  Array.iter
    (fun s ->
      Buffer.add_string b (Printf.sprintf "stage %s machine=%s steps_per_symbol=%d emit_per_symbol=%d width_bytes=%d symbol_bytes=%d initial=%d digest=%s\n"
        s.local s.machine s.steps s.emit s.width s.symbol s.initial (Finite_input_sha256.hex s.object_digest)))
    t.stages;
  Array.iteri (fun i (n, l) -> Buffer.add_string b (Printf.sprintf "input %s bytes=%d bound=%d\n" n l c.value_bound.(i))) t.inputs;
  let ni = Array.length t.inputs in
  Array.iteri
    (fun j (n, s) ->
      let kind = match s with Value _ -> "value" | Run _ -> "run" | Product _ -> "product" in
      Buffer.add_string b (Printf.sprintf "let %s %s bytes=%d steps=%d\n" n kind c.value_bound.(ni + j) c.step_bound.(j)))
    t.lets;
  Buffer.contents b

(* ---- the run (slice 4) ------------------------------------------------------------------------------------------------------- *)

(* Invoke of a composition: the statements in order over the stage tables the caller supplies, each statement held against the sealed certificate. A stage run
   is the chunked replay (requests of at most min(4096, stream_max) symbols, the state and instance carried), so the cut is free. A slice of a value shorter
   than its bound is the bytes that exist (the monoid is total), the way the reference reads it. *)
exception Run_refused of string
let run_refuse reason = raise (Run_refused reason)

let stage_run (table : Machine_data.table) ~initial ~instance data =
  let width = Machine_data.bytes_of_bits (Machine_data.width_bits table) in
  if String.length instance > width then run_refuse "an instance wider than its stage";
  let chunk = min Machine_data.max_chunk table.Machine_data.stream_max in
  if chunk < 1 then run_refuse "a stage that reads no symbols";
  let total = String.length data in
  let limit = (total / chunk) + 6 in
  let out = Buffer.create 64 in
  let rec go n state instance pos steps =
    if n > limit then run_refuse "a stage did not halt"
    else
      let part = String.sub data pos (min chunk (total - pos)) in
      let ended = pos + String.length part >= total in
      let r = Machine_data.stream table ~state ~instance ~symbols:part ~ended in
      Buffer.add_string out r.Machine_data.emitted;
      let steps = steps + r.Machine_data.steps and pos = pos + r.Machine_data.consumed in
      match r.Machine_data.cls with
      | Machine_data.Halted -> (Buffer.contents out, steps)
      | Machine_data.Waiting -> go (n + 1) r.Machine_data.sstate r.Machine_data.sinstance pos steps
      | _ -> run_refuse "a stage refused its stream"
  in
  go 0 initial (instance ^ String.make (width - String.length instance) '\000') 0 0

(* the result, and the bytes and steps of every let; refuses (Run_refused) a supplied input too long, a stream over a cut times its maximum, and any run that
   leaves its certificate *)
(* a stage that reads no symbols: one walk of its chain from the initial state, which must halt *)
let stage_walk (table : Machine_data.table) ~initial ~instance =
  let width = Machine_data.bytes_of_bits (Machine_data.width_bits table) in
  if String.length instance > width then run_refuse "an instance wider than its stage";
  let r = Machine_data.stream table ~state:initial ~instance:(instance ^ String.make (width - String.length instance) '\000') ~symbols:"" ~ended:true in
  match r.Machine_data.cls with
  | Machine_data.Halted -> (r.Machine_data.emitted, r.Machine_data.steps)
  | _ -> run_refuse "a stage did not halt"

let run t c ~(tables : Machine_data.table array) ~(inputs : string array) =
  let ni = Array.length t.inputs in
  let values = Array.make (ni + Array.length t.lets) "" in
  Array.iteri (fun i (_, mx) -> if String.length inputs.(i) > mx then run_refuse "an input longer than its declared bytes"; values.(i) <- inputs.(i)) t.inputs;
  let rec ev = function
    | Name i -> values.(i)
    | Bytes s -> s
    | Zeros n -> String.make n '\000'
    | Cat l -> String.concat "" (List.map ev l)
    | Slice (e, o, l) -> let v = ev e in let o = min o (String.length v) in String.sub v o (min l (String.length v - o))
  in
  let opt = function None -> "" | Some e -> ev e in
  let trace = Array.make (Array.length t.lets) (0, 0) in
  Array.iteri
    (fun j (_, s) ->
      let at = ni + j in
      let value, steps =
        match s with
        | Value e -> (ev e, 0)
        | Run { stage; instance; stream = None; _ } when t.stages.(stage).symbol = 0 -> stage_walk tables.(stage) ~initial:t.stages.(stage).initial ~instance:(opt instance)
        | Run { stage; instance; stream; _ } -> stage_run tables.(stage) ~initial:t.stages.(stage).initial ~instance:(opt instance) (opt stream)
        | Product { stage; cut; max; instance; stream; _ } ->
            let data = opt stream and instance = opt instance in
            if String.length data > cut * max then run_refuse "a stream longer than its cut times its maximum";
            let out = Buffer.create 64 and steps = ref 0 in
            let pos = ref 0 in
            while !pos < String.length data do
              let o, st = stage_run tables.(stage) ~initial:t.stages.(stage).initial ~instance (String.sub data !pos (min cut (String.length data - !pos))) in
              Buffer.add_string out o; steps := !steps + st; pos := !pos + cut
            done;
            (Buffer.contents out, !steps)
      in
      if String.length value > c.value_bound.(at) then run_refuse "a statement wrote more than its bound";
      if steps > c.step_bound.(j) then run_refuse "a statement took more steps than its certificate";
      values.(at) <- value; trace.(j) <- (String.length value, steps))
    t.lets;
  let result = ev t.output in
  if String.length result > c.output_bound then run_refuse "the output is longer than its bound";
  (result, trace)

(* ---- the Weave route --------------------------------------------------------------------------------------------------------- *)

let work_ceiling = Int64.add (Int64.mul 3L (Int64.of_int max_ir)) 1L
let memory_ceiling = Int64.add work_ceiling 4096L

(* --profile machine-compose-v1 --entry NAME -o OUT [--stage LOCAL=OBJECT]... IR: the stage flags are taken out first, wherever they stand *)
let parse_command arguments =
  let rec strip acc = function
    | "--stage" :: spec :: rest -> let found, others = strip (spec :: acc) rest in (found, others)
    | x :: rest -> let found, others = strip acc rest in (found, x :: others)
    | [] -> (List.rev acc, [])
  in
  let stages, others = strip [] arguments in
  match others with
  | [ "--profile"; profile; "--entry"; entry; "-o"; path; typed_ir ] when profile = profile_id && entry <> "" && path <> "" && path <> "-" -> Ok (entry, typed_ir, path, stages)
  | _ -> Error 1

let execute arguments =
  try
    let tool = Weave_core.tool_context (Weave_core.executable_digest ()) in
    let context = ref (match tool with Ok c | Error (c, _) -> { c with Weave_core.profile = profile_digest }) in
    let refuse_with ordinal = Weave_core.settle !context ~result:1 ~ordinal ~status:2 ~stdout_bytes:"" in
    (match tool with Ok _ -> () | Error (_, ordinal) -> refuse_with ordinal);
    match parse_command arguments with
    | Error ordinal -> refuse_with ordinal
    | Ok (entry, typed_ir_path, destination, stage_specs) ->
        Observation.advance "profile-resolved";
        if Weave_core.preflight_destination destination <> Ok () then refuse_with 1;
        if not (legal_identifier entry) then refuse_with ord_identity;
        let typed_ir =
          match Weave_core.read_file ~maximum:max_ir typed_ir_path with
          | Ok bytes -> bytes
          | Error `Bound -> refuse_with ord_bound
          | exception _ -> refuse_with 1
        in
        if Weave_core.canonical_typed_ir typed_ir <> Ok () then refuse_with ord_ir;
        let source_sha = digest typed_ir in
        context := { !context with Weave_core.typed_ir = source_sha };
        Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
        let supplied =
          List.fold_left
            (fun acc spec ->
              match String.index_opt spec '=' with
              | None -> refuse_with 1
              | Some i ->
                  let local = String.sub spec 0 i and path = String.sub spec (i + 1) (String.length spec - i - 1) in
                  if List.mem_assoc local acc || local = "" || path = "" then refuse_with ord_ir;
                  let bytes = match Weave_core.read_file ~maximum:Machine_data.max_object path with Ok b -> b | Error `Bound -> refuse_with ord_bound | exception _ -> refuse_with 1 in
                  (match Machine_data.inspect_object ~profile_digest:Machine_data.profile_digest bytes with
                   | Ok (table, _) -> (local, (bytes, table)) :: acc
                   | Error ordinal -> refuse_with ordinal))
            [] stage_specs
        in
        let t = try admit ~entry ~supplied typed_ir with Refuse (ordinal, _) -> refuse_with ordinal in
        Observation.advance "composition-admitted";
        Observation.use ~name:"stages" ~used:(Array.length t.stages) ~maximum:max_stages;
        let payload = encode_payload t in
        context := { !context with Weave_core.payload = digest payload };
        Observation.advance "plan-built";
        let object_bytes = encode_object ~source_sha t in
        if String.length object_bytes > max_object then refuse_with ord_bound;
        (match inspect_object object_bytes with Ok _ -> () | Error ordinal -> refuse_with ordinal);
        let work = Int64.of_int (String.length typed_ir + String.length payload + String.length object_bytes + 1) in
        let memory = Int64.add work 4096L in
        if Int64.compare work work_ceiling > 0 then refuse_with 12;
        if Int64.compare memory memory_ceiling > 0 then refuse_with 13;
        context := { !context with Weave_core.fabric = digest object_bytes; work_used = work; memory_used = memory };
        Observation.advance "object-emitted";
        (try Weave_core.atomic_publish destination object_bytes with _ -> refuse_with 1);
        Observation.advance "object-settled";
        Weave_core.settle !context ~result:0 ~ordinal:0 ~status:0 ~stdout_bytes:""
  with Weave_core.Settled result -> result

(* the profile an object names in its own header is Machine_data.header_profile *)
