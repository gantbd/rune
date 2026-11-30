let require condition message = if not condition then failwith message

let ir =
  {|(actor gate (states a b c) (initial a)
 (events (event a__b) (event b__c) (event c__a))
 (rungs (rung a compelled) (rung b choose) (rung c compelled))
 (postconditions (postcondition (state a) ()) (postcondition (state b) ("b holds")) (postcondition (state c) ()))
 (transitions
  (transition (from a) (to b) (on a__b) (precondition "a is ready"))
  (transition (from b) (to c) (on b__c))
  (transition (from c) (to a) (on c__a))))
|}

let canonical text =
  match Parsexp.Single.parse_string text with
  | Ok value -> Sexplib0.Sexp.to_string_hum value ^ "\n"
  | Error _ -> failwith "fixture parse"

let admit ?(entry = "gate") text =
  match Machine_kernel.admit ~entry (canonical text) with
  | table -> Ok table
  | exception Machine_kernel.Refuse ordinal -> Error ordinal

let refused ordinal text message =
  require (admit text = Error ordinal) message

let () =
  let table = match admit ir with Ok t -> t | Error _ -> failwith "admit gate" in
  (* one atomic attempt of the Actor Profile v1 law with scripted Maybe answers *)
  let attempt_with t ~state ?(choose = Machine_kernel.Selected 0) answers =
    let remaining = ref answers in
    let oracle =
      { Machine_kernel.evaluate =
          (fun ~edge:_ ~post:_ ~digest:_ ->
            match !remaining with a :: rest -> remaining := rest; a | [] -> failwith "unscripted answer");
        literal = (fun ~digest:_ -> failwith "unscripted literal");
        settle = (fun ~edge:_ ~digest:_ -> failwith "unscripted settlement");
        choose = (fun ~edges:_ -> choose) }
    in
    let outcome, _ = Machine_kernel.attempt t ~state ~oracle in
    (outcome, !remaining)
  in
  let denied_pre = function Machine_kernel.Refused (Machine_kernel.Pre_denied (0, _)), [] -> true | _ -> false in
  let denied_post = function Machine_kernel.Refused (Machine_kernel.Post_denied (0, 0, _)), [] -> true | _ -> false in
  require (denied_pre (attempt_with table ~state:0 [ false ])) "precondition denied first";
  require (denied_post (attempt_with table ~state:0 [ true; false ])) "postcondition denied after selection";
  require (attempt_with table ~state:0 [ true; true ] = (Machine_kernel.Advanced 0, [])) "both true advances";
  (* absent obligations consume no answers *)
  require (attempt_with table ~state:1 [] = (Machine_kernel.Advanced 1, [])) "absent obligations consume nothing";
  require (attempt_with table ~state:2 [] = (Machine_kernel.Advanced 2, [])) "absent post on a";
  (* the answer stream protocol: Invoke and the image return these exact bytes *)
  let reply state stream = Kernel_native.hex (Kernel_native.run table ~state stream) in
  require (reply 0 "\001\001" = "00000000010000") "advanced reply";
  require (reply 0 "\000" = "01010000") "precondition denied reply";
  require (reply 0 "\001\000" = "0104000000") "postcondition denied reply";
  require (reply 0 "\001" = "020004" ^ "0000" ^ "00") "missing answer names the outcome it lacks";
  require (reply 0 "" = "020001" ^ "0000" ^ "00") "missing answer names the precondition it lacks";
  require (reply 0 "\001\001\000" = "0201") "surplus answer";
  require (reply 0 "\002\001" = "0205") "malformed answer";
  require (reply 9 "" = "0209") "invalid state";
  require (reply 1 "" = "00000100020001") "unguarded edge advances";
  (* an empty outcome list is no obligation; a destination's outcomes ride on each edge in
     authored order *)
  let edges = table.Machine_kernel.edges in
  require (edges.(0).Machine_kernel.posts <> [] && edges.(1).Machine_kernel.posts = []
           && edges.(2).Machine_kernel.posts = [])
    "outcomes are obligations only when present";
  (* object round trip and determinism *)
  let digest = Weave_core.digest "profile" in
  let source_sha = Weave_core.digest "ir" in
  let bytes = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table () in
  require (bytes = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table ())
    "deterministic";
  (match Machine_kernel.inspect_object ~profile_digest:digest bytes with
  | Ok (decoded, sha) -> require (decoded = table && sha = source_sha) "round trip"
  | Error _ -> failwith "inspect valid");
  (* the prose never enters the object, only its digest *)
  let contains hay needle =
    let n = String.length needle in
    let rec go i = i + n <= String.length hay && (String.sub hay i n = needle || go (i + 1)) in
    go 0
  in
  require (not (contains bytes "a is ready") && not (contains bytes "b holds")) "no prose";
  require (contains bytes (Machine_kernel.obligation_digest ~machine:"gate" ~from_state:"a" ~to_state:"b" ~signal:"a__b" ~post:false ~expression:"a is ready")) "pre digest bound";
  require (contains bytes (Machine_kernel.obligation_digest ~machine:"gate" ~from_state:"a" ~to_state:"b" ~signal:"a__b" ~post:true ~expression:"b holds")) "post digest bound";
  (* every truncation and every trailing byte refuses *)
  for length = 0 to String.length bytes - 1 do
    require
      (match Machine_kernel.inspect_object ~profile_digest:digest (String.sub bytes 0 length)
       with Error _ -> true | Ok _ -> false)
      (Printf.sprintf "truncation accepted at %d" length)
  done;
  require
    (match Machine_kernel.inspect_object ~profile_digest:digest (bytes ^ "\000") with
     | Error _ -> true | Ok _ -> false)
    "trailing byte";
  (* every single-byte flip is either refused or yields a different valid object that
     re-encodes to exactly itself; none is silently equal to the original *)
  for offset = 0 to String.length bytes - 1 do
    let mutated = Bytes.of_string bytes in
    Bytes.set mutated offset (Char.chr (Char.code bytes.[offset] lxor 0x01));
    match Machine_kernel.inspect_object ~profile_digest:digest (Bytes.to_string mutated) with
    | Error _ -> ()
    | Ok (decoded, sha) ->
        require (decoded <> table || sha <> source_sha) "mutation equal to original"
  done;
  require
    (Machine_kernel.inspect_object ~profile_digest:(Weave_core.digest "other") bytes
     = Error Machine_kernel.ord_profile_digest)
    "profile digest binds";
  (* machine names are the Scry names: mixed case and underscores round trip *)
  (let pascal = {|(actor RuneGate_V1 (states Open-1 b) (initial Open-1) (events (event Open-1__b)) (rungs (rung Open-1 compelled)) (transitions (transition (from Open-1) (to b) (on Open-1__b))))|} in
   match Machine_kernel.admit ~entry:"RuneGate_V1" (canonical pascal) with
   | exception Machine_kernel.Refuse _ -> failwith "mixed-case machine refused"
   | t ->
       let obj = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table:t () in
       require
         (match Machine_kernel.inspect_object ~profile_digest:digest obj with
          | Ok (decoded, _) -> decoded = t | Error _ -> false)
         "mixed-case round trip");
  (* real Rune names are long: a 72 byte machine name and long synthesized events round trip *)
  (let long = String.make 72 'n' in
   let ev = "state-a-with-a-long-name__state-b-with-a-long-name" in
   let text = Printf.sprintf "(actor %s (states s0 s1) (initial s0) (events (event %s)) (rungs (rung s0 compelled)) (transitions (transition (from s0) (to s1) (on %s))))" long ev ev in
   match Machine_kernel.admit ~entry:long (canonical text) with
   | exception Machine_kernel.Refuse _ -> failwith "long names refused"
   | t ->
       let obj = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table:t () in
       require
         (match Machine_kernel.inspect_object ~profile_digest:digest obj with
          | Ok (decoded, _) -> decoded = t | Error _ -> false)
         "long names round trip");
  (* invoke is a one-level read-only settlement consulted after the precondition *)
  (match
     admit
       {|(actor gate (states a b c) (initial a) (events (event ab) (event ac)) (rungs (rung a choose)) (transitions (transition (from a) (to b) (on ab) (precondition "p") (invoke child)) (transition (from a) (to c) (on ac) (invoke other))))|}
   with
   | Error _ -> failwith "invoke refused"
   | Ok t ->
       let e0 = t.Machine_kernel.edges.(0) and e1 = t.Machine_kernel.edges.(1) in
       require (match e0.Machine_kernel.invoke with Some ("child", d) -> String.length d = 32 | _ -> false) "invoke identity";
       require (e0.Machine_kernel.invoke <> e1.Machine_kernel.invoke) "distinct invocation identities";
       let run pre verdicts =
         let pres = ref pre and vs = ref verdicts and consulted = ref [] in
         let oracle =
           { Machine_kernel.evaluate = (fun ~edge:_ ~post:_ ~digest:_ ->
               match !pres with a :: r -> pres := r; consulted := "pre" :: !consulted; a | [] -> failwith "pre");
             literal = (fun ~digest:_ -> failwith "literal");
             settle = (fun ~edge ~digest:_ ->
               match !vs with v :: r -> vs := r; consulted := Printf.sprintf "settle%d" edge :: !consulted; v | [] -> failwith "settle");
             choose = (fun ~edges:_ -> Machine_kernel.Selected 0) }
         in
         let outcome, c = Machine_kernel.attempt t ~state:0 ~oracle in
         (outcome, List.rev !consulted, c.Machine_kernel.children)
       in
       let ok = Machine_kernel.Settled_ok and no = Machine_kernel.Settled_refused and un = Machine_kernel.Settled_unknown in
       (* precondition false: the child is never asked *)
       (match run [ false ] [ ok ] with
        | Machine_kernel.Advanced 1, [ "pre"; "settle1" ], 1 -> ()
        | _ -> failwith "settlement skipped after a false precondition");
       (match run [ true ] [ no; ok ] with
        | Machine_kernel.Advanced 1, [ "pre"; "settle0"; "settle1" ], 2 -> ()
        | _ -> failwith "a refused child is not eligible but a sibling is");
       (match run [ true ] [ no; no ] with
        | Machine_kernel.Refused (Machine_kernel.Child_denied (0, _)), _, 2 -> ()
        | _ -> failwith "first refusal is reported");
       (match run [ true ] [ un; no ] with
        | Machine_kernel.Refused (Machine_kernel.Child_unknown (0, _)), _, 2 -> ()
        | _ -> failwith "Unknown is its own refusal");
       (match run [ true ] [ ok; ok ] with
        | Machine_kernel.Advanced 0, _, 2 -> ()
        | _ -> failwith "two eligible, chooser selects the first"));
  (* closed admission: every populated semantic field is refused, never dropped *)
  let with_transition extra =
    {|(actor gate (states a b) (initial a) (events (event a__b)) (transitions (transition (from a) (to b) (on a__b) |}
    ^ extra ^ {|)))|}
  in
  List.iter
    (fun extra ->
      refused Machine_kernel.ord_kind (with_transition extra) ("must refuse " ^ extra))
    [ {|(guard g)|}; {|(emits x)|};
      {|(effects e)|}; {|(input x)|} ];
  refused Machine_kernel.ord_ir (with_transition {|(precondition "a") (precondition "b")|})
    "duplicate precondition";
  let with_top extra =
    {|(actor gate (states a) (initial a) (events) |} ^ extra ^ {| (transitions))|}
  in
  List.iter
    (fun extra -> refused Machine_kernel.ord_kind (with_top extra) ("must refuse " ^ extra))
    [ {|(relations (relation r))|}; {|(input (symbol s))|};
      {|(unknown thing)|} ];
  refused Machine_kernel.ord_ir {|(actor gate (states a) (states a) (initial a) (events) (transitions))|}
    "duplicate top-level clause";
  refused Machine_kernel.ord_kind {|(domain gate (states a))|} "wrong head";
  require (admit ~entry:"other" ir = Error Machine_kernel.ord_entry) "entry must be the machine";
  refused Machine_kernel.ord_ir {|(actor gate (states a a) (initial a) (events) (transitions))|}
    "duplicate state";
  refused Machine_kernel.ord_ir {|(actor gate (states a) (initial z) (events) (transitions))|}
    "undeclared initial";
  refused Machine_kernel.ord_ir {|(actor gate (states) (initial a) (events) (transitions))|}
    "no states";
  (* parallel edges are distinct authored edges selected by index *)
  (match
     admit
       {|(actor gate (states a b) (initial a) (events (event e)) (rungs (rung a choose)) (transitions (transition (from a) (to b) (on e) (precondition "p")) (transition (from a) (to b) (on e))))|}
   with
   | Ok t ->
       let at ?choose answers = fst (attempt_with t ~state:0 ?choose answers) in
       require (at [ false ] = Machine_kernel.Advanced 1) "an unguarded parallel edge is the only eligible one";
       require (at ~choose:(Machine_kernel.Selected 0) [ true ] = Machine_kernel.Advanced 0) "chooser selects the first";
       require (at ~choose:(Machine_kernel.Selected 1) [ true ] = Machine_kernel.Advanced 1) "chooser selects the second";
       require (at ~choose:Machine_kernel.Declined [ true ] = Machine_kernel.Refused Machine_kernel.Choice_declined) "declined";
       require (at ~choose:(Machine_kernel.Selected 5) [ true ] = Machine_kernel.Refused (Machine_kernel.Choice_range (5, 2))) "out of range"
   | Error _ -> failwith "parallel edges refused");
  refused Machine_kernel.ord_ir
    {|(actor gate (states a) (initial a) (events) (rungs (rung a sideways)) (transitions))|}
    "unknown rung";
  refused Machine_kernel.ord_ir
    {|(actor gate (states a) (initial a) (events) (postconditions (postcondition (state z) ("x"))) (transitions))|}
    "postcondition for an undeclared state";
  (* guards and gates: Scry's proven DNF, evaluated inside the kernel over literal answers *)
  let gated =
    {|(actor g (states a b c) (initial a) (events (event a__b) (event a__c) (event b__c))
 (guards (guard ask) (guard human-ok) (guard pick))
 (criteria
  (gate human-ok (clause (tier bool) (pred human) (pred may approve)))
  (gate pick (clause (tier bool) (pred ready))
   (clause (tier bool) (pred agent) (not (pred distinct))))
  (gate ask (clause (tier mu) (pred claim x y) (pred approved))))
 (rungs (rung a choose) (rung b compelled)) (conditions (condition ready))
 (transitions (transition (from a) (to b) (on a__b) (when human-ok))
  (transition (from a) (to c) (on a__c) (when pick))
  (transition (from b) (to c) (on b__c) (when ask))))|}
  in
  (match admit ~entry:"g" gated with
   | Error o -> failwith (Printf.sprintf "gated machine refused %d" o)
   | Ok t ->
       let l = t.Machine_kernel.literals in
       require (Array.length l = 7) "seven distinct literals";
       require (l.(0).Machine_kernel.predicate = "human" && l.(1).Machine_kernel.predicate = "may"
                && l.(1).Machine_kernel.args = [ "approve" ]) "literals in first-use order";
       require (l.(5).Machine_kernel.tier = Machine_kernel.Tier_maybe && l.(6).Machine_kernel.tier = Machine_kernel.Tier_mu)
         "tiers are identity-bound";
       require (Array.length t.Machine_kernel.gates = 3
                && t.Machine_kernel.gates.(0).Machine_kernel.gname = "ask") "gates in guard order";
       let consult state answers =
         let remaining = ref answers and asked = ref [] in
         let oracle =
           { Machine_kernel.evaluate = (fun ~edge:_ ~post:_ ~digest:_ -> failwith "pre");
             literal = (fun ~digest ->
               let idx = ref (-1) in
               Array.iteri (fun i x -> if x.Machine_kernel.ldigest = digest then idx := i) l;
               asked := t.Machine_kernel.literals.(!idx).Machine_kernel.predicate :: !asked;
               match !remaining with a :: r -> remaining := r; a | [] -> failwith "unscripted literal");
             settle = (fun ~edge:_ ~digest:_ -> failwith "settle");
             choose = (fun ~edges:_ -> Machine_kernel.Selected 0) }
         in
         let outcome, c = Machine_kernel.attempt t ~state ~oracle in
         (outcome, List.rev !asked, c.Machine_kernel.evaluated)
       in
       (* human-ok needs human and may; pick needs ready, or agent and not distinct *)
       (match consult 0 [ true; true; false; false ] with
        | Machine_kernel.Advanced 0, [ "human"; "may"; "ready"; "agent" ], 4 -> ()
        | _ -> failwith "gate one true, gate two false by clause order");
       (match consult 0 [ false; true ] with
        | Machine_kernel.Advanced 1, [ "human"; "ready" ], 2 -> ()
        | _ -> failwith "a failed clause stops at its first false literal; a true clause stops the gate");
       (match consult 0 [ true; false; false; true; false ] with
        | Machine_kernel.Advanced 1, [ "human"; "may"; "ready"; "agent"; "distinct" ], 5 -> ()
        | _ -> failwith "negation: not distinct holds when distinct is false");
       (match consult 0 [ false; false; true; true ] with
        | Machine_kernel.Refused (Machine_kernel.Gate_denied (0, _)), [ "human"; "ready"; "agent"; "distinct" ], 4 -> ()
        | _ -> failwith "first denial is the gate of the first denied edge");
       (match consult 1 [ true; true ] with
        | Machine_kernel.Advanced 2, [ "claim"; "approved" ], 2 -> ()
        | _ -> failwith "maybe and mu literals are asked like any other");
       (* every question is asked once per attempt *)
       (match
          admit ~entry:"s"
            {|(actor s (states a b c) (initial a) (events (event ab) (event ac)) (guards (guard g1) (guard g2))
 (criteria (gate g1 (clause (tier bool) (pred human))) (gate g2 (clause (tier bool) (pred human) (pred agent))))
 (rungs (rung a choose))
 (transitions (transition (from a) (to b) (on ab) (when g1)) (transition (from a) (to c) (on ac) (when g2))))|}
        with
        | Error _ -> failwith "shared literal machine refused"
        | Ok t2 ->
            let asked = ref 0 in
            let oracle =
              { Machine_kernel.evaluate = (fun ~edge:_ ~post:_ ~digest:_ -> false);
                literal = (fun ~digest:_ -> incr asked; true);
                settle = (fun ~edge:_ ~digest:_ -> Machine_kernel.Settled_ok);
                choose = (fun ~edges:_ -> Machine_kernel.Selected 0) }
            in
            ignore (Machine_kernel.attempt t2 ~state:0 ~oracle);
            require (!asked = 2) "a literal shared by two gates is asked once");
       (* a guard with no criteria is always true; a gate with no clause is never true *)
       (match
          admit ~entry:"s"
            {|(actor s (states a b c) (initial a) (events (event ab) (event ac)) (guards (guard open) (guard shut))
 (criteria (gate shut)) (rungs (rung a choose))
 (transitions (transition (from a) (to b) (on ab) (when open)) (transition (from a) (to c) (on ac) (when shut))))|}
        with
        | Error _ -> failwith "open and shut guards refused"
        | Ok t3 ->
            let oracle =
              { Machine_kernel.evaluate = (fun ~edge:_ ~post:_ ~digest:_ -> false);
                literal = (fun ~digest:_ -> failwith "no literal here");
                settle = (fun ~edge:_ ~digest:_ -> Machine_kernel.Settled_ok);
                choose = (fun ~edges:_ -> Machine_kernel.Selected 0) }
            in
            require (fst (Machine_kernel.attempt t3 ~state:0 ~oracle) = Machine_kernel.Advanced 0)
              "an unconditioned guard is true and an empty gate is false");
       (* the gated object round trips and no single byte flip yields an equal object *)
       let obj = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table:t () in
       require
         (match Machine_kernel.inspect_object ~profile_digest:digest obj with
          | Ok (d, _) -> d = t | Error _ -> false)
         "gated object round trip";
       for offset = 0 to String.length obj - 1 do
         let m = Bytes.of_string obj in
         Bytes.set m offset (Char.chr (Char.code obj.[offset] lxor 0x01));
         match Machine_kernel.inspect_object ~profile_digest:digest (Bytes.to_string m) with
         | Error _ -> ()
         | Ok (d, sha) -> require (d <> t || sha <> source_sha) "gated mutation equal to original"
       done);
  (* effects: a closed table, an ordered list per edge; declared outputs, never performed *)
  let effectful =
    {|(actor gate (states a b c) (initial a) (events (event a__b) (event b__c) (event a__c))
 (rungs (rung a choose) (rung b compelled))
 (effects (effect read-notes (reads notes)) (effect write-log (writes log)))
 (transitions (transition (from a) (to b) (on a__b) (bears read-notes) (bears write-log))
  (transition (from b) (to c) (on b__c) (bears read-notes))
  (transition (from a) (to c) (on a__c))))|}
  in
  (match admit effectful with
   | Error o -> failwith (Printf.sprintf "effectful machine refused %d" o)
   | Ok t ->
       let e = t.Machine_kernel.edges in
       require (e.(0).Machine_kernel.bears = [ 0; 1 ] && e.(1).Machine_kernel.bears = [ 0 ] && e.(2).Machine_kernel.bears = [])
         "effects per edge in authored order";
       require (t.Machine_kernel.effects.(1).Machine_kernel.verb = "writes"
                && t.Machine_kernel.effects.(0).Machine_kernel.edigest <> t.Machine_kernel.effects.(1).Machine_kernel.edigest)
         "effect identities";
       (* the plan is deterministic, names the effects, and is sealed into the object *)
       let plan = Machine_kernel.plan_text t in
       require (plan = Machine_kernel.plan_text t) "plan is deterministic";
       let has needle =
         let n = String.length needle in
         let rec go i = i + n <= String.length plan && (String.sub plan i n = needle || go (i + 1)) in
         go 0
       in
       require (has "bears read-notes" && has "bears write-log" && has "choose a among 0,2") "plan names effects and chooser sets";
       require (has "effects-per-step=2") "certificate bounds effects per step";
       let obj = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table:t () in
       require
         (match Machine_kernel.inspect_object ~profile_digest:digest obj with Ok (d, _) -> d = t | Error _ -> false)
         "effectful object round trip";
       (* a plan seal that disagrees with the table is refused even when everything else is consistent *)
       let forged = Machine_kernel.encode_object ~seal:(Weave_core.digest "other plan") ~profile_digest:digest ~source_sha ~table:t () in
       require
         (match Machine_kernel.inspect_object ~profile_digest:digest forged with Error _ -> true | Ok _ -> false)
         "a forged plan seal is refused";
       for offset = 0 to String.length obj - 1 do
         let m = Bytes.of_string obj in
         Bytes.set m offset (Char.chr (Char.code obj.[offset] lxor 0x01));
         match Machine_kernel.inspect_object ~profile_digest:digest (Bytes.to_string m) with
         | Error _ -> ()
         | Ok (d, sha) -> require (d <> t || sha <> source_sha) "effectful mutation equal to original"
       done);
  refused Machine_kernel.ord_ir {|(actor gate (states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (transitions (transition (from a) (to b) (on e) (bears nope))))|} "bears an undeclared effect";
  refused Machine_kernel.ord_kind {|(actor gate (states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (effects (effect x (frob d))) (transitions (transition (from a) (to b) (on e))))|} "verb outside the lattice";
  refused Machine_kernel.ord_ir {|(actor gate (states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (effects (effect x (reads d)) (effect x (writes d))) (transitions (transition (from a) (to b) (on e))))|} "duplicate effect name";
  refused Machine_kernel.ord_ir {|(actor gate (states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (effects (effect x (reads d))) (transitions (transition (from a) (to b) (on e) (bears x) (bears x))))|} "an effect borne twice by one edge";
  refused Machine_kernel.ord_kind {|(actor gate (states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (permits read) (transitions (transition (from a) (to b) (on e))))|} "permits is not an IR field: Scry discharges it";
  (let many n =
     let names = List.init n (fun i -> Printf.sprintf "x%d" i) in
     Printf.sprintf "(actor gate (states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (effects %s) (transitions (transition (from a) (to b) (on e) %s)))"
       (String.concat " " (List.map (fun n -> Printf.sprintf "(effect %s (reads d))" n) names))
       (String.concat " " (List.map (fun n -> Printf.sprintf "(bears %s)" n) names))
   in
   refused Machine_kernel.ord_bound (many 9) "more than eight effects on one edge");
  (* the certificate of the gated machine: worst case of one attempt, by the law's own order *)
  (match admit ~entry:"g" gated with
   | Error _ -> failwith "gated"
   | Ok t ->
       let c = Machine_kernel.certificate t in
       require (c.Machine_kernel.c_max_exchanges = 6 && c.Machine_kernel.c_max_answer_bytes = 7
                && c.Machine_kernel.c_max_work = 13 && c.Machine_kernel.c_max_out_edges = 2)
         "certificate bounds of the gated machine");
  (* refused guard shapes: closed vocabulary, arity, declared tier, declared guard, bounds *)
  let guarded body crit =
    Printf.sprintf "(actor gate (states a b) (initial a) (events (event e)) (guards (guard g)) (criteria %s) (rungs (rung a compelled)) %s (transitions (transition (from a) (to b) (on e) (when g))))" crit body
  in
  refused Machine_kernel.ord_kind (guarded "" "(gate g (clause (tier bool) (pred owner)))") "relation or unknown predicate";
  refused Machine_kernel.ord_ir (guarded "" "(gate g (clause (tier bool) (pred may)))") "wrong arity";
  refused Machine_kernel.ord_ir (guarded "" "(gate g (clause (tier bool) (pred approved)))") "wrong declared tier";
  refused Machine_kernel.ord_ir (guarded "" "(gate g (clause (tier mu) (pred human)))") "tier above its literals";
  refused Machine_kernel.ord_ir {|(actor gate (states a b) (initial a) (events (event e)) (rungs (rung a compelled)) (transitions (transition (from a) (to b) (on e) (when nope))))|} "when on an undeclared guard";
  refused Machine_kernel.ord_ir (guarded "" "(gate other (clause (tier bool) (pred human)))") "criteria for an undeclared guard";
  refused Machine_kernel.ord_bound
    (guarded "" ("(gate g " ^ String.concat " " (List.init 9 (fun i -> Printf.sprintf "(clause (tier bool) (pred may a%d))" i)) ^ ")"))
    "more than eight clauses";
  refused Machine_kernel.ord_bound
    (guarded "" ("(gate g (clause (tier bool) " ^ String.concat " " (List.init 9 (fun _ -> "(pred human)")) ^ "))"))
    "more than eight literals in a clause";
  (let gate name base =
     Printf.sprintf "(gate %s %s)" name
       (String.concat " " (List.init 8 (fun i -> Printf.sprintf "(clause (tier bool) %s)"
          (String.concat " " (List.init 8 (fun j -> Printf.sprintf "(pred may x%d_%d_%d)" base i j))))))
   in
   refused Machine_kernel.ord_bound
     (Printf.sprintf "(actor gate (states a b) (initial a) (events (event e)) (guards (guard g) (guard h)) (criteria %s %s) (rungs (rung a compelled)) (transitions (transition (from a) (to b) (on e) (when g))))" (gate "g" 0) (gate "h" 1))
     "more than 64 distinct literals");
  (* bounds *)
  let many n =
    let names = List.init n (fun i -> Printf.sprintf "s%d" i) in
    Printf.sprintf "(actor gate (states %s) (initial s0) (events) (transitions))"
      (String.concat " " names)
  in
  require (admit (many 4095) <> Error Machine_kernel.ord_bound) "4095 states fit";
  refused Machine_kernel.ord_bound (many 4096) "4096 states exceed";
  (* agreement with rust-machine-v1 when both obligations are true *)
  let plain =
    {|(actor gate (states a b c) (initial a)
 (events (event a__b) (event b__c) (event c__a))
 (rungs (rung a compelled) (rung b compelled) (rung c compelled))
 (transitions
  (transition (from a) (to b) (on a__b))
  (transition (from b) (to c) (on b__c))
  (transition (from c) (to a) (on c__a))))
|}
  in
  let table = match admit plain with Ok t -> t | Error _ -> failwith "admit plain" in
  (match Rust_machine_projection.project ~ir:(canonical plain) with
  | Error _ -> failwith "rust projection"
  | Ok projection ->
      let text = projection.Rust_machine_projection.module_bytes in
      (* the rust projection names variants in PascalCase; compare by destination *)
      Array.iter
        (fun (e : Machine_kernel.edge) ->
          let variant name =
            String.concat ""
              (List.map String.capitalize_ascii
                 (String.split_on_char '_' (String.map (fun c -> if c = '-' then '_' else c) name)))
          in
          let line =
            Printf.sprintf "(State::%s, Event::%s) => Some(State::%s),"
              (variant table.Machine_kernel.states.(e.Machine_kernel.source))
              (variant table.Machine_kernel.events.(e.Machine_kernel.event))
              (variant table.Machine_kernel.states.(e.Machine_kernel.destination))
          in
          require (contains text line) ("rust agrees: " ^ line);
          require
            (let index = let rec find i = if table.Machine_kernel.edges.(i) == e then i else find (i + 1) in find 0 in
             fst (attempt_with table ~state:e.Machine_kernel.source []) = Machine_kernel.Advanced index)
            "kernel advances like rust")
        table.Machine_kernel.edges);
  print_endline "PASS machine-kernel-v1 kernel, admission, object, and rust agreement"
