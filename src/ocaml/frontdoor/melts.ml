(* MELTS, first slice (req/melts-v1.md): the producer of `rune.melts/1`, profile `boolean-single/1`.

   `rune melts record OBJECT.rune.obj --run R --producer P --generation G --answer true|false --out DIR [--ns T1,T2,T3,T4,T5,T6]`

   OBJECT is a machine-kernel-v1 object, the pinned machine. The boolean table is read from the object, not from a stand-in: the initial state has two
   edges, one gated by a literal and one by its negation. The one attempt is then run by the kernel itself, with the host's answer as the Maybe answer, and
   the producer refuses to write a bundle in which the kernel and the table disagree. Nothing here performs an effect, reads a clock the host did not give
   (unless no --ns is given), or changes what the kernel answers.

   Element identities are name paths from the machine: machine:M/state:S, machine:M/edge:S>T (with #K for the K-th edge between the same two states, K from
   2), machine:M/gate:G, machine:M/signal:E. They depend on names only, so a source edit that renames nothing leaves them as they were. *)

open Composition_core

let schema = "rune.melts/1"
let profile = "boolean-single/1"
let max_file = 65_536
let max_line = 8_192

(* ---- JSON: sorted keys, no spaces, the exact bytes that the digests cover ---- *)

type json = Str of string | Int of int | Bool of bool | Obj of (string * json) list

