module Sexp = Sexplib0.Sexp

let authority_source = {|(grounding rune-oracle-core-v4
  (rosetta
    (intent "provide the smallest deterministic grounding needed to use the current Rune tool correctly without repository or external-corpus inspection")
    (values exact-authority semantic-preservation boundedness epistemic-honesty actionable-refusal)
    (outcomes "a human or agent can identify Rune's current surfaces and limits" "the safe workflow and escalation boundary are explicit" "unavailable broader capability is Deferred rather than inferred")
    (who "Rune user Rune tool owner independent reviewer and accountable human sponsor")
    (what "Rune Oracle core grounding version four")
    (when "before invoking or engraving a Rune program")
    (where "the canonical rune oracle interface")
    (why "safe use requires one small authoritative packet rather than host-code or repository spelunking")
    (how "Scry this exact source preserve the twelve ordered facts and bind its SHA-256 in the rendered receipt")
    (extent "core grounding only; no arbitrary query corpus historical catalog external integration proof of full lattice or category BCM projection or self-hosting claim")
    (examples "rune oracle" "rune oracle --format rune"))
  (surface activated
    (entry authority guidance "C01 Rune Oracle Core is version 4; the authority is these exact Scry-valid source bytes, their SHA-256, and Rune tool authority commit b3a6d5b63a762f545a5b70731b14f26b0b8df7ec; a path or branch name alone is not authority")
    (entry surfaces guidance "C02 The canonical public tool is rune: bare rune and rune help discover oracle, scry, invoke, and engrave; Scry is current; Oracle Core is current only when this exact authority identity is served and independently qualified; Invoke is current only for named admitted finite-input-v1 Actor-profile-v1 and BCM4 slices; Engrave is current only for named admitted targets; operating Oracle Core neither implements nor authorizes general Invoke or Engrave, and both general runtimes remain absent")
    (entry rune-program guidance "C03 RuneProgram is one exact Rune source, its canonical Scry IR identity, its admitted profile, and explicit input; DESIGN TEST fixture and production are roles, not distinct semantic program types")
    (entry equivalence guidance "C04 The normative preservation law is Invoke(P,x) equals Invoke(Engrave_T(P),x) for every admitted P x and target T across outcome or typed refusal, public bytes, semantic evidence, resource usage, bounds, provenance, and zero-partial-output; current limited slices do not prove the general law operational")
    (entry boolean guidance "C05 Bool owns total bounded deterministic inference-free validation and execution under one admitted profile; unknown missing ambiguous unsupported or overbound input returns a typed refusal and never a guessed value")
    (entry maybe guidance "C06 Maybe owns explicit judgment observation and uncertainty data; it may propose or characterize but cannot silently become Boolean truth or repair a Boolean refusal")
    (entry mu guidance "C07 Mu is an explicit human authorization at a named gate; it may choose policy authority or residual risk but cannot change a digest equality validation result or Boolean fact and is never inferred from signer actor delegation correlation or development mode")
    (entry holofractal guidance "C08 Holofractal preservation means finite per-scale equality of named semantic obligations across Source canonical IR Artifact and invocation boundaries; it does not prove unbounded recursion universal self-similarity full lattice or categorical completeness")
    (entry workflow guidance "C09 Safe workflow: bind this Oracle source identity; Scry the complete Rune source; Invoke directly only when its profile is available; Engrave only to an available named target; invoke the validated artifact; compare complete receipts; on any mismatch or unavailable capability stop without normalization fallback repair retry or weaker projection")
    (entry andon hazard "C10 Rune owns typed HOLD refusal semantic evidence and actionable orientation; an authority bounds identity completeness or equivalence mismatch pulls ANDON and stops Boolean work; Maybe may investigate and Mu may decide a named gate, while external systems may route or retain the immutable reference but never redefine it")
    (entry bounds hazard "C11 RawArgvScanV4 observes host argv token count and raw token byte lengths without copying token bytes; raw_argv_measure starts at one and folds tokens in order as min(33,current+one+min(raw_token_byte_length,33)) with checked U64 addition, stopping when it reaches 33, so at most 32 token descriptors contribute and no unbounded sum exists; if raw_argv_measure is 33 then InvocationMalformed Overbound owns the first refusal before UTF8 validation or frame construction; when raw_argv_measure is at most 32 every raw token byte is examined once for UTF8 and invalid UTF8 returns InvocationMalformed InvalidUtf8; only after both checks pass ArgvFrameV4 exists as U8 token_count then for each token U8 UTF8_byte_length followed by exact UTF8 bytes and its length equals raw_argv_measure; accepted frames are 00, 01 04 core, 02 08 --format 04 rune, or 03 04 core 08 --format 04 rune; malformed evidence command_scanned is exactly raw_argv_measure, work_used is raw_argv_measure plus one, and peak_memory_used is raw_argv_measure with maximum 33; authority source and either rendered view are each at most 32768 bytes; accepted success work is frame length plus source bytes plus selected view bytes plus 16 fixed phases and peak semantic memory is frame length plus source plus selected view plus 4096 receipt bytes; remaining refusal precedence is UnsupportedFormat, AuthorityMismatch, SourceInvalid, SourceOverbound, WorkExceeded, MemoryExceeded, ViewOverbound, DigestMismatch; every refusal emits zero standard-output bytes")
    (entry provenance reference "C12 Every success keeps the selected view alone on stdout and emits exactly one OracleCoreReceiptV4 frame on stderr after settlement: ASCII rune-oracle-receipt-v4 then vertical-bar-delimited fields version, authority_source_sha256, tool_authority_commit, scry_source_sha256, fact_count, format, output_byte_length, work_used, peak_memory_used, result and one final LF; exact values use version 4, 64 lowercase hex, 40 lowercase hex, 64 lowercase hex, decimal 12, atom human or rune, minimal unsigned decimal numbers, and atom success; source identity proves bytes not truth or human approval; the current host bootstrap is a pre-existing transparent exception that may only embed and render exact Rune authority and retires when an admitted Rune-produced Oracle artifact reproduces both views refusals and receipts exactly; Rune-only DESIGN and TEST remain canonical and any future host authoring requires explicit Mu; general query topics arbitrary facts external grounding full algebra proofs self-hosting and broader runtime support are Deferred and must not be silently omitted inferred or advertised"))
  (concern rune-safe-use)
  (foundations
    (citation "Rune README canonical interface and language authority" (rationale "states the current public surfaces and honest limited Invoke boundary"))
    (citation "Rune language surface" (rationale "defines Scry as the executable grammar authority")))
  (standards
    (citation "Rune Boolean rail" (rationale "requires total bounded deterministic refusal-complete behavior"))
    (citation "Holofractal semantic preservation" (rationale "requires no weaker authoritative projection across admitted boundaries"))))
|}

let authority_digest =
  "27732528b122b5b26702eb74838e6f6aeb3f208aadd05917fe90c0244cb7c28d"

let tool_authority = "b3a6d5b63a762f545a5b70731b14f26b0b8df7ec"

let scry_source_digest =
  "cb4b508bc474fa28f508b0682723fee62be28a0e1a1a14a643515d0408dede19"

let expected_fact_ids =
  [| "authority"; "surfaces"; "rune-program"; "equivalence"; "boolean"; "maybe";
     "mu"; "holofractal"; "workflow"; "andon"; "bounds"; "provenance" |]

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
         (Sexp.Atom "grounding" :: Sexp.Atom "rune-oracle-core-v4" :: clauses)) ->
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
                         (Printf.sprintf "C%02d" (index + 1)) ->
                 collect (index + 1) (text :: acc) rest
             | _ -> None
           in
           collect 0 [] entries
       | _ -> None)
  | Ok _ -> None

let human_view facts =
  String.concat "\n"
    ([ "Rune Oracle Core v4";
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
    "rune-oracle-receipt-v4|4|%s|%s|%s|12|%s|%d|%d|%d|success\n"
    authority_digest tool_authority scry_source_digest format output_length
    work_used peak_memory_used

let run arguments =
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
