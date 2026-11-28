type kind = Source | Typed_ir | Neutral_object

type result = { status : int; stdout_bytes : string; stderr_bytes : string }
exception Stop of result

let stop ?(stdout_bytes = "") ?(stderr_bytes = "") status =
  raise (Stop { status; stdout_bytes; stderr_bytes })

let error phase code orientation =
  stop ~stderr_bytes:(Printf.sprintf "rune: %s: %s: %s\n" phase code orientation) 2

let ends_with text suffix =
  let text_length = String.length text and suffix_length = String.length suffix in
  text_length >= suffix_length
  && String.sub text (text_length - suffix_length) suffix_length = suffix

let classify path =
  if ends_with path ".rune.ir" then Some Typed_ir
  else if ends_with path ".rune.obj" then Some Neutral_object
  else if ends_with path ".rune" then Some Source
  else None

let require_regular phase path =
  try
    let stat = Unix.lstat path in
    if stat.Unix.st_kind <> Unix.S_REG then
      error phase "InputUnavailableOrBound" "use-regular-nonsymlink-input"
  with Unix.Unix_error _ ->
    error phase "InputUnavailableOrBound" "provide-readable-input"

let read phase ?maximum path =
  require_regular phase path;
  match Weave_core.read_file ?maximum path with
  | Ok bytes -> bytes
  | Error `Bound -> error phase "InputUnavailableOrBound" "reduce-input-bytes"
  | exception _ -> error phase "InputUnavailableOrBound" "provide-readable-input"

let publish_or_reuse phase ~maximum path bytes =
  try Custody.publish_or_reuse path bytes maximum
  with Failure message ->
    if String.equal message "destination-conflict" then
      error phase "OutputConflict" "destination-differs"
    else if String.equal message "destination-bound" then
      error phase "OutputConflict" "destination-exceeds-artifact-bound"
    else if String.equal message "destination-kind" then
      error phase "OutputConflict" "destination-must-be-regular-nonsymlink"
    else error phase "CustodyFailure" "atomic-publication-failed"

let run_process executable arguments =
  let out_fd = Custody.anonymous_temp () in
  let err_fd = Custody.anonymous_temp () in
  let cleanup () =
    (try Unix.close out_fd with _ -> ());
    (try Unix.close err_fd with _ -> ())
  in
  let read_capture fd maximum =
    let before = Unix.fstat fd in
    if before.Unix.st_kind <> Unix.S_REG || before.Unix.st_size > maximum then
      error "scry" "PhaseRefused" "bounded-child-capture-required";
    ignore (Unix.lseek fd 0 Unix.SEEK_SET);
    let bytes = Bytes.create before.Unix.st_size in
    let rec read_all offset =
      if offset = Bytes.length bytes then ()
      else
        let count = Unix.read fd bytes offset (Bytes.length bytes - offset) in
        if count = 0 then error "scry" "PhaseRefused" "complete-child-capture-required"
        else read_all (offset + count)
    in
    read_all 0;
    let after = Unix.fstat fd in
    if before.Unix.st_dev <> after.Unix.st_dev
       || before.Unix.st_ino <> after.Unix.st_ino
       || before.Unix.st_size <> after.Unix.st_size
    then error "scry" "PhaseRefused" "stable-child-capture-required";
    Bytes.unsafe_to_string bytes
  in
  Fun.protect ~finally:cleanup (fun () ->
      let pid =
        try Unix.create_process executable (Array.of_list ("scry" :: arguments))
              Unix.stdin out_fd err_fd
        with _ -> error "scry" "PhaseRefused" "qualified-scry-unavailable"
      in
      let _, process_status = Unix.waitpid [] pid in
      let stdout_bytes = read_capture out_fd 131_072 in
      let stderr_bytes = read_capture err_fd 65_536 in
      let status =
        match process_status with
        | Unix.WEXITED value -> value
        | Unix.WSIGNALED _ | Unix.WSTOPPED _ -> 2
      in
      { status; stdout_bytes; stderr_bytes })

let derive_ir source = source ^ ".ir"

let derive_object ir =
  String.sub ir 0 (String.length ir - String.length ".ir") ^ ".obj"

let derive_final input kind =
  let suffix =
    match kind with Source -> ".rune" | Typed_ir -> ".rune.ir" | Neutral_object -> ".rune.obj"
  in
  String.sub input 0 (String.length input - String.length suffix)

let scry_to_bytes ~scry_path source =
  let phase = run_process scry_path [ source ] in
  if phase.status <> 0 then stop ~stderr_bytes:phase.stderr_bytes phase.status;
  if phase.stderr_bytes <> "" || Weave_core.canonical_typed_ir phase.stdout_bytes <> Ok () then
    error "scry" "PhaseRefused" "noncanonical-scry-result";
  phase.stdout_bytes

let ensure_ir ~scry_path input kind =
  match kind with
  | Source ->
      let bytes = scry_to_bytes ~scry_path input in
      let path = derive_ir input in
      publish_or_reuse "scry" ~maximum:Weave_core.max_input path bytes;
      path
  | Typed_ir ->
      require_regular "weave" input;
      input
  | Neutral_object -> error "scry" "InputSuffixMismatch" "use-rune-source"

let scratch_path destination =
  let path = Filename.temp_file ~temp_dir:(Filename.dirname destination)
      ".rune-compose-kernel-" ".rune.obj" in
  Sys.remove path;
  path

let weave_to_path ~profile ~entry ir destination =
  let scratch = scratch_path destination in
  let cleanup () = try Sys.remove scratch with _ -> () in
  Fun.protect ~finally:cleanup (fun () ->
      let phase =
        Weave_core.execute
          [ "--profile"; profile; "--entry"; entry; "-o"; scratch; ir ]
      in
      if phase.status <> 0 then
        stop ~stdout_bytes:phase.stdout_bytes ~stderr_bytes:phase.stderr_bytes phase.status;
      let object_bytes = read "weave" ~maximum:Weave_core.max_object scratch in
      publish_or_reuse "weave" ~maximum:Weave_core.max_object destination object_bytes;
      phase.stderr_bytes)

let parse_scry = function
  | [ source ] -> (source, Some (derive_ir source))
  | [ source; "-o"; output ] when source <> "-" && output <> "-" ->
      (source, Some output)
  | _ -> error "scry" "InvocationMalformed" "use-rune-scry-source-optional-output"

let run_scry ~scry_path arguments =
  let source, output = parse_scry arguments in
  if classify source <> Some Source then
    error "scry" "InputSuffixMismatch" "use-dot-rune-source";
  let bytes = scry_to_bytes ~scry_path source in
  let path = match output with Some path -> path | None -> assert false in
  if not (ends_with path ".rune.ir") then
    error "scry" "OutputSuffixMismatch" "use-dot-rune-dot-ir-output";
  publish_or_reuse "scry" ~maximum:131_072 path bytes;
  { status = 0; stdout_bytes = ""; stderr_bytes = "" }

let parse_weave = function
  | [ "--profile"; profile; "--entry"; entry; input ]
    when profile <> "" && entry <> "" ->
      (profile, entry, input, None)
  | [ "--profile"; profile; "--entry"; entry; input; "-o"; output ]
    when profile <> "" && entry <> "" ->
      (profile, entry, input, Some output)
  | _ -> error "weave" "InvocationMalformed" "provide-profile-entry-and-input"

let run_weave ~scry_path arguments =
  let profile, entry, input, output = parse_weave arguments in
  let kind =
    match classify input with
    | Some (Source | Typed_ir as kind) -> kind
    | _ -> error "weave" "InputSuffixMismatch" "use-rune-or-rune-dot-ir-input"
  in
  let ir = ensure_ir ~scry_path input kind in
  let destination = match output with None -> derive_object ir | Some path -> path in
  if not (ends_with destination ".rune.obj") then
    error "weave" "OutputSuffixMismatch" "use-dot-rune-dot-obj-output";
  let receipt = weave_to_path ~profile ~entry ir destination in
  { status = 0; stdout_bytes = ""; stderr_bytes = receipt }

let parse_engrave arguments =
  match arguments with
  | [ input ] -> (None, None, input, None)
  | [ input; "-o"; output ] -> (None, None, input, Some output)
  | [ "--profile"; profile; "--entry"; entry; input ]
    when profile <> "" && entry <> "" ->
      (Some profile, Some entry, input, None)
  | [ "--profile"; profile; "--entry"; entry; input; "-o"; output ]
    when profile <> "" && entry <> "" ->
      (Some profile, Some entry, input, Some output)
  | _ -> error "engrave" "InvocationMalformed" "provide-canonical-input"

let run_engrave ~scry_path arguments =
  let profile, entry, input, output = parse_engrave arguments in
  let kind =
    match classify input with
    | Some kind -> kind
    | None -> error "engrave" "InputSuffixMismatch" "use-rune-ir-or-object-input"
  in
  let authority =
    match (kind, profile, entry) with
    | (Source | Typed_ir), Some profile, Some entry -> `Bound (profile, entry)
    | Neutral_object, None, None -> `Object
    | (Source | Typed_ir), _, _ ->
        error "engrave" "InvocationMalformed" "provide-profile-and-entry"
    | Neutral_object, _, _ ->
        error "engrave" "InvocationMalformed" "object-is-self-bound"
  in
  let final_path = match output with None -> derive_final input kind | Some value -> value in
  if final_path = "" || final_path = "-" then
    error "engrave" "OutputSuffixMismatch" "use-file-output";
  let phase_receipt =
    match authority with
    | `Bound (profile, entry) ->
        let ir = ensure_ir ~scry_path input kind in
        weave_to_path ~profile ~entry ir (derive_object ir)
    | `Object ->
        let bytes = read "engrave" ~maximum:Weave_core.max_object input in
        (match Weave_core.inspect_object bytes with
        | Ok _ -> ""
        | Error _ -> error "engrave" "PhaseRefused" "invalid-neutral-object")
  in
  stop
    ~stderr_bytes:
      (phase_receipt ^
       "rune: engrave: MissingObjectEngraveImplementation: unavailable\n")
    2

let render result =
  output_string stdout result.stdout_bytes;
  output_string stderr result.stderr_bytes;
  flush stdout;
  flush stderr;
  result.status

let invoke action =
  try action () with Stop result -> result

let run_scry ~scry_path arguments = render (invoke (fun () -> run_scry ~scry_path arguments))
let run_weave ~scry_path arguments = render (invoke (fun () -> run_weave ~scry_path arguments))
let run_engrave ~scry_path arguments = render (invoke (fun () -> run_engrave ~scry_path arguments))
