(* scry — FSM validator for .rune sources.

   Parses a .rune source, runs the FSM property checks, and emits the
   typed IR sexp. The output sexp shape is identical to the source —
   downstream codegen sees a stable contract; what changes is the
   guarantee, not the shape. If scry emits an IR, the following hold:

     1. state names are unique
     2. the initial state is in the state set
     3. every transition's from/to state is in the state set
     4. the FSM is deterministic — at most one transition per
        (from_state, event, guard) triple (ADR-0149: guards refine the
        key; an unguarded transition is the else, evaluated last)
     5. every declared state is reachable from the initial state
        (no dead states)
     6. every declared event fires some transition — no phantom
        affordances; extra is a failure (ADR-0148), because these FSMs
        front agents as skills and unused surface is wasted inference

   Governance (ADR-0149) — guards, gates, composition:

     7. guards are conditions: every (when G) names a declared guard;
        every declared guard is used (tight, ADR-0148)
     8. gates are authority (role-typed channels): each gate admits >=1
        declared event; if any gate is declared, every event is admitted
        by some gate (no ungated/phantom event)
     9. composition is invocation: (invoke F) round-trips through the IR;
        cross-FSM resolution is staged (ADR-0149)

   Context carry (ADR-0150 the lens, ADR-0151 the compass):

    10. the intrinsic compass (compass (intent S) (values S+) (outcomes S+))
        is well-formed if present — values and outcomes non-empty; it is
        the FSM's own intent/values/outcomes, runtime-meaningful for
        alignment and lens-carried
    11. the narrative ((narrative (who S+) ...)) carries only keys from the
        fixed lens set (who/what/when/where/why/how/extent/examples), no
        duplicates — the residual a forgetful projection drops into comments
    12. all three context blocks (compass, narrative, (ambient N)) round-trip
        through the IR unchanged; empty blocks are omitted so an FSM that
        carries none has byte-identical IR. The lens laws proper (GetPut /
        PutGet across smith's get/put) and the ambient-slot tightness +
        Kleisli env-threading are staged (ADR-0150/0151, ride invoke-resolution)

   The Checked module uses a packed existential (a real GADT) so the
   per-actor state set is witnessed by a phantom type; state_refs minted
   outside Validate cannot land in a Checked.actor.
*)

module Sexp = Sexplib0.Sexp

(* Raw — straight from sexp, no invariants enforced. *)

type error =
  | Expected_list
  (* World flavor dialect (ADR-0155) *)
  | World_missing of string
  | World_bad_number of string
  | World_bad_grid
  | World_empty_quadrants
  | World_bad_quadrant of string
  | World_bad_seed
  | World_empty_lexicon
  | World_bad_action of string
  (* Config dialect (ADR-0174): the ADE's runtime config grounds through scry. *)
  | Config_error of string
  (* Node grammar (ADR-0186/0188/0191): the (machine|state|gate …) front. *)
  | Node_error of string
  | Flow_error of string
  (* a located node error (ADR-0191 §3): message + a token to locate in source. *)
  | Node_error_at of string * string
  (* a located node error that also names its rule and subject (closed rule name, subject kind, 1-based index) *)
  | Rule_error of string * string * int * string list * string

let error_message = function
  | Expected_list -> "expected an sexp atom where a list appeared (or vice versa)"
  | World_missing s ->
    Printf.sprintf "world flavor is missing required element: %s (ADR-0155)" s
  | World_bad_number s ->
    Printf.sprintf "world flavor: '%s' should be a number" s
  | World_bad_grid ->
    "world flavor: (grid (width N) (height N)) requires positive integers"
  | World_empty_quadrants ->
    "world flavor: (quadrants ...) must declare at least one quadrant"
  | World_bad_quadrant q ->
    Printf.sprintf "world flavor: quadrant '%s' needs (k a b c d) — four numbers" q
  | World_bad_seed ->
    "world flavor: (seed (structure a b c d)) requires four numbers"
  | World_empty_lexicon ->
    "world flavor: (lexicon ...) must declare at least one (action ...)"
  | World_bad_action a ->
    Printf.sprintf "world flavor: action '%s' must be (transform (channel N) (delta F) (demand a b c d)) or (sense (demand a b c d))" a
  | Config_error s ->
    Printf.sprintf "config rune: %s (ADR-0174)" s
  | Node_error s ->
    Printf.sprintf "node rune: %s" s
  | Flow_error s ->
    Printf.sprintf "flow rune: %s" s
  | Node_error_at (s, _) ->
    Printf.sprintf "node rune: %s" s
  | Rule_error (rule, kind, ix, facts, _) ->
    Printf.sprintf "node rune: %s [rule=%s;%s=%d]" (Refusal_teaching.render rule facts) rule kind ix

let ( let* ) = Result.bind

(* Stage0's two content identities use SHA-256 directly.  This closed,
   allocation-bounded implementation avoids an ambient executable or callback
   becoming identity authority. *)
module Sha256 = struct
  let ( ++ ) = Int32.add
  let rotr x n =
    Int32.logor (Int32.shift_right_logical x n) (Int32.shift_left x (32 - n))

  let k = [|
    0x428a2f98l; 0x71374491l; 0xb5c0fbcfl; 0xe9b5dba5l;
    0x3956c25bl; 0x59f111f1l; 0x923f82a4l; 0xab1c5ed5l;
    0xd807aa98l; 0x12835b01l; 0x243185bel; 0x550c7dc3l;
    0x72be5d74l; 0x80deb1fel; 0x9bdc06a7l; 0xc19bf174l;
    0xe49b69c1l; 0xefbe4786l; 0x0fc19dc6l; 0x240ca1ccl;
    0x2de92c6fl; 0x4a7484aal; 0x5cb0a9dcl; 0x76f988dal;
    0x983e5152l; 0xa831c66dl; 0xb00327c8l; 0xbf597fc7l;
    0xc6e00bf3l; 0xd5a79147l; 0x06ca6351l; 0x14292967l;
    0x27b70a85l; 0x2e1b2138l; 0x4d2c6dfcl; 0x53380d13l;
    0x650a7354l; 0x766a0abbl; 0x81c2c92el; 0x92722c85l;
    0xa2bfe8a1l; 0xa81a664bl; 0xc24b8b70l; 0xc76c51a3l;
    0xd192e819l; 0xd6990624l; 0xf40e3585l; 0x106aa070l;
    0x19a4c116l; 0x1e376c08l; 0x2748774cl; 0x34b0bcb5l;
    0x391c0cb3l; 0x4ed8aa4al; 0x5b9cca4fl; 0x682e6ff3l;
    0x748f82eel; 0x78a5636fl; 0x84c87814l; 0x8cc70208l;
    0x90befffal; 0xa4506cebl; 0xbef9a3f7l; 0xc67178f2l |]

  let byte s i = Char.code s.[i]
  let word_be s i =
    Int32.logor (Int32.shift_left (Int32.of_int (byte s i)) 24)
      (Int32.logor (Int32.shift_left (Int32.of_int (byte s (i + 1))) 16)
         (Int32.logor (Int32.shift_left (Int32.of_int (byte s (i + 2))) 8)
            (Int32.of_int (byte s (i + 3)))))

  let digest input =
    let len = String.length input in
    let padded_len = ((len + 9 + 63) / 64) * 64 in
    let padded = Bytes.make padded_len '\000' in
    Bytes.blit_string input 0 padded 0 len;
    Bytes.set padded len '\128';
    let bit_len = Int64.mul (Int64.of_int len) 8L in
    for i = 0 to 7 do
      Bytes.set padded (padded_len - 1 - i)
        (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical bit_len (8 * i)) 0xffL)))
    done;
    let h = [| 0x6a09e667l; 0xbb67ae85l; 0x3c6ef372l; 0xa54ff53al;
               0x510e527fl; 0x9b05688cl; 0x1f83d9abl; 0x5be0cd19l |] in
    let block = Bytes.unsafe_to_string padded in
    let w = Array.make 64 0l in
    for base = 0 to (padded_len / 64) - 1 do
      let off = base * 64 in
      for i = 0 to 15 do w.(i) <- word_be block (off + (4 * i)) done;
      for i = 16 to 63 do
        let s0 = Int32.logxor (Int32.logxor (rotr w.(i - 15) 7) (rotr w.(i - 15) 18))
                   (Int32.shift_right_logical w.(i - 15) 3) in
        let s1 = Int32.logxor (Int32.logxor (rotr w.(i - 2) 17) (rotr w.(i - 2) 19))
                   (Int32.shift_right_logical w.(i - 2) 10) in
        w.(i) <- w.(i - 16) ++ s0 ++ w.(i - 7) ++ s1
      done;
      let a = ref h.(0) and b = ref h.(1) and c = ref h.(2) and d = ref h.(3)
      and e = ref h.(4) and f = ref h.(5) and g = ref h.(6) and hh = ref h.(7) in
      for i = 0 to 63 do
        let s1 = Int32.logxor (Int32.logxor (rotr !e 6) (rotr !e 11)) (rotr !e 25) in
        let ch = Int32.logxor (Int32.logand !e !f) (Int32.logand (Int32.lognot !e) !g) in
        let t1 = !hh ++ s1 ++ ch ++ k.(i) ++ w.(i) in
        let s0 = Int32.logxor (Int32.logxor (rotr !a 2) (rotr !a 13)) (rotr !a 22) in
        let maj = Int32.logxor (Int32.logxor (Int32.logand !a !b) (Int32.logand !a !c))
                    (Int32.logand !b !c) in
        let t2 = s0 ++ maj in
        hh := !g; g := !f; f := !e; e := !d ++ t1;
        d := !c; c := !b; b := !a; a := t1 ++ t2
      done;
      h.(0) <- h.(0) ++ !a; h.(1) <- h.(1) ++ !b;
      h.(2) <- h.(2) ++ !c; h.(3) <- h.(3) ++ !d;
      h.(4) <- h.(4) ++ !e; h.(5) <- h.(5) ++ !f;
      h.(6) <- h.(6) ++ !g; h.(7) <- h.(7) ++ !hh
    done;
    let out = Bytes.create 32 in
    Array.iteri
      (fun i x ->
        for j = 0 to 3 do
          Bytes.set out ((4 * i) + j)
            (Char.chr (Int32.to_int (Int32.logand (Int32.shift_right_logical x (24 - (8 * j))) 0xffl)))
        done)
      h;
    Bytes.unsafe_to_string out

  let hex raw =
    let digits = "0123456789abcdef" in
    String.init (2 * String.length raw) (fun i ->
      let b = Char.code raw.[i / 2] in
      digits.[if i mod 2 = 0 then b lsr 4 else b land 0xf])
end

let u16le n =
  String.init 2 (fun i -> Char.chr ((n lsr (8 * i)) land 0xff))

let u32le n =
  let n = Int64.of_int n in
  String.init 4 (fun i ->
    Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical n (8 * i)) 0xffL)))

let hash_framed domain fields =
  let b = Buffer.create 256 in
  Buffer.add_string b (u16le (String.length domain));
  Buffer.add_string b domain;
  Buffer.add_string b (u16le (List.length fields));
  List.iter
    (fun (tag, value) ->
      Buffer.add_char b (Char.chr tag);
      Buffer.add_string b (u32le (String.length value));
      Buffer.add_string b value)
    fields;
  Sha256.digest (Buffer.contents b)

(* Find the body of a (key ...) section in a list of sexps. *)
let rec section key = function
  | [] -> None
  | Sexp.List (Sexp.Atom k :: rest) :: _ when String.equal k key -> Some rest
  | _ :: tl -> section key tl

(* Convert a list of sexps to a list of atom strings, or fail. *)
let atoms xs =
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | Sexp.Atom a :: tl -> go (a :: acc) tl
    | Sexp.List _ :: _ -> Error Expected_list
  in
  go [] xs

(* Find the body of a single (key ...) clause within a clause-bag.
   Returns None if no clause has that head — the clause-bag pattern
   under ADR-0042 / ADR-0044. *)
let find_clause head clauses =
  List.find_map
    (fun c ->
      match c with
      | Sexp.List (Sexp.Atom k :: rest) when String.equal k head -> Some rest
      | _ -> None)
    clauses

(* Count headed clauses without accepting malformed lookalikes. Used by closed
   runtime declarations where "first one wins" would make duplicate authority
   ambiguous. *)
let clause_count head clauses =
  List.fold_left
    (fun count -> function
      | Sexp.List (Sexp.Atom k :: _) when String.equal k head -> count + 1
      | _ -> count)
    0 clauses

let nonempty_bounded max_len value =
  let len = String.length value in
  len > 0 && len <= max_len

let semantic_tag value =
  let len = String.length value in
  let first = function
    | 'a' .. 'z' | '0' .. '9' -> true
    | _ -> false
  in
  let rest = function
    | 'a' .. 'z' | '0' .. '9' | '.' | '_' | ':' | '/' | '-' -> true
    | _ -> false
  in
  let rec loop index =
    index = len || (rest value.[index] && loop (index + 1))
  in
  len > 0 && len <= 128 && first value.[0] && loop 1

(* A required single-atom clause (head S). *)
(* All single-atom clauses with the given head (head S)* (ADR-0044). *)
let all_atoms head clauses =
  List.filter_map
    (function
      | Sexp.List [Sexp.Atom k; Sexp.Atom s] when String.equal k head -> Some s
      | _ -> None)
    clauses

(* Parse each element of a list, short-circuiting on the first error. *)
let parse_list parse xs =
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | hd :: tl ->
      let* x = parse hd in
      go (x :: acc) tl
  in
  go [] xs

let narrative_keys = ["who"; "what"; "when"; "where"; "why"; "how"; "extent"; "examples"]

(* Run the property checks (ADR-0147/0148) plus governance (ADR-0149).
   Accumulates every violation rather than failing on the first. *)
let known_laws = ["growth-rate"; "decay-rate"; "diffusivity"; "gravity"; "activation-energy"]
let is_number s = Option.is_some (float_of_string_opt s)
let is_pos_int s = match int_of_string_opt s with Some n -> n > 0 | None -> false

(* All elements of a clause body are numeric atoms, and there are exactly n. *)
let is_vec n xs =
  List.length xs = n
  && List.for_all (function Sexp.Atom a -> is_number a | _ -> false) xs

