(* Kernel unification: the machine kernel's attempt law, driven through its transcript
   adapter, must agree exactly with the independent Actor Profile v1 reference
   (Actor_profile.execute) on every machine both admit: same outcome, same refusal
   identities, same transcript faults, and the same six counters.

   Scenarios are generated from the kernel itself: every assignment of Maybe answers to the
   consultations the kernel makes (evaluate true or false, chooser declined, each index,
   and one out of range), turned into the exact transcript that run implies. Each
   transcript is then also mutated (dropped, duplicated, reordered, flipped, wrong
   descriptor, wrong kind, wrong header, wrong candidate set, surplus) and the two
   implementations must still agree. Optional corpus: KERNEL_CORPUS_DIR holds *.ir files. *)

module A = Actor_profile
module K = Machine_kernel
module T = Kernel_transcript

let failures = ref 0
let comparisons = ref 0

let fail fmt = Printf.ksprintf (fun s -> incr failures; prerr_endline ("FAIL " ^ s)) fmt
let hex s = String.concat "" (List.init (String.length s) (fun i -> Printf.sprintf "%02x" (Char.code s.[i])))
let opt = function None -> "-" | Some s -> hex s

(* ---- rendering both sides to one canonical string ---- *)

let render_reference (outcome, (c : A.counters)) =
  let o =
    match outcome with
    | A.Advanced (st, sg) -> Printf.sprintf "advanced %s %s" st sg
    | A.MachineRefused r ->
        (match r with
         | A.NoEligible -> "refused no-eligible"
         | A.PreDenied d -> "refused pre-denied " ^ hex d
         | A.ChildDenied d -> "refused child-denied " ^ hex d
         | A.ChildUnknown d -> "refused child-unknown " ^ hex d
         | A.PostDenied d -> "refused post-denied " ^ hex d
         | A.Compelled n -> Printf.sprintf "refused compelled %d" n
         | A.ChoiceDeclined -> "refused declined"
         | A.ChoiceRange (i, n) -> Printf.sprintf "refused range %d %d" i n
         | A.InvalidEdge -> "refused invalid-edge")
    | A.TranscriptRefused (tag, ord, e, a) ->
        Printf.sprintf "transcript %d %d %s %s" tag ord (opt e) (opt a)
  in
  Printf.sprintf "%s | %Ld %Ld %Ld %Ld %Ld %Ld" o c.A.inspected c.A.evaluated c.A.children
    c.A.eligible c.A.chooser c.A.consumed

let render_kernel (table : K.table) (result, (c : T.counters)) =
  let o =
    match result with
    | T.Outcome (K.Advanced e) ->
        let edge = table.K.edges.(e) in
        Printf.sprintf "advanced %s %s" table.K.states.(edge.K.destination) table.K.events.(edge.K.event)
    | T.Outcome (K.Refused r) ->
        (match r with
         | K.No_eligible -> "refused no-eligible"
         | K.Pre_denied (_, d) -> "refused pre-denied " ^ hex d
         | K.Gate_denied (_, d) -> "refused gate-denied " ^ hex d
         | K.Child_denied (_, d) -> "refused child-denied " ^ hex d
         | K.Child_unknown (_, d) -> "refused child-unknown " ^ hex d
         | K.Post_denied (_, _, d) -> "refused post-denied " ^ hex d
         | K.Compelled n -> Printf.sprintf "refused compelled %d" n
         | K.Choice_declined -> "refused declined"
         | K.Choice_range (i, n) -> Printf.sprintf "refused range %d %d" i n)
    | T.Transcript_refused (tag, ord, e, a) ->
        Printf.sprintf "transcript %d %d %s %s" tag ord (opt e) (opt a)
  in
  Printf.sprintf "%s | %d %d %d %d %d %d" o c.T.inspected c.T.evaluated c.T.children c.T.eligible
    c.T.chooser c.T.consumed

