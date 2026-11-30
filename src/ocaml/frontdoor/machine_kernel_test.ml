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
  require (reply 0 "\001" = "0200") "missing answer";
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
  let bytes = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table in
  require (bytes = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table)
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
       let obj = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table:t in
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
       let obj = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table:t in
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
    [ {|(guard g)|}; {|(when "x")|}; {|(bears e)|}; {|(emits x)|};
      {|(effects e)|}; {|(input x)|} ];
  refused Machine_kernel.ord_ir (with_transition {|(precondition "a") (precondition "b")|})
    "duplicate precondition";
  let with_top extra =
    {|(actor gate (states a) (initial a) (events) |} ^ extra ^ {| (transitions))|}
  in
  List.iter
    (fun extra -> refused Machine_kernel.ord_kind (with_top extra) ("must refuse " ^ extra))
    [ {|(guards (guard g))|}; {|(effects (effect e))|}; {|(relations (relation r))|};
      {|(conditions (condition c))|}; {|(input (symbol s))|}; {|(criteria (criterion c))|};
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
