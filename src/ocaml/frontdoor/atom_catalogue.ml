(* Atom resolution for the machine-data-v1 Weave (fsm/rune-weave-atom-resolution-v1).

   Reads the closed lowering catalogue and the receipts, both Scry IR of a config named by the caller, and decides for a
   list of atom names which entry each is, with which receipt and cost, or refuses. Nothing here trusts a receipt for a
   fact the Weave can recompute: the entry digest is recomputed from the entry, and a receipt is valid only while its three
   bindings equal the digests of the sources this binary was built from (Atom_bindings). The fidelity phase is the meet
   over grounds; test/evidence_fold.py is the independent reading and the two are compared on the shipped catalogue.

   Refusals are (kind, reason): UnknownAtom, MissingLoweringImplementation, AtomMismatch, or InvalidCatalogue. *)


include Atom_entries

(* ---- the receipts ---- *)

type receipt = {
  rid : string;
  ratom : string;
  rlowering : string;
  rentry : string;
  rbuiltin : string option;
  rnative : string option;
  roracle : string;
}

let read_receipts text =
  let cfg = match parse text with L (A "config" :: A _ :: rest) -> rest | _ -> refuse "InvalidCatalogue" "the receipts are not a config" in
  List.filter_map
    (function
      | L (A "receipt" :: A rid :: fields) ->
          let one key =
            List.find_map (function L [ A k; A v ] when k = key -> Some v | _ -> None) fields
          in
          let need key = match one key with Some v -> v | None -> refuse "InvalidCatalogue" (Printf.sprintf "receipt %s lacks %s" rid key) in
          Some { rid; ratom = need "atom"; rlowering = need "lowering"; rentry = need "entry-digest";
                 rbuiltin = one "builtin-digest"; rnative = one "native-digest"; roracle = need "oracle-digest" }
      | _ -> None)
    cfg

(* valid only while it is bound to what it was computed from (test/atom_receipts.py valid) *)
let valid_receipts cat receipts =
  List.filter
    (fun r ->
      match List.find_opt (fun e -> e.name = r.ratom) cat.entries with
      | None -> false
      | Some e ->
          let source_ok =
            if r.rlowering = "aarch64" then r.rnative = Some Atom_bindings.native_digest
            else r.rbuiltin = Some Atom_bindings.builtin_digest
          in
          r.rentry = e.digest && source_ok && r.roracle = Atom_bindings.oracle_digest)
    receipts

(* ---- the fold: the meet over grounds, quantum < designed < observable < derived < axiom ---- *)

type phase = Quantum | Designed | Observable | Derived_phase | Axiom

let rank = function Quantum -> 0 | Designed -> 1 | Observable -> 2 | Derived_phase -> 3 | Axiom -> 4
let phase_name = function
  | Quantum -> "quantum" | Designed -> "designed" | Observable -> "observable" | Derived_phase -> "derived" | Axiom -> "axiom"
let meet a b = if rank a <= rank b then a else b

let phase_of cat valid name low =
  let ids = List.map (fun r -> r.rid) valid in
  let rec go active name =
    if List.mem (name, low) active then refuse "InvalidCatalogue" ("a derived-from cycle through " ^ name);
    match List.find_opt (fun e -> e.name = name) cat.entries with
    | None -> Quantum
    | Some e ->
        let own = match List.assoc_opt low e.lowerings with Some g -> g | None -> [] in
        let phases =
          List.map
            (function
              | Theorem id -> if List.mem id cat.theorems then Axiom else Quantum
              | Receipt id -> if List.mem id ids then Observable else Quantum
              | Choice _ -> Designed
              | Derived other ->
                  let p = go ((name, low) :: active) other in
                  if rank p <= rank Derived_phase then p else Derived_phase)
            (e.grounds @ own)
        in
        (match phases with [] -> Quantum | p :: rest -> List.fold_left meet p rest)
  in
  go [] name

(* ---- the VM built-ins a reference step may apply: single-result generators only ---- *)

let builtin name : (int list -> int) option =
  match name with
  | "and1" -> Some (function [ a; b ] -> Atom_builtins.and1 a b | _ -> 0)
  | "or1" -> Some (function [ a; b ] -> Atom_builtins.or1 a b | _ -> 0)
  | "xor1" -> Some (function [ a; b ] -> Atom_builtins.xor1 a b | _ -> 0)
  | "not1" -> Some (function [ a ] -> Atom_builtins.not1 a | _ -> 0)
  | "eq8" -> Some (function [ a; b ] -> Atom_builtins.eq8 a b | _ -> 0)
  | "lt8" -> Some (function [ a; b ] -> Atom_builtins.lt8 a b | _ -> 0)
  | "and32" -> Some (function [ a; b ] -> Atom_builtins.and32 a b | _ -> 0)
  | "xor32" -> Some (function [ a; b ] -> Atom_builtins.xor32 a b | _ -> 0)
  | "not32" -> Some (function [ a ] -> Atom_builtins.not32 a | _ -> 0)
  | "add32" -> Some (function [ a; b ] -> Atom_builtins.add32 a b | _ -> 0)
  | _ ->
      (* one entry per amount: rotr32-07 is the rotate by seven, and only the amounts the catalogue names exist *)
      let amount prefix =
        let n = String.length prefix in
        if String.length name = n + 2 && String.sub name 0 n = prefix then int_of_string_opt (String.sub name n 2) else None
      in
      (match amount "rotr32-", amount "shr32-" with
       | Some k, _ when List.mem k Atom_builtins.rotr32_amounts -> Some (function [ a ] -> Atom_builtins.rotr32 k a | _ -> 0)
       | _, Some k when List.mem k Atom_builtins.shr32_amounts -> Some (function [ a ] -> Atom_builtins.shr32 k a | _ -> 0)
       | _ -> None)