let escape s =
  let b = Buffer.create (String.length s + 2) in
  String.iter
    (function
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let rec json = function
  | Str s -> "\"" ^ escape s ^ "\""
  | Int n -> string_of_int n
  | Bool b -> if b then "true" else "false"
  | Obj fields ->
      "{"
      ^ String.concat ","
          (List.map (fun (k, v) -> json (Str k) ^ ":" ^ json v) (List.sort compare fields))
      ^ "}"

(* ---- identities ---- *)

let machine_id (t : Machine_kernel.table) = "machine:" ^ t.name
let state_id t index = machine_id t ^ "/state:" ^ (t : Machine_kernel.table).states.(index)

let edge_id (t : Machine_kernel.table) index =
  let e = t.edges.(index) in
  let earlier = ref 0 in
  Array.iteri
    (fun i (f : Machine_kernel.edge) -> if i < index && f.source = e.source && f.destination = e.destination then incr earlier)
    t.edges;
  Printf.sprintf "%s/edge:%s>%s%s" (machine_id t) t.states.(e.source) t.states.(e.destination)
    (if !earlier = 0 then "" else "#" ^ string_of_int (!earlier + 1))

let gate_id (t : Machine_kernel.table) gate = machine_id t ^ "/gate:" ^ t.gates.(gate).gname
let signal_id (t : Machine_kernel.table) event = machine_id t ^ "/signal:" ^ t.events.(event)

(* ---- the boolean table of the pinned machine ---- *)

type branch = { edge : int; destination : int; signal : int; posts : int }
type table = { machine : Machine_kernel.table; gate : int; yes : branch; no : branch }

let derive (t : Machine_kernel.table) =
  let outs = List.filter (fun i -> t.edges.(i).source = t.initial) (List.init (Array.length t.edges) Fun.id) in
  let plain (e : Machine_kernel.edge) =
    e.pre = None && e.bears = [] && e.invoke = None && e.destination <> t.initial
  in
  match outs with
  | [ a; b ] ->
      let ea = t.edges.(a) and eb = t.edges.(b) in
      (match ea.gate, eb.gate with
       | Some (ga, _), Some (gb, _) ->
           (match t.gates.(ga).clauses, t.gates.(gb).clauses with
            | [ [ (la, false) ] ], [ [ (lb, true) ] ]
              when la = lb && plain ea && plain eb && ea.destination <> eb.destination ->
                let branch i (e : Machine_kernel.edge) =
                  { edge = i; destination = e.destination; signal = e.event; posts = List.length e.posts }
                in
                Ok { machine = t; gate = ga; yes = branch a ea; no = branch b eb }
            | _ -> Error "gates-are-not-a-literal-and-its-negation")
       | _ -> Error "edges-are-not-both-gated")
  | _ -> Error "initial-state-has-not-two-edges"

(* the Maybe answers of the one attempt: the gate literal, then each outcome of the selected edge, true *)
let answers table answer =
  let chosen = if answer then table.yes else table.no in
  String.init (1 + chosen.posts) (fun i -> if i = 0 then (if answer then '\001' else '\000') else '\001')

let machine_json table =
  let t = table.machine in
  let b name (x : branch) = (name, Obj [ ("edge", Str (edge_id t x.edge)); ("to", Str (state_id t x.destination)); ("signal", Str (signal_id t x.signal)) ]) in
  json
    (Obj
       [ ("machine", Str (machine_id t)); ("initial", Str (state_id t t.initial)); ("gate", Str (gate_id t table.gate));
         b "yes" table.yes; b "no" table.no ])
  ^ "\n"

(* ---- the six records ---- *)

let record ~run ~producer ~generation ~seq ~ns kind data =
  json
    (Obj
       [ ("run", Str run); ("producer", Str producer); ("generation", Str generation); ("span", Str "p1");
         ("kind", Str kind); ("seq", Int seq); ("ns", Int ns); ("data", Obj data) ])
  ^ "\n"

let records ~run ~producer ~generation ~ns table answer =
  let t = table.machine in
  let branch = if answer then table.yes else table.no in
  let initial = state_id t t.initial and to_ = state_id t branch.destination in
  let r seq kind data = record ~run ~producer ~generation ~seq ~ns:(List.nth ns (seq - 1)) kind data in
  String.concat ""
    [ r 1 "enter" [ ("state", Str initial) ];
      r 2 "decision"
        [ ("from", Str initial); ("gate", Str (gate_id t table.gate)); ("answer", Bool answer); ("edge", Str (edge_id t branch.edge));
          ("to", Str to_) ];
      r 3 "signal" [ ("symbol", Str (signal_id t branch.signal)); ("direction", Str "emit"); ("edge", Str (edge_id t branch.edge)); ("occurrence", Str "s1") ];
      r 4 "log" [ ("code", Str "edge-verified"); ("decision_seq", Int 2) ];
      r 5 "metric" [ ("name", Str "decision.duration"); ("unit", Str "ns"); ("value", Int (List.nth ns 1 - List.nth ns 0)) ];
      r 6 "exit" [ ("state", Str to_); ("outcome", Str "returned") ] ]

let manifest ~run ~producer ~generation ~machine_bytes ~records_bytes =
  json
    (Obj
       [ ("schema", Str schema); ("profile", Str profile); ("run", Str run); ("producer", Str producer); ("generation", Str generation);
         ("machine_sha256", Str (Finite_input_sha256.hex (Finite_input_sha256.digest machine_bytes)));
         ("records_sha256", Str (Finite_input_sha256.hex (Finite_input_sha256.digest records_bytes))); ("count", Int 6) ])
  ^ "\n"

(* ---- the verb ---- *)

let identifier_ok s =
  s <> "" && String.length s <= 128
  && String.for_all (function 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '.' | '_' | ':' | '/' | '@' | '+' | '-' -> true | _ -> false) s

let now_ns () = int_of_float (Unix.gettimeofday () *. 1e9)

let run_record arguments =
  let rec parse (object_path, run, producer, generation, answer, out, ns) = function
    | [] -> (object_path, run, producer, generation, answer, out, ns)
    | "--run" :: v :: tl -> parse (object_path, Some v, producer, generation, answer, out, ns) tl
    | "--producer" :: v :: tl -> parse (object_path, run, Some v, generation, answer, out, ns) tl
    | "--generation" :: v :: tl -> parse (object_path, run, producer, Some v, answer, out, ns) tl
    | "--answer" :: v :: tl -> parse (object_path, run, producer, generation, Some v, out, ns) tl
    | "--out" :: v :: tl -> parse (object_path, run, producer, generation, answer, Some v, ns) tl
    | "--ns" :: v :: tl -> parse (object_path, run, producer, generation, answer, out, Some v) tl
    | path :: tl when object_path = None && String.length path > 0 && path.[0] <> '-' ->
        parse (Some path, run, producer, generation, answer, out, ns) tl
    | _ -> error "melts" "InvocationMalformed" "use-rune-melts-record-object-run-producer-generation-answer-out"
  in
  let object_path, run, producer, generation, answer, out, ns = parse (None, None, None, None, None, None, None) arguments in
  match object_path, run, producer, generation, answer, out with
  | Some object_path, Some run, Some producer, Some generation, Some answer, Some out ->
      if classify object_path <> Some Neutral_object then error "melts" "InputSuffixMismatch" "use-dot-rune-dot-obj-object";
      List.iter (fun v -> if not (identifier_ok v) then error "melts" "InvocationMalformed" "identifiers-are-closed-printable-names") [ run; producer; generation ];
      let answer =
        match answer with "true" -> true | "false" -> false | _ -> error "melts" "InvocationMalformed" "answer-is-true-or-false"
      in
      let bytes = read "melts" ~maximum:Machine_kernel.max_object object_path in
      let t, _ =
        match Machine_kernel.inspect_object ~profile_digest:Machine_kernel.profile_digest bytes with
        | Ok value -> value
        | Error _ -> error "melts" "PhaseRefused" "invalid-machine-kernel-object"
      in
      let table =
        match derive t with Ok x -> x | Error why -> error "melts" "UnsupportedProfile" why
      in
      (* the one attempt, by the kernel itself, with the host's answer *)
      let reply = Kernel_native.run t ~state:t.initial (answers table answer) in
      let text = Kernel_native.describe t reply in
      let branch = if answer then table.yes else table.no in
      let agrees =
        reply.[0] = '\000'
        && (try
              Scanf.sscanf text "advanced edge=%d state=%d name=%s signal=%s" (fun e s _ g ->
                  e = branch.edge && s = branch.destination && g = t.events.(branch.signal))
            with _ -> false)
      in
      if not agrees then error "melts" "KernelDisagrees" "the-kernel-did-not-take-the-edge-the-table-names";
      let ns =
        match ns with
        | Some text ->
            let parts = String.split_on_char ',' text in
            let numbers = List.filter_map (fun p -> if p <> "" && String.length p <= 18 && String.for_all (fun c -> c >= '0' && c <= '9') p then Some (int_of_string p) else None) parts in
            if List.length parts <> 6 || List.length numbers <> 6 then error "melts" "InvocationMalformed" "ns-is-six-decimal-numbers";
            numbers
        | None ->
            let last = ref 0 in
            List.init 6 (fun _ -> let n = max (now_ns ()) !last in last := n; n)
      in
      let rec nondecreasing = function a :: (b :: _ as tl) -> a <= b && nondecreasing tl | _ -> true in
      if not (nondecreasing ns) then error "melts" "InvocationMalformed" "ns-never-goes-back";
      let machine_bytes = machine_json table in
      let records_bytes = records ~run ~producer ~generation ~ns table answer in
      String.split_on_char '\n' records_bytes
      |> List.iter (fun line -> if String.length line + 1 > max_line then error "melts" "PhaseRefused" "record-over-the-line-limit");
      let manifest_bytes = manifest ~run ~producer ~generation ~machine_bytes ~records_bytes in
      (try Unix.mkdir out 0o755 with
       | Unix.Unix_error (Unix.EEXIST, _, _) -> ()
       | Unix.Unix_error _ -> error "melts" "CustodyFailure" "out-dir-unavailable");
      (match Unix.lstat out with
       | { Unix.st_kind = Unix.S_DIR; _ } -> ()
       | _ -> error "melts" "OutputConflict" "out-must-be-a-directory"
       | exception Unix.Unix_error _ -> error "melts" "CustodyFailure" "out-dir-unavailable");
      List.iter
        (fun (name, content) -> publish_or_reuse "melts" ~maximum:max_file (Filename.concat out name) content)
        [ ("machine.json", machine_bytes); ("records.jsonl", records_bytes); ("manifest.json", manifest_bytes) ];
      { status = 0;
        stdout_bytes =
          Printf.sprintf "bundle %s\nrun %s\nprofile %s\nmanifest-sha256 %s\n" out run profile
            (Finite_input_sha256.hex (Finite_input_sha256.digest manifest_bytes));
        stderr_bytes = "" }
  | _ -> error "melts" "InvocationMalformed" "use-rune-melts-record-object-run-producer-generation-answer-out"

let run arguments =
  observed "melts" arguments (fun () ->
      match arguments with
      | "record" :: rest -> run_record rest
      | _ -> error "melts" "InvocationMalformed" "use-rune-melts-record")
