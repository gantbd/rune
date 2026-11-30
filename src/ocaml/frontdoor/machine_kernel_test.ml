let require condition message = if not condition then failwith message

let ir =
  {|(actor gate (states a b c) (initial a)
 (events (event a__b) (event b__c) (event c__a))
 (rungs (rung a compelled) (rung b choose))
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
  let step state edge pre post = Machine_kernel.step table ~state ~edge ~pre ~post in
  (* decision order *)
  require (step 9 0 true true = Error Machine_kernel.Invalid_state) "invalid state first";
  require (step (-1) 0 true true = Error Machine_kernel.Invalid_state) "negative state";
  require (step 0 9 true true = Error Machine_kernel.Invalid_edge) "invalid edge second";
  require (step 1 0 true true = Error Machine_kernel.Edge_not_from_state) "edge from state";
  require (step 0 0 false false = Error Machine_kernel.Precondition_false) "pre before post";
  require (step 0 0 true false = Error Machine_kernel.Postcondition_false) "post false";
  require (step 0 0 true true = Ok 1) "both true advances";
  (* absent obligations are vacuously true and their input is ignored *)
  require (step 1 1 false false = Ok 2) "absent obligations ignore inputs";
  require (step 2 2 false false = Ok 0) "absent post on a";
  (* a state with an empty outcome list carries no postcondition *)
  require (table.Machine_kernel.posts.(0) = None && table.Machine_kernel.posts.(2) = None)
    "empty outcomes are no obligation";
  require (table.Machine_kernel.posts.(1) <> None) "outcomes are an obligation";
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
  require (contains bytes (Machine_kernel.obligation_digest [ "a is ready" ])) "pre digest bound";
  require (contains bytes (Machine_kernel.obligation_digest [ "b holds" ])) "post digest bound";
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
  (let pascal = {|(actor RuneGate_V1 (states Open-1 b) (initial Open-1) (events (event Open-1__b)) (transitions (transition (from Open-1) (to b) (on Open-1__b))))|} in
   match Machine_kernel.admit ~entry:"RuneGate_V1" (canonical pascal) with
   | exception Machine_kernel.Refuse _ -> failwith "mixed-case machine refused"
   | t ->
       let obj = Machine_kernel.encode_object ~profile_digest:digest ~source_sha ~table:t in
       require
         (match Machine_kernel.inspect_object ~profile_digest:digest obj with
          | Ok (decoded, _) -> decoded = t | Error _ -> false)
         "mixed-case round trip");
  (* closed admission: every populated semantic field is refused, never dropped *)
  let with_transition extra =
    {|(actor gate (states a b) (initial a) (events (event a__b)) (transitions (transition (from a) (to b) (on a__b) |}
    ^ extra ^ {|)))|}
  in
  List.iter
    (fun extra ->
      refused Machine_kernel.ord_kind (with_transition extra) ("must refuse " ^ extra))
    [ {|(guard g)|}; {|(when "x")|}; {|(invoke child)|}; {|(bears e)|}; {|(emits x)|};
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
       {|(actor gate (states a b) (initial a) (events (event e)) (transitions (transition (from a) (to b) (on e) (precondition "p")) (transition (from a) (to b) (on e))))|}
   with
   | Ok t ->
       let st edge pre = Machine_kernel.step t ~state:0 ~edge ~pre ~post:true in
       require (st 0 false = Error Machine_kernel.Precondition_false) "guarded parallel edge";
       require (st 1 false = Ok 1) "unguarded parallel edge";
       require (st 0 true = Ok 1) "parallel edge advances"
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
            (Machine_kernel.step table ~state:e.Machine_kernel.source
               ~edge:(let rec find i = if table.Machine_kernel.edges.(i) == e then i else find (i + 1) in find 0)
               ~pre:true ~post:true
             = Ok e.Machine_kernel.destination)
            "kernel advances like rust")
        table.Machine_kernel.edges);
  print_endline "PASS machine-kernel-v1 kernel, admission, object, and rust agreement"
