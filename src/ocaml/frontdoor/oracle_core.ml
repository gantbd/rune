module Sexp = Sexplib0.Sexp

let authority_source = {|(grounding rune-oracle-core-v6
  (rosetta
    (intent "ground humans and agents in Rune's canonical file lifecycle and honest current boundary")
    (values exact-authority shared-kernels durable-checkpoints boundedness epistemic-honesty)
    (outcomes "source typed IR and neutral object names are predictable" "composition never duplicates phase semantics" "unavailable final Engrave refuses after useful intermediates settle")
    (who "Rune users agents language owners independent reviewers and human sponsors")
    (what "Rune Oracle file lifecycle doctrine version six")
    (when "before Scry Weave Invoke or Engrave")
    (where "canonical rune oracle grounding boundary")
    (why "a convenient facade must preserve phase laws and state current capability honestly")
    (how "bind rune-composition-facade-v1 source f2053d5a80826dc51cb42792de5ff95963147d0707cb4120166d9d104a0fd5ed and IR beb7bbc456a652dd922f0311f74ede8425719658baae4aa486099a47ccf4bf2a plus v2 source 4ed8f04e6e9392ab73259484965b9d2a1e4186f527c478ccc4bb27ed0721d5ef and IR 9feefca05a81510b49939addac43e6006fa67d66e3349431243e5d65851b0836")
    (extent "DEV file composition doctrine only; no object Invoke backend native production or self-hosting claim")
    (examples "rune scry program.rune" "rune weave --profile byte-chunk-materialize-v4 --entry literal_one program.rune" "rune engrave program.rune.obj"))
  (surface activated
    (entry authority guidance "L01 Oracle version six is this exact ordered Scry-valid packet plus the bound composition DESIGN identity; prompts paths and host code are not semantic authority")
    (entry program guidance "L02 one RuneProgram source is Scry-validated into canonical typed IR and Weave-crystallized into a language-and-profile-typed NeutralFabricObject; tests and production are roles rather than semantic tiers")
    (entry scry guidance "L03 Scry alone parses validates types and canonicalizes source; public file custody derives SOURCE.rune.ir by default or explicit .rune.ir and exact reuse requires recomputed byte equality; Scry never emits neutral fabric or executes")
    (entry weave guidance "L04 Weave alone validates canonical typed IR plus explicit profile and entry and emits RUNEFAB1 with unchanged RUNEWR01; source convenience first calls Scry once and passes exact IR to the same strict Weave kernel; profile and entry are never inferred")
    (entry naming guidance "L05 exact longest suffix selects kind without content sniffing: .rune source .rune.ir typed IR and .rune.obj neutral object; x.rune becomes x.rune.ir then x.rune.obj and explicit -o changes only the current final phase output")
    (entry custody guidance "L06 absent outputs publish atomically without replacement; existing outputs are independently recomputed or validated and only exact bytes reuse; conflict refuses without overwrite; completed IR and object checkpoints survive downstream refusal and paths never enter semantic identity")
    (entry engrave guidance "L07 canonical rune engrave requires explicit profile and entry for source or typed IR input while a neutral object is self-bound; it creates or validates missing canonical intermediates then refuses MissingObjectEngraveImplementation with zero final artifact; Smith projections and native candidates are not canonical final artifacts")
    (entry invoke guidance "L08 general object Invoke is not operational; existing finite admitted Invoke slices remain separate and cannot be misrepresented as the complete neutral-object runtime")
    (entry boolean guidance "L09 Boolean law requires total bounded deterministic complete-input behavior exact first refusal zero partial phase output checked arithmetic and no normalization repair fallback content inference profile inference or duplicated kernel")
    (entry epistemic guidance "L10 Maybe may investigate and propose but cannot choose a Boolean decode; Mu is explicit human authorization and cannot change bytes bounds or capability facts; Holofractal preservation means finite obligations survive each admitted phase and does not claim unbounded recursion")
    (entry safe-use guidance "L11 bind this Oracle identity then supply exact profile and entry for every source or typed IR Weave and Engrave route; use object Engrave only with the expectation of terminal refusal; retain durable checkpoints inspect exact diagnostics and stop on suffix conflict identity mismatch bound refusal or missing capability")
    (entry maturity guidance "L12 current DEV availability is canonical Scry file custody and BCM4 source-or-IR composition to exact .rune.obj; general object Invoke object Engrave native final executable VM backend breadth production release and self-hosting remain unavailable or Deferred and must never be simulated"))
  (concern rune-safe-use)
  (foundations
    (citation "rune-composition-facade-v1" (rationale "owns public grammar filenames reuse atomicity and terminal refusal"))
    (citation "rune-weave-lifecycle-v1" (rationale "owns neutral object and strict phase semantics")))
  (standards
    (citation "Rune Boolean rail" (rationale "requires total bounded deterministic refusal-complete behavior"))
    (citation "Holofractal semantic preservation" (rationale "forbids weaker authoritative projection across admitted boundaries"))))
|}

