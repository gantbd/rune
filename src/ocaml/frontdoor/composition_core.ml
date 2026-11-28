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

let existing_regular path =
  try
    let stat = Unix.lstat path in
    if stat.Unix.st_kind = Unix.S_REG then Some stat else Some stat
  with Unix.Unix_error (Unix.ENOENT, _, _) -> None

let publish_or_reuse phase ~maximum path bytes =
  let compare_existing () =
    match existing_regular path with
    | None -> `Absent
    | Some stat when stat.Unix.st_kind <> Unix.S_REG ->
        error phase "OutputConflict" "destination-must-be-regular-nonsymlink"
    | Some stat when stat.Unix.st_size > maximum ->
        error phase "OutputConflict" "destination-exceeds-artifact-bound"
    | Some _ ->
        let existing = read phase ~maximum path in
        if String.equal existing bytes then `Reused
        else error phase "OutputConflict" "destination-differs"
  in
  match compare_existing () with
  | `Reused -> ()
  | `Absent ->
      (try Weave_core.atomic_publish path bytes with _ ->
        match compare_existing () with
        | `Reused -> ()
        | `Absent -> error phase "CustodyFailure" "atomic-publication-failed")

let run_process executable arguments =
  let stdout_path = Filename.temp_file "rune-compose-" ".out" in
  let stderr_path = Filename.temp_file "rune-compose-" ".err" in
  let cleanup () =
    (try Sys.remove stdout_path with _ -> ());
    (try Sys.remove stderr_path with _ -> ())
  in
  Fun.protect ~finally:cleanup (fun () ->
      let out_fd = Unix.openfile stdout_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
      let err_fd = Unix.openfile stderr_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
      let pid =
        try Unix.create_process executable (Array.of_list ("scry" :: arguments))
              Unix.stdin out_fd err_fd
        with _ ->
          Unix.close out_fd;
          Unix.close err_fd;
          error "scry" "PhaseRefused" "qualified-scry-unavailable"
      in
      Unix.close out_fd;
      Unix.close err_fd;
      let _, process_status = Unix.waitpid [] pid in
      let stdout_bytes =
        match Weave_core.read_file stdout_path with Ok value -> value | Error _ -> assert false
      in
      let stderr_bytes =
        match Weave_core.read_file stderr_path with Ok value -> value | Error _ -> assert false
      in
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
  require_regular "scry" source;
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
  | [ source; "-o"; "-" ] -> (source, None)
  | [ source; "-o"; output ] -> (source, Some output)
  | _ -> error "scry" "InvocationMalformed" "use-rune-scry-source-optional-output"

let run_scry ~scry_path arguments =
  let source, output = parse_scry arguments in
  if classify source <> Some Source then
    error "scry" "InputSuffixMismatch" "use-dot-rune-source";
  let bytes = scry_to_bytes ~scry_path source in
  match output with
  | None -> { status = 0; stdout_bytes = bytes; stderr_bytes = "" }
  | Some path ->
      if not (ends_with path ".rune.ir") then
        error "scry" "OutputSuffixMismatch" "use-dot-rune-dot-ir-output";
      publish_or_reuse "scry" ~maximum:Weave_core.max_input path bytes;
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