let validate_world (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add e = errs := e :: !errs in
  let body =
    match s with
    | Sexp.List (Sexp.Atom "world" :: Sexp.Atom _ :: rest) -> rest
    | _ -> add (World_missing "(world NAME ...)"); []
  in

  (* the flavor carries a FULL rosetta too (ADR-0201/0203 option B): IVO + every
     journalistic key — the same bar as a node. Comments are forbidden, so the
     rosetta is the flavor's sole carrier of context. The schema is closed: a
     missing required key, or an unknown key, is a hard error (skip not). *)
  (match section "rosetta" body with
   | None -> add (World_missing "rosetta — the flavor's context (ADR-0201)")
   | Some r ->
     (match find_clause "intent" r with
      | Some [Sexp.Atom _] -> ()
      | _ -> add (World_missing "rosetta (intent \"…\")"));
     List.iter
       (fun k ->
         match find_clause k r with
         | Some (_ :: _) -> ()
         | _ -> add (World_missing (Printf.sprintf "rosetta (%s …)" k)))
       ("values" :: "outcomes" :: narrative_keys);
     let known = "intent" :: "values" :: "outcomes" :: narrative_keys in
     List.iter
       (function
         | Sexp.List (Sexp.Atom k :: _) ->
           if not (List.mem k known) then
             add (World_missing (Printf.sprintf "unknown rosetta key '%s' (the rosetta schema is closed)" k))
         | _ -> add (World_missing "malformed rosetta clause (not a headed list)"))
       r);

  (* laws — every known law present, each numeric; no unknown laws *)
  (match section "laws" body with
   | None -> add (World_missing "laws")
   | Some laws ->
     let seen = Hashtbl.create 8 in
     List.iter
       (function
         | Sexp.List [Sexp.Atom k; Sexp.Atom n] ->
           Hashtbl.replace seen k ();
           if not (List.mem k known_laws) then add (World_missing ("unknown law " ^ k));
           if not (is_number n) then add (World_bad_number n)
         | _ -> add (World_missing "law (key value)"))
       laws;
     List.iter (fun k -> if not (Hashtbl.mem seen k) then add (World_missing ("law " ^ k))) known_laws);

  (* continent — grid (positive ints), quadrants (≥1, each a 4-vec), seed (4-vec, optional) *)
  (match section "continent" body with
   | None -> add (World_missing "continent")
   | Some cont ->
     (match find_clause "grid" cont with
      | Some g ->
        let dim k = match find_clause k g with Some [Sexp.Atom a] -> a | _ -> "" in
        if not (is_pos_int (dim "width") && is_pos_int (dim "height")) then add World_bad_grid
      | None -> add World_bad_grid);
     (match find_clause "quadrants" cont with
      | None -> add (World_missing "quadrants")
      | Some [] -> add World_empty_quadrants
      | Some qs ->
        List.iter
          (function
            | Sexp.List (Sexp.Atom qname :: rest) ->
              (match find_clause "k" rest with
               | Some ks when is_vec 4 ks -> ()
               | _ -> add (World_bad_quadrant qname))
            | _ -> add (World_bad_quadrant "?"))
          qs);
     (match find_clause "seed" cont with
      | None -> ()
      | Some seed ->
        (match find_clause "structure" seed with
         | Some xs when is_vec 4 xs -> ()
         | _ -> add World_bad_seed)));

  (* lexicon — ≥1 action; each a transform (channel int, delta, demand 4-vec) or sense (demand 4-vec) *)
  (match section "lexicon" body with
   | None -> add (World_missing "lexicon")
   | Some [] -> add World_empty_lexicon
   | Some acts ->
     List.iter
       (function
         | Sexp.List (Sexp.Atom "action" :: Sexp.Atom aname :: clauses) ->
           let demand_ok c = match find_clause "demand" c with Some d -> is_vec 4 d | None -> false in
           let ok =
             match find_clause "transform" clauses with
             | Some t ->
               (match find_clause "channel" t with Some [Sexp.Atom c] -> Option.is_some (int_of_string_opt c) | _ -> false)
               && (match find_clause "delta" t with Some [Sexp.Atom d] -> is_number d | _ -> false)
               && demand_ok t
             | None ->
               (match find_clause "sense" clauses with Some sn -> demand_ok sn | None -> false)
           in
           if not ok then add (World_bad_action aname)
         | _ -> add (World_bad_action "?"))
       acts);

  match !errs with [] -> Ok () | es -> Error (List.rev es)

(* ---- Config dialect (ADR-0174) -------------------------------------------
   A config rune is (config SECTION...) where each SECTION is (name CHILD...)
   and each CHILD is a value atom (a leaf's value) or another atom-headed
   sub-list. The ADE's runtime config grounds through scry, the canonical
   parser/validator. v1 checks structural well-formedness: every clause is an
   atom-headed list. Round-trips (emit as-is; the rune is the canonical form).
   Typed and per-key invariant checks are staged. *)
let validate_config (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add e = errs := Config_error e :: !errs in
  let rec walk = function
    | Sexp.Atom _ -> ()                              (* a value atom — a leaf's value *)
    | Sexp.List [] -> add "empty list — every clause needs a head atom"
    | Sexp.List (Sexp.Atom _ :: rest) -> List.iter walk rest
    | Sexp.List (Sexp.List _ :: _) -> add "a clause must be headed by an atom, not a list"
  in
  (match s with
   | Sexp.List (Sexp.Atom "config" :: rest) -> List.iter walk rest
   | _ -> add "a config rune must be (config …)");
  match !errs with [] -> Ok () | es -> Error (List.rev es)

(* ---- Workspace + Forge dialects (ADR-0281) --------------------------------
   The root manifest's un-join from the tagged-union `workspace.forge` into a
   categorical-coproduct pair (Mac Lane CH.III): `pies.workspace.rune` carries
   the workspace's identity-declaring clauses (project / check / install / bin);
   `pies.forge.rune` carries the forge's build recipe (step …). Both are
   consumer-parsed structures (forge binary + Pies.UI.Workspace own their own
   structural parsing); scry validates structural well-formedness — every
   clause atom-headed — and round-trips the canonical rune. The shape is
   (workspace NAME …) / (forge NAME …); the instance NAME is required, matching
   the (workspace pies …) form's second token. *)
let validate_workspace_or_forge ~(head : string) (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add e = errs := Config_error e :: !errs in
  let rec walk = function
    | Sexp.Atom _ -> ()                              (* a value atom — a leaf's value *)
    | Sexp.List [] -> add "empty list — every clause needs a head atom"
    | Sexp.List (Sexp.Atom _ :: rest) -> List.iter walk rest
    | Sexp.List (Sexp.List _ :: _) -> add "a clause must be headed by an atom, not a list"
  in
  (match s with
   | Sexp.List (Sexp.Atom h :: Sexp.Atom _name :: rest) when String.equal h head ->
     List.iter walk rest
   | Sexp.List (Sexp.Atom h :: _) when String.equal h head ->
     add (Printf.sprintf "a (%s …) rune needs an instance name: (%s NAME …)" head head)
   | _ ->
     add (Printf.sprintf "a %s rune must be (%s NAME …)" head head));
  match !errs with [] -> Ok () | es -> Error (List.rev es)

(* Read incrementally rather than seeking for a length. Besides regular files,
   this admits an explicit `-` stdin capability for bounded service adapters.
   The parser and every validation rail remain identical; only the transport
   stops assuming its input is seekable. *)
(* The limits of Scry, version 3 (fsm/rune-scry-limits-v3): one table, derived from the corpus, read by every refusal below.
   Capacity is the next strict binary above the headroom times the measured maximum: the largest source in the corpus is
   1,895,331 bytes, so 4 times that is 2^23 (8 MiB); the largest quoted string is 8,189 bytes, so 64 times that is 2^19. The
   v1 constants (131072, 8192, 8194, 4096, 8192) are superseded. Measured at the cap: a machine of 8 MiB runs in seconds
   (growth is roughly quadratic, see req/machine-data-surface-v1.md). HexPayload (8194) and Identifier (128) are classes of
   their own and do not scale with a file; depth does not either. *)
let limit_source = 8_388_608           (* 2^23 *)
let limit_ir = 16_777_216              (* 2^24, twice the source: the IR carries the source and the narrative *)
let limit_string = 524_288             (* 2^19, a decoded quoted string and a semantic string *)
let limit_atom_transport = limit_string + 2
let limit_nodes = 4_194_304            (* 2^22, one node per two bytes of source capacity *)
let limit_lists = 2_097_152            (* 2^21 *)
let limit_atoms = 2_097_152            (* 2^21 *)
let limit_depth = 32
let public_source_limit = limit_source
let public_ir_limit = limit_ir

exception Scry_exit of int

type scry_meter = {
  mutable argv_bytes : int64;
  mutable source_bytes : int64;
  mutable syntax_nodes : int64;
  mutable atom_bytes : int64;
  mutable constructs : int64;
  mutable edges : int64;
  mutable name_comparisons : int64;
  mutable endpoint_comparisons : int64;
  mutable reachability_comparisons : int64;
  mutable signal_comparisons : int64;
  mutable criteria_nodes : int64;
  mutable dnf_clauses : int64;
  mutable dnf_literals : int64;
  mutable rung_comparisons : int64;
  mutable ir_nodes : int64;
  mutable ir_bytes : int64;
  mutable phase : int;
}

let new_meter () =
  { argv_bytes = 0L; source_bytes = 0L; syntax_nodes = 0L; atom_bytes = 0L;
    constructs = 0L; edges = 0L; name_comparisons = 0L;
    endpoint_comparisons = 0L; reachability_comparisons = 0L;
    signal_comparisons = 0L; criteria_nodes = 0L; dnf_clauses = 0L;
    dnf_literals = 0L; rung_comparisons = 0L; ir_nodes = 0L; ir_bytes = 0L;
    phase = 1 }

let active_meter = ref (new_meter ())
let captured_source = ref ""
let captured_stdout = Buffer.create 65_536
let captured_stderr = Buffer.create 4096

let reset_scry_observation argv =
  active_meter := new_meter ();
  (!active_meter).argv_bytes <-
    List.fold_left (fun total value -> Int64.add total (Int64.of_int (String.length value))) 0L argv;
  captured_source := "";
  Buffer.clear captured_stdout;
  Buffer.clear captured_stderr

let print_string value = Buffer.add_string captured_stdout value
let prerr_string value = Buffer.add_string captured_stderr value
let prerr_endline value = Buffer.add_string captured_stderr value; Buffer.add_char captured_stderr '\n'
let exit status = raise (Scry_exit status)

let rec sexp_counts = function
  | Sexp.Atom value -> (1L, Int64.of_int (String.length value))
  | Sexp.List values ->
      List.fold_left
        (fun (nodes, bytes) child ->
           let child_nodes, child_bytes = sexp_counts child in
           (Int64.add nodes child_nodes, Int64.add bytes child_bytes))
        (1L, 0L) values

let refuse_public_transport () =
  prerr_string
    "rune scry requires regular-file SOURCE and regular-file .rune.ir output; use a file adapter before invoking Scry";
  exit 2

let read_file path =
  if String.equal path "-" then refuse_public_transport ();
  try
    let bytes = Custody.read_regular path public_source_limit in
    captured_source := bytes;
    (!active_meter).source_bytes <- Int64.of_int (String.length bytes);
    bytes
  with Failure message ->
    if String.equal message "source-bound" then begin
      prerr_endline (Printf.sprintf "scry: source bound exceeded (maximum %d bytes)" limit_source);
      exit 3
    end;
    refuse_public_transport ()

let check_public_lexical_bounds source =
  let length = String.length source in
  let depth = ref 0 and nodes = ref 0 and atoms = ref 0 and lists = ref 0 in
  let in_string = ref false and escaped = ref false and atom_length = ref 0 in
  let string_length = ref 0 in
  let finish_atom () =
    if !atom_length > 0 then begin
      incr atoms;
      incr nodes;
      if !atom_length > limit_atom_transport then begin
        prerr_endline (Printf.sprintf "scry: atom transport bound exceeded (maximum %d bytes)" limit_atom_transport);
        exit 3
      end;
      atom_length := 0
    end
  in
  for index = 0 to length - 1 do
    let byte = source.[index] in
    if !in_string then begin
      if !escaped then (escaped := false; incr string_length)
      else if byte = '\\' then escaped := true
      else if byte = '"' then begin
        in_string := false;
        incr atoms;
        incr nodes;
        if !string_length > limit_string then begin
          prerr_endline (Printf.sprintf "scry: decoded string bound exceeded (maximum %d bytes)" limit_string);
          exit 3
        end;
        string_length := 0
      end else incr string_length
    end else
      match byte with
      | '"' -> finish_atom (); in_string := true
      | '(' ->
          finish_atom (); incr depth; incr lists; incr nodes;
          if !depth > limit_depth then begin
            prerr_endline (Printf.sprintf "scry: nesting bound exceeded (maximum %d)" limit_depth);
            exit 3
          end
      | ')' -> finish_atom (); decr depth
      | ' ' | '\t' | '\r' | '\n' -> finish_atom ()
      | _ -> incr atom_length
  done;
  finish_atom ();
  if !nodes > limit_nodes || !lists > limit_lists || !atoms > limit_atoms then begin
    prerr_endline "scry: syntax cardinality bound exceeded";
    exit 3
  end;
  (!active_meter).syntax_nodes <- Int64.of_int !nodes

let lowercase_hex value =
  String.for_all
    (function '0' .. '9' | 'a' .. 'f' -> true | _ -> false)
    value

let quoted_string_field_heads =
  [ "intent"; "values"; "outcomes"; "who"; "what"; "when"; "where";
    "why"; "how"; "extent"; "examples"; "precondition"; "rationale";
    "row-key-preimage"; "row-order"; "aggregate-preimage"; "path-law";
    "duplicate-law"; "scope" ]

(* Closed public field-role table.  These are grammar roles, not spelling
   heuristics: only an argument of a listed field head receives the role. *)
let digest_hex_field_heads =
  [ "DCBUILD3_sha256"; "DCCARGO3_sha256";
    "a_joint_tree_sha256_or_zero"; "aggregate-sha256";
    "b_joint_tree_sha256_or_zero"; "cargo_sha256"; "dc0g1_sha256";
    "dc0g2_sha256"; "dc0i1_sha256"; "dc0p1_sha256"; "dc0s2_sha256";
    "executable_sha256"; "fabric_sha256"; "inner_manifest_sha256_or_zero";
    "ir-sha256"; "ir_sha256"; "mu_receipt_sha256";
    "outer_dc0c1_sha256_or_zero"; "post_overlay_tree_sha256";
    "proof_sha256"; "public_manifest_sha256"; "rustc_sha256";
    "scry-executable-sha256"; "sha256"; "source-sha256";
    "source_review_sha256"; "source_sha256"; "stage0_result_tree_sha256";
    "stage1_result_tree_sha256"; "typed_ir_sha256"; "v2_contract_sha256";
    "v2_fsm_sha256" ]

let decimal_u64_field_heads =
  [ "allocation-count"; "allocation_count"; "artifact-count";
    "byte-length"; "capacity"; "child-count"; "child_evidence_count";
    "count"; "detail"; "fact-count"; "input-length"; "ir-length";
    "ir_length"; "item-count"; "length"; "limit"; "memory";
    "offset"; "ordinal"; "phase"; "receipt-count"; "row-count";
    "row_count"; "size"; "source-length"; "source_length";
    "status"; "subject-count"; "target-row-count"; "tool-count";
    "version"; "work" ]

type public_atom_context =
  | Identifier
  | Semantic_string
  | Hex_payload
  | Digest_hex
  | Decimal_u64
  | Bcm_context
  | Literal_context

let check_public_atom_taxonomy sexp =
  let refuse message = prerr_endline ("scry: " ^ message); exit 3 in
  let check_identifier value =
    let size = String.length value in
    if size = 0 || size > 128 then
      refuse "semantic Identifier bound exceeded (maximum 128 bytes)"
  in
  let check_hex_payload value =
    let size = String.length value in
    if size > 8194 || size mod 2 <> 0 || not (lowercase_hex value) then
      refuse "typed HexPayload must be lowercase even hexadecimal of at most 8194 characters"
  in
  let check_digest_hex value =
    if String.length value <> 64 || not (lowercase_hex value) then
      refuse "typed DigestHex64 must be exactly 64 lowercase hexadecimal characters"
  in
  let check_decimal_u64 value =
    let size = String.length value in
    let digits = size > 0 && String.for_all (function '0' .. '9' -> true | _ -> false) value in
    let canonical = size = 1 || (size > 1 && value.[0] <> '0') in
    let in_range =
      size < 20 ||
      (size = 20 && String.compare value "18446744073709551615" <= 0)
    in
    if not digits || not canonical || not in_range then
      refuse "typed DecimalU64 must be canonical unsigned decimal in range 0..18446744073709551615"
  in
  let rec walk context = function
    | Sexp.Atom value ->
        (match context with
         | Semantic_string ->
             if String.length value > limit_string then
               refuse (Printf.sprintf "semantic string bound exceeded (maximum %d bytes)" limit_string)
         | Hex_payload -> check_hex_payload value
         | Digest_hex -> check_digest_hex value
         | Decimal_u64 -> check_decimal_u64 value
         | Identifier | Bcm_context | Literal_context -> check_identifier value)
    | Sexp.List values ->
        let head = match values with Sexp.Atom value :: _ -> Some value | _ -> None in
        let exact_hex =
          match context, values with
          | Literal_context, [ Sexp.Atom "hex"; Sexp.Atom _ ] -> true
          | _ -> false
        in
        let exact_literal =
          match context, values with
          | Bcm_context, [ Sexp.Atom "literal"; Sexp.List _ ] -> true
          | _ -> false
        in
        let exact_bcm =
          match values with
          | [ Sexp.Atom "byte-chunk-materialize-v4"; Sexp.List _ ] -> true
          | _ -> false
        in
        List.iteri
          (fun index child ->
             let child_context =
               if index = 0 then Identifier
               else if exact_hex && index = 1 then Hex_payload
               else if exact_literal && index = 1 then Literal_context
               else if exact_bcm && index = 1 then Bcm_context
               else
                 match head with
                 | Some "entry" when index = List.length values - 1 -> Semantic_string
                 | Some name when List.mem name quoted_string_field_heads -> Semantic_string
                 | Some name when List.mem name digest_hex_field_heads && index = 1 -> Digest_hex
                 | Some name when List.mem name decimal_u64_field_heads && index = 1 -> Decimal_u64
                 | _ -> Identifier
             in
             walk child_context child)
          values
  in
  walk Identifier sexp;
  let _, bytes = sexp_counts sexp in
  (!active_meter).atom_bytes <- bytes;
  (!active_meter).constructs <- (!active_meter).syntax_nodes;
  (!active_meter).name_comparisons <-
    Int64.mul (!active_meter).syntax_nodes (!active_meter).syntax_nodes

let emit_public_ir sexp =
  let bytes = Sexp.to_string_hum sexp ^ "\n" in
  if String.length bytes > public_ir_limit then begin
    prerr_endline (Printf.sprintf "scry: canonical IR bound exceeded (maximum %d bytes)" limit_ir);
    exit 3
  end;
  (!active_meter).ir_bytes <- Int64.of_int (String.length bytes);
  let nodes, _ = sexp_counts sexp in
  (!active_meter).ir_nodes <- nodes;
  print_string bytes

let stage0_max_input_bytes = 2 * 1024 * 1024

let read_stage0_file ~kind path =
  if String.equal path "-" then
    Error (Printf.sprintf "Stage0 %s must be a bounded regular file, not stdin" kind)
  else
    try
      let path_stat = Unix.lstat path in
      if path_stat.Unix.st_kind <> Unix.S_REG then
        Error (Printf.sprintf "Stage0 %s path is not a regular file" kind)
      else
        let fd = Unix.openfile path [ Unix.O_RDONLY; Unix.O_NONBLOCK ] 0 in
        Fun.protect ~finally:(fun () -> Unix.close fd) (fun () ->
        let opened_stat = Unix.fstat fd in
        if opened_stat.Unix.st_kind <> Unix.S_REG
           || opened_stat.Unix.st_dev <> path_stat.Unix.st_dev
           || opened_stat.Unix.st_ino <> path_stat.Unix.st_ino then
          Error (Printf.sprintf "Stage0 %s is not a regular file" kind)
        else
        let buffer = Buffer.create 4096 in
        let chunk = Bytes.create 4096 in
        let rec loop remaining =
          if remaining < 0 then Error (Printf.sprintf "Stage0 %s exceeds %d bytes" kind stage0_max_input_bytes)
          else
            let requested = min (Bytes.length chunk) (remaining + 1) in
            match Unix.read fd chunk 0 requested with
            | 0 -> Ok (Buffer.contents buffer)
            | count ->
              if count > remaining then
                Error (Printf.sprintf "Stage0 %s exceeds %d bytes" kind stage0_max_input_bytes)
              else begin
                Buffer.add_subbytes buffer chunk 0 count;
                loop (remaining - count)
              end
        in
        loop stage0_max_input_bytes)
    with
    | Unix.Unix_error (error, operation, _) ->
      Error (Printf.sprintf "%s: %s" operation (Unix.error_message error))

(* ---- Filename shape-suffix gate (ADR-0280) --------------------------------
   Typed runes may carry a shape-typed filename suffix `.<shape>.rune` whose
   `<shape>` MUST match the parsed top-level form's head. The bare `.rune`
   form is accepted during the transition window (ADR-0280 §"Bare `.rune`
   accepted during transition"). An unrecognized typed suffix is a hard
   error (skip-not per ADR-0203).

   The recognized-suffix set begins as {machine, realm, world, config} —
   the census set plus the validator-known but currently-unused config —
   and extends per ADR-0264 earned-only when a new top-level form lands.
   ADR-0281 earns {workspace, forge}: the root manifest's un-join from the
   tagged-union `workspace.forge` into the categorical-coproduct pair
   `pies.workspace.rune` + `pies.forge.rune` (Mac Lane CH.III). The set
   lives next to scry's head dispatch as a single point of truth. *)

let recognized_suffixes = ["machine"; "realm"; "world"; "config"; "workspace"; "forge"; "grounding"; "lattice"; "fold"; "flow"; "domain"; "domain-test"; "composition"]

type filename_shape =
  | Shape_bare              (* `*.rune` with no inner dot before the .rune *)
  | Shape_typed of string   (* `*.<known>.rune` — `<known>` in the recognized set *)
  | Shape_unknown of string (* `*.<unknown>.rune` — `<unknown>` not in the set *)

(* Detect the shape-suffix on a path. Splits the basename on `.`; the
   rightmost segment is required to be `rune`; the segment before that
   (if any) is the candidate shape. *)
let filename_shape path =
  let basename =
    try
      let i = String.rindex path '/' in
      String.sub path (i + 1) (String.length path - i - 1)
    with Not_found -> path
  in
  let parts = String.split_on_char '.' basename in
  match List.rev parts with
  | "rune" :: shape :: _ :: _ ->
    (* basename has the form `<stem>.<shape>.rune` (at least two inner dots
       beyond `.rune`); the rightmost dot-segment before `.rune` is the
       candidate shape. *)
    if List.mem shape recognized_suffixes then Shape_typed shape
    else Shape_unknown shape
  | "rune" :: shape :: [] ->
    (* basename is `<shape>.rune` — single dot. Could be bare (`foo.rune`)
       or shape-typed (`foo.machine.rune` would have hit the prior arm).
       A bare `<name>.rune` always has exactly one dot, so this arm IS the
       bare path. *)
    let _ = shape in
    Shape_bare
  | _ -> Shape_bare  (* defensive: caller's responsibility is to pass *.rune *)

(* ---- Sub-FSM resolution + the composition-bound (ADR-0161/0159) -----------
   When a bounded FSM `(invoke G)`s, its effect signature must contain G's —
   resolution reads `<G>.rune` from the search path, parses it, and unions its
   transitive effect-kind set (G's own effects ∪ everything G invokes). The
   composition-bound then checks that union ⊆ the parent's (permits …). Search
   path: the parent rune's directory, then $SCRY_PATH (colon-separated). *)

let is_atom_boundary contents i =
  if i < 0 || i >= String.length contents then true
  else
    match contents.[i] with
    | 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' | '-' -> false
    | _ -> true

(* Locate the (line, col) of an atom in the source text. 1-indexed; (1,1) if
   not found verbatim. Lightweight scan; good enough for unambiguous names. *)
let locate_atom contents atom =
  let len = String.length contents in
  let alen = String.length atom in
  if alen = 0 then (1, 1)
  else
    let rec scan i line col =
      if i + alen > len then (1, 1)
      else if String.sub contents i alen = atom
           && is_atom_boundary contents (i - 1)
           && is_atom_boundary contents (i + alen)
      then (line, col)
      else
        let c = contents.[i] in
        let line', col' =
          if c = '\n' then (line + 1, 1) else (line, col + 1)
        in
        scan (i + 1) line' col'
    in
    scan 0 1 1

(* the closed rule and subject of the first refusal, when it has one (L16: closed names and integers only) *)
let first_rule : (string * string) option ref = ref None

let error_location contents = function
  | World_bad_number s
  | World_bad_quadrant s
  | World_bad_action s -> locate_atom contents s
  | Node_error_at (_, at) -> locate_atom contents at
  | Rule_error (_, _, _, _, at) -> locate_atom contents at
  | _ -> (1, 1)

(* ============================================================
   Node grammar (ADR-0186/0188/0191) — the honest constructors, the source
   grammar alongside the lowered (actor …) IR. The abstract `node` is written
   with one of three heads: (machine …) the compound sub-FSM, (state …) the
   immobile leaf (no (atom) marker — atomicity is structural), (gate …) the
   DNF-criteria decision node (criteria FSM staged). Effects are MOTION, borne
   by (edge …)s as (verb Domain)*; the immobile state's (permits …) is the
   effect lattice — a compile-time capability bound on the region (ADR-0191
   §2a), checked as: every in-scope edge-effect ⊆ effective(source), the
   meet-fold of enclosing permits. This front parses the grammar and checks:
   the rosetta demand (IVO on every node at parse; the full narrative on the
   root machine); structural closedness (initial ∈ states; edges reference
   declared states/gates); reachability; and the effect lattice. The cross-rune
   composition meet-fold + signal resolution are staged; this proves the
   grammar and its core hold.
   ============================================================ *)

type n_rosetta = {
  n_intent : string;
  n_values : string list;
  n_outcomes : string list;
  (* the journalistic remainder (ADR-0189/0150): who/what/when/where/why/how/
     extent/examples. Optional; folded into the one (rosetta …) rather than a
     sibling (narrative …). Lowers to the actor IR's narrative_block. *)
  n_narrative : (string * string list) list;
}
(* The complete, closed set of typed effects (ADR-0185/0188): the sense/act ×
   create/destroy product — CRUD over the holofractal. read/write touch a
   domain's state; create/destroy touch its existence. invoke is composition
   (ADR-0159), not an effect. The grammar admits only these four verbs. *)
type n_verb = VRead | VWrite | VCreate | VDestroy
let verb_name = function VRead -> "read" | VWrite -> "write" | VCreate -> "create" | VDestroy -> "destroy"
type n_effect = { ef_verb : n_verb; ef_domain : string }
(* A typed inter-node reference (ADR-0188/0189): (ref RELATION TARGET). The
   relation vocabulary is a closed type (a relation-FSM, ADR-0189); the target
   resolves as a node-anchor (ADR-0188). Here: relation ∈ the closed set, target
   well-formed; the relation-rules (DAG/status-effect) + cross-rune resolution
   are staged. *)
type n_ref = { r_rel : string; r_target : string }
(* the gate-criteria policy algebra (ADR-0202 / criteria-grammar.md): a criterion
   is a boolean tree over a CLOSED predicate set — three combinators (all/any/not),
   no override algebra. The principal/self/world are the ambient Reader env, never
   arguments; a predicate's args name only a node/object. *)
type tier = TBool | TMaybe | TMu
type crit =
  | CPred of string * string list   (* a predicate literal: pname + atom args *)
  | CAll of crit list               (* ∧ *)
  | CAny of crit list               (* ∨ *)
  | CNot of crit                    (* ¬; NNF pushes it to literals *)
(* a relation declaration (ADR-0202 §6 / criteria-grammar.md): a relation predicate
   resolves by bounded reachability over the typed-ref graph; the declaration names
   which ref-kinds it (walks …) and its (bound well-founded|recursive) — well-founded
   gets a static depth, recursive an explicit runtime visited-set. The full
   type-closure proof over the holofractal type graph (0189) is staged; here the
   declaration is parsed, completeness-checked, and bound to its criteria uses. *)
type reldecl = {
  rd_name : string;
  rd_rosetta : n_rosetta;
  rd_walks : string list;   (* the typed-ref kinds this relation may traverse *)
  rd_bound : string;        (* "well-founded" | "recursive" *)
}
(* a world-state condition (ADR-0202 §3, unstaged): a declared 0-arg bool predicate
   a gate's criteria read from the world Env (e.g. clear-of-people). Like a relation,
   it must be DECLARED (closed vocab, skip not); unlike one it carries no graph
   walk — it is a substrate read, bool-tier (resolved at runtime, like authenticated). *)
type conddecl = {
  cd_name : string;
  cd_rosetta : n_rosetta;
}
type finite_input = {
  fi_symbol_type : string;
  fi_width : int;
  fi_max_count : int;
  fi_on_symbol_cost : int64;
  fi_on_end_cost : int64;
  fi_transition_cost : int64;
  fi_emit_cost : int64;
}
type finite_input_label =
  | FSymbol of { fil_type : string; fil_literal : string; fil_bytes : string }
  | FAny of string   (* (on-symbol TYPE any): every symbol of the type; a data machine only *)
  | FEnd
(* an edge is MOTION (ADR-0191 §2): it carries the effect of the transition it
   is — the closed-verb (verb Domain)* — plus its emitted signals and an
   optional gateref. The effect lives on the edge; the state is immobile. *)
type n_edge = {
  e_from : string;
  e_to : string;
  e_gate : string option;
  (* The exact child-machine identity whose successful settlement is required
     before this motion may advance (ADR-0149/0159).  This is not a dependency
     hint: it lowers into the actor IR as `(invoke F)` and remains an executable
     obligation in every admitted target. *)
  e_invoke : string option;
  e_emits : string list;
  e_input : finite_input_label option;
  e_effects : n_effect list;
  (* the motion's own rosetta delta (ADR-0192): the meaning of the crossing.
     Intent required; the rest folds from the containing machine (Reader-fold,
     ADR-0186 §6). This is where an edge's context lives — never a comment. *)
  e_rosetta : n_rosetta option;
  (* Hoare 1969 precondition on the motion (ADR-0282 §V2): the declarative
     predicate that must hold over the FROM state's rosetta for the edge to
     fire honestly. Optional — backward-compat with V1 edges. Pure
     declarative; no predicate engine at this layer. Empty string is
     forbidden (skip-not per ADR-0203). *)
  e_precondition : string option;
  (* Level 3 data forms (req/machine-data-surface-v1.md, fsm/rune-scry-data-forms-v1): the (next C EXPR) writes and the
     (on-value C SET) scrutinee of the edge, kept as the forms the author wrote and typed by data_errors below. Empty
     for every source that does not use them, so the IR of such a source is unchanged. *)
  e_next : Sexp.t list;
  e_on_value : Sexp.t option;
  e_output : Sexp.t list;   (* the one (output BYTE ...) clause of a data edge, or none: declared bytes, never a write *)
}
(* a component of the product: one node of a finite number of states, (u N) for N from 0 to 64 or an enum of names *)
type comp_ty = CU of int | CEnum of string list
(* the honest constructor (ADR-0191 §1 / 0192): the abstract `node` is written as
   one of four heads. KState is the immobile leaf (NAtom); KMachine the compound
   sub-FSM (NCompound); KGate the DNF-criteria decision node (criteria FSM
   staged); KSignal an emitted output token (atomic, rosetta-bearing) — the
   machine's declared output lexicon (ADR-0192; LSP + tightness, ADR-0148). *)
type n_kind = KMachine | KState | KGate | KSignal
type n_body =
  | NAtom
  | NCompound of {
      n_initial : string;
      n_states : node list;
      n_gates : node list;
      n_signals : node list;
      n_edges : n_edge list;
      n_relations : reldecl list;
      n_conditions : conddecl list;
      n_input : finite_input option;
      n_exits : (string * string) list option;
      n_components : (string * comp_ty) list;
    }
and node = {
  n_name : string;
  n_kind : n_kind;
  n_rosetta : n_rosetta;
  (* the effect lattice element on this region (ADR-0191 §2a): the verbs
     permitted within it. None = unbounded (lattice top); Some vs = only those.
     The effective bound at a node is the meet (∩) of its own permits and every
     enclosing scope's — checked against each in-scope edge's effects. *)
  n_permits : n_verb list option;
  n_refs : n_ref list;
  (* the gate's criteria (ADR-0202): present only on KGate, None elsewhere. A gate
     with no criteria is always-compelled (lattice top of the decision). *)
  n_criteria : crit option;
  n_body : n_body;
}

(* The closed relation vocabulary (ADR-0189) — eventually an authored
   relation-FSM rune; the closed set here mirrors the ley dialect. *)
let known_relations = [ "depends-on"; "refines"; "supersedes"; "implements"; "compiles-to" ]

let parse_rosetta (clauses : Sexp.t list) : (n_rosetta, error) result =
  match section "rosetta" clauses with
  | None ->
    Error (Node_error "missing required (rosetta …) — every node carries its own IVO (T4, ADR-0187)")
  | Some r ->
    let* n_intent =
      match find_clause "intent" r with
      | Some [Sexp.Atom s] -> Ok s
      | _ -> Error (Node_error "rosetta missing (intent S)")
    in
    let* n_values =
      match find_clause "values" r with Some xs -> atoms xs | None -> Ok []
    in
    let* n_outcomes =
      match find_clause "outcomes" r with Some xs -> atoms xs | None -> Ok []
    in
    (* journalism: every (key S+) clause whose key is in the fixed lens set, in
       source order. A clause with an unknown key (and not intent/values/
       outcomes) is rejected — the schema is closed (ADR-0150). *)
    let* n_narrative =
      let rec go acc = function
        | [] -> Ok (List.rev acc)
        | Sexp.List (Sexp.Atom k :: vals) :: tl
          when List.mem k narrative_keys ->
          if List.mem_assoc k acc then
            Error (Node_error (Printf.sprintf "duplicate rosetta key: %s" k))
          else
            let* vs = atoms vals in
            if vs = [] then Error (Node_error (Printf.sprintf "rosetta (%s …) must be non-empty" k))
            else go ((k, vs) :: acc) tl
        | Sexp.List (Sexp.Atom k :: _) :: tl
          when k = "intent" || k = "values" || k = "outcomes" -> go acc tl
        | Sexp.List (Sexp.Atom k :: _) :: _ ->
          Error (Node_error (Printf.sprintf
            "rosetta key '%s' is not intent/values/outcomes nor one of who/what/when/where/why/how/extent/examples (ADR-0150)" k))
        | _ :: tl -> go acc tl
      in
      go [] r
    in
    (* the delta model (ADR-0192): only `intent` is required here — the element's
       irreducible own meaning. values/outcomes/narrative are deltas that fold
       from the containing machine (Reader-fold). Effective completeness — the
       folded result carrying full IVO + narrative — is demanded in validation,
       where the root has no parent to inherit from and so must be self-complete. *)
    Ok { n_intent; n_values; n_outcomes; n_narrative }

let verb_of = function
  | "reads" -> Some VRead
  | "writes" -> Some VWrite
  | "creates" -> Some VCreate
  | "destroys" -> Some VDestroy
  | _ -> None

(* edge-borne effects (ADR-0191 §2): the closed-verb (verb Domain) clauses that
   appear directly among an edge's clauses — the motion's effect. *)
let parse_edge_effects (clauses : Sexp.t list) : n_effect list =
  List.filter_map
    (function
      | Sexp.List [ Sexp.Atom v; Sexp.Atom d ] ->
        (match verb_of v with Some ef_verb -> Some { ef_verb; ef_domain = d } | None -> None)
      | _ -> None)
    clauses

(* the effect gate: (permits read write create destroy)? — the allowable kinds,
   named bare (matching verb_name, ADR-0164's depth-0 grant). Absent ⇒ unbounded.
   Note: effects use the verb form (reads/writes); permits use the bare kind. *)
let verb_of_kind = function
  | "read" -> Some VRead
  | "write" -> Some VWrite
  | "create" -> Some VCreate
  | "destroy" -> Some VDestroy
  | _ -> None

let parse_n_permits (clauses : Sexp.t list) : (n_verb list option, error) result =
  match section "permits" clauses with
  | None -> Ok None
  | Some xs ->
    (* closed and exact: an unknown verb, a repeated verb or a non-atom is a refusal and never silently dropped,
       so a typo can never narrow a capability bound to the empty set without a word *)
    let rec go acc = function
      | [] -> Ok (Some (List.rev acc))
      | Sexp.Atom v :: tl -> (
          match verb_of_kind v with
          | None ->
            Error (Node_error_at
                     (Printf.sprintf "(permits …): '%s' is not a verb kind (one of read write create destroy)" v, v))
          | Some k ->
            if List.mem k acc then
              Error (Node_error_at (Printf.sprintf "(permits …): '%s' appears twice" v, v))
            else go (k :: acc) tl)
      | Sexp.List _ :: _ -> Error (Node_error "(permits …) takes verb atoms only")
    in
    go [] xs

let parse_n_refs (clauses : Sexp.t list) : n_ref list =
  List.filter_map
    (function
      | Sexp.List [ Sexp.Atom "ref"; Sexp.Atom r_rel; Sexp.Atom r_target ] ->
        Some { r_rel; r_target }
      | _ -> None)
    clauses

(* skip not, kill on sight (the bool rail must not nap): the clause-bag is CLOSED.
   After the by-kind selectors run, every clause must be a recognized head — an
   unknown clause is a hard error, never silently ignored. *)
let reject_unknown_clauses ~(ctx : string) ~(allowed : string list)
    (clauses : Sexp.t list) : (unit, error) result =
  let rec go = function
    | [] -> Ok ()
    | Sexp.List (Sexp.Atom h :: _) :: tl ->
      if List.mem h allowed then go tl
      else
        Error (Node_error
                 (Printf.sprintf "%s: unknown clause (%s …) — the grammar is closed (skip not)" ctx h))
    | _ :: _ -> Error (Node_error (Printf.sprintf "%s: malformed clause (not a headed list)" ctx))
  in
  go clauses

(* Native semantic operations are runtime declarations, not grounding tags.
   Their clause bags are deliberately closed and total so consumers can retain
   them as content-addressed authority without reparsing prose. *)
let semantic_error head name message =
  Error
    (Node_error_at
       (Printf.sprintf "%s '%s': %s" head name message, name))

let require_semantic_clauses ~node_head ~node_name ~declaration ~allowed clauses =
  let* () =
    reject_unknown_clauses
      ~ctx:(Printf.sprintf "%s '%s' (%s …)" node_head node_name declaration)
      ~allowed clauses
  in
  match List.find_opt (fun key -> clause_count key clauses <> 1) allowed with
  | None -> Ok ()
  | Some key ->
    semantic_error node_head node_name
      (Printf.sprintf "(%s …) requires exactly one (%s …) clause" declaration key)

let validate_semantic_tags ~node_head ~node_name ~declaration clauses =
  match find_clause "tags" clauses with
  | Some xs ->
    (match atoms xs with
     | Ok tags
       when List.length tags <= 64
            && List.for_all semantic_tag tags
            && List.sort_uniq String.compare tags = tags -> Ok ()
     | Ok _ ->
       semantic_error node_head node_name
         (Printf.sprintf
            "(%s …) tags must be sorted, unique normalized semantic tag atoms"
            declaration)
     | Error _ ->
       semantic_error node_head node_name
         (Printf.sprintf "(%s …) tags must be a flat atom list" declaration))
  | None -> assert false

let validate_semantic_read ~node_head ~node_name clauses =
  let declaration = "semantic-read" in
  let allowed = [ "semantic-key"; "tags"; "purpose"; "required"; "limit" ] in
  let* () =
    require_semantic_clauses ~node_head ~node_name ~declaration ~allowed clauses
  in
  let* () =
    match find_clause "semantic-key" clauses with
    | Some [Sexp.Atom value] when nonempty_bounded 512 value -> Ok ()
    | _ ->
      semantic_error node_head node_name
        "(semantic-read …) semantic-key must be one non-empty atom of at most 512 bytes"
  in
  let* () = validate_semantic_tags ~node_head ~node_name ~declaration clauses in
  let* () =
    match find_clause "purpose" clauses with
    | Some [Sexp.Atom value] when nonempty_bounded 128 value -> Ok ()
    | _ ->
      semantic_error node_head node_name
        "(semantic-read …) purpose must be one non-empty atom of at most 128 bytes"
  in
  let* () =
    match find_clause "required" clauses with
    | Some [Sexp.Atom ("true" | "false")] -> Ok ()
    | _ ->
      semantic_error node_head node_name
        "(semantic-read …) required must be true or false"
  in
  match find_clause "limit" clauses with
  | Some [Sexp.Atom value] ->
    (match int_of_string_opt value with
     | Some limit when limit >= 1 && limit <= 256 -> Ok ()
     | _ ->
       semantic_error node_head node_name
         "(semantic-read …) limit must be an integer from 1 through 256")
  | _ ->
    semantic_error node_head node_name
      "(semantic-read …) limit must be an integer from 1 through 256"

let validate_semantic_elevation ~node_head ~node_name ~tier clauses =
  let declaration = "semantic-elevation" in
  let allowed = [ "semantic-key"; "tags"; "scope" ] in
  let* () =
    require_semantic_clauses ~node_head ~node_name ~declaration ~allowed clauses
  in
  let* () =
    match tier with
    | Some [Sexp.Atom "maybe"] -> Ok ()
    | _ ->
      semantic_error node_head node_name
        "(semantic-elevation …) requires an explicit (epistemic-tier maybe) on the same executable node"
  in
  let* () =
    match find_clause "semantic-key" clauses with
    | Some [Sexp.Atom value] when nonempty_bounded 512 value -> Ok ()
    | _ ->
      semantic_error node_head node_name
        "(semantic-elevation …) semantic-key must be one non-empty atom of at most 512 bytes"
  in
  let* () = validate_semantic_tags ~node_head ~node_name ~declaration clauses in
  match find_clause "scope" clauses with
  | Some [Sexp.Atom ("workspace" | "room")] -> Ok ()
  | _ ->
    semantic_error node_head node_name
      "(semantic-elevation …) scope must be workspace or room"

let validate_semantic_declarations ~node_head ~node_name clauses =
  let read_count = clause_count "semantic-read" clauses in
  let elevation_count = clause_count "semantic-elevation" clauses in
  let executable = node_head = "state" || node_head = "machine" in
  let* () =
    if read_count > 1 then
      semantic_error node_head node_name "duplicate (semantic-read …) declaration"
    else if read_count = 1 && not executable then
      semantic_error node_head node_name
        "(semantic-read …) is valid only on an executable state or machine"
    else
      match find_clause "semantic-read" clauses with
      | Some body -> validate_semantic_read ~node_head ~node_name body
      | None -> Ok ()
  in
  if elevation_count > 1 then
    semantic_error node_head node_name "duplicate (semantic-elevation …) declaration"
  else if elevation_count = 1 && not executable then
    semantic_error node_head node_name
      "(semantic-elevation …) is valid only on an executable state or machine"
  else
    match find_clause "semantic-elevation" clauses with
    | Some body ->
      validate_semantic_elevation ~node_head ~node_name
        ~tier:(find_clause "epistemic-tier" clauses) body
    | None -> Ok ()

(* V3 (ADR-0287 §1, §7): typed predicate atom namespace.

   Reserved atoms by category. The Path-V3 Belnap evaluator
   (Pies.UI.Loom.Path.Predicate) reads these directly from the source
   rune; scry validates structural shape and namespace discipline
   only (not semantic SAT — that's V3c).

   Comparison operators include both the ADR-canonical spellings
   (geq/leq/neq) and the equivalent C-style spellings (gte/lte/ne)
   to reduce friction; they are aliases at the namespace layer.
   Logical connectives and/or/not are V3-implemented; xor/implies and
   the quantifiers forall/exists are reserved here for V4. Literals
   are lit-int/lit-atom/lit-bool. References go through ref-name. *)
let predicate_comparison_atoms = [
  "gt"; "lt"; "eq"; "geq"; "leq"; "neq"; "gte"; "lte"; "ne"
]
let predicate_logical_atoms = [
  "and"; "or"; "not"; "xor"; "implies"
]
let predicate_quantifier_atoms = [
  "forall"; "exists"
]
let predicate_literal_atoms = [
  "lit-int"; "lit-atom"; "lit-bool"
]
let predicate_reference_atoms = [
  "ref-name"
]
let predicate_reserved_atoms =
  predicate_comparison_atoms
  @ predicate_logical_atoms
  @ predicate_quantifier_atoms
  @ predicate_literal_atoms
  @ predicate_reference_atoms

(* FSM atoms that cannot appear as head positions INSIDE a typed
   predicate form (ADR-0287 §7 Path Path1 namespace discipline).
   These atoms name FSM-grammar surfaces; using them inside a
   predicate would conflate the predicate vocabulary with the
   FSM-grammar vocabulary. *)
let fsm_atoms_refused_in_predicates = [
  "state"; "transition"; "signal"; "gate"; "rosetta"; "outcome";
  "machine"; "initial"; "edge"; "from"; "to"; "invoke"; "emit"; "precondition"
]

(* Validate a typed (precondition (TYPED-EXPR)) sexp structurally.
   This does NOT evaluate SAT (that's V3c in Pies.UI.Loom.Path.Predicate).
   Checks: every head atom inside the typed form is in the reserved
   predicate namespace; no FSM atom appears as a head; no empty list. *)
let rec validate_typed_predicate_expr ~(e_from : string) ~(e_to : string)
    (s : Sexp.t) : (unit, error) result =
  match s with
  | Sexp.Atom _ ->
    (* Bare atoms are not legal at predicate-head level — every
       typed predicate is a headed list per the ADR §7 grammar.
       Atoms appear ONLY as arguments to ref-name / lit-atom / etc. *)
    Ok ()  (* leaf — caller validates context *)
  | Sexp.List [] ->
    Error (Node_error_at
             (Printf.sprintf
                "edge %s→%s has (precondition ()) — empty predicate list refused (skip-not, ADR-0203; ADR-0287 §V3)"
                e_from e_to, e_from))
  | Sexp.List (Sexp.Atom head :: args) ->
    if List.mem head fsm_atoms_refused_in_predicates then
      Error (Node_error_at
               (Printf.sprintf
                  "edge %s→%s precondition refuses FSM atom '%s' inside typed predicate (namespace discipline, ADR-0287 §7 Path Path1)"
                  e_from e_to head, e_from))
    else if not (List.mem head predicate_reserved_atoms) then
      Error (Node_error_at
               (Printf.sprintf
                  "edge %s→%s precondition uses unreserved predicate head '%s' — allowed: %s (ADR-0287 §7)"
                  e_from e_to head
                  (String.concat " / " predicate_reserved_atoms),
                e_from))
    else
      (* Recurse into args. For literal/reference heads, the argument
         is a leaf atom (lit-int N / lit-atom A / lit-bool B / ref-name N)
         and we don't recurse into it; for comparison/logical/quantifier
         heads, args are sub-expressions and we recurse. *)
      if List.mem head predicate_literal_atoms
         || List.mem head predicate_reference_atoms
      then
        (* Leaf form — exactly one atom argument. *)
        (match args with
         | [Sexp.Atom _] -> Ok ()
         | _ ->
           Error (Node_error_at
                    (Printf.sprintf
                       "edge %s→%s precondition: '%s' expects exactly one atom argument (ADR-0287 §7)"
                       e_from e_to head, e_from)))
      else
        validate_typed_predicate_args ~e_from ~e_to args
  | Sexp.List _ ->
    Error (Node_error_at
             (Printf.sprintf
                "edge %s→%s precondition: malformed predicate sub-expression — every form is a headed list (ADR-0287 §7)"
                e_from e_to, e_from))

and validate_typed_predicate_args ~(e_from : string) ~(e_to : string)
    (args : Sexp.t list) : (unit, error) result =
  match args with
  | [] -> Ok ()
  | a :: rest ->
    let* () = validate_typed_predicate_expr ~e_from ~e_to a in
    validate_typed_predicate_args ~e_from ~e_to rest

let validate_typed_precondition ~(e_from : string) ~(e_to : string)
    (s : Sexp.t) : (unit, error) result =
  match s with
  | Sexp.List _ -> validate_typed_predicate_expr ~e_from ~e_to s
  | Sexp.Atom _ ->
    Error (Node_error_at
             (Printf.sprintf
                "edge %s→%s precondition: typed form expects a list (ADR-0287 §V3)"
                e_from e_to, e_from))

let parse_bounded_uint ~what ~max_value value =
  let canonical =
    String.length value > 0
    && String.for_all (function '0'..'9' -> true | _ -> false) value
    && (String.length value = 1 || value.[0] <> '0')
  in
  match canonical, int_of_string_opt value with
  | true, Some n when n >= 0 && n <= max_value -> Ok n
  | _ -> Error (Node_error (Printf.sprintf "%s must be an integer from 0 through %d" what max_value))

let parse_u64 ~what value =
  let canonical =
    String.length value > 0
    && String.for_all (function '0'..'9' -> true | _ -> false) value
    && (String.length value = 1 || value.[0] <> '0')
  in
  match canonical, Int64.of_string_opt value with
  | true, Some n when Int64.compare n 0L >= 0 -> Ok n
  | _ -> Error (Node_error (what ^ " must be an unsigned 64-bit integer"))

let parse_finite_input clauses =
  let symbol_count = clause_count "input-symbol" clauses in
  let stream_count = clause_count "input-stream" clauses in
  let cost_count = clause_count "input-cost" clauses in
  if symbol_count = 0 && stream_count = 0 && cost_count = 0 then Ok None
  else if symbol_count <> 1 || stream_count <> 1 || cost_count <> 1 then
    Error (Node_error "finite input requires exactly one input-symbol, input-stream, and input-cost declaration")
  else
    let* () =
      match Finite_input_order.validate_machine clauses with
      | Ok () -> Ok ()
      | Error message -> Error (Node_error message)
    in
    let* fi_symbol_type, fi_width =
      match find_clause "input-symbol" clauses with
      | Some [Sexp.Atom ty; Sexp.List [Sexp.Atom "bytes"; Sexp.Atom width]]
        when semantic_tag ty ->
        let* width = parse_bounded_uint ~what:"input-symbol width" ~max_value:32 width in
        Ok (ty, width)
      | _ -> Error (Node_error "input-symbol must be (input-symbol TYPE (bytes W)) with normalized TYPE and W=0..32")
    in
    let* fi_max_count =
      match find_clause "input-stream" clauses with
      | Some [Sexp.List [Sexp.Atom "vector"; Sexp.Atom count; Sexp.Atom ty]]
        when String.equal ty fi_symbol_type ->
        parse_bounded_uint ~what:"input-stream bound" ~max_value:65535 count
      | _ -> Error (Node_error "input-stream must be (input-stream (vector N TYPE)) using the declared TYPE")
    in
    let* fi_on_symbol_cost, fi_on_end_cost, fi_transition_cost, fi_emit_cost =
      match find_clause "input-cost" clauses with
      | Some cost_clauses ->
        let allowed = ["on-symbol"; "on-end"; "transition"; "emit"] in
        let* () = reject_unknown_clauses ~ctx:"input-cost" ~allowed cost_clauses in
        let* () =
          match Finite_input_order.validate_cost cost_clauses with
          | Ok () -> Ok ()
          | Error message -> Error (Node_error message)
        in
        let single name =
          if clause_count name cost_clauses <> 1 then
            Error (Node_error ("input-cost requires exactly one " ^ name))
          else
            match find_clause name cost_clauses with
            | Some [Sexp.Atom value] -> parse_u64 ~what:("input-cost " ^ name) value
            | _ -> Error (Node_error ("input-cost " ^ name ^ " must have one integer"))
        in
        let* cs = single "on-symbol" in
        let* ce = single "on-end" in
        let* ct = single "transition" in
        let* co = single "emit" in
        Ok (cs, ce, ct, co)
      | None -> assert false
    in
    if fi_on_symbol_cost <> Int64.of_int (1 + fi_width)
       || fi_on_end_cost <> 1L || fi_transition_cost <> 1L || fi_emit_cost <> 1L
    then Error (Node_error "input-cost witnesses must be on-symbol=1+W and on-end=transition=emit=1")
    else
      Ok (Some { fi_symbol_type; fi_width; fi_max_count; fi_on_symbol_cost;
                 fi_on_end_cost; fi_transition_cost; fi_emit_cost })

let decode_hex_literal atom =
  match String.index_opt atom ':' with
  | None -> Error (Node_error "on-symbol literal must be canonical L:lowercase-hex")
  | Some colon ->
    let declared = String.sub atom 0 colon in
    let hex = String.sub atom (colon + 1) (String.length atom - colon - 1) in
    let* length = parse_bounded_uint ~what:"on-symbol literal length" ~max_value:32 declared in
    let lower_hex c = match c with '0'..'9' | 'a'..'f' -> true | _ -> false in
    if String.length hex <> 2 * length || not (String.for_all lower_hex hex) then
      Error (Node_error "on-symbol literal length/hex is noncanonical")
    else
      let byte i =
        let nibble c = if c <= '9' then Char.code c - Char.code '0' else 10 + Char.code c - Char.code 'a' in
        Char.chr ((nibble hex.[2 * i] lsl 4) lor nibble hex.[(2 * i) + 1])
      in
      Ok (length, String.init length byte)

let parse_edge (s : Sexp.t) : (n_edge, error) result =
  match s with
  | Sexp.List (Sexp.Atom "edge" :: clauses) ->
    let* e_from =
      match find_clause "from" clauses with
      | Some [Sexp.Atom a] -> Ok a
      | _ -> Error (Node_error "edge missing (from S)")
    in
    let* e_to =
      match find_clause "to" clauses with
      | Some [Sexp.Atom a] -> Ok a
      | _ -> Error (Node_error "edge missing (to S)")
    in
    let e_gate =
      match find_clause "gate" clauses with Some [Sexp.Atom g] -> Some g | _ -> None
    in
    let* e_invoke =
      match clause_count "invoke" clauses, find_clause "invoke" clauses with
      | count, _ when count > 1 ->
        Error (Node_error_at
                 (Printf.sprintf
                    "edge %s→%s declares (invoke …) %d times — child settlement identity must be singular"
                    e_from e_to count, e_from))
      | _, None -> Ok None
      | _, Some [Sexp.Atom f] when String.length (String.trim f) > 0 -> Ok (Some f)
      | _ ->
        Error (Node_error_at
                 (Printf.sprintf
                    "edge %s→%s has malformed (invoke …) — expected exactly one non-empty child-machine atom (ADR-0149/0159)"
                    e_from e_to, e_from))
    in
    let e_emits = all_atoms "emit" clauses in
    let* e_input =
      let symbol_count = clause_count "on-symbol" clauses in
      let end_count = clause_count "on-end" clauses in
      if symbol_count + end_count > 1 then
        Error (Node_error_at (Printf.sprintf "edge %s→%s has more than one finite input label" e_from e_to, e_from))
      else if symbol_count = 1 then
        (match find_clause "on-symbol" clauses with
         | Some [Sexp.Atom fil_type; Sexp.Atom "any"] -> Ok (Some (FAny fil_type))
         | Some [Sexp.Atom fil_type; Sexp.Atom fil_literal] ->
           let* _, fil_bytes = decode_hex_literal fil_literal in
           Ok (Some (FSymbol { fil_type; fil_literal; fil_bytes }))
         | _ -> Error (Node_error_at (Printf.sprintf "edge %s→%s on-symbol must be (on-symbol TYPE L:HEX)" e_from e_to, e_from)))
      else if end_count = 1 then
        (match find_clause "on-end" clauses with
         | Some [] -> Ok (Some FEnd)
         | _ -> Error (Node_error_at (Printf.sprintf "edge %s→%s on-end takes no arguments" e_from e_to, e_from)))
      else Ok None
    in
    let e_effects = parse_edge_effects clauses in
    let* e_rosetta =
      match section "rosetta" clauses with
      | None ->
        Error (Node_error_at
                 (Printf.sprintf
                    "edge %s→%s carries no (rosetta …) — every motion states its own meaning (ADR-0192); add (rosetta (intent \"…\"))"
                    e_from e_to, e_from))
      | Some _ -> let* r = parse_rosetta clauses in Ok (Some r)
    in
    (* Hoare precondition on the edge. Two forms accepted:

       V2 (ADR-0282 §V2): (precondition "predicate-text") — free-form
       string; pure declarative; satisfaction-checking external (V3
       evaluator). Empty string forbidden per skip-not (ADR-0203).

       V3 (ADR-0287 §1, §7): (precondition (TYPED-EXPR)) — typed
       predicate using Belnap 1977 four-valued logic; reserved atom
       namespace: gt/lt/eq/geq/leq/neq/ne/gte/lte (comparison),
       and/or/not/xor/implies (logical), forall/exists (reserved for
       V4), lit-int/lit-atom/lit-bool (literals), ref-name (FSM
       vocabulary reference). FSM atoms (state/transition/signal/
       gate/rosetta/outcome) refused inside predicate forms per
       namespace discipline. Empty list form forbidden per skip-not.

       Both forms coexist (ADR-0287 §9 Plan P4 — no sunset clause
       yet). The IR stores a canonical string serialization either
       way to keep downstream codegen contract stable; the V3
       evaluator (Pies.UI.Loom.Path.Predicate) reads the source rune
       directly to extract the typed sexp.

       Backward-compat: V2 free-form strings continue to validate;
       existing test fixtures pass unchanged. *)
    let* e_precondition =
      match find_clause "precondition" clauses with
      | None -> Ok None
      | Some [Sexp.Atom s] when String.length (String.trim s) > 0 -> Ok (Some s)
      | Some [Sexp.Atom _] ->
        Error (Node_error_at
                 (Printf.sprintf
                    "edge %s→%s has empty (precondition \"\") — declare a non-empty predicate text or omit the clause (ADR-0203 skip-not; ADR-0282 §V2)"
                    e_from e_to, e_from))
      | Some [Sexp.List _ as typed_sexp] ->
        let* () = validate_typed_precondition ~e_from ~e_to typed_sexp in
        (* Serialize the typed form as a string for IR backward-compat;
           the V3 evaluator reads the source directly. *)
        Ok (Some (Sexp.to_string typed_sexp))
      | _ ->
        Error (Node_error_at
                 (Printf.sprintf
                    "edge %s→%s has malformed (precondition …) — expected (precondition \"text\") OR (precondition (TYPED-EXPR)) (ADR-0282 §V2 + ADR-0287 §V3)"
                    e_from e_to, e_from))
    in
    let* () =
      reject_unknown_clauses ~ctx:(Printf.sprintf "edge %s→%s" e_from e_to)
        ~allowed:[ "from"; "to"; "gate"; "invoke"; "emit"; "reads"; "writes"; "creates"; "destroys"; "rosetta"; "precondition"; "on-symbol"; "on-end"; "next"; "on-value"; "output" ]
        clauses
    in
    let e_next = List.filter (function Sexp.List (Sexp.Atom "next" :: _) -> true | _ -> false) clauses in
    let* e_on_value =
      match List.filter (function Sexp.List (Sexp.Atom "on-value" :: _) -> true | _ -> false) clauses with
      | [] -> Ok None
      | [ x ] -> Ok (Some x)
      | _ -> Error (Node_error_at (Printf.sprintf "edge %s→%s has more than one (on-value …)" e_from e_to, e_from))
    in
    let* e_output =
      match List.filter (function Sexp.List (Sexp.Atom "output" :: _) -> true | _ -> false) clauses with
      | [] | [ _ ] as l -> Ok l
      | _ -> Error (Node_error_at (Printf.sprintf "edge %s→%s has more than one (output …)" e_from e_to, e_from))
    in
    Ok { e_from; e_to; e_gate; e_invoke; e_emits; e_input; e_effects; e_rosetta; e_precondition; e_next; e_on_value; e_output }
  | _ -> Error (Node_error "expected (edge (from S) (to S') (gate N)? (emit Sig)* (verb Domain)* (rosetta …))")

(* (component NAME TYPE), TYPE (u N) with N an integer from 0 to 64 or (enum A B ...) of at least one distinct name that is not
   an integer (so a literal and an enum value never read alike). Names are unique among components. *)
let is_dec s =
  s <> "" && String.for_all (fun c -> c >= '0' && c <= '9') s && (String.length s = 1 || s.[0] <> '0')

let parse_components machine_name clauses : ((string * comp_ty) list, error) result =
  let bad fmt = Printf.ksprintf (fun m -> Error (Node_error_at (Printf.sprintf "machine '%s': %s" machine_name m, machine_name))) fmt in
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | Sexp.List [ Sexp.Atom "component"; Sexp.Atom name; ty ] :: tl ->
      if List.mem_assoc name acc then bad "component '%s' is declared twice" name
      else (
        match ty with
        | Sexp.List [ Sexp.Atom "u"; Sexp.Atom n ] ->
          if is_dec n && String.length n <= 2 && int_of_string n <= 64 then go ((name, CU (int_of_string n)) :: acc) tl
          else bad "component '%s': (u N) needs an integer N from 0 to 64" name
        | Sexp.List (Sexp.Atom "enum" :: names) ->
          let names = List.map (function Sexp.Atom a -> Some a | _ -> None) names in
          if names = [] then bad "component '%s': an enum needs at least one name (an empty enum has no instance)" name
          else if List.exists (fun x -> x = None) names then bad "component '%s': enum values are plain atoms" name
          else
            let names = List.filter_map (fun x -> x) names in
            if List.exists is_dec names then bad "component '%s': an enum value may not be an integer" name
            else if List.length (List.sort_uniq compare names) <> List.length names then bad "component '%s': an enum repeats a value" name
            else go ((name, CEnum names) :: acc) tl
        | _ -> bad "component '%s': the type is (u N) or (enum A B ...)" name)
    | Sexp.List (Sexp.Atom "component" :: _) :: _ -> bad "a component is (component NAME TYPE)"
    | _ :: tl -> go acc tl
  in
  go [] clauses

(* a relation declaration (ADR-0202 §6): (relation NAME (rosetta …) (walks LABEL…)
   (bound well-founded|recursive)). Parsed here; rosetta-completeness is demanded in
   validation; the type-closure proof over the holofractal type graph is staged. *)
let parse_relation (s : Sexp.t) : (reldecl, error) result =
  match s with
  | Sexp.List (Sexp.Atom "relation" :: Sexp.Atom rd_name :: rest) ->
    let* rd_rosetta = parse_rosetta rest in
    let* rd_walks =
      match find_clause "walks" rest with
      | Some (_ :: _ as xs) -> atoms xs
      | _ -> Error (Node_error_at
                      (Printf.sprintf "relation '%s' needs (walks LABEL …) — the ref-kinds it traverses" rd_name, rd_name))
    in
    let* rd_bound =
      match find_clause "bound" rest with
      | Some [ Sexp.Atom (("well-founded" | "recursive") as b) ] -> Ok b
      | _ -> Error (Node_error_at
                      (Printf.sprintf "relation '%s' needs (bound well-founded|recursive)" rd_name, rd_name))
    in
    let* () =
      reject_unknown_clauses ~ctx:(Printf.sprintf "relation %s" rd_name)
        ~allowed:[ "rosetta"; "walks"; "bound" ] rest
    in
    Ok { rd_name; rd_rosetta; rd_walks; rd_bound }
  | _ -> Error (Node_error "expected (relation NAME (rosetta …) (walks LABEL…) (bound well-founded|recursive))")

(* a (condition NAME (rosetta …)) declaration: a world-state predicate a gate reads
   (ADR-0202 §3). Rosetta-complete like any element; resolution against the world
   Env is the runtime's (staged, like the original guard name). *)
let parse_condition (s : Sexp.t) : (conddecl, error) result =
  match s with
  | Sexp.List (Sexp.Atom "condition" :: Sexp.Atom cd_name :: rest) ->
    let* cd_rosetta = parse_rosetta rest in
    let* () =
      reject_unknown_clauses ~ctx:(Printf.sprintf "condition %s" cd_name)
        ~allowed:[ "rosetta" ] rest
    in
    Ok { cd_name; cd_rosetta }
  | _ -> Error (Node_error "expected (condition NAME (rosetta …))")

(* ── gate-criteria: the policy algebra (ADR-0202 / criteria-grammar.md) ──────── *)

let tier_name = function TBool -> "bool" | TMaybe -> "maybe" | TMu -> "mu"
let tier_join a b =
  match a, b with TMu, _ | _, TMu -> TMu | TMaybe, _ | _, TMaybe -> TMaybe | _ -> TBool

(* the CLOSED predicate vocabulary (criteria-grammar.md §3): pname -> (arity, tier).
   role (human/agent/service) · relation (owner/member/…) · authority (may EFFECT) ·
   decision (claim=maybe live fetch, approved=mu the loom cut). authenticated is the
   substrate-agnostic identity seam (SPIFFE/OIDC the resolver). Relations validate
   here as bool predicates; their type-closure proof (well-founded/recursive) is the
   next wedge. *)
let criteria_vocab : (string * (int * tier)) list =
  [ "human", (0, TBool); "agent", (0, TBool); "service", (0, TBool);
    "may", (1, TBool);
    "authenticated", (0, TBool);
    (* cross-principal SoD (ADR-0212): four-eyes — the acting principal differs
       from the counterparty (the prior actor). bool, no args. *)
    "distinct", (0, TBool);
    "claim", (2, TMaybe);
    "approved", (0, TMu) ]
(* relation predicates (owner/member/…) are NOT in the static vocab — they must be
   DECLARED in the machine via (relation …) (ADR-0202 §6); a relation predicate is
   the relation name with 0 args (→ self) or 1 arg (→ a named target). bool tier. *)

(* preconditions are environment, not atoms (criteria-grammar.md §7): a gate's state
   precondition is the edge's (from …); never a criterion. *)
let forbidden_precondition = [ "in-state"; "in"; "state" ]

let rec parse_crit (s : Sexp.t) : (crit, error) result =
  match s with
  | Sexp.List (Sexp.Atom "all" :: (_ :: _ as rest)) ->
    let* xs = parse_crit_list rest in Ok (CAll xs)
  | Sexp.List (Sexp.Atom "any" :: (_ :: _ as rest)) ->
    let* xs = parse_crit_list rest in Ok (CAny xs)
  | Sexp.List [ Sexp.Atom "not"; x ] -> let* c = parse_crit x in Ok (CNot c)
  | Sexp.List (Sexp.Atom ("all" | "any") :: []) ->
    Error (Node_error "(all …)/(any …) needs at least one criterion")
  | Sexp.List (Sexp.Atom p :: args) ->
    let rec go acc = function
      | [] -> Ok (List.rev acc)
      | Sexp.Atom x :: tl -> go (x :: acc) tl
      | _ -> Error (Node_error (Printf.sprintf "criterion (%s …) takes only atom arguments" p))
    in
    let* a = go [] args in Ok (CPred (p, a))
  | _ -> Error (Node_error "a criterion is (all …)/(any …)/(not …) or a predicate (pname arg*)")
and parse_crit_list = function
  | [] -> Ok []
  | x :: tl -> let* c = parse_crit x in let* r = parse_crit_list tl in Ok (c :: r)

(* the (criteria EXPR) clause — exactly one expression. *)
let parse_criteria (clauses : Sexp.t list) : (crit option, error) result =
  match find_clause "criteria" clauses with
  | None -> Ok None
  | Some [ expr ] -> let* c = parse_crit expr in Ok (Some c)
  | Some _ -> Error (Node_error "(criteria EXPR) takes exactly one expression")

(* validate the tree against the closed vocabulary + the declared relations;
   accumulate errors; return the join of all literal tiers (the conservative gate
   tier). `relations` is the set of relation names declared in scope (ADR-0202 §6). *)
let rec criteria_errors ~(relations : string list) ~(conditions : string list) (gate : string) (c : crit) (add : error -> unit) : tier =
  match c with
  | CAll xs | CAny xs ->
    List.fold_left (fun t x -> tier_join t (criteria_errors ~relations ~conditions gate x add)) TBool xs
  | CNot x -> criteria_errors ~relations ~conditions gate x add
  | CPred (p, args) ->
    if List.mem p forbidden_precondition then begin
      add (Node_error_at
             (Printf.sprintf
                "gate '%s': '%s' is a precondition, not a criterion — state is the edge's (from …) (criteria-grammar.md §7)"
                gate p, gate));
      TBool
    end
    else
      (match List.assoc_opt p criteria_vocab with
       | Some (arity, tier) ->
         if List.length args <> arity then
           add (Node_error_at
                  (Printf.sprintf "gate '%s': criterion '%s' takes %d argument(s), got %d"
                     gate p arity (List.length args), gate));
         tier
       | None ->
         (* a relation predicate (ADR-0202 §6): must be DECLARED via (relation …);
            0 args (→ self) or 1 (→ a named target). The undeclared case is the
            minimal dead-policy check (the full type-closure proof is staged). *)
         if List.mem p relations then begin
           if List.length args > 1 then
             add (Node_error_at
                    (Printf.sprintf
                       "gate '%s': relation '%s' takes 0 (→ self) or 1 (→ a target) argument(s), got %d"
                       gate p (List.length args), gate));
           TBool
         end
         else if List.mem p conditions then begin
           (* a declared world-state condition (ADR-0202 §3): a 0-arg bool predicate
              read from the world Env at runtime. *)
           if List.length args <> 0 then
             add (Node_error_at
                    (Printf.sprintf
                       "gate '%s': condition '%s' takes no arguments, got %d"
                       gate p (List.length args), gate));
           TBool
         end
         else begin
           add (Node_error_at
                  (Printf.sprintf
                     "gate '%s': unknown criterion '%s' — not in the predicate vocabulary, no (relation %s …) and no (condition %s …) declared (criteria-grammar.md §3/§6)"
                     gate p p p, gate));
           TBool
         end)

(* NNF then DNF — DNF is the proof form (criteria-grammar.md §5): a ⋁ of clauses,
   each a ⋀ of literals. The witnessing clause is the runtime justification; the
   per-clause tier drives resolve-down-first. *)
type lit = LPos of string * string list | LNeg of string * string list
let rec nnf = function
  | CNot (CAll xs) -> CAny (List.map (fun x -> nnf (CNot x)) xs)
  | CNot (CAny xs) -> CAll (List.map (fun x -> nnf (CNot x)) xs)
  | CNot (CNot x) -> nnf x
  | CNot (CPred _ as p) -> CNot p
  | CAll xs -> CAll (List.map nnf xs)
  | CAny xs -> CAny (List.map nnf xs)
  | CPred _ as p -> p
let rec to_dnf : crit -> lit list list = function
  | CPred (p, a) -> [ [ LPos (p, a) ] ]
  | CNot (CPred (p, a)) -> [ [ LNeg (p, a) ] ]
  | CAny xs -> List.concat_map to_dnf xs
  | CAll xs ->
    List.fold_left
      (fun acc x ->
        let dx = to_dnf x in
        List.concat_map (fun c1 -> List.map (fun c2 -> c1 @ c2) dx) acc)
      [ [] ] xs
  | CNot _ -> [] (* unreachable after nnf *)
let dnf_of c = to_dnf (nnf c)

let rec criterion_size = function
  | CPred (_, arguments) -> 1 + List.length arguments
  | CNot value -> 1 + criterion_size value
  | CAll values | CAny values ->
      1 + List.fold_left (fun total value -> total + criterion_size value) 0 values

let record_node_meter root =
  let machines = ref 0 and states = ref 0 and gates = ref 0 and signals = ref 0 in
  let edges = ref 0 and relations = ref 0 and conditions = ref 0 in
  let refs = ref 0 and emits = ref 0 and effects = ref 0 and criteria = ref 0 in
  let clauses = ref 0 and literals = ref 0 and rung = ref 0 in
  let rec walk node =
    refs := !refs + List.length node.n_refs;
    (match node.n_kind with
     | KMachine -> incr machines | KState -> incr states
     | KGate -> incr gates | KSignal -> incr signals);
    (match node.n_criteria with
     | None -> ()
     | Some value ->
         criteria := !criteria + criterion_size value;
         let dnf = dnf_of value in
         clauses := !clauses + List.length dnf;
         literals := !literals + List.fold_left (fun n row -> n + List.length row) 0 dnf);
    match node.n_body with
    | NAtom -> ()
    | NCompound body ->
        edges := !edges + List.length body.n_edges;
        relations := !relations + List.length body.n_relations;
        conditions := !conditions + List.length body.n_conditions;
        List.iter
          (fun edge ->
             emits := !emits + List.length edge.e_emits;
             effects := !effects + List.length edge.e_effects)
          body.n_edges;
        List.iter
          (fun state ->
             let outgoing = List.filter (fun edge -> String.equal edge.e_from state.n_name) body.n_edges in
             let count = List.length outgoing in
             rung := !rung + ((count * (count - 1)) / 2))
          body.n_states;
        List.iter walk body.n_states;
        List.iter walk body.n_gates;
        List.iter walk body.n_signals
  in
  walk root;
  let constructs =
    !machines + !states + !gates + !signals + !edges + !relations + !conditions
    + !refs + !emits + !effects + !criteria + !clauses + !literals
  in
  let m = !active_meter in
  m.constructs <- Int64.of_int constructs;
  m.edges <- Int64.of_int !edges;
  m.criteria_nodes <- Int64.of_int !criteria;
  m.dnf_clauses <- Int64.of_int !clauses;
  m.dnf_literals <- Int64.of_int !literals;
  m.name_comparisons <- Int64.of_int (constructs * constructs);
  m.endpoint_comparisons <- Int64.of_int (!edges * (!states + !gates + !signals + 8));
  m.reachability_comparisons <- Int64.of_int (!states * !edges);
  m.signal_comparisons <- Int64.of_int (!edges * !signals);
  m.rung_comparisons <- Int64.of_int !rung
let lit_tier = function
  | LPos (p, _) | LNeg (p, _) ->
    (match List.assoc_opt p criteria_vocab with Some (_, t) -> t | None -> TBool)
let clause_tier cl = List.fold_left (fun t l -> tier_join t (lit_tier l)) TBool cl

(* lower the gates' criteria to the IR (criteria-grammar.md §5): a (criteria …)
   block of per-gate DNF with each clause's tier — so smith/projections see the
   proven form, not the raw tree. *)
let criteria_to_sexp (gates : node list) : Sexp.t list =
  let a s = Sexp.Atom s in
  let lit_sexp = function
    | LPos (p, args) -> Sexp.List (a "pred" :: a p :: List.map a args)
    | LNeg (p, args) -> Sexp.List [ a "not"; Sexp.List (a "pred" :: a p :: List.map a args) ]
  in
  let gate_sexp (g : node) =
    match g.n_criteria with
    | None -> None
    | Some c ->
      Some
        (Sexp.List
           (a "gate" :: a g.n_name
            :: List.map
                 (fun cl ->
                   Sexp.List
                     (a "clause"
                      :: Sexp.List [ a "tier"; a (tier_name (clause_tier cl)) ]
                      :: List.map lit_sexp cl))
                 (dnf_of c)))
  in
  match List.filter_map gate_sexp gates with [] -> [] | gs -> [ Sexp.List (a "criteria" :: gs) ]

(* the rung of a state (ADR-0185/0186 made computable, criteria-grammar.md §5):
   determinism is whether at most one out-edge can fire in any context. Two gates
   are DISJOINT iff every cross clause-pair is contradictory — a complementary
   literal (p ∧ ¬p), or two distinct mutually-exclusive role atoms (a principal is
   exactly one of human/agent/service). A state with ≤1 out-edge, or all-pairwise-
   disjoint out-edge gates, is COMPELLED (the bool rail); otherwise CHOOSE (ascend —
   the agent/human selects). Conservative: unprovable-disjoint ⇒ overlap ⇒ choose,
   never a false determinism (the bool rail stays pure, ADR-0201). *)
let exclusive_roles = [ "human"; "agent"; "service" ]
let complementary l1 l2 =
  match l1, l2 with
  | LPos (p1, a1), LNeg (p2, a2) | LNeg (p1, a1), LPos (p2, a2) -> p1 = p2 && a1 = a2
  | _ -> false
let clause_roles c =
  List.filter_map (function LPos (p, _) when List.mem p exclusive_roles -> Some p | _ -> None) c
let clauses_contradict c1 c2 =
  List.exists (fun l1 -> List.exists (complementary l1) c2) c1
  || (let r1 = clause_roles c1 and r2 = clause_roles c2 in
      List.exists (fun ra -> List.exists (fun rb -> ra <> rb) r2) r1)
let dnfs_disjoint d1 d2 =
  List.for_all (fun c1 -> List.for_all (fun c2 -> clauses_contradict c1 c2) d2) d1

(* a compound body has no (atom) marker — atomicity is structural (ADR-0191 §1).
   A child is a direct (state …)|(machine …) (the states list — a sub-machine
   reads as a composite state to its parent), a (gate …), or a (signal …) (the
   declared output lexicon, ADR-0192). *)
let rec parse_states (clauses : Sexp.t list) : (node list, error) result =
  parse_list parse_node
    (List.filter
       (function Sexp.List (Sexp.Atom ("state" | "machine") :: _) -> true | _ -> false)
       clauses)

and parse_gates (clauses : Sexp.t list) : (node list, error) result =
  parse_list parse_node
    (List.filter (function Sexp.List (Sexp.Atom "gate" :: _) -> true | _ -> false) clauses)

and parse_signals (clauses : Sexp.t list) : (node list, error) result =
  parse_list parse_node
    (List.filter (function Sexp.List (Sexp.Atom "signal" :: _) -> true | _ -> false) clauses)

(* The honest constructors (ADR-0191 §1 / 0192): the head names the node's kind.
   (machine …) is compound; (state …) the immobile leaf; (gate …) the
   DNF-criteria decision node (criteria FSM staged); (signal …) an atomic emitted
   output token. No (node …), no (atom). *)
and parse_node (s : Sexp.t) : (node, error) result =
  match s with
  | Sexp.List (Sexp.Atom (("machine" | "state" | "gate" | "signal") as head) :: Sexp.Atom n_name :: rest) ->
    let* n_rosetta = parse_rosetta rest in
    let n_refs = parse_n_refs rest in
    let* n_permits = parse_n_permits rest in
    (* (criteria …) is the gate's policy algebra (ADR-0202) — valid only on a gate. *)
    let* n_criteria =
      match find_clause "criteria" rest with
      | None -> Ok None
      | Some _ when head <> "gate" ->
        Error (Node_error_at
                 (Printf.sprintf "%s '%s': (criteria …) is only valid on a gate (ADR-0202)" head n_name, n_name))
      | Some _ -> parse_criteria rest
    in
    let n_kind =
      match head with
      | "machine" -> KMachine | "gate" -> KGate | "signal" -> KSignal | _ -> KState
    in
    let* () =
      if head <> "machine"
         && (clause_count "input-symbol" rest > 0
             || clause_count "input-stream" rest > 0
             || clause_count "input-cost" rest > 0)
      then Error (Node_error_at (Printf.sprintf "%s '%s': finite input declarations are valid only on a machine" head n_name, n_name))
      else Ok ()
    in
    (* the node clause-bag is CLOSED (skip not): every clause must be a recognized
       head. Kind-specific rules (immobility, etc.) are enforced below; this kills
       a stray/typo'd clause that the by-kind selectors would otherwise ignore. *)
    let* () =
      reject_unknown_clauses ~ctx:(Printf.sprintf "%s '%s'" head n_name)
        ~allowed:
          [ "rosetta"; "permits"; "ref"; "initial"; "state"; "machine"; "gate";
            "signal"; "edge"; "relation"; "condition"; "criteria";
            "input-symbol"; "input-stream"; "input-cost";
            "exits"; "component";
            (* ADR-0260: verb-rune may declare a recursive ensemble fold over
               role-rosettas (worker / validator / auditor / security /
               governance / reviewer …). Surface-grammar only; semantic
               validation that referenced roles resolve to runes happens
               at the conductor / future audit layer. *)
            "ensemble";
            (* ADR-0274: rune-level epistemic-tier — the author's self-
               classification of the rune's load-bearing claim tier per
               the math/faith invariant (bool/maybe/mu). Optional; absent
               defaults to maybe per ADR-0264 earned-only. *)
            "epistemic-tier";
            (* rune/req/folding.md: this node's own declared context
               tags — what a fold rune's (rule TAG …) matches against
               to decide which SMEs fold in beyond the default ensemble.
               Optional, a flat atom list, the same shape and validation
               grounding's own (concern A B …) already uses (`atoms`).
               Scry-validated metadata only — deliberately NOT lowered
               into the actor IR below (node_to_actor_sexp): it
               describes which SMEs should review this node, not
               anything about the node's own runtime behavior, so it
               has no business affecting generated code. Zero blast
               radius on codegen, the same property citation-
               structuring.md's own grammar change had, for the same
               underlying reason. *)
            "context";
            (* axon req/DISCIPLINE_EXECUTION.md Gate 8.6: closed native
               runtime declarations. Unlike (context …), these intentionally
               remain in rune-source for a consumer execution contract. *)
            "semantic-read"; "semantic-elevation" ]
        rest
    in
    (* ADR-0274 validation: when (epistemic-tier …) is present, its value
       must be one of the three math/faith atoms. *)
    let* () =
      match find_clause "epistemic-tier" rest with
      | None -> Ok ()
      | Some [Sexp.Atom ("bool" | "maybe" | "mu")] -> Ok ()
      | _ ->
        Error (Node_error_at
                 (Printf.sprintf
                    "%s '%s' has malformed (epistemic-tier …) — \
                     expected one of bool|maybe|mu (ADR-0274)"
                    head n_name, n_name))
    in
    (* rune/req/folding.md validation: when (context …) is present, it
       must be a non-empty flat list of bare atoms — the same shape and
       the same "non-empty when present" discipline validate_grounding
       already applies to (concern …). *)
    let* () =
      match find_clause "context" rest with
      | None -> Ok ()
      | Some [] ->
        Error (Node_error_at
                 (Printf.sprintf "%s '%s': (context …) must be non-empty when present" head n_name, n_name))
      | Some xs ->
        (match atoms xs with
         | Ok _ -> Ok ()
         | Error _ ->
           Error (Node_error_at
                    (Printf.sprintf "%s '%s': (context …) must be a list of atoms" head n_name, n_name)))
    in
    let* () =
      validate_semantic_declarations ~node_head:head ~node_name:n_name rest
    in
    let has_compound_clause =
      section "initial" rest <> None
      || find_clause "exits" rest <> None
      || List.exists
           (function Sexp.List (Sexp.Atom ("state" | "machine" | "gate" | "signal" | "edge" | "component") :: _) -> true | _ -> false)
           rest
    in
    (match n_kind with
     | KState | KGate | KSignal ->
       (* immobile — a leaf carries no motion. A sub-FSM must be a (machine …). *)
       if has_compound_clause then
         Error (Node_error_at
                  (Printf.sprintf
                     "%s '%s' is immobile — it carries no initial/state/edge; use (machine %s …) for a sub-FSM"
                     head n_name n_name, n_name))
       else Ok { n_name; n_kind; n_rosetta; n_permits; n_refs; n_criteria; n_body = NAtom }
     | KMachine ->
       let* n_input = parse_finite_input rest in
       let* n_initial =
         match find_clause "initial" rest with
         | Some [Sexp.Atom a] -> Ok a
         | _ -> Error (Node_error_at
                         (Printf.sprintf "machine '%s' needs (initial S)" n_name, n_name))
       in
       let* n_states = parse_states rest in
       let* n_components = parse_components n_name rest in
       let* n_gates = parse_gates rest in
       let* n_signals = parse_signals rest in
       let edge_sexps =
         List.filter (function Sexp.List (Sexp.Atom "edge" :: _) -> true | _ -> false) rest
       in
       let* n_edges =
         let rec edges acc = function
           | [] -> Ok (List.rev acc)
           | x :: tl -> let* e = parse_edge x in edges (e :: acc) tl
         in
         edges [] edge_sexps
       in
       let* n_relations =
         let rec rels acc = function
           | [] -> Ok (List.rev acc)
           | x :: tl -> let* r = parse_relation x in rels (r :: acc) tl
         in
         rels [] (List.filter (function Sexp.List (Sexp.Atom "relation" :: _) -> true | _ -> false) rest)
       in
       let* n_conditions =
         let rec conds acc = function
           | [] -> Ok (List.rev acc)
           | x :: tl -> let* c = parse_condition x in conds (c :: acc) tl
         in
         conds [] (List.filter (function Sexp.List (Sexp.Atom "condition" :: _) -> true | _ -> false) rest)
       in
       (* Level 2 of the machine-data surface: a nested machine may declare that it REFINES the state it
          stands for in its parent: (exits (EXIT-STATE COARSE-DESTINATION) ...). The claim is decided by
          check_refinement below, never trusted. *)
       let* n_exits =
         match find_clause "exits" rest with
         | None -> Ok None
         | Some pairs ->
           let rec go acc = function
             | [] -> Ok (Some (List.rev acc))
             | Sexp.List [ Sexp.Atom s; Sexp.Atom d ] :: tl -> go ((s, d) :: acc) tl
             | _ ->
               Error (Node_error_at
                        (Printf.sprintf "machine '%s': (exits …) takes pairs (EXIT-STATE COARSE-DESTINATION)" n_name, n_name))
           in
           go [] pairs
       in
       Ok { n_name; n_kind; n_rosetta; n_permits; n_refs; n_criteria;
            n_body = NCompound { n_initial; n_states; n_gates; n_signals; n_edges; n_relations; n_conditions; n_input; n_exits; n_components } })
  | _ -> Error (Node_error "expected (machine|state|gate|signal NAME (rosetta …) …)")

(* the effect lattice (ADR-0191 §2a): a capability is a verb-set; None is the
   top (unbounded). meet = ∩, with None acting as the identity (no constraint).
   effective(n) = meet of its own permits with every enclosing scope's. *)
let permits_meet (a : n_verb list option) (b : n_verb list option) : n_verb list option =
  match a, b with
  | None, x | x, None -> x
  | Some xs, Some ys -> Some (List.filter (fun v -> List.mem v ys) xs)

(* OWN-completeness (ADR-0194, revising 0192's folded leniency): every element
   declares its *own* complete rosetta. The Reader-fold is NOT a compile-time
   completeness crutch — inheriting the machine's narrative into a gate gives the
   gate the machine's who/what/where, which is semantically wrong; the compiler
   cannot tell inherited-from-correct, so it demands each element own its context.
   (The fold survives only as a runtime IVO-injection for reuse, ADR-0186 §7.)
   `ivo_missing` is the IVO part (intent/values/outcomes); `rosetta_missing` adds
   the full journalistic narrative. *)
let ivo_missing (r : n_rosetta) : string list =
  (if r.n_intent = "" then [ "intent" ] else [])
  @ (if r.n_values = [] then [ "values" ] else [])
  @ (if r.n_outcomes = [] then [ "outcomes" ] else [])

let rosetta_missing (r : n_rosetta) : string list =
  ivo_missing r
  @ List.filter (fun k -> not (List.mem_assoc k r.n_narrative)) narrative_keys

(* Level 2 of the machine-data surface (req/machine-data-surface-v1.md): a nested machine that declares
   (exits (EXIT-STATE COARSE-DESTINATION) ...) claims to REFINE the state it stands for in its parent: the
   parent's edges out of that state are big steps, each standing for a complete run of the body from its
   entry (the body's `initial`) to an exit. The claim is DECIDED here, exactly, over the finite graph:

     rank       the authored order of the body's states is its rank, and every edge goes to a strictly
                later state, so the body is acyclic and every run halts within the number of its states;
     exits      the declared exits are exactly the terminal states of the body (all of them reachable from
                the entry, which Scry's own check of every nested machine already requires), so every
                path from the entry ends at a declared exit;
     coverage   every exit names a coarse edge of the parent (this state to that destination);
     no vacuity every coarse edge out of this state is named by some exit, so it has a realizing path;
     read only  a body edge can only name a state of the body (the existing endpoint check), and the
                body carries states and plain edges only (gates, signals, effects and the rest are Deferred).

   It is a view that informs and never authorizes: the coarse machine is what Weave encodes, exactly as
   before, and the body is checked, not woven. A failed claim is a typed refusal. *)
let check_refinement ~(parent_edges : n_edge list) (child : node) (add : error -> unit) : unit =
  match child.n_body with
  | NAtom -> ()
  | NCompound b -> (
    match b.n_exits with
    | None -> ()
    | Some exits ->
      let name = child.n_name in
      let err at fmt =
        Printf.ksprintf (fun m -> add (Node_error_at (Printf.sprintf "refinement '%s': %s" name m, at))) fmt
      in
      if b.n_gates <> [] || b.n_signals <> [] || b.n_relations <> [] || b.n_conditions <> [] || b.n_input <> None then
        err name "a refinement body carries states and edges only (gates, signals, relations, conditions and finite input are Deferred)";
      List.iter
        (fun (e : n_edge) ->
          if e.e_effects <> [] || e.e_gate <> None || e.e_invoke <> None || e.e_precondition <> None then
            err e.e_from "edge %s to %s carries a gate, an invoke, an effect or a precondition; the edges of a refinement body are plain (Deferred)" e.e_from e.e_to)
        b.n_edges;
      let states = List.map (fun (s : node) -> s.n_name) b.n_states in
      let rank s =
        let rec go i = function [] -> -1 | x :: tl -> if String.equal x s then i else go (i + 1) tl in
        go 0 states
      in
      List.iter
        (fun (e : n_edge) ->
          if rank e.e_from >= 0 && rank e.e_to >= 0 && rank e.e_to <= rank e.e_from then
            err e.e_from "edge %s to %s does not go to a strictly later state in the authored order (a cycle or a back edge)" e.e_from e.e_to)
        b.n_edges;
      let has_out s = List.exists (fun (e : n_edge) -> String.equal e.e_from s) b.n_edges in
      (* every body state is reachable from the entry: Scry's own check refuses an unreachable one *)
      let sinks = List.filter (fun s -> not (has_out s)) states in
      let declared = List.map fst exits in
      List.iteri
        (fun i (s, d) ->
          if List.exists (String.equal s) (List.filteri (fun j _ -> j < i) declared) then
            err s "exit %s is declared twice" s
          else if not (List.mem s states) then err s "exit %s is not a state of the body" s
          else if not (List.mem s sinks) then err s "exit %s is not a terminal state of the body" s;
          if not (List.exists (fun (e : n_edge) -> String.equal e.e_from name && String.equal e.e_to d) parent_edges) then
            err s "exit %s maps to %s but the parent has no edge %s to %s" s d name d)
        exits;
      List.iter
        (fun s ->
          if not (List.mem s declared) then
            err s "terminal state %s is not a declared exit, so a path would leave the refinement undeclared" s)
        sinks;
      let coarse = List.filter (fun (e : n_edge) -> String.equal e.e_from name) parent_edges in
      List.iteri
        (fun i (e : n_edge) ->
          if List.exists (fun (f : n_edge) -> String.equal f.e_to e.e_to) (List.filteri (fun j _ -> j < i) coarse) then
            err e.e_to "two coarse edges %s to %s make the exit map ambiguous" name e.e_to;
          if not (List.exists (fun (_, d) -> String.equal d e.e_to) exits) then
            err e.e_to "coarse edge %s to %s is named by no exit, so it has no realizing path (vacuous)" name e.e_to)
        coarse)

(* ---- the data forms (fsm/rune-scry-data-forms-v1): typed locally, with no catalogue and no enumeration of a product ---- *)
let pow2m1_dec n =
  (* 2^n - 1 as a decimal string, by doubling a digit list, so N up to 64 needs no wide integer *)
  let dbl digits =
    let rec go carry = function
      | [] -> if carry > 0 then [ carry ] else []
      | d :: tl -> let v = (2 * d) + carry in (v mod 10) :: go (v / 10) tl
    in
    go 0 digits
  in
  let rec pow k acc = if k = 0 then acc else pow (k - 1) (dbl acc) in
  let digits = pow n [ 1 ] in
  let rec dec1 = function [] -> [] | 0 :: tl -> 9 :: dec1 tl | d :: tl -> (d - 1) :: tl in
  let r = List.rev (dec1 digits) in
  let rec strip = function 0 :: (_ :: _ as tl) -> strip tl | l -> l in
  String.concat "" (List.map string_of_int (strip r))

let dec_le a b = String.length a < String.length b || (String.length a = String.length b && String.compare a b <= 0)

let lit_in_range ty s =
  match ty with CU n -> is_dec s && dec_le s (pow2m1_dec n) | CEnum names -> List.mem s names

(* the 1-based position of a state or an edge in the source, which a refusal gives as its subject *)
let state_position (states : node list) name = let rec go i = function [] -> 0 | (s : node) :: r -> if s.n_name = name then i else go (i + 1) r in go 1 states
let edge_position (edges : n_edge list) (e : n_edge) = let rec go i = function [] -> 0 | x :: r -> if x == e then i else go (i + 1) r in go 1 edges

(* the machine by index, for the rules that every phase runs (rune_data_admission). Lowering is total: what the source
   shapes of data_errors refuse (an undeclared component, a malformed form) is left out, so the typing reports every fault that
   can still be named. A component is its 0-based index here. *)
let lower_comps (comps : (string * comp_ty) list) =
  Array.of_list (List.map (fun (_, t) -> match t with CU k -> Data_admission.U k | CEnum names -> Data_admission.Enum (List.length names)) comps)

let comp_index (comps : (string * comp_ty) list) name = let rec go i = function [] -> -1 | (k, _) :: r -> if k = name then i else go (i + 1) r in go 0 comps

let lower_edge (comps : (string * comp_ty) list) (cix : string -> int) ~(has_input : bool) (e : n_edge) : Data_admission.edge =
  (* the symbol is read where the edge carries a symbol label (or the machine has no input, which the shared rule symbol-no-input
     names); an unlabelled edge that reads it is the source rule symbol-unlabelled, and counts once *)
  let reads_symbol = (not has_input) || (match e.e_input with None | Some FEnd -> false | Some _ -> true) in
  let lit ty l =
    match ty with
    | CEnum names -> let rec idx i = function [] -> Data_admission.Outside | x :: r -> if String.equal x l then Data_admission.Lit (Int64.of_int i) else idx (i + 1) r in idx 0 names
    | CU _ -> (match Int64.of_string_opt ("0u" ^ l) with Some v when is_dec l -> Data_admission.Lit v | _ -> Data_admission.Outside)
  in
  { Data_admission.writes =
      List.filter_map
        (function
          | Sexp.List [ Sexp.Atom "next"; Sexp.Atom comp; expr ] when cix comp >= 0 ->
            let w = cix comp in
            (match expr with
             | Sexp.Atom l -> Some (w, lit (List.assoc comp comps) l)
             | Sexp.List [ Sexp.Atom "old"; Sexp.Atom src ] -> if cix src >= 0 then Some (w, Data_admission.Copy (cix src)) else None
             | Sexp.List [ Sexp.Atom "symbol" ] -> if reads_symbol then Some (w, Data_admission.Symbol) else None
             | Sexp.List (Sexp.Atom "atom" :: Sexp.Atom name :: ops) when ops <> [] && not (is_dec name) ->
               (* an operand that is no operand is refused by the source-shape checks, and the use is then left to them *)
               let operand = function
                 | Sexp.Atom l -> if is_dec l then Some (match Int64.of_string_opt ("0u" ^ l) with Some v -> Data_admission.Op_lit v | None -> Data_admission.Op_outside) else None
                 | Sexp.List [ Sexp.Atom "old"; Sexp.Atom src ] -> if cix src >= 0 then Some (Data_admission.Op_copy (cix src)) else None
                 | Sexp.List [ Sexp.Atom "symbol" ] -> if reads_symbol then Some Data_admission.Op_symbol else None   (* on an edge with no symbol label it is symbol-unlabelled, named by the source-shape checks *)
                 | Sexp.List [ Sexp.Atom "view"; Sexp.Atom v0; Sexp.Atom v1; Sexp.Atom v2; Sexp.Atom v3 ] ->
                   let cs = List.map cix [ v0; v1; v2; v3 ] in
                   if List.exists (fun c -> c < 0) cs then None else Some (Data_admission.Op_view (Array.of_list cs))
                 | _ -> None
               in
               let lowered = List.map operand ops in
               if List.exists (fun o -> o = None) lowered then None
               else Some (w, Data_admission.Atom { Data_admission.sg = Atom_pinned.signature name; ops = List.filter_map (fun o -> o) lowered })
             | _ -> None)
          | _ -> None)
        e.e_next;
    output =
      List.concat_map
        (function
          | Sexp.List (Sexp.Atom "output" :: bytes) ->
            List.filter_map
              (function
                | Sexp.Atom l -> (match int_of_string_opt l with Some n when is_dec l && n <= 255 -> Some (Data_admission.Out_lit n) | _ -> None)
                | Sexp.List [ Sexp.Atom "old"; Sexp.Atom src ] -> if cix src >= 0 then Some (Data_admission.Out_copy (cix src)) else None
                | Sexp.List [ Sexp.Atom "symbol" ] -> if reads_symbol then Some Data_admission.Out_symbol else None
                | Sexp.List [ Sexp.Atom "byte"; Sexp.Atom k; Sexp.Atom src ] ->
                  (match int_of_string_opt k with Some n when is_dec k && cix src >= 0 -> Some (Data_admission.Out_byte (cix src, n)) | _ -> None)
                | _ -> None)
              bytes
          | _ -> [])
        e.e_output }

(* the width in bits of a component: a u N, or the bits an enum of k members needs *)
let comp_bits = function
  | CU k -> k
  | CEnum names -> let k = List.length names in if k <= 1 then 0 else (let rec lg v acc = if v = 0 then acc else lg (v lsr 1) (acc + 1) in lg (k - 1) 0)

let data_errors (_n : node) (body : n_body) (add : error -> unit) : unit =
  match body with
  | NAtom -> ()
  | NCompound c ->
  let comps : (string * comp_ty) list = c.n_components in
  let state_ix = state_position c.n_states in
  let edge_ix = edge_position c.n_edges in
  let comp_ix name = let rec go i = function [] -> 0 | (k, _) :: r -> if k = name then i else go (i + 1) r in go 1 comps in
  let si = string_of_int in
  let err rule kind ix facts at = add (Rule_error (rule, kind, ix, facts, at)) in
  let state_names = List.map (fun (s : node) -> s.n_name) c.n_states
  and other_names = List.map (fun (g : node) -> g.n_name) c.n_gates @ List.map (fun (g : node) -> g.n_name) c.n_signals in
  List.iter
    (fun (name, _) ->
      if List.mem name state_names || List.mem name other_names then err "component-name-clash" "component" (comp_ix name) [] name)
    comps;
  let comp_ty (e : n_edge) at name = match List.assoc_opt name comps with Some t -> Some t | None -> err "component-undeclared" "edge" (edge_ix e) [] at; None in
  List.iter
    (fun (e : n_edge) ->
      let at = e.e_from in
      (* the input symbol: read on an edge that carries a symbol label, as one value of at most 8 bytes *)
      let symbol_ok () =
        match c.n_input, e.e_input with
        | None, _ -> None   (* a symbol read in a machine without input is the shared rule symbol-no-input *)
        | Some _, (None | Some FEnd) -> err "symbol-unlabelled" "edge" (edge_ix e) [] at; None
        | Some input, Some _ ->
          if input.fi_width > 8 then (err "symbol-read-wide" "edge" (edge_ix e) [si input.fi_width] at; None)
          else Some (8 * input.fi_width)
      in
      let operand = function
        | Sexp.List [ Sexp.Atom "symbol" ] -> if c.n_input <> None then ignore (symbol_ok ())   (* an edge with no symbol label is symbol-unlabelled here; the machine without input and the width are the shared rules symbol-no-input and atom-operand-width *)
        | Sexp.Atom l -> if not (is_dec l) then err "operand-word" "edge" (edge_ix e) [] at
        | Sexp.List [ Sexp.Atom "old"; Sexp.Atom c3 ] -> ignore (comp_ty e at c3)
        | Sexp.List [ Sexp.Atom "view"; Sexp.Atom v0; Sexp.Atom v1; Sexp.Atom v2; Sexp.Atom v3 ] ->
          List.iter (fun v -> ignore (comp_ty e at v)) [ v0; v1; v2; v3 ]
        | Sexp.List (Sexp.Atom "atom" :: _) -> err "operand-nested-atom" "edge" (edge_ix e) [] at
        | _ -> err "operand-shape" "edge" (edge_ix e) [] at
      in
      List.iter
        (function
          | Sexp.List [ Sexp.Atom "next"; Sexp.Atom comp; expr ] ->
            (* the typing of a write (a literal in range, a copy of identical type, no keep, no component written twice, the width
               of the symbol) is the shared rule set of rune_data_admission, run in data_admission on the lowered form *)
            (match comp_ty e at comp, expr with
             | None, _ -> ()
             | Some _, Sexp.Atom _ -> ()
             | Some _, Sexp.List [ Sexp.Atom "old"; Sexp.Atom src ] -> ignore (comp_ty e at src)
             | Some _, Sexp.List (Sexp.Atom "atom" :: Sexp.Atom name :: ops) ->
               if is_dec name then err "atom-name-numeric" "edge" (edge_ix e) [] at;
               if ops = [] then err "atom-no-operand" "edge" (edge_ix e) [] at;
               List.iter operand ops
             | Some _, Sexp.List [ Sexp.Atom "symbol" ] -> ignore (symbol_ok ())
             | Some _, _ -> err "write-value-shape" "edge" (edge_ix e) [] at)
          | _ -> err "write-shape" "edge" (edge_ix e) [] at)
        e.e_next;
      (* (output BYTE ...): declared bytes, each an integer from 0 to 255, (old C) of a u8 component, or (symbol) of a one byte
         input; an output is no write and names no target *)
      List.iter
        (function
          | Sexp.List (Sexp.Atom "output" :: bytes) ->
            if bytes = [] then err "output-empty" "edge" (edge_ix e) [] at;
            List.iter
              (function
                | Sexp.Atom l -> if not (is_dec l && int_of_string_opt l <> None && int_of_string l <= 255) then err "output-byte-shape" "edge" (edge_ix e) [] at
                | Sexp.List [ Sexp.Atom "old"; Sexp.Atom src ] ->
                  ignore (comp_ty e at src)
                | Sexp.List [ Sexp.Atom "symbol" ] ->
                  ignore (symbol_ok ())
                | Sexp.List [ Sexp.Atom "byte"; Sexp.Atom k; Sexp.Atom src ] ->
                  (* (byte K C): the K-th byte from the most significant of a component of a whole number of bytes, 8 to 64 bits *)
                  if not (is_dec k && int_of_string_opt k <> None) then err "output-byte-outside" "edge" (edge_ix e) [] at;
                  ignore (comp_ty e at src)
                | _ -> err "output-byte-shape" "edge" (edge_ix e) [] at)
              bytes
          | _ -> ())
        e.e_output;
      (match e.e_on_value with
       | None -> ()
       | Some (Sexp.List [ Sexp.Atom "on-value"; Sexp.Atom comp; set ]) ->
         if e.e_input <> None then err "scrutinee-twice" "edge" (edge_ix e) [] at;
         (match comp_ty e at comp with
          | None -> ()
          | Some ty ->
            let ok l = lit_in_range ty l in
            (match set, ty with
             | Sexp.List (Sexp.Atom "set" :: vs), _ ->
               let vs = List.map (function Sexp.Atom a -> Some a | _ -> None) vs in
               if vs = [] || List.exists (fun v -> v = None) vs then err "set-shape" "edge" (edge_ix e) [] at
               else
                 let vs = List.filter_map (fun v -> v) vs in
                 if List.exists (fun v -> not (ok v)) vs then err "set-outside" "edge" (edge_ix e) [si (comp_bits ty)] at
                 else if List.length (List.sort_uniq compare vs) <> List.length vs then err "set-repeat" "edge" (edge_ix e) [] at
             | Sexp.List [ Sexp.Atom "range"; Sexp.Atom lo; Sexp.Atom hi ], CU _ ->
               if not (ok lo && ok hi) then err "range-outside" "edge" (edge_ix e) [si (comp_bits ty)] at
               else if not (dec_le lo hi) then err "range-order" "edge" (edge_ix e) [] at
             | Sexp.List (Sexp.Atom "range" :: _), CEnum _ -> err "enum-range" "edge" (edge_ix e) [] at
             | _ -> err "scrutinee-shape" "edge" (edge_ix e) [] at))
       | Some _ -> err "scrutinee-shape" "edge" (edge_ix e) [] at))
    c.n_edges;
  (* the atoms, then the typing of the writes and the output bytes, every fault: the rules that Weave runs on the decoded object *)
  (let lsym = match c.n_input with Some i -> Some i.fi_width | None -> None in
   let ledges = Array.of_list (List.map (lower_edge comps (comp_index comps) ~has_input:(c.n_input <> None)) c.n_edges) in
   List.iter
     (fun (r : Data_admission.refusal) ->
       let at = (List.nth c.n_edges (r.Data_admission.ix - 1)).e_from in
       err r.Data_admission.rule r.Data_admission.kind r.Data_admission.ix r.Data_admission.facts at)
     (Data_admission.atoms_all ~comps:(lower_comps comps) ~symbol_width:lsym ~edges:ledges
      @ Data_admission.typing_all ~comps:(lower_comps comps) ~symbol_width:lsym ~edges:ledges));
  (* one scrutinee per control state: every edge of a state names the same component, or none does *)
  List.iter
    (fun (st : node) ->
      let outs = List.filter (fun (e : n_edge) -> String.equal e.e_from st.n_name) c.n_edges in
      let scrut = List.map (fun (e : n_edge) -> match e.e_on_value with Some (Sexp.List [ _; Sexp.Atom comp; _ ]) -> Some comp | _ -> None) outs in
      let is_v (e : n_edge) = e.e_on_value <> None and is_s (e : n_edge) = e.e_input <> None in
      let has_v = List.exists is_v outs and has_s = List.exists is_s outs in
      let has_n = List.exists (fun e -> not (is_v e) && not (is_s e)) outs in
      if has_v && has_n then err "state-mixed-value" "state" (state_ix st.n_name) [] st.n_name
      else if has_v && has_s then err "state-mixed-scrutinee" "state" (state_ix st.n_name) [] st.n_name
      else if has_v && List.length (List.sort_uniq compare scrut) > 1 then err "state-two-components" "state" (state_ix st.n_name) [] st.n_name;
      if comps <> [] && has_s && has_n then err "state-mixed-label" "state" (state_ix st.n_name) [] st.n_name;
      let symbol_edges = List.filter (fun (e : n_edge) -> match e.e_input with Some (FSymbol _ | FAny _) -> true | _ -> false) outs in
      if List.exists (fun (e : n_edge) -> match e.e_input with Some (FAny _) -> true | _ -> false) outs && List.length symbol_edges > 1 then
        err "any-beside-symbol" "state" (state_ix st.n_name) [] st.n_name)
    c.n_states

(* ---- the admission of fsm/rune-scry-data-admission-v1, run after every other check of a node found nothing ---- *)
let data_admission (n : node) (body : n_body) (add : error -> unit) : unit =
  match body with
  | NAtom -> ()
  | NCompound c ->
  let comps : (string * comp_ty) list = c.n_components in
  let state_ix = state_position c.n_states in
  let edge_ix = edge_position c.n_edges in
  let err rule kind ix facts at = add (Rule_error (rule, kind, ix, facts, at)) in
  let si = string_of_int in
  (* what Weave refused for a reason of the language, refused here, so that the first refusal is
     where the author works. Nothing below needs the lowering catalogue; the signature of an atom is the one rule that does. The constants are those of
     machine_data.ml (max_components, max_states, max_edges, max_width_bits, max_symbol_bytes, max_output), held equal by run_scry_admission_v1_tests.sh. *)
  if comps <> [] then begin
    let first_state = match c.n_states with (s0 : node) :: _ -> s0.n_name | [] -> n.n_name in
    let norm s = let len = String.length s in let rec go i = if i < len - 1 && s.[i] = '0' then go (i + 1) else i in let i = go 0 in String.sub s i (len - i) in
    let bits_of = function
      | CU k -> k
      | CEnum names -> let k = List.length names in if k <= 1 then 0 else (let rec lg v acc = if v = 0 then acc else lg (v lsr 1) (acc + 1) in lg (k - 1) 0)
    in
    (* the bounds of the profile are the rules that Weave runs on the decoded object (rune_data_admission): lower the machine to
       its form by index and run them once, ahead of everything below *)
    let width = match c.n_input with Some i -> i.fi_width | None -> 0 in
    let cix = comp_index comps in
    let lcomps = lower_comps comps in
    let ledges = Array.of_list (List.map (lower_edge comps cix ~has_input:(c.n_input <> None)) c.n_edges) in
    let lsym = match c.n_input with Some i -> Some i.fi_width | None -> None in
    let edge_at ix = List.nth c.n_edges (ix - 1) in
    (match Data_admission.bounds ~comps:lcomps ~symbol_width:lsym ~edges:ledges with
     | Some r ->
       let at = if r.Data_admission.kind = "edge" then (edge_at r.Data_admission.ix).e_from else first_state in
       err r.Data_admission.rule r.Data_admission.kind r.Data_admission.ix r.Data_admission.facts at
     | None -> ());

    (* the edges of each state, in order *)
    let outs_of = Hashtbl.create 64 in
    List.iter (fun (e : n_edge) -> Hashtbl.replace outs_of e.e_from (e :: (try Hashtbl.find outs_of e.e_from with Not_found -> []))) c.n_edges;
    let outs_of_state name = List.rev (try Hashtbl.find outs_of name with Not_found -> []) in
    (* the shape and the tiling of every state; a state is reading when any of its edges carries a label *)
    let reading_t = Hashtbl.create 64 in
    List.iter
      (fun (st : node) ->
        let outs = outs_of_state st.n_name in
        let labelled = List.exists (fun (e : n_edge) -> e.e_input <> None) outs in
        let valued = List.exists (fun (e : n_edge) -> e.e_on_value <> None) outs in
        if labelled then begin
          Hashtbl.replace reading_t st.n_name ();
          let ends = List.filter (fun (e : n_edge) -> e.e_input = Some FEnd) outs in
          let syms = List.filter (fun (e : n_edge) -> match e.e_input with Some (FSymbol _ | FAny _) -> true | _ -> false) outs in
          let lits = List.filter_map (fun (e : n_edge) -> match e.e_input with Some (FSymbol { fil_bytes; _ }) -> Some fil_bytes | _ -> None) syms in
          (* a literal wider than the symbol is refused with the finite input; one that is narrower is refused here, since an object cannot hold it *)
          let narrow = List.exists (fun b -> String.length b < width) lits in
          if narrow then err "symbol-literal-narrow" "state" (state_ix st.n_name) [si width] st.n_name;
          (* the shape and the tiling of the symbol range are the rules that Weave runs on the decoded object (rune_data_admission) *)
          let value b = String.fold_left (fun acc ch -> Int64.logor (Int64.shift_left acc 8) (Int64.of_int (Char.code ch))) 0L b in
          let lowered =
            List.map
              (fun (e : n_edge) ->
                match e.e_input with
                | Some (FSymbol { fil_bytes; _ }) -> (edge_ix e, [ (value fil_bytes, value fil_bytes) ])
                | _ -> (edge_ix e, [ (0L, Data_admission.symbol_max width) ]))
              syms
          in
          if not narrow then
            (match Data_admission.reading_state ~state:(state_ix st.n_name) ~width ~ends:(List.length ends) ~symbols:lowered with
             | Some r -> err r.Data_admission.rule r.Data_admission.kind r.Data_admission.ix r.Data_admission.facts st.n_name
             | None -> ())
          else if List.length ends > 1 then err "state-two-ends" "state" (state_ix st.n_name) [si (List.length ends)] st.n_name
        end
        else if valued then begin
          let intervals =
            List.filter_map
              (fun (e : n_edge) ->
                match e.e_on_value with
                | Some (Sexp.List [ Sexp.Atom "on-value"; Sexp.Atom comp; set ]) ->
                  (match List.assoc_opt comp comps, set with
                   | Some ty, Sexp.List (Sexp.Atom "set" :: vs) ->
                     let key = function
                       | Sexp.Atom v -> (match ty with
                           | CEnum names -> let rec idx i = function [] -> None | x :: r -> if String.equal x v then Some (string_of_int i) else idx (i + 1) r in idx 0 names
                           | CU _ -> if is_dec v then Some (norm v) else None)
                       | _ -> None
                     in
                     let ks = List.map key vs in
                     if List.exists (fun k -> k = None) ks then None else Some (List.filter_map (fun k -> match k with Some k -> Some (k, k) | None -> None) ks, ty)
                   | Some (CU _ as ty), Sexp.List [ Sexp.Atom "range"; Sexp.Atom lo; Sexp.Atom hi ] ->
                     if is_dec lo && is_dec hi then Some ([ (norm lo, norm hi) ], ty) else None
                   | _ -> None)
                | _ -> None)
              outs
          in
          if List.length intervals = List.length outs && intervals <> [] then begin
            let ty = snd (List.hd intervals) in
            let u64 v = Int64.of_string ("0u" ^ v) in
            let top = match ty with CU k -> u64 (pow2m1_dec k) | CEnum names -> Int64.of_int (List.length names - 1) in
            let lowered = List.map2 (fun e (ivs, _) -> (edge_ix e, List.map (fun (lo, hi) -> (u64 lo, u64 hi)) ivs)) outs intervals in
            (* the tiling of the range is the rule that Weave runs on the decoded object (rune_data_admission) *)
            (match Data_admission.tiling ~state:(state_ix st.n_name) ~bits:(bits_of ty) ~top lowered with
             | Some r -> err r.Data_admission.rule r.Data_admission.kind r.Data_admission.ix r.Data_admission.facts st.n_name
             | None -> ())
          end
        end
        else if List.length outs > 1 then err "state-needs-scrutinee" "state" (state_ix st.n_name) [si (List.length outs)] st.n_name)
      c.n_states;
    (* the edges that read no symbol are acyclic: the order is the one that Weave computes on the object *)
    let compute =
      List.filter_map
        (fun (e : n_edge) ->
          let s = state_ix e.e_from and d = state_ix e.e_to in
          if Hashtbl.mem reading_t e.e_from || s = 0 || d = 0 then None else Some (s - 1, d - 1))
        c.n_edges
    in
    (match Data_admission.compute_cycle ~n:(List.length c.n_states) compute with
     | Some r ->
       let at = (List.nth c.n_states (r.Data_admission.ix - 1)).n_name in
       err r.Data_admission.rule r.Data_admission.kind r.Data_admission.ix r.Data_admission.facts at
     | None -> ())
  end

(* Core validation (ADR-0186/0188/0191): structural closedness + reachability;
   the effect lattice (edge effects ⊆ the meet-folded permits of enclosing
   scopes, ADR-0191 §2a); the rosetta demand (full narrative on the root
   machine). Accumulates every violation; recurses with the meet-folded bound.
   `inherited` is the meet of all enclosing scopes' permits; `root` marks the
   rune's contract (the top machine). *)
let rec collect_node_errors ~(inherited : n_verb list option) ~(relations : string list)
    ~(conditions : string list) (path : string) (n : node) (add : error -> unit) : unit =
  let seen_errors = ref 0 in
  let add e = incr seen_errors; add e in
  (* the rosetta demand (ADR-0194): an element carries its OWN complete rosetta —
     no fold leniency (a gate is not the machine; it cannot borrow its narrative).
     Entities (machine/state/gate — what is, what decides) carry the FULL rosetta
     (IVO + every narrative key); a signal is a transient output token, held to
     full IVO like an edge. *)
  let kind_name = match n.n_kind with KMachine -> "machine" | KState -> "state" | KGate -> "gate" | KSignal -> "signal" in
  (* every element — node OR signal — carries the FULL rosetta (ADR-0201, the
     entity/transient split of 0194 dissolved). No IVO-only allowance. *)
  let missing = rosetta_missing n.n_rosetta in
  (match missing with
   | [] -> ()
   | missing ->
     add (Node_error_at
            (Printf.sprintf
               "%s '%s': rosetta is incomplete — missing %s; every element states its own (ADR-0194). Add %s"
               kind_name n.n_name (String.concat ", " missing)
               (String.concat " " (List.map (fun k -> Printf.sprintf "(%s \"…\")" k) missing)),
             n.n_name)));
  (* the gate's criteria (ADR-0202 / criteria-grammar.md): validate against the
     closed predicate vocabulary + arities; reject precondition atoms (state is the
     edge's (from …)). The DNF/tier is computed here too (criteria_errors returns the
     gate tier); the rung-disjointness proof across out-edges is the next wedge. *)
  (match n.n_kind, n.n_criteria with
   | KGate, Some c -> ignore (criteria_errors ~relations ~conditions n.n_name c add)
   | _ -> ());
  (* typed inter-node references (ADR-0189): relation ∈ the closed relation-FSM;
     target well-formed. The relation-rules (DAG/status-effect) + cross-rune
     target resolution are staged. *)
  List.iter
    (fun r ->
      if not (List.mem r.r_rel known_relations) then
        add (Node_error (Printf.sprintf
          "%s: (ref %s …) — '%s' is not a known relation (one of: %s) (ADR-0189)"
          path r.r_rel r.r_rel (String.concat ", " known_relations)));
      if String.equal r.r_target "" then
        add (Node_error (Printf.sprintf "%s: (ref %s …) — empty target" path r.r_rel)))
    n.n_refs;
  match n.n_body with
  | NAtom -> ()
  | NCompound c ->
    (* the machine's region bound: its own permits met with what it inherits.
       Its edges, and its children's regions, are bounded by this. *)
    let machine_bound = permits_meet inherited n.n_permits in
    let state_names = List.map (fun (s : node) -> s.n_name) c.n_states in
    let gate_names = List.map (fun (g : node) -> g.n_name) c.n_gates in
    let signal_names = List.map (fun (s : node) -> s.n_name) c.n_signals in
    data_errors n n.n_body add;
    (match c.n_input with
     | None ->
       List.iter
         (fun e ->
           if e.e_input <> None then
             add (Node_error_at
                    (Printf.sprintf "edge %s→%s has a finite input label but its machine has no finite input declarations" e.e_from e.e_to, e.e_from)))
         c.n_edges
     | Some input ->
       if c.n_gates <> [] || c.n_relations <> [] || c.n_conditions <> []
          || List.exists (fun child -> child.n_kind = KMachine) c.n_states
       then add (Node_error "finite-input P0 excludes gates, relations, conditions, and nested machines");
       List.iter
         (fun e ->
           if e.e_gate <> None || e.e_invoke <> None || e.e_effects <> [] || e.e_precondition <> None then
             add (Node_error_at
                    (Printf.sprintf "finite-input edge %s→%s excludes gate, invoke, effect, and precondition clauses" e.e_from e.e_to, e.e_from));
           match e.e_input with
           | None ->
             (* a data machine has compute states: a state labels all its edges or none (checked in data_errors) *)
             if c.n_components = [] then
               add (Node_error_at
                      (Printf.sprintf "finite-input edge %s→%s requires exactly one on-symbol or on-end label" e.e_from e.e_to, e.e_from))
           | Some FEnd -> ()
           | Some (FAny ty) ->
             if not (String.equal ty input.fi_symbol_type) then
               add (Node_error_at
                      (Printf.sprintf "finite-input edge %s→%s symbol type does not match input-symbol" e.e_from e.e_to, e.e_from))
           | Some (FSymbol label) ->
             if not (String.equal label.fil_type input.fi_symbol_type) then
               add (Node_error_at
                      (Printf.sprintf "finite-input edge %s→%s symbol type does not match input-symbol" e.e_from e.e_to, e.e_from));
             if String.length label.fil_bytes > input.fi_width then
               add (Node_error_at
                      (Printf.sprintf "finite-input edge %s→%s literal exceeds declared symbol width" e.e_from e.e_to, e.e_from)))
         c.n_edges);
    (* tightness (ADR-0148): no duplicate child names within a node *)
    let dups names =
      let seen = Hashtbl.create 8 in
      List.iter
        (fun nm ->
          if Hashtbl.mem seen nm then
            add (Node_error (Printf.sprintf "%s: duplicate child node '%s'" path nm))
          else Hashtbl.add seen nm ())
        names
    in
    (* states + gates share the node-reference namespace (initial/from/to/gate);
       signals are a distinct output namespace (an emit may mirror a state name,
       e.g. `open`), so they are checked separately. *)
    dups (state_names @ gate_names);
    dups signal_names;
    (* signal tightness (ADR-0192 / 0148): every emit resolves to a declared
       (signal …); every declared signal is emitted by some edge — extra is a
       failure. The declared output lexicon is what LSP completes against. *)
    let emitted = List.concat_map (fun e -> e.e_emits) c.n_edges in
    List.iter
      (fun e ->
        List.iter
          (fun sig_ ->
            if not (List.mem sig_ signal_names) then
              add (Node_error_at
                     (Printf.sprintf
                        "%s: edge %s→%s emits '%s', which is not a declared (signal …); add (signal %s (rosetta (intent \"…\"))) (ADR-0192)"
                        path e.e_from e.e_to sig_ sig_, sig_)))
          e.e_emits)
      c.n_edges;
    List.iter
      (fun s ->
        if not (List.mem s emitted) then
          add (Node_error_at
                 (Printf.sprintf "%s: signal '%s' is declared but never emitted (extra is a failure, ADR-0148)" path s, s)))
      signal_names;
    if not (List.mem c.n_initial state_names) then
      add (Node_error (Printf.sprintf "%s: (initial %s) is not a declared state" path c.n_initial));
    List.iter
      (fun e ->
        if not (List.mem e.e_from state_names) then
          add (Node_error (Printf.sprintf "%s: edge from undeclared state '%s'" path e.e_from));
        if not (List.mem e.e_to state_names) then
          add (Node_error (Printf.sprintf "%s: edge to undeclared state '%s'" path e.e_to));
        match e.e_gate with
        | Some g when not (List.mem g gate_names) ->
          add (Node_error (Printf.sprintf "%s: edge gate '%s' is not a declared gate" path g))
        | _ -> ())
      c.n_edges;
    (* reachability: every state reachable from initial via edges *)
    if List.mem c.n_initial state_names then begin
      let reached = Hashtbl.create 8 in
      let rec visit s =
        if not (Hashtbl.mem reached s) then begin
          Hashtbl.add reached s ();
          List.iter
            (fun e -> if String.equal e.e_from s then visit e.e_to)
            c.n_edges
        end
      in
      visit c.n_initial;
      List.iter
        (fun s -> if not (Hashtbl.mem reached s) then
            if c.n_components <> [] then begin
              let rec ix i = function [] -> 0 | x :: r -> if x = s then i else ix (i + 1) r in
              add (Rule_error ("state-unreachable", "state", ix 1 state_names, [], s))
            end else add (Node_error (Printf.sprintf "%s: state '%s' is unreachable from initial" path s)))
        state_names
    end;
    (* the effect lattice (ADR-0191 §2a): an edge is motion FROM its source
       state, so its effects are bounded by effective(source) = the meet of the
       machine's region bound with the source state's own permits. An effect
       whose verb is outside that bound does not pass — a type error. *)
    List.iter
      (fun e ->
        let src_permits =
          match List.find_opt (fun (s : node) -> s.n_name = e.e_from) c.n_states with
          | Some s -> s.n_permits
          | None -> None
        in
        match permits_meet machine_bound src_permits with
        | None -> ()
        | Some allowed ->
          List.iter
            (fun (eff : n_effect) ->
              if not (List.mem eff.ef_verb allowed) then
                add (Node_error_at
                       (Printf.sprintf
                          "%s: edge %s→%s bears (%s %s), outside the effect lattice — '%s' is not in the permitted set {%s} for that region; widen its (permits …) or drop the effect (ADR-0191 §2a)"
                          path e.e_from e.e_to (verb_name eff.ef_verb) eff.ef_domain
                          (verb_name eff.ef_verb)
                          (String.concat " " (List.map verb_name allowed)),
                        e.e_from)))
            e.e_effects)
      c.n_edges;
    (* each edge — a motion — carries its OWN FULL rosetta (ADR-0201): IVO + the
       full journalistic narrative, like any element. With no comment to lean on,
       a one-line intent under-describes the motion an auditor/agent must read. *)
    List.iter
      (fun e ->
        let own = match e.e_rosetta with Some r -> r | None -> { n_intent = ""; n_values = []; n_outcomes = []; n_narrative = [] } in
        match rosetta_missing own with
        | [] -> ()
        | missing ->
          add (Node_error_at
                 (Printf.sprintf
                    "%s: edge %s→%s has an incomplete rosetta — missing %s; every motion states its own complete rosetta (ADR-0201)"
                    path e.e_from e.e_to (String.concat ", " missing), e.e_from)))
      c.n_edges;
    (* relation declarations (ADR-0202 §6): each carries a FULL rosetta like any
       element (ADR-0201). Names join the in-scope set its gates' criteria bind to.
       The type-closure / well-foundedness proof over the holofractal type graph
       (0189) is staged. *)
    dups (List.map (fun (r : reldecl) -> r.rd_name) c.n_relations);
    List.iter
      (fun (r : reldecl) ->
        match rosetta_missing r.rd_rosetta with
        | [] -> ()
        | missing ->
          add (Node_error_at
                 (Printf.sprintf
                    "%s: relation '%s' has an incomplete rosetta — missing %s; every element states its own (ADR-0201)"
                    path r.rd_name (String.concat ", " missing), r.rd_name)))
      c.n_relations;
    let in_scope_relations = relations @ List.map (fun (r : reldecl) -> r.rd_name) c.n_relations in
    (* condition declarations (ADR-0202 §3): each a full-rosetta element (0201); names
       join the in-scope set a gate's criteria may read from the world. *)
    dups (List.map (fun (c : conddecl) -> c.cd_name) c.n_conditions);
    List.iter
      (fun (cd : conddecl) ->
        match rosetta_missing cd.cd_rosetta with
        | [] -> ()
        | missing ->
          add (Node_error_at
                 (Printf.sprintf
                    "%s: condition '%s' has an incomplete rosetta — missing %s; every element states its own (ADR-0201)"
                    path cd.cd_name (String.concat ", " missing), cd.cd_name)))
      c.n_conditions;
    let in_scope_conditions = conditions @ List.map (fun (cd : conddecl) -> cd.cd_name) c.n_conditions in
    (* recurse into the holofractal, threading the meet-folded permits bound (it
       survives navigation, ADR-0191 §2a) and the in-scope relations + conditions (so a
       gate's criteria bind to its machine's declarations). Rosetta does not fold (0194). *)
    let recurse child =
      collect_node_errors ~inherited:machine_bound ~relations:in_scope_relations
        ~conditions:in_scope_conditions (path ^ "/" ^ child.n_name) child add
    in
    List.iter (fun child -> check_refinement ~parent_edges:c.n_edges child add) c.n_states;
    List.iter recurse c.n_states;
    List.iter recurse c.n_gates;
    List.iter recurse c.n_signals;
    (* the admission of a data machine starts from a machine that every other check of this node, and of its children, accepted *)
    if !seen_errors = 0 then data_admission n n.n_body add

let validate_node (s : Sexp.t) : (node, error list) result =
  match parse_node s with
  | Error e -> Error [ e ]
  | Ok n ->
    let errs = ref [] in
    (match n.n_body with
     | NCompound { n_exits = Some _; _ } ->
       errs := Node_error_at (Printf.sprintf "machine '%s': (exits …) belongs to a nested machine, which refines the state it stands for in its parent" n.n_name, n.n_name) :: !errs
     | _ -> ());
    (* the data forms belong to the root machine; a nested machine is a refinement view and carries none (Level 2b is Deferred) *)
    let rec nested_data (m : node) =
      match m.n_body with
      | NAtom -> ()
      | NCompound b ->
        List.iter
          (fun (ch : node) ->
            (match ch.n_body with
             | NCompound cb when cb.n_components <> [] || List.exists (fun (e : n_edge) -> e.e_next <> [] || e.e_on_value <> None || e.e_output <> []) cb.n_edges ->
               errs := Node_error_at (Printf.sprintf "machine '%s': the data forms (component, next, on-value) belong to the root machine, not a nested one" ch.n_name, ch.n_name) :: !errs
             | _ -> ());
            nested_data ch)
          b.n_states
    in
    nested_data n;
    collect_node_errors ~inherited:None ~relations:[] ~conditions:[] n.n_name n (fun e -> errs := e :: !errs);
    (match List.rev !errs with [] -> Ok n | es -> Error es)

(* Lower a node's FSM core to the existing actor IR (ADR-0186 wedge — codegen
   via the proven smith pipeline). A compelled edge becomes an actor transition
   keyed on its emitted signal (the observable — events are outputs, ADR-0186 §4);
   a gate lowers to a guard; the rosetta IVO lowers to the compass. This is a
   lossy lowering to the FSM core (gates-as-sub-nodes, the per-node rosetta of
   children, and references are dropped) — enough to reach every smith target;
   node-native codegen is staged. *)
let node_to_actor_sexp ?(lean = false) ~(source : Sexp.t) (n : node) : Sexp.t =
  let a s = Sexp.Atom s in
  (* the complete original node, carried as a NESTED SEXP (not a stringified
     atom — that would double-escape non-ASCII) into the lens, so the full
     rosetta travels and round-trips (lossless, ADR-0186/0188). *)
  let rune_source = Sexp.List [ a "rune-source"; source ] in
  let compass (r : n_rosetta) =
    Sexp.List
      [ a "compass";
        Sexp.List [ a "intent"; a r.n_intent ];
        Sexp.List (a "values" :: List.map a r.n_values);
        Sexp.List (a "outcomes" :: List.map a r.n_outcomes) ]
  in
  (* the journalistic remainder lowers to the actor IR's narrative_block, so a
     node's narrative survives into every smith target (not only via the
     rune-source lens) — lossless at the IR level (ADR-0189/0150). *)
  let narrative (r : n_rosetta) =
    match r.n_narrative with
    | [] -> []
    | nv ->
      [ Sexp.List (a "narrative" :: List.map (fun (k, vals) -> Sexp.List (a k :: List.map a vals)) nv) ]
  in
  match n.n_body with
  | NAtom ->
    Sexp.List
      ([ a "actor"; a n.n_name;
        Sexp.List [ a "states"; a n.n_name ];
        Sexp.List [ a "initial"; a n.n_name ];
        Sexp.List [ a "events" ] ]
      @ (if lean then [] else compass n.n_rosetta :: narrative n.n_rosetta @ [ rune_source ])
      @ [ Sexp.List [ a "transitions" ] ])
  | NCompound c ->
    let event_of e = match e.e_emits with x :: _ -> x | [] -> e.e_from ^ "__" ^ e.e_to in
    let events =
      match c.n_input with
      | None -> List.sort_uniq compare (List.map event_of c.n_edges)
      | Some _ when c.n_components <> [] ->
        (* a data machine has labelled edges, which emit, and compute edges, which carry their own event *)
        List.sort_uniq compare (List.concat_map (fun e -> match e.e_input with Some _ -> e.e_emits | None -> [ event_of e ]) c.n_edges)
      | Some _ -> List.sort_uniq compare (List.concat_map (fun e -> e.e_emits) c.n_edges)
    in
    let gates_used = List.sort_uniq compare (List.filter_map (fun e -> e.e_gate) c.n_edges) in
    (* edge-borne effects (ADR-0191 §2) lower to the actor IR's named effects +
       per-transition (bears …). The synthesized name `verb-domain` is the
       effect's identity (verb × domain); the runtime handler dispatches by it. *)
    let verb_plural = function
      | VRead -> "reads" | VWrite -> "writes" | VCreate -> "creates" | VDestroy -> "destroys"
    in
    let eff_name (eff : n_effect) = verb_name eff.ef_verb ^ "-" ^ eff.ef_domain in
    let all_effects =
      List.sort_uniq compare
        (List.concat_map (fun e -> List.map (fun eff -> (eff.ef_verb, eff.ef_domain)) e.e_effects) c.n_edges)
    in
    let effects_block =
      if all_effects = [] then []
      else
        [ Sexp.List
            (a "effects"
             :: List.map
                  (fun (v, d) ->
                    Sexp.List [ a "effect"; a (eff_name { ef_verb = v; ef_domain = d });
                                Sexp.List [ a (verb_plural v); a d ] ])
                  all_effects) ]
    in
    (* the data forms, in canonical order: the scrutinee, then the writes sorted by component. Absent when unused, so the IR of a
       source without them is byte equal to what it was. *)
    let data_clause e =
      let writes = List.sort compare e.e_next in
      match e.e_on_value, writes, e.e_output with
      | None, [], [] -> []
      | scrut, _, _ -> [ Sexp.List (a "data" :: (match scrut with Some x -> [ x ] | None -> []) @ writes @ e.e_output) ]
    in
    let transition e =
      match c.n_input, e.e_input with
      | Some _, Some label ->
        let input =
          match label with
          | FEnd -> Sexp.List [ a "input"; a "end" ]
          | FAny ty -> Sexp.List [ a "input"; Sexp.List [ a "symbol"; a ty; a "any" ] ]
          | FSymbol symbol ->
            Sexp.List [ a "input";
                        Sexp.List [ a "symbol"; a symbol.fil_type; a symbol.fil_literal ] ]
        in
        Sexp.List
          ([ a "transition";
            Sexp.List [ a "from"; a e.e_from ];
            Sexp.List [ a "to"; a e.e_to ];
            input;
            Sexp.List (a "emits" :: List.map a e.e_emits) ]
          @ data_clause e)
      | _ ->
        Sexp.List
          ([ a "transition";
             Sexp.List [ a "from"; a e.e_from ];
             Sexp.List [ a "to"; a e.e_to ];
             Sexp.List [ a "on"; a (event_of e) ] ]
           @ (match e.e_gate with Some g -> [ Sexp.List [ a "when"; a g ] ] | None -> [])
           @ (match e.e_invoke with Some f -> [ Sexp.List [ a "invoke"; a f ] ] | None -> [])
           @ (match e.e_precondition with
              | Some p -> [ Sexp.List [ a "precondition"; a p ] ]
              | None -> [])
           @ List.map (fun eff -> Sexp.List [ a "bears"; a (eff_name eff) ]) e.e_effects
           @ data_clause e)
    in
    let guards =
      if gates_used = [] then []
      else [ Sexp.List (a "guards" :: List.map (fun g -> Sexp.List [ a "guard"; a g ]) gates_used) ]
    in
    (* the rung per state (ADR-0185/0186): compelled (≤1 enabled out-edge, the bool
       rail) vs choose (overlapping out-edge gates — ascend). An ungated edge or a
       criteria-less gate is always-true ([[]]). Emitted for projection + the audit. *)
    let gate_dnf name =
      match List.find_opt (fun (g : node) -> g.n_name = name) c.n_gates with
      | Some { n_criteria = Some cr; _ } -> dnf_of cr
      | _ -> [ [] ]
    in
    let edge_dnf e = match e.e_gate with Some g -> gate_dnf g | None -> [ [] ] in
    let rung_of (st : node) =
      match List.filter (fun e -> e.e_from = st.n_name) c.n_edges with
      | [] -> None
      | _ when c.n_input <> None -> Some "compelled"
      | [ _ ] -> Some "compelled"
      | outs ->
        let dnfs = List.map edge_dnf outs in
        let rec pairwise = function
          | [] | [ _ ] -> true
          | x :: tl -> List.for_all (dnfs_disjoint x) tl && pairwise tl
        in
        Some (if pairwise dnfs then "compelled" else "choose")
    in
    let rungs_block =
      match
        List.filter_map
          (fun (s : node) ->
            match rung_of s with Some r -> Some (Sexp.List [ a "rung"; a s.n_name; a r ]) | None -> None)
          c.n_states
      with
      | [] -> []
      | rs -> [ Sexp.List (a "rungs" :: rs) ]
    in
    (* per-state postconditions, sibling to the per-edge (transitions ...)
       block: a state's own (outcomes ...) field IS its postcondition, per
       arch/PRINCIPLES.md's FSMs-as-canonical-functors bullet, but until now
       it was only recoverable by parsing the full rune-source echo — the
       exact asymmetry that let a state's outcome contradict its own
       incoming edge's precondition hide undetected in axon.machine.rune's
       first adversarial review pass. Compact and query-able now, matching
       how (transitions ...) already works for edges. *)
    let postconditions_block =
      match c.n_states with
      | [] -> []
      | states ->
        [ Sexp.List
            (a "postconditions"
             :: List.map
                  (fun (s : node) ->
                    Sexp.List
                      [ a "postcondition"; Sexp.List [ a "state"; a s.n_name ];
                        Sexp.List (List.map a s.n_rosetta.n_outcomes) ])
                  states) ]
    in
    (* relation declarations (ADR-0202 §6): name + walks (ref-kinds) + bound, so the
       resolvers/projection see the reachability contract. *)
    let relations_block =
      match c.n_relations with
      | [] -> []
      | rs ->
        [ Sexp.List
            (a "relations"
             :: List.map
                  (fun (r : reldecl) ->
                    Sexp.List
                      [ a "relation"; a r.rd_name;
                        Sexp.List (a "walks" :: List.map a r.rd_walks);
                        Sexp.List [ a "bound"; a r.rd_bound ] ])
                  rs) ]
    in
    (* condition declarations (ADR-0202 §3): the world-state predicates the gates
       read, so the resolvers/projection see the declared world vocabulary. *)
    let conditions_block =
      match c.n_conditions with
      | [] -> []
      | cs ->
        [ Sexp.List
            (a "conditions" :: List.map (fun (cd : conddecl) -> Sexp.List [ a "condition"; a cd.cd_name ]) cs) ]
    in
    let input_block =
      match c.n_input with
      | None -> []
      | Some input ->
        [ Sexp.List
            [ a "input";
              Sexp.List [ a "symbol"; a input.fi_symbol_type;
                          Sexp.List [ a "bytes"; a (string_of_int input.fi_width) ] ];
              Sexp.List [ a "stream";
                          Sexp.List [ a "vector"; a (string_of_int input.fi_max_count); a input.fi_symbol_type ] ];
              Sexp.List
                [ a "cost";
                  Sexp.List [ a "on-symbol"; a (Int64.to_string input.fi_on_symbol_cost) ];
                  Sexp.List [ a "on-end"; a (Int64.to_string input.fi_on_end_cost) ];
                  Sexp.List [ a "transition"; a (Int64.to_string input.fi_transition_cost) ];
                  Sexp.List [ a "emit"; a (Int64.to_string input.fi_emit_cost) ] ] ] ]
    in
    let components_block =
      match c.n_components with
      | [] -> []
      | cs ->
        [ Sexp.List
            (a "components"
             :: List.map
                  (fun (name, ty) ->
                    Sexp.List
                      [ a "component"; a name;
                        (match ty with
                         | CU k -> Sexp.List [ a "u"; a (string_of_int k) ]
                         | CEnum vs -> Sexp.List (a "enum" :: List.map a vs)) ])
                  cs) ]
    in
    Sexp.List
      ([ a "actor"; a n.n_name;
         Sexp.List (a "states" :: List.map (fun (s : node) -> a s.n_name) c.n_states);
         Sexp.List [ a "initial"; a c.n_initial ] ]
       @ input_block
       @ components_block
       @ [ Sexp.List (a "events" :: List.map (fun e -> Sexp.List [ a "event"; a e ]) events) ]
       @ (if lean then [] else compass n.n_rosetta :: narrative n.n_rosetta @ [ rune_source ])
       @ guards
       @ criteria_to_sexp c.n_gates
       @ rungs_block
       @ relations_block
       @ conditions_block
       @ effects_block
       @ postconditions_block
       @ [ Sexp.List (a "transitions" :: List.map transition c.n_edges) ])

(* ============================================================
   The realm dialect (ADR-0199/0202, option B) — the ownership graph: the first
   real typed-ref graph (0188/0189). A realm declares `resource`s (ownable nodes,
   linked by `belongs-to` containment) and `principal`s (attested identities of a
   `kind`, linked to resources by `owns` and to groups by `member`). The
   gate-criteria `(owner)` predicate resolves by bounded reachability over this
   graph; here scry proves it well-formed AND #1: the `belongs-to` and `member`
   relations are **well-founded (acyclic)**, so the reachability terminates. Every
   element carries a full rosetta (0201); the clause schema is closed (skip not).
   ============================================================ *)
let validate_realm (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add e = errs := e :: !errs in
  let chk_rosetta ctx tok rest =
    match parse_rosetta rest with
    | Error e -> add e
    | Ok r ->
      List.iter
        (fun k -> add (Node_error_at (Printf.sprintf "%s: rosetta is incomplete — missing %s (ADR-0201)" ctx k, tok)))
        (rosetta_missing r)
  in
  (match s with
   | Sexp.List (Sexp.Atom "realm" :: Sexp.Atom _name :: body) ->
     chk_rosetta "realm" "realm" body;
     (* ADR-0274 §Consequences closure (narrowed-α per ADR-0264 earned-only):
        the realm form admits (epistemic-tier bool|maybe|mu) as a top-level
        clause — the author's self-classification of the realm's load-bearing
        claim tier per the math/faith invariant. Optional; absent defaults to
        maybe. Mirrors the machine-form precedent at the node clause-bag site.
        (world …) and (config …) stay deferred-by-earned-only. *)
     (match reject_unknown_clauses ~ctx:"realm" ~allowed:[ "rosetta"; "resource"; "principal"; "epistemic-tier" ] body with
      | Error e -> add e | Ok () -> ());
     (* ADR-0274 validation: when (epistemic-tier …) is present, its value
        must be one of the three math/faith atoms. Inline mirror of the
        machine-form site (substrate prefers two readable inlines over one
        shared helper for two call sites). *)
     (match find_clause "epistemic-tier" body with
      | None -> ()
      | Some [Sexp.Atom ("bool" | "maybe" | "mu")] -> ()
      | _ ->
        add (Node_error_at
               ("realm has malformed (epistemic-tier …) — \
                 expected one of bool|maybe|mu (ADR-0274)", "realm")));
     let forms head = List.filter (function Sexp.List (Sexp.Atom h :: _) when h = head -> true | _ -> false) body in
     let resource_forms = forms "resource" in
     let principal_forms = forms "principal" in
     let names fs = List.filter_map (function Sexp.List (_ :: Sexp.Atom n :: _) -> Some n | _ -> None) fs in
     let resources = names resource_forms in
     let principals = names principal_forms in
     (* resources: rosetta + an optional (ref belongs-to <resource>) *)
     List.iter
       (function
         | Sexp.List (Sexp.Atom "resource" :: Sexp.Atom rn :: rest) ->
           chk_rosetta (Printf.sprintf "resource '%s'" rn) rn rest;
           (match reject_unknown_clauses ~ctx:(Printf.sprintf "resource %s" rn) ~allowed:[ "rosetta"; "ref" ] rest with
            | Error e -> add e | Ok () -> ());
           List.iter
             (fun (rf : n_ref) ->
               if rf.r_rel <> "belongs-to" then
                 add (Node_error_at (Printf.sprintf "resource '%s': a resource's only ref is (belongs-to …), got '%s'" rn rf.r_rel, rn));
               if rf.r_rel = "belongs-to" && not (List.mem rf.r_target resources) then
                 add (Node_error_at (Printf.sprintf "resource '%s': belongs-to '%s' is not a declared resource" rn rf.r_target, rn)))
             (parse_n_refs rest)
         | _ -> ())
       resource_forms;
     (* principals: rosetta + (kind …) + (ref owns <resource>)* + (ref member <principal>)* *)
     List.iter
       (function
         | Sexp.List (Sexp.Atom "principal" :: Sexp.Atom pn :: rest) ->
           chk_rosetta (Printf.sprintf "principal '%s'" pn) pn rest;
           (match reject_unknown_clauses ~ctx:(Printf.sprintf "principal %s" pn) ~allowed:[ "rosetta"; "kind"; "ref" ] rest with
            | Error e -> add e | Ok () -> ());
           (* NO external-identity binding lives here (ADR-0207). An (id …) clause
              would be a *contingent* binding — present for some deployments, absent
              for others — i.e. a Maybe, and the prover holds no maybes (math ≢ faith).
              scry proves the realm SHAPE; the external-id→principal binding is a
              runtime PARAMETER threaded in at genesis (config/env), where its
              maybe is honestly resolved to a Result. `id` is thus an unknown clause
              above and the bool rail screams it — total, no optionality. *)
           (match find_clause "kind" rest with
            | Some [ Sexp.Atom k ] when List.mem k [ "human"; "agent"; "service" ] -> ()
            | _ -> add (Node_error_at (Printf.sprintf "principal '%s' needs (kind human|agent|service)" pn, pn)));
           List.iter
             (fun (rf : n_ref) ->
               match rf.r_rel with
               | "owns" ->
                 if not (List.mem rf.r_target resources) then
                   add (Node_error_at (Printf.sprintf "principal '%s': owns '%s' is not a declared resource" pn rf.r_target, pn))
               | "member" ->
                 if not (List.mem rf.r_target principals) then
                   add (Node_error_at (Printf.sprintf "principal '%s': member '%s' is not a declared principal" pn rf.r_target, pn))
               | other ->
                 add (Node_error_at (Printf.sprintf "principal '%s': a principal's refs are owns|member, got '%s'" pn other, pn)))
             (parse_n_refs rest)
         | _ -> ())
       principal_forms;
     (* #1 — the type-closure proof: belongs-to (resource→parent) and member
        (principal→group) must be WELL-FOUNDED (acyclic) so `(owner)` reachability
        terminates (ADR-0202 §6). A cycle is a hard error. *)
     let edges label fs =
       List.concat_map
         (function
           | Sexp.List (_ :: Sexp.Atom n :: rest) ->
             List.filter_map (fun (rf : n_ref) -> if rf.r_rel = label then Some (n, rf.r_target) else None) (parse_n_refs rest)
           | _ -> [])
         fs
     in
     let acyclic label es nodes =
       let adj n = List.filter_map (fun (a, b) -> if a = n then Some b else None) es in
       let rec dfs stack n =
         if List.mem n stack then
           add (Node_error (Printf.sprintf "realm: '%s' is cyclic at '%s' — it must be well-founded/acyclic so reachability terminates (#1, ADR-0202)" label n))
         else List.iter (dfs (n :: stack)) (adj n)
       in
       List.iter (dfs []) nodes
     in
     acyclic "belongs-to" (edges "belongs-to" resource_forms) resources;
     acyclic "member" (edges "member" principal_forms) principals
   | _ -> add (Node_error "a realm rune is (realm NAME (rosetta …) (resource …)* (principal …)*)"));
  match List.rev !errs with [] -> Ok () | es -> Error es

(* Validates one (foundations ...) or (standards ...) clause body under the
   citation-structuring grammar (rune/req/citation-structuring.md): each
   entry must be (citation "KEY" (rationale "...")?), replacing the old flat
   opaque-string form. `key` stays a single undecomposed string — no
   author/year/venue split, since no consumer asked to query by those
   fields separately (Akaike's added-complexity-must-buy-power logic, per
   rune/sme/parsimony.grounding.rune, argued directly against building it).
   `rationale` is optional: a direct count against rune/sme/*.grounding.rune
   found 90% of existing citations are bare key-only, so requiring rationale
   on every citation would invent authoring work the migration itself has
   no reason to demand. *)
let validate_citations ~ctx ~clause_name name (entries : Sexp.t list) : error list =
  let errs = ref [] in
  let add e = errs := e :: !errs in
  let bad_shape () =
    add
      (Node_error_at
         ( Printf.sprintf
             "%s: (%s …) entries must be (citation \"KEY\" (rationale \"...\")?) — not a bare string or other form (rune/req/citation-structuring.md)"
             ctx clause_name,
           name ))
  in
  List.iter
    (fun entry ->
      match entry with
      | Sexp.List (Sexp.Atom "citation" :: Sexp.Atom key :: rest) when String.trim key <> "" -> (
        match rest with
        | [] -> ()
        | [ Sexp.List (Sexp.Atom "rationale" :: rat) ] -> (
          match rat with
          | [ Sexp.Atom r ] when String.trim r <> "" -> ()
          | _ ->
            add
              (Node_error_at
                 ( Printf.sprintf
                     "%s: (%s …) citation's (rationale …) must be a single non-empty string, or omitted entirely"
                     ctx clause_name,
                   name )))
        | _ ->
          add
            (Node_error_at
               ( Printf.sprintf
                   "%s: (%s …) citation has an unrecognized sub-clause — only an optional (rationale \"...\") is allowed after the key (schema is closed, ADR-0203)"
                   ctx clause_name,
                 name )))
      | Sexp.List (Sexp.Atom "citation" :: _) ->
        add
          (Node_error_at
             ( Printf.sprintf "%s: (%s …) citation is missing its key — (citation \"KEY\" ...) requires a non-empty key string"
                 ctx clause_name,
               name ))
      | _ -> bad_shape ())
    entries;
  List.rev !errs

(* Layered SME surfaces (rune/req/sme-surfaces.md) remain authored corpus
   content. Consumers choose a depth; Rune validates the closed, portable
   representation that a consumer can later project without scraping prose. *)
let validate_grounding_surfaces name (body : Sexp.t list) : error list =
  let errs = ref [] in
  let add e = errs := e :: !errs in
  let seen = Hashtbl.create 3 in
  let surfaces =
    List.filter
      (function Sexp.List (Sexp.Atom "surface" :: _) -> true | _ -> false)
      body
  in
  let valid_depth = function
    | "ambient" | "activated" | "reference" -> true
    | _ -> false
  in
  let valid_kind = function
    | "guidance" | "question" | "hazard" | "probe" | "reference" -> true
    | _ -> false
  in
  let valid_entry_id id =
    let len = String.length id in
    let is_lower = function 'a' .. 'z' -> true | _ -> false in
    let is_digit = function '0' .. '9' -> true | _ -> false in
    let rec loop index previous_hyphen =
      if index = len then not previous_hyphen
      else
        let ch = id.[index] in
        if is_lower ch || is_digit ch then loop (index + 1) false
        else if ch = '-' && not previous_hyphen then loop (index + 1) true
        else false
    in
    len > 0 && is_lower id.[0] && loop 1 false
  in
  List.iter
    (function
      | Sexp.List (Sexp.Atom "surface" :: Sexp.Atom depth :: entries) ->
        if not (valid_depth depth) then
          add
            (Node_error_at
               ( "grounding: surface depth must be ambient|activated|reference",
                 name ));
        if Hashtbl.mem seen depth then
          add
            (Node_error_at
               (Printf.sprintf "grounding: duplicate surface depth '%s'" depth, name))
        else Hashtbl.add seen depth ();
        if entries = [] then
          add (Node_error_at ("grounding: surface entries must be non-empty", name));
        if List.length entries > 64 then
          add
            (Node_error_at
               ("grounding: surface may contain at most 64 entries", name));
        let identity_mode = ref None in
        let entry_ids = Hashtbl.create (List.length entries) in
        List.iter
          (function
            | Sexp.List
                [ Sexp.Atom "entry"; Sexp.Atom kind; Sexp.Atom text ] ->
              (match !identity_mode with
              | None -> identity_mode := Some false
              | Some false -> ()
              | Some true ->
                add
                  (Node_error_at
                     ( "grounding: surface may not mix identified and anonymous entries",
                       name )));
              if not (valid_kind kind) then
                add
                  (Node_error_at
                     ( "grounding: surface entry kind must be guidance|question|hazard|probe|reference",
                       name ));
              if String.trim text = "" then
                add
                  (Node_error_at
                     ("grounding: surface entry text must be non-empty", name))
            | Sexp.List
                [ Sexp.Atom "entry"; Sexp.Atom id; Sexp.Atom kind; Sexp.Atom text ] ->
              (match !identity_mode with
              | None -> identity_mode := Some true
              | Some true -> ()
              | Some false ->
                add
                  (Node_error_at
                     ( "grounding: surface may not mix identified and anonymous entries",
                       name )));
              if not (valid_entry_id id) then
                add
                  (Node_error_at
                     ( "grounding: surface entry id must be lower-kebab-case",
                       name ));
              if Hashtbl.mem entry_ids id then
                add
                  (Node_error_at
                     ( Printf.sprintf "grounding: duplicate surface entry id '%s'" id,
                       name ))
              else Hashtbl.add entry_ids id ();
              if not (valid_kind kind) then
                add
                  (Node_error_at
                     ( "grounding: surface entry kind must be guidance|question|hazard|probe|reference",
                       name ));
              if String.trim text = "" then
                add
                  (Node_error_at
                     ("grounding: surface entry text must be non-empty", name))
            | _ ->
              add
                (Node_error_at
                   ( "grounding: surface entries must be exactly (entry KIND \"TEXT\") or (entry ID KIND \"TEXT\")",
                     name )))
          entries
      | _ ->
        add
            (Node_error_at
             ( "grounding: malformed surface; expected (surface DEPTH (entry KIND \"TEXT\")+) or identified entries",
               name )))
    surfaces;
  List.rev !errs

(* ---- Grounding dialect (ADR-0264 earned-only: authored here) -------------
   A grounding rune declares a rosetta-governed judgment backed by real,
   checkable citations — either a role/persona's expertise across a set of
   concern domains, or a narrower single tech-stack decision. These were
   previously two separate file conventions (a role file, a standards-
   declaration file) with identical structure; unified into one form,
   because a role's authority IS a citation-backed judgment — the same
   thing a standards declaration is — with `concern` the only optional
   discriminator between "this grounds a persona's broad expertise" and
   "this grounds one narrow decision." Full rosetta required (ADR-0201);
   the clause schema is closed (skip not, ADR-0203). *)
let validate_grounding (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add e = errs := e :: !errs in
  let chk_rosetta ctx tok rest =
    match parse_rosetta rest with
    | Error e -> add e
    | Ok r ->
      List.iter
        (fun k -> add (Node_error_at (Printf.sprintf "%s: rosetta is incomplete — missing %s (ADR-0201)" ctx k, tok)))
        (rosetta_missing r)
  in
  (match s with
   | Sexp.List (Sexp.Atom "grounding" :: Sexp.Atom name :: body) ->
     chk_rosetta "grounding" name body;
     (match reject_unknown_clauses ~ctx:"grounding" ~allowed:[ "rosetta"; "concern"; "surface"; "foundations"; "standards" ] body with
      | Error e -> add e | Ok () -> ());
     List.iter add (validate_grounding_surfaces name body);
     (match find_clause "concern" body with
      | None -> ()
      | Some [] -> add (Node_error_at ("grounding: (concern …) must be non-empty when present", name))
      | Some xs ->
        (match atoms xs with
         | Ok _ -> ()
         | Error _ -> add (Node_error_at ("grounding: (concern …) must be a list of atoms", name))));
     (match find_clause "foundations" body with
      | None -> add (Node_error_at ("grounding: missing required (foundations …) — a citation grounds every judgment", name))
      | Some [] -> add (Node_error_at ("grounding: (foundations …) must be non-empty", name))
      | Some xs -> List.iter add (validate_citations ~ctx:"grounding" ~clause_name:"foundations" name xs));
     (match find_clause "standards" body with
      | None -> add (Node_error_at ("grounding: missing required (standards …) — a recognized standards-body citation grounds every judgment", name))
      | Some [] -> add (Node_error_at ("grounding: (standards …) must be non-empty", name))
      | Some xs -> List.iter add (validate_citations ~ctx:"grounding" ~clause_name:"standards" name xs))
   | _ -> add (Node_error "a grounding rune is (grounding NAME (rosetta …) (concern …)? (foundations …) (standards …))"));
  match List.rev !errs with [] -> Ok () | es -> Error es

(* ---- Lattice dialect (authored to close a real, three-times-named gap:
   axon's CONCERN-TAXONOMY.md's own Open section, GAP_ANALYSIS.md item 1,
   and this file's own (ensemble …) clause comment above all separately
   named the same unmet need — a concern-domain taxonomy with no
   compiler-checked representation, only markdown a human reads).

   A lattice rune declares a faceted concern-domain taxonomy (Ranganathan
   analysis, per rune/sme/librarian.grounding.rune's own methodology): a
   set of named facets, each holding the (concern …) tag-pairs — root
   term + narrower term, matching a grounding rune's own (concern A B)
   clause shape exactly — that belong to it. Two concern tags are
   orthogonal (for ensemble-orthogonality purposes, arch/PRINCIPLES.md's
   productive-adversariality principle) exactly when they land in
   different facets; this rune is what "different facets" checks against
   mechanically instead of by eyeballing a markdown table.

   Facets carry NO required rosetta of their own — deliberately, per
   rune/sme/parsimony.grounding.rune: a facet's reason for existing is
   fully carried by which concerns land under it, and a full eleven-field
   rosetta repeated once per facet would be restatement wearing the form
   of rigor, not new checkable content. The lattice's own top-level
   rosetta is where the taxonomy's overall rationale belongs. Full rosetta
   IS required there (ADR-0201, same as every other dialect); the clause
   schema is closed (skip not, ADR-0203). *)
let validate_lattice (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add e = errs := e :: !errs in
  let chk_rosetta ctx tok rest =
    match parse_rosetta rest with
    | Error e -> add e
    | Ok r ->
      List.iter
        (fun k -> add (Node_error_at (Printf.sprintf "%s: rosetta is incomplete — missing %s (ADR-0201)" ctx k, tok)))
        (rosetta_missing r)
  in
  (match s with
   | Sexp.List (Sexp.Atom "lattice" :: Sexp.Atom name :: body) ->
     chk_rosetta "lattice" name body;
     (match reject_unknown_clauses ~ctx:"lattice" ~allowed:[ "rosetta"; "facet" ] body with
      | Error e -> add e | Ok () -> ());
     let facet_forms =
       List.filter (function Sexp.List (Sexp.Atom "facet" :: _) -> true | _ -> false) body
     in
     if facet_forms = [] then
       add (Node_error_at ("lattice: at least one (facet …) is required — a taxonomy with no facets checks nothing", name));
     (* per-facet: a name, and one or more (member A B) tag-pairs — no
        facet-level rosetta requirement, see the dialect comment above *)
     let facet_members = Hashtbl.create 16 in
     (* pair -> facet name it was first seen under, for the cross-facet
        uniqueness check below (CONCERN-TAXONOMY.md's own stated rule: "a
        concern tag belongs to exactly one facet") *)
     let seen_pairs = Hashtbl.create 32 in
     List.iter
       (function
         | Sexp.List (Sexp.Atom "facet" :: Sexp.Atom fname :: frest) ->
           (match reject_unknown_clauses ~ctx:(Printf.sprintf "facet '%s'" fname) ~allowed:[ "member" ] frest with
            | Error e -> add e | Ok () -> ());
           let member_forms =
             List.filter (function Sexp.List (Sexp.Atom "member" :: _) -> true | _ -> false) frest
           in
           if member_forms = [] then
             add (Node_error_at (Printf.sprintf "facet '%s': at least one (member A B) is required — an empty facet has no orthogonality meaning" fname, fname));
           let members =
             List.filter_map
               (function
                 | Sexp.List [ Sexp.Atom "member"; Sexp.Atom a; Sexp.Atom b ] -> Some (a, b)
                 | Sexp.List (Sexp.Atom "member" :: _) ->
                   add (Node_error_at (Printf.sprintf "facet '%s': (member A B) needs exactly two atoms — a concern's root term and its narrower term, matching a grounding rune's own (concern A B) clause" fname, fname));
                   None
                 | _ -> None)
               member_forms
           in
           List.iter
             (fun (a, b) ->
               (match Hashtbl.find_opt seen_pairs (a, b) with
                | Some prior_facet when prior_facet <> fname ->
                  add (Node_error_at
                         (Printf.sprintf "facet '%s': (member %s %s) already belongs to facet '%s' — a concern tag belongs to exactly one facet" fname a b prior_facet, fname))
                | Some _ ->
                  add (Node_error_at (Printf.sprintf "facet '%s': (member %s %s) is declared more than once in this facet" fname a b, fname))
                | None -> Hashtbl.add seen_pairs (a, b) fname)
             )
             members;
           Hashtbl.replace facet_members fname members
         | _ -> ())
       facet_forms;
     (* duplicate facet names would silently merge under Hashtbl.replace
        above — catch it explicitly rather than let it pass quietly *)
     let facet_names =
       List.filter_map (function Sexp.List (Sexp.Atom "facet" :: Sexp.Atom n :: _) -> Some n | _ -> None) facet_forms
     in
     let rec check_dups = function
       | [] -> ()
       | n :: rest ->
         if List.mem n rest then
           add (Node_error_at (Printf.sprintf "lattice: facet '%s' is declared more than once" n, name));
         check_dups rest
     in
     check_dups facet_names
   | _ -> add (Node_error "a lattice rune is (lattice NAME (rosetta …) (facet NAME (member A B)*)*)"));
  match List.rev !errs with [] -> Ok () | es -> Error es

(* rune/req/folding.md: a fold rune maps a context tag to the set of
   roles that fold in when that tag applies — (fold NAME (rosetta …)
   (rule TAG role role …)+). Deliberately NOT lattice's own (member A B)
   pairing: a fold rule has no pairing concept, it's one tag to a *set*
   of roles, the same flat-atom-list shape grounding's own
   (concern A B …) already uses (validated the same way, via `atoms`).
   No cross-rule uniqueness constraint on roles, unlike lattice's
   cross-facet one on pairs — a real, considered difference: nothing
   should stop the same role folding in under multiple different tags,
   since a role can be independently relevant to more than one context.
   What IS checked, mirroring lattice's own "facet declared more than
   once": no duplicate CONTEXT-TAG across rules in one file — two
   (rule tdd-request …) forms in the same fold rune is ambiguous, not a
   legitimate additive case. *)
let validate_fold (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add e = errs := e :: !errs in
  let chk_rosetta ctx tok rest =
    match parse_rosetta rest with
    | Error e -> add e
    | Ok r ->
      List.iter
        (fun k -> add (Node_error_at (Printf.sprintf "%s: rosetta is incomplete — missing %s (ADR-0201)" ctx k, tok)))
        (rosetta_missing r)
  in
  (match s with
   | Sexp.List (Sexp.Atom "fold" :: Sexp.Atom name :: body) ->
     chk_rosetta "fold" name body;
     (match reject_unknown_clauses ~ctx:"fold" ~allowed:[ "rosetta"; "rule" ] body with
      | Error e -> add e | Ok () -> ());
     let rule_forms =
       List.filter (function Sexp.List (Sexp.Atom "rule" :: _) -> true | _ -> false) body
     in
     if rule_forms = [] then
       add (Node_error_at ("fold: at least one (rule TAG role …) is required — a fold table with no rules checks nothing", name));
     let tags =
       List.filter_map
         (function
           | Sexp.List (Sexp.Atom "rule" :: Sexp.Atom tag :: roles) ->
             (if roles = [] then
                add (Node_error_at (Printf.sprintf "fold: rule '%s' names no roles — a rule that folds in nothing is a real authoring mistake, not a legitimate empty case" tag, tag))
              else
                match atoms roles with
                | Ok _ -> ()
                | Error _ -> add (Node_error_at (Printf.sprintf "fold: rule '%s': every role must be a bare atom" tag, tag)));
             Some tag
           | Sexp.List (Sexp.Atom "rule" :: _) ->
             add (Node_error_at ("fold: (rule TAG role …) needs a context tag before its role atoms", name));
             None
           | _ -> None)
         rule_forms
     in
     let rec check_dups = function
       | [] -> ()
       | t :: rest ->
         if List.mem t rest then
           add (Node_error_at (Printf.sprintf "fold: rule tag '%s' is declared more than once — ambiguous about which roles actually fold in for that tag" t, t));
         check_dups rest
     in
     check_dups tags
   | _ -> add (Node_error "a fold rune is (fold NAME (rosetta …) (rule TAG role …)*)"));
  match List.rev !errs with [] -> Ok () | es -> Error es

(* A composition (req/machine-compose-v1.md) is a straight-line, closed, non-Turing list of statements over byte strings: stages are declared, inputs are bounded
   byte strings, a statement names only what an earlier statement defined, every name is defined once, every length is a constant of the source, and the
   output is the one last statement. Scry checks what the source alone decides; what needs the plans of the stages (an instance wider than a stage, a stream
   that does not fit its cut and maximum, a symbol that is not one byte) is Weave's, which has the stage objects. *)
let validate_composition (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add m = errs := Node_error m :: !errs in
  let chk_rosetta ctx tok rest =
    match parse_rosetta rest with
    | Error e -> errs := e :: !errs
    | Ok r ->
      List.iter
        (fun k -> errs := Node_error_at (Printf.sprintf "%s: rosetta is incomplete — missing %s (ADR-0201)" ctx k, tok) :: !errs)
        (rosetta_missing r)
  in
  let valid_name v =
    String.length v > 0
    && (let c = v.[0] in (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))
    && String.for_all (fun c -> (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c = '-' || c = '_') v
  in
  let number v = String.length v > 0 && String.length v < 10 && String.for_all (fun c -> c >= '0' && c <= '9') v && (String.length v = 1 || v.[0] <> '0') in
  let nat ctx v = if number v then int_of_string v else (add (Printf.sprintf "composition: %s: %s is not a constant of the source" ctx v); 0) in
  let rec expr defined e =
    match e with
    | Sexp.Atom n -> if not (List.mem n defined) then add (Printf.sprintf "composition: %s is used before it is defined" n)
    | Sexp.List (Sexp.Atom "bytes" :: bs) ->
      List.iter (function Sexp.Atom b when number b && int_of_string b < 256 -> () | _ -> add "composition: (bytes ...) takes constants from 0 to 255") bs
    | Sexp.List [ Sexp.Atom "zeros"; Sexp.Atom n ] -> ignore (nat "zeros" n)
    | Sexp.List (Sexp.Atom "cat" :: (_ :: _ as es)) -> List.iter (expr defined) es
    | Sexp.List [ Sexp.Atom "slice"; e1; Sexp.Atom o; Sexp.Atom l ] -> expr defined e1; ignore (nat "slice offset" o); ignore (nat "slice length" l)
    | _ -> add "composition: a byte expression is a name, (bytes B...), (zeros N), (cat E...) or (slice E OFFSET LENGTH)"
  in
  (match s with
   | Sexp.List (Sexp.Atom "composition" :: Sexp.Atom name :: body) ->
     if not (valid_name name) then add (Printf.sprintf "composition: %s is not a name" name);
     chk_rosetta "composition" name body;
     (match reject_unknown_clauses ~ctx:"composition" ~allowed:[ "rosetta"; "stage"; "input"; "let"; "output" ] body with
      | Error e -> errs := e :: !errs | Ok () -> ());
     let stages = ref [] and defined = ref [] and outputs = ref 0 and after_output = ref false in
     let define n =
       if List.mem n !defined || List.mem n !stages then add (Printf.sprintf "composition: %s is defined more than once" n)
       else if not (valid_name n) then add (Printf.sprintf "composition: %s is not a name" n)
       else defined := n :: !defined
     in
     List.iter
       (fun c ->
         (match c with
          | Sexp.List (Sexp.Atom ("stage" | "input" | "let" | "output") :: _) when !after_output -> add "composition: a statement after the output"
          | _ -> ());
         match c with
         | Sexp.List [ Sexp.Atom "stage"; Sexp.Atom n; Sexp.Atom m ] ->
           if List.mem n !stages || List.mem n !defined then add (Printf.sprintf "composition: %s is declared more than once" n)
           else if not (valid_name n && valid_name m) then add (Printf.sprintf "composition: stage %s %s: names are needed" n m)
           else stages := n :: !stages
         | Sexp.List (Sexp.Atom "stage" :: _) -> add "composition: a stage is (stage NAME MACHINE)"
         | Sexp.List [ Sexp.Atom "input"; Sexp.Atom n; Sexp.List [ Sexp.Atom "bytes"; Sexp.Atom l ] ] -> ignore (nat "input length" l); define n
         | Sexp.List (Sexp.Atom "input" :: _) -> add "composition: an input is (input NAME (bytes LENGTH))"
         | Sexp.List [ Sexp.Atom "let"; Sexp.Atom n; (Sexp.List (Sexp.Atom (("run" | "product") as k) :: Sexp.Atom st :: opts)) ] ->
           if not (List.mem st !stages) then add (Printf.sprintf "composition: %s is not a declared stage" st);
           let allowed = if k = "run" then [ "instance"; "stream"; "bound" ] else [ "cut"; "max"; "instance"; "stream"; "bound" ] in
           let seen = ref [] in
           List.iter
             (function
               | Sexp.List [ Sexp.Atom o; v ] when List.mem o allowed ->
                 if List.mem o !seen then add (Printf.sprintf "composition: (%s ...) is given twice in a %s" o k);
                 seen := o :: !seen;
                 (match o, v with
                  | ("instance" | "stream"), e -> expr !defined e
                  | ("cut" | "max"), Sexp.Atom a -> if nat o a = 0 then add (Printf.sprintf "composition: (%s ...) is a positive constant" o)
                  | "bound", Sexp.Atom a -> ignore (nat o a)
                  | _ -> add (Printf.sprintf "composition: (%s ...) is a constant" o))
               | _ -> add (Printf.sprintf "composition: a %s takes only %s" k (String.concat ", " allowed)))
             opts;
           if k = "product" && not (List.mem "cut" !seen && List.mem "max" !seen && List.mem "stream" !seen) then
             add "composition: a product needs (cut C), (max N) and (stream E)";
           define n
         | Sexp.List [ Sexp.Atom "let"; Sexp.Atom n; e ] -> expr !defined e; define n
         | Sexp.List (Sexp.Atom "let" :: _) -> add "composition: a statement is (let NAME (run STAGE ...)), (let NAME (product STAGE ...)) or (let NAME BYTES)"
         | Sexp.List [ Sexp.Atom "output"; e ] -> expr !defined e; incr outputs; after_output := true
         | Sexp.List (Sexp.Atom "output" :: _) -> add "composition: an output is (output E)"
         | _ -> ())
       body;
     if !outputs <> 1 then add "composition: exactly one (output E) is required"
   | _ -> add "a composition is (composition NAME (rosetta ...) (stage NAME MACHINE)* (input NAME (bytes N))* (let NAME STATEMENT)* (output E))");
  match List.rev !errs with [] -> Ok () | es -> Error es

(* A domain artifact is a closed, non-Turing schema/program.  Scry emits the
   validated form as typed IR; Smith performs reference/type compatibility and
   deterministic material lowering.  There is deliberately no raw target text. *)
let validate_domain (s : Sexp.t) : (Sexp.t, error list) result =
  let errs = ref [] in
  let add message = errs := Node_error message :: !errs in
  let valid_name value =
    String.length value > 0
    && let c = value.[0] in
       ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c = '_')
    && String.for_all (fun c ->
         (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
         || (c >= '0' && c <= '9') || c = '_') value
  in
  let rec valid_type = function
    | Sexp.Atom name -> valid_name name
    | Sexp.List [ Sexp.Atom "option"; inner ] -> valid_type inner
    | Sexp.List [ Sexp.Atom "result"; ok; err ] -> valid_type ok && valid_type err
    | Sexp.List [ Sexp.Atom "array"; inner; Sexp.Atom bound ] ->
      valid_type inner && (try let n = int_of_string bound in n > 0 && n <= 1_048_576 with Failure _ -> false)
    | Sexp.List [ Sexp.Atom ("bounded-seq" | "bounded-set"); inner; Sexp.Atom bound ] ->
      valid_type inner && (try let n = int_of_string bound in n > 0 && n <= 65_536 with Failure _ -> false)
    | Sexp.List [ Sexp.Atom "bounded-map"; key; value; Sexp.Atom bound ] ->
      valid_type key && valid_type value && (try let n = int_of_string bound in n > 0 && n <= 65_536 with Failure _ -> false)
    | Sexp.List [ Sexp.Atom "pair"; left; right ] -> valid_type left && valid_type right
    | Sexp.List [ Sexp.Atom "effect-request"; Sexp.Atom port ] -> valid_name port
    | _ -> false
  in
  let canonical_u64 text =
    let maximum = "18446744073709551615" in
    let length = String.length text in
    if length = 0 || (length > 1 && text.[0] = '0')
       || not (String.for_all (function '0' .. '9' -> true | _ -> false) text)
       || length > String.length maximum
       || (length = String.length maximum && String.compare text maximum > 0)
    then None
    else Some (String.fold_left (fun value digit ->
      Int64.add (Int64.mul value 10L) (Int64.of_int (Char.code digit - Char.code '0'))) 0L text)
  in
  let parse_bcm4_expr = function
    | Sexp.List [ Sexp.Atom "byte-chunk-materialize-v4"; source ] ->
      (match source with
       | Sexp.List [ Sexp.Atom "literal"; Sexp.List [ Sexp.Atom "hex"; Sexp.Atom encoded ] ] ->
         (match Byte_chunk_materialize_v4.of_hex encoded with
          | Error _ -> Error "domain: BCM4 literal hex must be lowercase, even, and hexadecimal"
          | Ok bytes when String.length bytes > 4097 -> Error "domain: BCM4 literal exceeds the 4097-byte source ceiling"
          | Ok bytes -> Ok (Byte_chunk_materialize_v4.ByteChunkMaterializeV4 (Byte_chunk_materialize_v4.Literal bytes)))
       | Sexp.List (Sexp.Atom "literal" :: _) -> Error "domain: BCM4 literal must be exactly (literal (hex H))"
       | Sexp.List
           [ Sexp.Atom "resource-slice";
             Sexp.List [ Sexp.Atom "identity"; Sexp.List [ Sexp.Atom "sha256"; Sexp.Atom digest ] ];
             Sexp.List [ Sexp.Atom "resource-length"; Sexp.List [ Sexp.Atom "u64"; Sexp.Atom resource_length ] ];
             Sexp.List [ Sexp.Atom "offset"; Sexp.List [ Sexp.Atom "u64"; Sexp.Atom offset ] ];
             Sexp.List [ Sexp.Atom "length"; Sexp.List [ Sexp.Atom "u64"; Sexp.Atom requested_n ] ] ] ->
         (match Byte_chunk_materialize_v4.of_hex digest with
          | Error _ -> Error "domain: BCM4 sha256 must be exactly 64 lowercase hexadecimal digits"
          | Ok digest when String.length digest <> 32 -> Error "domain: BCM4 sha256 must be exactly 64 lowercase hexadecimal digits"
          | Ok digest ->
            (match canonical_u64 resource_length, canonical_u64 offset, canonical_u64 requested_n with
             | Some resource_length, Some offset, Some requested_n ->
               Ok (Byte_chunk_materialize_v4.ByteChunkMaterializeV4
                     (Byte_chunk_materialize_v4.Resource_slice
                        { slice_digest = digest; resource_length; offset; requested_n }))
             | _ -> Error "domain: BCM4 u64 fields must be canonical unsigned decimal"))
       | Sexp.List (Sexp.Atom "resource-slice" :: _) ->
         Error "domain: BCM4 resource fields are missing, unknown, duplicated, or out of order"
       | _ -> Error "domain: BCM4 source variant must be literal or resource-slice")
    | Sexp.List (Sexp.Atom "byte-chunk-materialize-v4" :: _) ->
      Error "domain: BCM4 expression requires exactly one source variant"
    | _ -> Error "domain: BCM4 expression head is malformed"
  in
  let rec contains_bcm4 = function
    | Sexp.List (Sexp.Atom "byte-chunk-materialize-v4" :: _) -> true
    | Sexp.List children -> List.exists contains_bcm4 children
    | Sexp.Atom _ -> false
  in
  let rec constructs_bcm4_intrinsic = function
    | Sexp.List (Sexp.Atom "construct" :: Sexp.Atom ("ByteChunkV4" | "ByteChunkMaterializeResultV4") :: _) -> true
    | Sexp.List children -> List.exists constructs_bcm4_intrinsic children
    | Sexp.Atom _ -> false
  in
  let rec valid_expr = function
    | Sexp.List [ Sexp.Atom "arg"; Sexp.Atom _ ] -> true
    | Sexp.List [ Sexp.Atom "bool"; Sexp.Atom ("true" | "false") ] -> true
    | Sexp.List [ Sexp.Atom "u64"; Sexp.Atom n ] -> (try ignore (Int64.of_string n); true with Failure _ -> false)
    | Sexp.List (Sexp.Atom "construct" :: Sexp.Atom _ :: fields) ->
      fields <> [] && List.for_all (function Sexp.List [ Sexp.Atom "field"; Sexp.Atom _; e ] -> valid_expr e | _ -> false) fields
    | Sexp.List [ Sexp.Atom "get"; e; Sexp.Atom _ ] -> valid_expr e
    | Sexp.List [ Sexp.Atom "variant"; Sexp.Atom _; Sexp.Atom _ ] -> true
    | Sexp.List [ Sexp.Atom "variant"; Sexp.Atom _; Sexp.Atom _; e ] -> valid_expr e
    | Sexp.List [ Sexp.Atom "newtype"; Sexp.Atom _; e ] -> valid_expr e
    | Sexp.List [ Sexp.Atom "constant"; Sexp.Atom _ ] -> true
    | Sexp.List [ Sexp.Atom "pair"; left; right ] -> valid_expr left && valid_expr right
    | Sexp.List [ Sexp.Atom ("first" | "second"); pair ] -> valid_expr pair
    | Sexp.List [ Sexp.Atom ("eq" | "checked-add"); a; b ] -> valid_expr a && valid_expr b
    | Sexp.List [ Sexp.Atom ("checked-sub" | "lt" | "le" | "gt" | "ge"); a; b ] -> valid_expr a && valid_expr b
    | Sexp.List [ Sexp.Atom ("not" | "some" | "ok" | "err"); e ] -> valid_expr e
    | Sexp.List [ Sexp.Atom "none" ] -> true
    | Sexp.List (Sexp.Atom ("and" | "or") :: es) -> es <> [] && List.for_all valid_expr es
    | Sexp.List [ Sexp.Atom "if"; condition; yes; no ] -> valid_expr condition && valid_expr yes && valid_expr no
    | Sexp.List [ Sexp.Atom "let"; Sexp.List [ Sexp.Atom "bind"; Sexp.Atom name; value ]; body ] ->
      valid_name name && valid_expr value && valid_expr body
    | Sexp.List (Sexp.Atom "call" :: Sexp.Atom name :: args) -> valid_name name && List.for_all valid_expr args
    | Sexp.List (Sexp.Atom "call-method" :: Sexp.Atom owner :: Sexp.Atom name :: args) ->
      valid_name owner && valid_name name && List.for_all valid_expr args
    | Sexp.List (Sexp.Atom "request" :: Sexp.Atom port :: Sexp.Atom method_name :: args) ->
      valid_name port && valid_name method_name && List.for_all valid_expr args
    | Sexp.List [ Sexp.Atom "empty" ] -> true
    | Sexp.List (Sexp.Atom ("seq-push" | "set-insert" | "set-remove") :: args) ->
      List.length args = 2 && List.for_all valid_expr args
    | Sexp.List (Sexp.Atom ("map-insert") :: args) ->
      List.length args = 3 && List.for_all valid_expr args
    | Sexp.List (Sexp.Atom ("map-get" | "map-remove" | "contains") :: args) ->
      List.length args = 2 && List.for_all valid_expr args
    | Sexp.List [ Sexp.Atom "len"; collection ] -> valid_expr collection
    | Sexp.List [ Sexp.Atom "fold"; collection;
                  Sexp.List [ Sexp.Atom "acc"; Sexp.Atom acc; initial ];
                  Sexp.List [ Sexp.Atom "item"; Sexp.Atom item ]; body ] ->
      valid_name acc && valid_name item && acc <> item && valid_expr collection && valid_expr initial && valid_expr body
    | Sexp.List (Sexp.Atom "match" :: scrutinee :: cases) ->
      valid_expr scrutinee && cases <> [] && List.for_all (function
        | Sexp.List [ Sexp.Atom "case"; Sexp.Atom tag; body ] -> valid_name tag && valid_expr body
        | Sexp.List [ Sexp.Atom "case"; Sexp.Atom tag; Sexp.List [ Sexp.Atom "bind"; Sexp.Atom binder ]; body ] ->
          valid_name tag && valid_name binder && valid_expr body
        | _ -> false) cases
    | _ -> false
  in
  let names = Hashtbl.create 32 in
  let lowered_bodies = Hashtbl.create 8 in
  let declare kind name =
    if not (valid_name name) then add (Printf.sprintf "domain: invalid %s name '%s'" kind name)
    else if Hashtbl.mem names name then add (Printf.sprintf "domain: duplicate declaration '%s'" name)
    else Hashtbl.add names name kind
  in
  let valid_field head = function
    | Sexp.List [ Sexp.Atom h; Sexp.Atom name; ty ] when h = head && valid_name name && valid_type ty -> true
    | _ -> false
  in
  let validate_decl = function
    | Sexp.List (_ :: Sexp.Atom ("ByteChunkV4" | "ByteChunkMaterializeResultV4") :: _) ->
      add "domain: BCM4 intrinsic types cannot be declared by source"
    | Sexp.List [ Sexp.Atom "newtype"; Sexp.Atom name; ty ] when valid_type ty -> declare "type" name
    | Sexp.List [ Sexp.Atom "fixed-bytes"; Sexp.Atom name; Sexp.Atom width ] ->
      declare "type" name;
      (try let n = int_of_string width in if n <= 0 || n > 1_048_576 then add "domain: fixed-bytes bound is outside 1..=1048576"
       with Failure _ -> add "domain: fixed-bytes width must be an integer")
    | Sexp.List (Sexp.Atom "record" :: Sexp.Atom name :: fields) ->
      declare "type" name;
      if fields = [] || not (List.for_all (valid_field "field") fields) then
        add (Printf.sprintf "domain: record %s needs (field NAME TYPE)+" name)
    | Sexp.List (Sexp.Atom "enum" :: Sexp.Atom name :: variants) ->
      declare "type" name;
      if variants = [] || not (List.for_all (function
        | Sexp.List [ Sexp.Atom "variant"; Sexp.Atom v ] -> valid_name v
        | Sexp.List [ Sexp.Atom "variant"; Sexp.Atom v; ty ] -> valid_name v && valid_type ty
        | _ -> false) variants) then add (Printf.sprintf "domain: enum %s has malformed variants" name)
    | Sexp.List [ Sexp.Atom "constant"; Sexp.Atom name; ty;
                  Sexp.List [ Sexp.Atom "u64"; Sexp.Atom value ] ] when valid_type ty ->
      declare "constant" name; (try ignore (Int64.of_string value) with Failure _ -> add "domain: invalid u64 constant")
    | Sexp.List [ Sexp.Atom "constant"; Sexp.Atom name; ty;
                  Sexp.List [ Sexp.Atom "bytes"; Sexp.Atom _ ] ] when valid_type ty -> declare "constant" name
    | _ -> add "domain: unsupported type declaration"
  in
  let validate_port = function
    | Sexp.List (Sexp.Atom "port" :: Sexp.Atom name :: methods) ->
      declare "port" name;
      if methods = [] || not (List.for_all (function
        | Sexp.List [ Sexp.Atom "method"; Sexp.Atom m; Sexp.List (Sexp.Atom "args" :: args); Sexp.List [ Sexp.Atom "returns"; ty ] ] ->
          valid_name m && valid_type ty && List.for_all (valid_field "arg") args
        | _ -> false) methods) then add (Printf.sprintf "domain: port %s has malformed methods" name)
    | _ -> add "domain: malformed port"
  in
  let validate_function = function
    | Sexp.List [ Sexp.Atom "function"; Sexp.Atom name; Sexp.List (Sexp.Atom "args" :: args);
                  Sexp.List [ Sexp.Atom "returns"; ty ]; Sexp.List [ Sexp.Atom "body"; body ] ] ->
      if not (valid_name name) then add "domain: invalid function name"
      else if not (valid_type ty) then add ("domain: invalid function return type for " ^ name)
      else if not (List.for_all (valid_field "arg") args) then add ("domain: invalid function arguments for " ^ name)
      else
        (match body with
         | Sexp.List (Sexp.Atom "byte-chunk-materialize-v4" :: _) ->
           (match parse_bcm4_expr body with
            | Error message -> add message
            | Ok node ->
              if ty <> Sexp.Atom "ByteChunkMaterializeResultV4" then
                add "domain: BCM4 expression requires return type ByteChunkMaterializeResultV4"
              else begin
                let ir4 = Byte_chunk_materialize_v4.encode_ir4 node in
                let embedded = Byte_chunk_materialize_v4.embedded_ir4 ir4 in
                let identity = Byte_chunk_materialize_v4.node_identity_v4 ir4 in
                Hashtbl.replace lowered_bodies name
                  (Sexp.List
                     [ Sexp.Atom "domain-expr"; Sexp.Atom "ByteChunkMaterializeV4";
                       Sexp.List [ Sexp.Atom "static-type"; Sexp.Atom "ByteChunkMaterializeResultV4" ];
                       Sexp.List [ Sexp.Atom "embedded-ir4";
                         Sexp.List [ Sexp.Atom "hex"; Sexp.Atom (Byte_chunk_materialize_v4.hex embedded) ] ];
                       Sexp.List [ Sexp.Atom "node-identity-v4";
                         Sexp.List [ Sexp.Atom "sha256"; Sexp.Atom (Byte_chunk_materialize_v4.hex identity) ] ] ]);
                declare "function" name
              end)
         | _ ->
           if contains_bcm4 body then
             add "domain: BCM4 expression is allowed only as the complete function body"
           else if constructs_bcm4_intrinsic body then
             add "domain: BCM4 intrinsic types have no user constructor"
           else if not (valid_expr body) then add ("domain: unsupported function body for " ^ name)
           else declare "function" name)
    | Sexp.List [ Sexp.Atom "method"; Sexp.Atom owner; Sexp.Atom name; Sexp.List (Sexp.Atom "args" :: args);
                  Sexp.List [ Sexp.Atom "returns"; ty ]; Sexp.List [ Sexp.Atom "body"; body ] ] ->
      if not (valid_name owner && valid_name name) then add "domain: invalid method name"
      else if not (valid_type ty) then add ("domain: invalid method return type for " ^ owner ^ "::" ^ name)
      else if not (List.for_all (valid_field "arg") args) then add ("domain: invalid method arguments for " ^ owner ^ "::" ^ name)
      else if not (valid_expr body) then add ("domain: unsupported method body for " ^ owner ^ "::" ^ name)
      else declare "method" (owner ^ "__" ^ name)
    | form -> add ("domain: function uses unsupported or malformed syntax: " ^ Sexp.to_string_hum form)
  in
  (match s with
   | Sexp.List (Sexp.Atom "domain" :: Sexp.Atom name :: clauses) when valid_name name ->
     let seen = Hashtbl.create 8 in
     List.iter (function
       | Sexp.List [ Sexp.Atom "version"; Sexp.Atom "1" ] -> Hashtbl.replace seen "version" true
       | Sexp.List [ Sexp.Atom "module"; Sexp.Atom name ] when valid_name name -> Hashtbl.replace seen "module" true
       | Sexp.List (Sexp.Atom "types" :: decls) -> Hashtbl.replace seen "types" true; List.iter validate_decl decls
       | Sexp.List (Sexp.Atom "ports" :: ports) -> Hashtbl.replace seen "ports" true; List.iter validate_port ports
       | Sexp.List (Sexp.Atom "functions" :: functions) -> Hashtbl.replace seen "functions" true; List.iter validate_function functions
       | Sexp.List (Sexp.Atom "codecs" :: codecs) ->
         Hashtbl.replace seen "codecs" true;
         List.iter (function
           | Sexp.List [ Sexp.Atom "codec"; ty; Sexp.List [ Sexp.Atom "encode"; Sexp.Atom en ]; Sexp.List [ Sexp.Atom "decode"; Sexp.Atom de ] ]
             when valid_type ty && valid_name en && valid_name de -> ()
           | _ -> add "domain: codec must be (codec TYPE (encode NAME) (decode NAME))") codecs
       | Sexp.List (Sexp.Atom h :: _) -> add (Printf.sprintf "domain: unknown section '%s'" h)
       | _ -> add "domain: malformed section") clauses;
     List.iter (fun required -> if not (Hashtbl.mem seen required) then add ("domain: missing " ^ required ^ " section"))
       [ "version"; "module"; "types"; "ports"; "functions"; "codecs" ]
   | _ -> add "a domain rune is (domain NAME (version 1) (module NAME) (types ...) (ports ...) (functions ...) (codecs ...))");
  let lower = function
    | Sexp.List (Sexp.Atom "domain" :: Sexp.Atom name :: clauses) ->
      let clauses = List.map (function
        | Sexp.List (Sexp.Atom "functions" :: functions) ->
          Sexp.List (Sexp.Atom "functions" :: List.map (function
            | Sexp.List [ Sexp.Atom "function"; Sexp.Atom function_name; args; returns;
                          Sexp.List [ Sexp.Atom "body"; _ ] ] as original ->
              (match Hashtbl.find_opt lowered_bodies function_name with
               | None -> original
               | Some body -> Sexp.List [ Sexp.Atom "function"; Sexp.Atom function_name;
                                           args; returns; Sexp.List [ Sexp.Atom "body"; body ] ])
            | other -> other) functions)
        | clause -> clause) clauses in
      Sexp.List (Sexp.Atom "domain" :: Sexp.Atom name :: clauses)
    | other -> other
  in
  match List.rev !errs with [] -> Ok (lower s) | es -> Error es

let validate_domain_test (s : Sexp.t) : (unit, error list) result =
  let errs = ref [] in
  let add message = errs := Node_error message :: !errs in
  let valid_digest value =
    String.length value = 71 && String.sub value 0 7 = "sha256:"
    && String.for_all (function '0'..'9' | 'a'..'f' -> true | _ -> false) (String.sub value 7 64)
  in
  let valid_test_expr = function
    | Sexp.List (Sexp.Atom head :: rest) when List.mem head
        [ "arg"; "bool"; "u64"; "construct"; "get"; "variant"; "eq"; "and"; "or"; "not";
          "checked-add"; "checked-sub"; "lt"; "le"; "gt"; "ge"; "some"; "none"; "ok"; "err"; "pair"; "first"; "second";
          "if"; "let"; "call"; "call-method"; "request"; "empty"; "seq-push"; "set-insert"; "set-remove";
          "map-insert"; "map-get"; "map-remove"; "contains"; "len"; "fold"; "match" ] ->
      rest <> [] || head = "none" || head = "empty"
    | _ -> false
  in
  (match s with
   | Sexp.List (Sexp.Atom "domain-test" :: Sexp.Atom _ :: clauses) ->
     let seen = Hashtbl.create 4 in
     List.iter (function
       | Sexp.List [ Sexp.Atom "version"; Sexp.Atom "1" ] -> Hashtbl.replace seen "version" true
       | Sexp.List [ Sexp.Atom "subject"; Sexp.Atom path; Sexp.Atom digest ] ->
         Hashtbl.replace seen "subject" true;
         if path = "" || not (valid_digest digest) then add "domain-test: subject needs a relative path and lowercase sha256"
       | Sexp.List (Sexp.Atom "cases" :: cases) ->
         Hashtbl.replace seen "cases" true;
         if cases = [] then add "domain-test: at least one case is required";
         List.iter (function
           | Sexp.List [ Sexp.Atom "case"; Sexp.Atom _; Sexp.List [ Sexp.Atom "expect-true"; expression ] ]
             when valid_test_expr expression -> ()
           | Sexp.List [ Sexp.Atom "case"; Sexp.Atom _; Sexp.List [ Sexp.Atom "expect-eq"; left; right ] ]
             when valid_test_expr left && valid_test_expr right -> ()
           | _ -> add "domain-test: case must contain one closed expect-true or expect-eq") cases
       | Sexp.List (Sexp.Atom h :: _) -> add (Printf.sprintf "domain-test: unknown section '%s'" h)
       | _ -> add "domain-test: malformed section") clauses;
     List.iter (fun required -> if not (Hashtbl.mem seen required) then add ("domain-test: missing " ^ required ^ " section"))
       [ "version"; "subject"; "cases" ]
   | _ -> add "a domain-test rune is (domain-test NAME (version 1) (subject PATH SHA256) (cases ...))");
  match List.rev !errs with [] -> Ok () | es -> Error es

(* ADR-0201 (canonical/invariant): comments are forbidden in a rune — the rosetta
   is the sole carrier of context. Find the first `;` outside a string literal;
   return its 1-based line:col so the rejection is located. *)
let find_comment (s : string) : (int * int) option =
  let n = String.length s in
  let line = ref 1 and col = ref 0 in
  let in_string = ref false and escaped = ref false in
  let result = ref None in
  let i = ref 0 in
  while !result = None && !i < n do
    let c = s.[!i] in
    if c = '\n' then (incr line; col := 0) else incr col;
    (if !in_string then
       (if !escaped then escaped := false
        else if c = '\\' then escaped := true
        else if c = '"' then in_string := false)
     else if c = '"' then in_string := true
     else if c = ';' then result := Some (!line, !col));
    incr i
  done;
  !result

let stage0_law_digest =
  "12dda96d35df5b2325a500552d6ee817fdc2d32da1c1cdf7fdebef651724ba0a"

let stage0_source_ids =
  [ "c9ccb14c1bca52ec1bfe693f9f89abb6f2a75c35ec531b68fd09d9fc2f2b3571";
    "32eae325aba70e474a9cb31d6b9a318d1a0129cdba60f39a2fa12c72f3600fa0";
    "9c7825492f19ac4de49baaa9d9c23c7673aa82a3bcce9c605166fc1651a1cd06";
    "5da6527ab2714c0c79240aa5baabd16f563d1f066e2d56a9bbe060c10d514261";
    "8ae008c064645f49451eab5d9ee492910821910999ae33c78a2186bfed91ee7b";
    "73f5583f449cfee5501eaaaf343f22d01d24efeab1182025acf928c923a4d54b" ]

let source_bytes_id contents =
  Sha256.hex (hash_framed "rune-source-bytes-v1" [ (1, contents) ])

let semantic_ir_id bytes =
  Sha256.hex (hash_framed "rune-semantic-ir-v1" [ (1, bytes) ])

let has_finite_input_source = function
  | Sexp.List (Sexp.Atom "machine" :: _name :: clauses) when clause_count "component" clauses = 0 ->
    clause_count "input-symbol" clauses > 0
    || clause_count "input-stream" clauses > 0
    || clause_count "input-cost" clauses > 0
  | _ -> false

let canonical_ir_bytes sexp =
  let bytes = Sexp.to_string sexp ^ "\n" in
  match Finite_input_ir.decode bytes with
  | Error message -> Error ("canonical finite-input IR refused: " ^ message)
  | Ok decoded ->
    let encoded = Sexp.to_string decoded ^ "\n" in
    if String.equal bytes encoded then Ok bytes
    else Error "canonical IR decode/re-encode changed bytes"

type cli = {
  cli_lean : bool;
  cli_stage0_law : string option;
  cli_emit_semantic_ir_id : bool;
  cli_path : string option;
}

let parse_cli args =
  let rec go cli = function
    | [] -> Some cli
    | "--lean" :: tl -> go { cli with cli_lean = true } tl
    | "--emit-semantic-ir-id" :: tl ->
      go { cli with cli_emit_semantic_ir_id = true } tl
    | "--stage0-law" :: law :: tl when cli.cli_stage0_law = None ->
      go { cli with cli_stage0_law = Some law } tl
    | arg :: tl when String.length arg > 0
                     && (String.equal arg "-" || arg.[0] <> '-')
                     && cli.cli_path = None ->
      go { cli with cli_path = Some arg } tl
    | _ -> None
  in
  go { cli_lean = false; cli_stage0_law = None;
       cli_emit_semantic_ir_id = false; cli_path = None } args

let run_scry_semantics args =
  (* --lean (ADR-0264 earned-only: authored to close a named gap — measured
     on a real compiled file, the essay tier (compass/narrative/rune-source)
     is 93% of output an execution/navigation-focused caller never asked
     for). Filtered out of argv rather than given its own match arm, so it
     composes with every dialect's existing path-matching below without
     duplicating it; dialects with no essay tier to trim (world, config,
     workspace, forge, realm, grounding, lattice) just ignore it silently
     rather than erroring — there's nothing wrong with passing it, it's
     simply a no-op for them. *)
  reset_scry_observation args;
  match parse_cli args with
  | Some { cli_path = Some path; cli_lean = lean; cli_stage0_law;
           cli_emit_semantic_ir_id } ->
    (match cli_stage0_law with
     | None -> ()
     | Some law_path ->
       let law_bytes =
         match read_stage0_file ~kind:"law" law_path with
         | Ok bytes -> bytes
         | Error message ->
           prerr_endline ("scry: cannot read Stage0 law bytes: " ^ message);
           exit 3
       in
       let actual = Sha256.hex (Sha256.digest law_bytes) in
       if not (String.equal actual stage0_law_digest) then begin
         prerr_endline
           (Printf.sprintf "scry: Stage0 law digest mismatch: expected %s, got %s"
              stage0_law_digest actual);
         exit 3
       end;
       if lean then begin
         prerr_endline "scry: --lean is not permitted for canonical finite-input P0 IR";
         exit 3
       end);
    (!active_meter).phase <- 2;
    let contents =
      match cli_stage0_law with
      | None -> read_file path
      | Some _ ->
        (match read_stage0_file ~kind:"source" path with
         | Ok bytes -> bytes
         | Error message ->
           prerr_endline ("scry: cannot read Stage0 source bytes: " ^ message);
           exit 3)
    in
    (!active_meter).phase <- 3;
    if cli_stage0_law = None then check_public_lexical_bounds contents;
    (match cli_stage0_law with
     | None -> ()
     | Some _ ->
       let actual_source_id = source_bytes_id contents in
       if not (List.mem actual_source_id stage0_source_ids) then begin
         prerr_endline
           (Printf.sprintf "scry: finite-input source bytes are not authorized by P0: %s"
              actual_source_id);
         exit 3
       end);
    (* ADR-0201 (canonical/invariant): comments are forbidden in *every* rune,
       in every dialect — the rosetta is the sole carrier of context. This is a
       lexical gate ahead of any head dispatch, so it holds for node, actor,
       world, and config runes alike. *)
    (!active_meter).phase <- 4;
    (match find_comment contents with
     | Some (line, col) ->
       prerr_endline
         (Printf.sprintf "scry: %d:%d: comments are forbidden in a rune (ADR-0201) — put the context in the rosetta" line col);
       exit 3
     | None -> ());
    let sexp =
      match Parsexp.Single.parse_string contents with
      | Ok s -> s
      | Error err ->
        let pos = Parsexp.Parse_error.position err in
        prerr_endline
          (Printf.sprintf "scry: %d:%d: parse failed in %s: %s"
             pos.line pos.col path (Parsexp.Parse_error.message err));
        exit 1
    in
    (* Level 0 of the machine-data surface: the finite generator expands here, in Scry, and the
       rest of the pipeline sees ordinary source (req/machine-data-surface-v1.md). *)
    let sexp =
      match Rune_expand.expand sexp with
      | Ok expanded -> expanded
      | Error { Rune_expand.message; at } ->
        let (line, col) = locate_atom contents at in
        prerr_endline (Printf.sprintf "scry: %d:%d: %s" line col message);
        exit 3
    in
    (!active_meter).phase <- 5;
    if cli_stage0_law = None then check_public_atom_taxonomy sexp;
    (* scry validates both rune dialects (ADR-0155), dispatching on the head:
       (actor …) → FSM checks + typed IR; (world …) → flavor checks, emit as-is. *)
    let report errs =
      (match errs with
       | (Rule_error (rule, kind, ix, facts, _) as e) :: _ ->
         let (line, col) = error_location contents e in
         first_rule := Some (Printf.sprintf "rule=%s;%s=%d;line=%d;col=%d" rule kind ix line col, Refusal_teaching.render rule facts)
       | _ -> ());
      List.iter
        (fun e ->
          let (line, col) = error_location contents e in
          prerr_endline
            (Printf.sprintf "scry: %d:%d: %s" line col (error_message e)))
        errs;
      exit 3
    in
    let head = match sexp with Sexp.List (Sexp.Atom h :: _) -> h | _ -> "" in
    let finite_input_source = has_finite_input_source sexp in
    (match finite_input_source, cli_stage0_law with
     | true, None ->
       prerr_endline "scry: finite-input Stage0 requires --stage0-law with the exact authorized G1 bytes";
       exit 3
     | true, Some _ -> ()
     | false, Some _ ->
       prerr_endline "scry: --stage0-law is valid only for an authorized finite-input source";
       exit 3
     | false, None ->
       if cli_emit_semantic_ir_id then begin
         prerr_endline "scry: --emit-semantic-ir-id is valid only for an authorized finite-input source";
         exit 3
       end);
    (* Filename shape-suffix gate (ADR-0280): if the path carries a typed
       `.<shape>.rune` suffix, the parsed top-level head MUST equal the
       suffix. Bare `.rune` is accepted during the transition window. An
       unrecognized typed suffix is a hard error (skip-not per ADR-0203). *)
    (match filename_shape path with
     | Shape_bare -> ()
     | Shape_typed shape when shape = head -> ()
     | Shape_typed shape ->
       prerr_endline
         (Printf.sprintf
            "scry: %s: filename suffix \"%s\" does not match parsed form \"(%s …)\" (ADR-0280)"
            path shape head);
       exit 3
     | Shape_unknown shape ->
       prerr_endline
         (Printf.sprintf
            "scry: %s: filename suffix \"%s\" is not a recognized rune shape — expected one of %s, or rename to bare *.rune (ADR-0280 skip-not)"
            path shape (String.concat ", " recognized_suffixes));
       exit 3);
    (!active_meter).phase <- 6;
    (match head with
     | "flow" ->
       (match Flow_model.parse sexp with
        | Ok _ -> emit_public_ir sexp
        | Error errors -> report (List.map (fun e -> Flow_error e) errors))
     | "world" ->
       (match validate_world sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "config" ->
       (* the ADE's runtime config grounds through scry (ADR-0174) — parse +
          validate structure, round-trip the canonical rune. *)
       (match validate_config sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "workspace" | "forge" ->
       (* the root manifests (ADR-0281): un-join of the legacy `workspace.forge`
          tagged-union into the categorical-coproduct pair `pies.workspace.rune`
          (identity: project + check + install + bin) and `pies.forge.rune`
          (recipe: step …). Structural well-formedness; consumers (the forge
          binary + Pies.UI.Workspace) own their own structural parsing. *)
       (match validate_workspace_or_forge ~head sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "realm" ->
       (* the ownership graph (ADR-0199/0202) — resources + principals + typed
          refs (owns/belongs-to/member); validate structure + rosetta + the #1
          well-foundedness proof, round-trip the canonical rune. *)
       (match validate_realm sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "grounding" ->
       (* a rosetta-governed judgment backed by real citations — a role's
          expertise or a single tech-stack decision; validate structure +
          full rosetta + closed clause-bag, round-trip the canonical rune. *)
       (match validate_grounding sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "lattice" ->
       (* a faceted concern-domain taxonomy — validate structure + full
          top-level rosetta + closed clause-bag + cross-facet tag-pair
          uniqueness, round-trip the canonical rune. *)
       (match validate_lattice sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "fold" ->
       (* rune/req/folding.md — a context-tag -> role-set rule table;
          validate structure + full top-level rosetta + closed
          clause-bag + no-duplicate-tag, round-trip the canonical rune. *)
       (match validate_fold sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "composition" ->
       (* machine-compose-v1 (req/machine-compose-v1.md): the straight-line composition of machines, whose graph is acyclic by construction *)
       (match validate_composition sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "domain" ->
       (match validate_domain sexp with
        | Ok typed_ir -> emit_public_ir typed_ir
        | Error errs -> report errs)
     | "domain-test" ->
       (match validate_domain_test sexp with
        | Ok () -> emit_public_ir sexp
        | Error errs -> report errs)
     | "machine" | "state" | "gate" ->
       (* the node grammar (ADR-0186/0188/0191) — honest constructors: parse +
          core validation (rosetta demand, structure, reachability, the effect
          lattice), then lower the FSM core to the actor IR so the existing
          smith pipeline codegens it. *)
       (match validate_node sexp with
        | Ok n ->
          record_node_meter n;
          let ir = node_to_actor_sexp ~lean ~source:sexp n in
          if finite_input_source then
            (match canonical_ir_bytes ir with
             | Error message -> report [ Node_error message ]
             | Ok bytes ->
               if cli_emit_semantic_ir_id then
                 prerr_endline ("semantic-ir-id " ^ semantic_ir_id bytes);
               print_string bytes)
          else emit_public_ir ir
        | Error errs -> report errs)
     | other ->
       report
         [ Node_error
             (Printf.sprintf
                "unrecognized rune head: '%s' — expected machine|state|gate, realm, world, config, workspace, forge, grounding, lattice, fold, domain, domain-test, or composition"
                other) ])
  | _ ->
    prerr_endline "usage: scry [--lean] [--stage0-law FILE] [--emit-semantic-ir-id] <file.rune>";
    exit 2

type semantic_run = {
  legacy_status : int;
  semantic_stdout : string;
  semantic_stderr : string;
  meter : scry_meter;
}

let execute_semantics arguments =
  let legacy_status =
    try run_scry_semantics arguments; 0 with Scry_exit status -> status
  in
  { legacy_status;
    semantic_stdout = Buffer.contents captured_stdout;
    semantic_stderr = Buffer.contents captured_stderr;
    meter = !active_meter }

let checked_add left right =
  if Int64.compare right 0L < 0 || Int64.compare left (Int64.sub Int64.max_int right) > 0
  then raise Exit;
  Int64.add left right

let checked_mul left right =
  if left = 0L || right = 0L then 0L
  else if Int64.compare left (Int64.div Int64.max_int right) > 0 then raise Exit
  else Int64.mul left right

let semantic_work meter diagnostic_length =
  let add = checked_add and mul = checked_mul in
  let total = ref 8L in
  let charge value = total := add !total value in
  charge (add 16L meter.argv_bytes);
  if meter.phase >= 2 then charge (add 32L meter.source_bytes);
  if meter.phase >= 3 then charge (add (mul 2L meter.source_bytes) meter.syntax_nodes);
  if meter.phase >= 4 then charge (add (mul 2L meter.source_bytes) (mul 4L meter.syntax_nodes));
  if meter.phase >= 5 then begin
    charge meter.atom_bytes;
    charge (mul 4L meter.constructs);
    charge meter.name_comparisons;
    charge meter.endpoint_comparisons;
    charge meter.reachability_comparisons;
    charge meter.signal_comparisons;
    charge meter.criteria_nodes;
    charge meter.dnf_clauses;
    charge meter.dnf_literals;
    charge meter.rung_comparisons
  end;
  if meter.phase >= 6 then begin
    charge (mul 8L meter.constructs);
    charge (mul 12L meter.edges);
    charge (mul 4L meter.dnf_clauses);
    charge (mul 4L meter.dnf_literals);
    charge meter.ir_nodes;
    charge meter.ir_bytes
  end;
  if meter.phase >= 8 then charge (add 32L meter.ir_bytes);
  charge (Int64.of_int diagnostic_length);
  !total

let max64 left right = if Int64.compare left right >= 0 then left else right

let semantic_peak meter diagnostic_length =
  let f = 65_536L and b = meter.source_bytes and t = meter.syntax_nodes in
  let validation =
    Int64.add f
      (Int64.add b
         (Int64.add (Int64.mul 24L t)
            (Int64.add (Int64.mul 128L meter.constructs)
               (Int64.add (Int64.mul 96L meter.edges)
                  (Int64.add (Int64.mul 64L meter.criteria_nodes)
                     (Int64.add (Int64.mul 32L (Int64.add meter.dnf_clauses meter.dnf_literals))
                        (Int64.of_int diagnostic_length)))))))
  in
  let peak = ref f in
  let reach value = peak := max64 !peak value in
  reach (Int64.add f meter.argv_bytes);
  if meter.phase >= 2 then reach (Int64.add f (Int64.add meter.argv_bytes (Int64.add b 1L)));
  if meter.phase >= 3 then reach (Int64.add f (Int64.add b (Int64.mul 24L t)));
  if meter.phase >= 5 then reach validation;
  if meter.phase >= 6 then begin
    reach (Int64.add validation (Int64.mul 32L meter.ir_nodes));
    reach (Int64.add f (Int64.add b (Int64.add (Int64.mul 24L t)
      (Int64.add (Int64.mul 32L meter.ir_nodes) meter.ir_bytes))));
    reach (Int64.add f meter.ir_bytes)
  end;
  reach (Int64.add f (Int64.of_int diagnostic_length));
  !peak

let u16be bytes offset value =
  Bytes.set bytes offset (Char.chr ((value lsr 8) land 0xff));
  Bytes.set bytes (offset + 1) (Char.chr (value land 0xff))

let u64be bytes offset value =
  for index = 0 to 7 do
    Bytes.set bytes (offset + index)
      (Char.chr (Int64.to_int
        (Int64.logand (Int64.shift_right_logical value (56 - (8 * index))) 0xffL)))
  done

let raw_digest_of_hex value =
  String.init 32 (fun index ->
    Char.chr (int_of_string ("0x" ^ String.sub value (2 * index) 2)))

let zero_digest = String.make 32 '\000'
let empty_digest = Sha256.digest ""
let profile_authority =
  raw_digest_of_hex "c298d494adc621a791169e7c85b626e27d1bb7496dd1e113d1d99776f9563dbd"

type receipt_row = {
  result : int; ordinal : int; detail : int; phase : int; status : int;
  source : string; ir : string; diagnostic : string;
  work : int64; peak : int64; destination : string;
}

let encode_receipt_into substrate executable_digest row =
  Bytes.fill substrate 0 284 '\000';
  Bytes.blit_string "RUNESR03" 0 substrate 0 8;
  u16be substrate 8 3;
  u16be substrate 10 row.result;
  u16be substrate 12 row.ordinal;
  u16be substrate 14 row.detail;
  Bytes.set substrate 16 (Char.chr row.phase);
  Bytes.set substrate 17 '\001';
  u64be substrate 20 (Int64.of_int (String.length row.source));
  u64be substrate 28 (Int64.of_int (String.length row.ir));
  u64be substrate 36 row.work;
  u64be substrate 44 504_806_488L;
  u64be substrate 52 row.peak;
  u64be substrate 60 1_253_376L;
  u64be substrate 68 0L;
  u64be substrate 76 (Int64.of_int (String.length row.diagnostic));
  let put_digest offset value = Bytes.blit_string value 0 substrate offset 32 in
  put_digest 84 (if row.source = "" then zero_digest else Sha256.digest row.source);
  put_digest 116 (if row.ir = "" then zero_digest else Sha256.digest row.ir);
  put_digest 148 executable_digest;
  put_digest 180 profile_authority;
  put_digest 212 empty_digest;
  put_digest 244 (Sha256.digest row.diagnostic);
  Bytes.set substrate 276 '\001'

let refusal_tuple (meter : scry_meter) legacy_status =
  if legacy_status = 2 && meter.phase = 1 then (2, 1, 1)
  else match meter.phase with
  | 1 -> (2, 1, 1)
  | 2 -> (6, 1, 2)
  | 3 -> (7, 1, 3)
  | 4 -> (8, 1, 4)
  | 5 | 6 -> (11, 1, 5)
  | 7 -> (14, 2, 7)
  | _ -> (18, 3, 8)

let diagnostic ordinal detail phase =
  match !first_rule with
  | Some (located, text) -> Printf.sprintf "rune scry refused: ordinal=%d;detail=%d;phase=%d;%s\n%s\n" ordinal detail phase located text
  | None -> Printf.sprintf "rune scry refused: ordinal=%d;detail=%d;phase=%d\n" ordinal detail phase

let row_of_run executable_digest (run : semantic_run) =
  let source = !captured_source in
  if run.legacy_status = 0 then begin
    run.meter.phase <- 8;
    let work = semantic_work run.meter 0 in
    let peak = semantic_peak run.meter 0 in
    { result = 0; ordinal = 0; detail = 0; phase = 8; status = 0;
      source; ir = run.semantic_stdout; diagnostic = ""; work; peak;
      destination = "candidate" }
  end else
    let ordinal, detail, phase = refusal_tuple run.meter run.legacy_status in
    let diagnostic = diagnostic ordinal detail phase in
    let work = semantic_work run.meter (String.length diagnostic) in
    let peak = semantic_peak run.meter (String.length diagnostic) in
    ignore executable_digest;
    { result = 1; ordinal; detail; phase; status = 2; source;
      ir = ""; diagnostic; work; peak; destination = "absent" }

let fd_of_decimal value =
  try
    if value = "" || (String.length value > 1 && value.[0] = '0') then raise Exit;
    let number = int_of_string value in
    if number < 3 then raise Exit;
    (Obj.magic number : Unix.file_descr)
  with _ -> raise Exit

let u16be_string value =
  String.init 2 (fun index ->
    Char.chr ((value lsr (8 * (1 - index))) land 0xff))

let validate_public_invocation ~public_argv_bytes ~identity ~form ~source ~destination =
  let form_code, tokens =
    match form with
    | "default" ->
        if not (String.equal destination (source ^ ".ir")) then raise Exit;
        (1, [ source ])
    | "explicit-output" -> (2, [ source; "-o"; destination ])
    | _ -> raise Exit
  in
  if String.length identity <> 64 || not (lowercase_hex identity)
     || List.exists (fun token -> String.length token > 1024) tokens
  then raise Exit;
  let observed_a =
    List.fold_left (fun total token -> total + String.length token) 0 tokens
  in
  let supplied_a =
    if public_argv_bytes = "" ||
       (String.length public_argv_bytes > 1 && public_argv_bytes.[0] = '0')
    then raise Exit
    else int_of_string public_argv_bytes
  in
  if supplied_a <> observed_a || supplied_a > 4096 then raise Exit;
  let framed = Buffer.create (16 + (2 * List.length tokens) + observed_a) in
  Buffer.add_string framed "RUNESPI1";
  Buffer.add_string framed (u16be_string 1);
  Buffer.add_char framed '\001';
  Buffer.add_char framed (Char.chr form_code);
  Buffer.add_string framed (u16be_string (List.length tokens));
  Buffer.add_string framed "\000\000";
  List.iter
    (fun token ->
       Buffer.add_string framed (u16be_string (String.length token));
       Buffer.add_string framed token)
    tokens;
  if not (String.equal identity (Sha256.hex (Sha256.digest (Buffer.contents framed))))
  then raise Exit;
  supplied_a

let same_file left right =
  left.Unix.st_dev = right.Unix.st_dev && left.Unix.st_ino = right.Unix.st_ino

let validate_evidence_fd fd source destination =
  if not (Custody.evidence_fd_admitted fd) then false
  else
    let observed = Unix.fstat fd in
    let aliases_descriptor candidate =
      try same_file observed (Unix.fstat candidate) with _ -> false
    in
    let aliases_path path =
      try same_file observed (Unix.lstat path) with _ -> false
    in
    not (aliases_descriptor Unix.stdin || aliases_descriptor Unix.stdout
         || aliases_descriptor Unix.stderr || aliases_path source
         || aliases_path destination)

let run_private evidence_text public_argv_bytes invocation_identity form source destination =
  let substrate = Bytes.make 512 '\000' in
  let evidence_fd = fd_of_decimal evidence_text in
  if not (validate_evidence_fd evidence_fd source destination) then raise Exit;
  let admitted_argv_bytes =
    validate_public_invocation ~public_argv_bytes ~identity:invocation_identity
      ~form ~source ~destination
  in
  let destination_fd, destination_basename, destination_maximum =
    Custody.prepare_scry_destination destination public_ir_limit
  in
  let executable = Custody.read_regular (Unix.realpath Sys.executable_name) (64 * 1024 * 1024) in
  let executable_digest = Sha256.digest executable in
  let run = execute_semantics [ source ] in
  run.meter.argv_bytes <- Int64.of_int admitted_argv_bytes;
  let row = row_of_run executable_digest run in
  encode_receipt_into substrate executable_digest row;
  let observation =
    if row.result = 0 then
      Custody.settle_scry_destination destination_fd destination_basename
        destination_maximum row.ir
    else 0
  in
  let custody_code = observation land 0xf in
  if custody_code <> 0 then Custody.rewrite_scry_custody_receipt substrate observation;
  if not (Custody.write_once_at_zero evidence_fd substrate 284) then raise Exit;
  if custody_code = 1 then begin
    Stdlib.output_string Stdlib.stderr "rune scry refused: ordinal=17;detail=1;phase=8\n";
    Stdlib.flush Stdlib.stderr;
    Stdlib.exit 2
  end else if custody_code <> 0 then begin
    Stdlib.output_string Stdlib.stderr "rune scry refused: ordinal=16;detail=1;phase=8\n";
    Stdlib.flush Stdlib.stderr;
    Stdlib.exit 2
  end else begin
    if row.diagnostic <> "" then Stdlib.output_string Stdlib.stderr row.diagnostic;
    Stdlib.flush Stdlib.stderr;
    Stdlib.exit row.status
  end

let run_legacy arguments =
  let run = execute_semantics arguments in
  Stdlib.output_string Stdlib.stdout run.semantic_stdout;
  Stdlib.output_string Stdlib.stderr run.semantic_stderr;
  Stdlib.flush Stdlib.stdout;
  Stdlib.flush Stdlib.stderr;
  Stdlib.exit run.legacy_status

let () =
  match List.tl (Array.to_list Sys.argv) with
  | [ "--kernel-v2"; "--evidence-fd"; evidence;
      "--public-argv-bytes"; public_argv_bytes;
      "--public-invocation-sha256"; invocation_identity;
      "--form"; form; "--source"; source; "--destination"; destination ] ->
      (try run_private evidence public_argv_bytes invocation_identity form source destination
       with _ -> Stdlib.exit 70)
  | ("--kernel-v1" | "--kernel-v2") :: _ -> Stdlib.exit 70
  | arguments -> run_legacy arguments