let authority_digest =
  "c66f1b69282b0676b6d34d7fee9dcfc7c0c1d6f81acde2b9f3c76882de4f72a8"

let tool_authority = "b3a6d5b63a762f545a5b70731b14f26b0b8df7ec"

let scry_source_digest =
  "cb4b508bc474fa28f508b0682723fee62be28a0e1a1a14a643515d0408dede19"

let expected_fact_ids =
  [| "authority"; "program"; "scry"; "weave"; "naming"; "custody";
     "engrave"; "invoke"; "boolean"; "epistemic"; "safe-use"; "maturity" |]

let help_view =
  String.concat "\n"
    [ "usage:";
      "  rune oracle";
      "  rune oracle core";
      "  rune oracle --format rune";
      "  rune oracle core --format rune";
      "  rune oracle --help";
      "";
      "The default view is approachable human text.";
      "--format rune returns the exact canonical Rune grounding source.";
      "core is the only admitted selector; no topic or arbitrary fact query exists.";
      "Unsupported selectors, formats, duplicates, reordering, and trailing arguments refuse.";
      "" ]

let refuse code orientation =
  prerr_endline (Printf.sprintf "rune: oracle: %s: %s" code orientation);
  exit 2

let digest bytes =
  Finite_input_sha256.hex (Finite_input_sha256.digest bytes)

let valid_utf8 bytes =
  let length = String.length bytes in
  let byte index = Char.code bytes.[index] in
  let continuation value = value land 0xc0 = 0x80 in
  let rec loop index =
    if index = length then true
    else
      let first = byte index in
      if first <= 0x7f then loop (index + 1)
      else if first >= 0xc2 && first <= 0xdf && index + 1 < length
              && continuation (byte (index + 1)) then
        loop (index + 2)
      else if first = 0xe0 && index + 2 < length
              && byte (index + 1) >= 0xa0 && byte (index + 1) <= 0xbf
              && continuation (byte (index + 2)) then
        loop (index + 3)
      else if first >= 0xe1 && first <= 0xec && index + 2 < length
              && continuation (byte (index + 1))
              && continuation (byte (index + 2)) then
        loop (index + 3)
      else if first = 0xed && index + 2 < length
              && byte (index + 1) >= 0x80 && byte (index + 1) <= 0x9f
              && continuation (byte (index + 2)) then
        loop (index + 3)
      else if first >= 0xee && first <= 0xef && index + 2 < length
              && continuation (byte (index + 1))
              && continuation (byte (index + 2)) then
        loop (index + 3)
      else if first = 0xf0 && index + 3 < length
              && byte (index + 1) >= 0x90 && byte (index + 1) <= 0xbf
              && continuation (byte (index + 2))
              && continuation (byte (index + 3)) then
        loop (index + 4)
      else if first >= 0xf1 && first <= 0xf3 && index + 3 < length
              && continuation (byte (index + 1))
              && continuation (byte (index + 2))
              && continuation (byte (index + 3)) then
        loop (index + 4)
      else if first = 0xf4 && index + 3 < length
              && byte (index + 1) >= 0x80 && byte (index + 1) <= 0x8f
              && continuation (byte (index + 2))
              && continuation (byte (index + 3)) then
        loop (index + 4)
      else false
  in
  loop 0

let raw_argv_measure arguments =
  let rec scan measure descriptors = function
    | _ when measure = 33 || descriptors = 32 -> 33
    | [] -> measure
    | token :: rest ->
        let token_measure = min (String.length token) 33 in
        let next = min 33 (measure + 1 + token_measure) in
        if next = 33 then 33 else scan next (descriptors + 1) rest
  in
  scan 1 0 arguments