(* ---- resolution ---- *)

type resolved = {
  atom : string;
  entry_digest : string;
  clauses : string;        (* the entry as the digest was taken over it: an object is read without the catalogue *)
  receipt : string;
  lowering : string;
  cost : int;
  in_widths : int list;
  out_width : int;
}

let width_of ty =
  if String.length ty >= 2 && ty.[0] = 'u' then
    match int_of_string_opt (String.sub ty 1 (String.length ty - 1)) with
    | Some n when n >= 0 -> n
    | _ -> refuse "InvalidCatalogue" ("a type " ^ ty)
  else refuse "InvalidCatalogue" ("a type " ^ ty)

(* Resolve the distinct atom names of a machine for one lowering. Result: ascending by name. *)
let resolve ~catalogue ~receipts ~lowering names =
  let cat = read_catalogue catalogue in
  let valid = valid_receipts cat (read_receipts receipts) in
  List.map
    (fun name ->
      let e = match List.find_opt (fun e -> e.name = name) cat.entries with
        | Some e -> e
        | None -> refuse "UnknownAtom" (Printf.sprintf "%s is not an entry of the closed catalogue" name)
      in
      let p = phase_of cat valid name lowering in
      if rank p < rank Observable then
        refuse "MissingLoweringImplementation"
          (Printf.sprintf "the computed phase of %s on %s is %s, below observable" name lowering (phase_name p));
      let receipt =
        let ground = (match List.assoc_opt lowering e.lowerings with Some g -> g | None -> []) in
        match List.find_map (function Receipt id when List.exists (fun r -> r.rid = id) valid -> Some id | _ -> None) ground with
        | Some id -> id
        | None -> "-"   (* a phase held by a theorem or a derivation alone has no receipt of its own *)
      in
      if e.family then refuse "AtomMismatch" (Printf.sprintf "%s is a family entry and has no fixed widths" name);
      (match e.outs with
       | [ _ ] -> ()
       | _ -> refuse "AtomMismatch" (Printf.sprintf "%s has %d results and a use writes one component" name (List.length e.outs)));
      if lowering = "vm" && builtin name = None then
        refuse "MissingLoweringImplementation" (Printf.sprintf "the VM has no single-result built-in for %s" name);
      { atom = name; entry_digest = e.digest; clauses = e.clauses; receipt; lowering; cost = e.cost;
        in_widths = List.map width_of e.ins; out_width = width_of (List.hd e.outs) })
    (List.sort_uniq String.compare names)

let catalogue_digest text = sha text

(* every (entry, lowering) with its computed phase and the recomputed entry digest: what the qualification compares with
   test/evidence_fold.py and test/atom_receipts.py *)
let phases ~catalogue ~receipts =
  let cat = read_catalogue catalogue in
  let valid = valid_receipts cat (read_receipts receipts) in
  let rows =
    List.concat_map
      (fun e -> List.map (fun (low, _) -> (e.name, low, phase_name (phase_of cat valid e.name low), e.digest)) e.lowerings)
      cat.entries
  in
  (rows, List.map (fun r -> r.rid) valid)

(* An object carries the clauses of each atom it uses. They must hash to its entry digest and must say what the object
   relies on: the name, and the operand and result widths. Nothing outside the object is read. *)
let clauses_ok (r : resolved) =
  r.entry_digest = sha r.clauses
  &&
  match parse r.clauses with
  | exception Refuse _ -> false
  | L (A "atom" :: A name :: fields) when name = r.atom -> (
      match List.find_map (function L (A "type" :: parts) -> Some parts | _ -> None) fields with
      | None -> false
      | Some parts ->
          let tys key = List.find_map (function L (A k :: ts) when k = key -> Some (List.map (function A t -> t | _ -> "?") ts) | _ -> None) parts in
          (match tys "in", tys "out" with
           | Some i, Some o -> (
               try List.map width_of i = r.in_widths && List.map width_of o = [ r.out_width ] with Refuse _ -> false)
           | _ -> false))
  | _ -> false