(* ---- conversion of a reference transcript to the adapter's form ---- *)

let to_adapter (tr : A.transcript) =
  { T.classifier = tr.A.classifier; source_id = tr.A.source_id; ir_id = tr.A.ir_id; state = tr.A.state;
    exchanges =
      Array.map
        (function
          | A.Eval (_, o, answer) -> T.Eval { digest = o.A.odigest; answer }
          | A.Settle (_, i, v) ->
              T.Settle
                { digest = i.A.idigest;
                  verdict =
                    (match v with
                     | A.Succeeded -> K.Settled_ok
                     | A.ChildRefused -> K.Settled_refused
                     | A.Unknown -> K.Settled_unknown) }
          | A.Choose (_, state, cs, set, c) ->
              T.Choose
                { state;
                  candidates =
                    List.map
                      (fun (x : A.candidate) ->
                        { T.edge = x.A.edge; cfrom = x.A.cfrom; cto = x.A.cto; csignal = x.A.csignal;
                          cdigest = x.A.cdigest })
                      cs;
                  set;
                  choice = (match c with A.Declined -> K.Declined | A.Selected i -> K.Selected i) })
        tr.A.exchanges }

let renumber exchanges =
  Array.mapi
    (fun i -> function
      | A.Eval (_, o, a) -> A.Eval (i, o, a)
      | A.Settle (_, x, v) -> A.Settle (i, x, v)
      | A.Choose (_, s, c, d, x) -> A.Choose (i, s, c, d, x))
    exchanges

(* ---- scenario generation from the kernel ---- *)

exception Need of int

type step =
  | Eval_step of int * bool * string * bool
  | Settle_step of int * string * K.verdict
  | Choose_step of int list * K.choice

let run_kernel table state decisions =
  let remaining = ref decisions and trace = ref [] in
  let take n = match !remaining with [] -> raise (Need n) | x :: rest -> remaining := rest; x in
  let oracle =
    { K.evaluate =
        (fun ~edge ~post ~digest ->
          let a = take 2 = 1 in
          trace := Eval_step (edge, post, digest, a) :: !trace; a);
      literal = (fun ~digest:_ -> failwith "a gate literal in a v1 machine");
      settle =
        (fun ~edge ~digest ->
          let v = match take 3 with 0 -> K.Settled_ok | 1 -> K.Settled_refused | _ -> K.Settled_unknown in
          trace := Settle_step (edge, digest, v) :: !trace; v);
      choose =
        (fun ~edges ->
          let x = take (List.length edges + 2) in
          let c = if x = 0 then K.Declined else K.Selected (x - 1) in
          trace := Choose_step (edges, c) :: !trace; c) }
  in
  let _ = K.attempt table ~state ~oracle in
  List.rev !trace

let explore table state ~limit =
  let queue = Queue.create () and done_ = ref [] and runs = ref 0 in
  Queue.add [] queue;
  while (not (Queue.is_empty queue)) && !runs < limit do
    let prefix = Queue.pop queue in
    match run_kernel table state prefix with
    | trace -> incr runs; done_ := trace :: !done_
    | exception Need n -> for i = 0 to n - 1 do Queue.add (prefix @ [ i ]) queue done
  done;
  List.rev !done_

(* ---- one machine ---- *)

let source_id = A.digest "kernel-unification-source"

let obligation_for (actor : A.actor) (t : A.transition) digest =
  let o0 kind expression =
    { A.machine = actor.A.name; from_s = t.A.from_s; to_s = t.A.to_s; signal = t.A.signal; kind;
      expression; odigest = "" }
  in
  let with_digest o = { o with A.odigest = A.obligation_digest o } in
  let candidates =
    (match t.A.precondition with Some e -> [ with_digest (o0 A.Pre e) ] | None -> [])
    @ List.map (fun e -> with_digest (o0 A.Post e))
        (Option.value ~default:[] (List.assoc_opt t.A.to_s actor.A.postconditions))
  in
  match List.find_opt (fun o -> String.equal o.A.odigest digest) candidates with
  | Some o -> o
  | None -> failwith "kernel obligation digest is not a reference obligation digest"

let candidate_of (actor : A.actor) ir_id (t : A.transition) =
  { A.edge = t.A.ordinal; cfrom = t.A.from_s; cto = t.A.to_s; csignal = t.A.signal;
    cdigest = A.candidate_digest A.classifier_identity source_id ir_id t.A.ordinal t.A.from_s t.A.to_s t.A.signal }
  |> fun c -> ignore actor; c

let reference_exchanges (actor : A.actor) ir_id state trace =
  let nth i = List.nth actor.A.transitions i in
  Array.of_list
    (List.mapi
       (fun ordinal -> function
         | Eval_step (edge, _, digest, answer) ->
             A.Eval (ordinal, obligation_for actor (nth edge) digest, answer)
         | Settle_step (edge, digest, verdict) ->
             let t = nth edge in
             let child = match t.A.invoke with Some c -> c | None -> failwith "settled an edge without invoke" in
             let i0 = { A.imachine = actor.A.name; ifrom = t.A.from_s; ito = t.A.to_s; isignal = t.A.signal;
                        child; idigest = "" } in
             let i = { i0 with A.idigest = A.invocation_digest i0 } in
             if not (String.equal i.A.idigest digest) then failwith "kernel invocation digest is not the reference's";
             A.Settle (ordinal, i,
                       (match verdict with
                        | K.Settled_ok -> A.Succeeded
                        | K.Settled_refused -> A.ChildRefused
                        | K.Settled_unknown -> A.Unknown))
         | Choose_step (edges, choice) ->
             let cs = List.map (fun e -> candidate_of actor ir_id (nth e)) edges in
             let set = A.candidate_set_digest A.classifier_identity source_id ir_id state cs in
             A.Choose (ordinal, state, cs, set,
                       (match choice with K.Declined -> A.Declined | K.Selected i -> A.Selected i)))
       trace)

let compare_one ~label (actor : A.actor) (table : K.table) ir_id (tr : A.transcript) =
  incr comparisons;
  let reference = render_reference (A.execute actor source_id ir_id tr) in
  let kernel = render_kernel table (T.execute table ~source_id ~ir_id (to_adapter tr)) in
  if not (String.equal reference kernel) then
    fail "%s: %s state %s\n  reference: %s\n  kernel:    %s" actor.A.name label tr.A.state reference kernel

let mutations (actor : A.actor) ir_id (tr : A.transcript) =
  let ex = tr.A.exchanges in
  let n = Array.length ex in
  let with_ex e = { tr with A.exchanges = renumber e } in
  let other_state =
    match List.find_opt (fun s -> s <> tr.A.state) actor.A.states with Some s -> s | None -> "no-such-state"
  in
  let flip_first =
    Array.mapi (fun i x -> match (i, x) with 0, A.Eval (o, ob, a) -> A.Eval (o, ob, not a) | _ -> x) ex
  in
  let wrong_digest =
    Array.mapi
      (fun i x ->
        match (i, x) with
        | 0, A.Eval (o, ob, a) -> A.Eval (o, { ob with A.odigest = A.digest (ob.A.odigest ^ "x") }, a)
        | _ -> x)
      ex
  in
  let bad_set =
    Array.map
      (function A.Choose (o, s, c, _, x) -> A.Choose (o, s, c, A.digest "wrong set", x) | y -> y)
      ex
  in
  let short_set =
    Array.map
      (function A.Choose (o, s, c, d, x) when List.length c > 1 -> A.Choose (o, s, List.tl c, d, x) | y -> y)
      ex
  in
  let out_of_range =
    Array.map (function A.Choose (o, s, c, d, _) -> A.Choose (o, s, c, d, A.Selected 99) | y -> y) ex
  in
  let settle = A.Settle (0, { A.imachine = actor.A.name; ifrom = "a"; ito = "b"; isignal = "s"; child = "c"; idigest = "" },
                         A.Succeeded) in
  let first_eval =
    Array.to_list ex |> List.find_map (function A.Eval _ as e -> Some e | _ -> None)
  in
  [ ("empty", with_ex [||]);
    ("drop-last", if n > 0 then with_ex (Array.sub ex 0 (n - 1)) else tr);
    ("duplicate-last", if n > 0 then with_ex (Array.append ex [| ex.(n - 1) |]) else tr);
    ("swap-first-two", if n > 1 then (let c = Array.copy ex in c.(0) <- ex.(1); c.(1) <- ex.(0); with_ex c) else tr);
    ("flip-first", with_ex flip_first);
    ("wrong-digest", with_ex wrong_digest);
    ("wrong-set", with_ex bad_set);
    ("short-set", with_ex short_set);
    ("out-of-range", with_ex out_of_range);
    ("settle-front", with_ex (Array.append [| settle |] ex));
    ("surplus-eval", (match first_eval with Some e -> with_ex (Array.append ex [| e |]) | None -> tr));
    ("wrong-state", { tr with A.state = other_state });
    ("wrong-source", { tr with A.source_id = A.digest "other source" });
    ("wrong-ir", { tr with A.ir_id = A.digest "other ir" });
    ("wrong-classifier", { tr with A.classifier = A.digest "other classifier" }) ]
  |> fun l -> ignore ir_id; l

let machine_name ir =
  match Parsexp.Single.parse_string ir with
  | Ok (Sexplib0.Sexp.List (Sexplib0.Sexp.Atom "actor" :: Sexplib0.Sexp.Atom n :: _)) -> Some n
  | _ -> None

let skipped = ref 0 and machines = ref 0 and v2_only = ref 0

(* Actor Profile v2 admits what v1 refuses (gates, effects). The kernel may admit more than the
   v1 reference only for a machine that populates one of those v2 fields; any other machine the
   reference refuses, the kernel must refuse too. *)
let uses_v2_field ir =
  let contains needle =
    let n = String.length needle and m = String.length ir in
    let rec at i = i + n <= m && (String.sub ir i n = needle || at (i + 1)) in
    at 0
  in
  contains "(criteria" || contains "(bears"

let check_machine classifier label ir =
  match machine_name ir with
  | None -> incr skipped
  | Some name ->
      let reference = try Some (A.parse_actor classifier ir) with A.Refused _ -> None in
      let kernel = try Some (K.admit ~entry:name ir) with K.Refuse _ -> None in
      (match (reference, kernel) with
       | None, None -> incr skipped
       | None, Some _ when uses_v2_field ir -> incr v2_only
       | None, Some _ -> fail "%s: kernel admits what the reference refuses" label
       | Some _, None -> fail "%s: kernel refuses what the reference admits" label
       | Some actor, Some table ->
           incr machines;
           let ir_id = A.digest ir in
           Array.iteri
             (fun state _ ->
               let runs = explore table state ~limit:48 in
               List.iteri
                 (fun i trace ->
                   let exchanges = reference_exchanges actor ir_id table.K.states.(state) trace in
                   let tr =
                     { A.classifier = A.classifier_identity; source_id; ir_id;
                       state = table.K.states.(state); exchanges; bytes = ""; tdigest = "" }
                   in
                   compare_one ~label:"valid" actor table ir_id tr;
                   if i < 6 then
                     List.iter (fun (m, t) -> compare_one ~label:m actor table ir_id t) (mutations actor ir_id tr))
                 runs)
             table.K.states)

(* ---- corpus ---- *)

let handcrafted =
  let actor body = "(actor m " ^ body ^ ")" in
  [ actor "(states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (postconditions) (transitions (transition (from a) (to b) (on e)))";
    actor "(states ready done) (initial ready) (events (event advance)) (rungs (rung ready compelled)) (postconditions (postcondition (state done) (\"done holds\"))) (transitions (transition (from ready) (to done) (on advance) (precondition \"allowed\")))";
    actor "(states s x y z) (initial s) (events (event s__x) (event s__y) (event s__z)) (rungs (rung s choose)) (postconditions (postcondition (state x) (\"x1\" \"x2\" \"x3\")) (postcondition (state y) (\"y1\")) (postcondition (state z) ())) (transitions (transition (from s) (to x) (on s__x) (precondition \"px\")) (transition (from s) (to y) (on s__y) (precondition \"py\")) (transition (from s) (to z) (on s__z)))";
    actor "(states s x y) (initial s) (events (event e1) (event e2)) (rungs (rung s compelled)) (postconditions) (transitions (transition (from s) (to x) (on e1)) (transition (from s) (to y) (on e2)))";
    actor "(states s x y) (initial s) (events (event e1) (event e2)) (rungs (rung s compelled)) (postconditions) (transitions (transition (from s) (to x) (on e1) (precondition \"p1\")) (transition (from s) (to y) (on e2) (precondition \"p2\")))";
    actor "(states a b) (initial a) (events (event e)) (rungs (rung a choose)) (postconditions (postcondition (state b) (\"b1\" \"b2\"))) (transitions (transition (from a) (to b) (on e) (precondition \"first\")) (transition (from a) (to b) (on e) (precondition \"second\")) (transition (from a) (to a) (on e)))";
    actor "(states a b c) (initial a) (events (event ab) (event bc) (event ca)) (rungs (rung a compelled) (rung b compelled) (rung c compelled)) (postconditions (postcondition (state a) (\"back home\")) (postcondition (state b) (\"b1\" \"b2\"))) (transitions (transition (from a) (to b) (on ab) (precondition \"go\")) (transition (from b) (to c) (on bc)) (transition (from c) (to a) (on ca) (precondition \"return\")))";
    actor "(states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (postconditions (postcondition (state b) (\"caf\xc3\xa9 \xe2\x9c\x93\"))) (transitions (transition (from a) (to b) (on e) (precondition \"\xce\xbb\xe2\x86\x92\xcf\x80\")))";
    actor "(states solo) (initial solo) (events) (rungs) (postconditions) (transitions)";
    actor "(states s x) (initial s) (events (event go)) (rungs (rung s compelled)) (postconditions (postcondition (state x) (\"x holds\"))) (transitions (transition (from s) (to x) (on go) (invoke child)))";
    actor "(states s x y z) (initial s) (events (event a) (event b) (event c)) (rungs (rung s choose)) (postconditions (postcondition (state y) (\"y1\" \"y2\"))) (transitions (transition (from s) (to x) (on a) (precondition \"pa\") (invoke ca)) (transition (from s) (to y) (on b) (invoke cb)) (transition (from s) (to z) (on c) (precondition \"pc\")))";
    actor "(states s x y) (initial s) (events (event a) (event b)) (rungs (rung s compelled)) (postconditions) (transitions (transition (from s) (to x) (on a) (invoke same)) (transition (from s) (to y) (on b) (invoke same)))" ]

let () =
  let classifier = A.load_classifier () in
  List.iteri (fun i ir -> check_machine classifier (Printf.sprintf "handcrafted-%d" i) ir) handcrafted;
  let handcrafted_machines = !machines in
  (match Sys.getenv_opt "KERNEL_CORPUS_DIR" with
   | None -> ()
   | Some dir ->
       Array.iter
         (fun f ->
           if Filename.check_suffix f ".ir" then
             check_machine classifier f (A.read_bounded_file "corpus" (Filename.concat dir f)))
         (let l = Sys.readdir dir in Array.sort compare l; l));
  (* the obligation definition the kernel duplicates must equal the reference's *)
  let o = { A.machine = "m"; from_s = "a"; to_s = "b"; signal = "e"; kind = A.Pre; expression = "x";
            odigest = "" } in
  if A.obligation_digest o
     <> K.obligation_digest ~machine:"m" ~from_state:"a" ~to_state:"b" ~signal:"e" ~post:false ~expression:"x"
  then fail "obligation digest definitions differ";
  if T.classifier_identity <> A.classifier_identity then fail "classifier identity differs";
  if !failures > 0 then (Printf.eprintf "FAIL kernel unification: %d disagreement(s)\n" !failures; exit 1);
  if handcrafted_machines < List.length handcrafted - 1 then (prerr_endline "FAIL handcrafted corpus not admitted"; exit 1);
  Printf.printf "PASS kernel unification: %d machines (%d skipped, %d use v2 fields the v1 reference refuses), %d transcripts agree with Actor Profile v1\n"
    !machines !skipped !v2_only !comparisons