let frame_length arguments =
  let measure = raw_argv_measure arguments in
  if measure = 33 then
    refuse "InvocationMalformed" "reduce-command-bytes";
  if not (List.for_all valid_utf8 arguments) then
    refuse "InvocationMalformed" "use-valid-utf8";
  measure

let select_format = function
  | [] | [ "core" ] -> `Human
  | [ "--format"; "rune" ] | [ "core"; "--format"; "rune" ] -> `Rune
  | _ -> refuse "UnsupportedFormat" "use-rune-oracle-or-format-rune"

let parse_facts () =
  match Parsexp.Single.parse_string authority_source with
  | Error _ -> None
  | Ok
      (Sexp.List
         (Sexp.Atom "grounding" :: Sexp.Atom "rune-oracle-core-v6" :: clauses)) ->
      let surfaces =
        List.filter_map
          (function
            | Sexp.List
                (Sexp.Atom "surface" :: Sexp.Atom "activated" :: entries) ->
                Some entries
            | _ -> None)
          clauses
      in
      (match surfaces with
       | [ entries ] when List.length entries = Array.length expected_fact_ids ->
           let rec collect index acc = function
             | [] -> Some (List.rev acc)
             | Sexp.List
                 [ Sexp.Atom "entry"; Sexp.Atom id; Sexp.Atom _;
                   Sexp.Atom text ] :: rest
               when index < Array.length expected_fact_ids
                    && String.equal id expected_fact_ids.(index)
                    && String.length text >= 3
                    && String.equal (String.sub text 0 3)
                         (Printf.sprintf "L%02d" (index + 1)) ->
                 collect (index + 1) (text :: acc) rest
             | _ -> None
           in
           collect 0 [] entries
       | _ -> None)
  | Ok _ -> None

let human_view facts =
  String.concat "\n"
    ([ "Rune Oracle Core v6";
       "Authority source sha256: " ^ authority_digest;
       "Tool authority: " ^ tool_authority;
       "" ]
     @ facts)
  ^ "\n"

let checked_sum values code orientation =
  List.fold_left
    (fun total value ->
      if value < 0 || total > max_int - value then refuse code orientation;
      total + value)
    0 values

let success_receipt selected_format output_length work_used peak_memory_used =
  let format =
    match selected_format with
    | `Human -> "human"
    | `Rune -> "rune"
  in
  Printf.sprintf
    "rune-oracle-receipt-v6|6|%s|%s|%s|12|%s|%d|%d|%d|success\n"
    authority_digest tool_authority scry_source_digest format output_length
    work_used peak_memory_used

let run arguments =
  if arguments = [ "--help" ] then (
    output_string stdout help_view;
    flush stdout;
    exit 0);
  let command_frame_length = frame_length arguments in
  let selected_format = select_format arguments in
  if not (String.equal (digest authority_source) authority_digest) then
    refuse "AuthorityMismatch" "rebuild-from-bound-source";
  let facts =
    match parse_facts () with
    | Some facts -> facts
    | None -> refuse "SourceInvalid" "scry-bound-source"
  in
  let source_length = String.length authority_source in
  if source_length > 32768 then
    refuse "SourceOverbound" "reduce-authority-source";
  let view =
    match selected_format with
    | `Human -> human_view facts
    | `Rune -> authority_source
  in
  let view_length = String.length view in
  let work_used =
    checked_sum [ command_frame_length; source_length; view_length; 16 ]
      "WorkExceeded" "reduce-command-or-source"
  in
  let peak_memory_used =
    checked_sum [ command_frame_length; source_length; view_length; 4096 ]
      "MemoryExceeded" "reduce-live-bytes"
  in
  if view_length > 32768 then refuse "ViewOverbound" "reduce-view";
  (match selected_format with
   | `Rune when not (String.equal (digest view) authority_digest) ->
       refuse "DigestMismatch" "rebuild-and-verify"
   | `Human | `Rune -> ());
  let receipt =
    success_receipt selected_format view_length work_used peak_memory_used
  in
  if String.length receipt > 512 then
    refuse "MemoryExceeded" "reduce-live-bytes";
  output_string stdout view;
  output_string stderr receipt;
  flush stdout;
  flush stderr;
  ()
