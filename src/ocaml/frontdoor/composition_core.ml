type kind = Source | Typed_ir | Neutral_object
type scry_form = Default_output | Explicit_output

type result = { status : int; stdout_bytes : string; stderr_bytes : string }
exception Stop of result

let stop ?(stdout_bytes = "") ?(stderr_bytes = "") status =
  raise (Stop { status; stdout_bytes; stderr_bytes })

let error phase code orientation =
  Observation.category code;
  stop ~stderr_bytes:(Printf.sprintf "rune: %s: %s: %s\n" phase code orientation) 2

(* the refusal of a machine-data object, naming the shared admission rule (rule, subject, integer facts) when one refused it, as Scry and Weave do *)
let machine_data_object_orientation why =
  if String.length why > 5 && String.sub why 0 5 = "rule=" then "invalid-machine-data-object;" ^ why else "invalid-machine-data-object"

let ends_with text suffix =
  let text_length = String.length text and suffix_length = String.length suffix in
  text_length >= suffix_length
  && String.sub text (text_length - suffix_length) suffix_length = suffix

let starts_with text prefix =
  let text_length = String.length text and prefix_length = String.length prefix in
  text_length >= prefix_length && String.sub text 0 prefix_length = prefix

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

(* The caps that carry Scry's own input and output through the front door: they are the limits of Scry version 3
   (fsm/rune-scry-limits-v3) and must equal limit_source and limit_ir in scry.ml; run_scry_limits_v3_tests.sh pins that. A
   formatted source is at most twice its source, so Scribe publishes under the IR cap. Weave and the objects have their own
   bounds, which are not Scry's. *)
let scry_source_limit = 8_388_608
let scry_ir_limit = 16_777_216

let read phase ?maximum path =
  require_regular phase path;
  match Weave_core.read_file ?maximum path with
  | Ok bytes ->
      (match maximum with
       | Some m -> Observation.use ~name:"input_bytes" ~used:(String.length bytes) ~maximum:m
       | None -> ());
      bytes
  | Error `Bound ->
      (match maximum with
       | Some m -> Observation.use ~name:"input_bytes" ~used:m ~maximum:m
       | None -> ());
      error phase "InputUnavailableOrBound" "reduce-input-bytes"
  | exception _ -> error phase "InputUnavailableOrBound" "provide-readable-input"

let publish_or_reuse phase ~maximum path bytes =
  try Custody.publish_or_reuse path bytes maximum
  with Failure message ->
    if starts_with message "destination-conflict:" then
      error phase "OutputConflict" "destination-differs"
    else if String.equal message "destination-bound" then
      error phase "OutputConflict" "destination-exceeds-artifact-bound"
    else if String.equal message "destination-kind" then
      error phase "OutputConflict" "destination-must-be-regular-nonsymlink"
    else error phase "CustodyFailure" "atomic-publication-failed"

let publish_executable_or_reuse phase ~maximum path bytes =
  try Custody.publish_executable_or_reuse path bytes maximum
  with Failure message ->
    if starts_with message "destination-conflict:" then
      error phase "OutputConflict" "destination-differs"
    else if String.equal message "destination-bound" then
      error phase "OutputConflict" "destination-exceeds-artifact-bound"
    else if String.equal message "destination-kind" then
      error phase "OutputConflict" "destination-must-be-regular-nonsymlink"
    else if String.equal message "destination-mode" then
      error phase "OutputConflict" "destination-is-not-executable"
    else error phase "CustodyFailure" "atomic-executable-publication-failed"

let u16be_string value =
  String.init 2 (fun index ->
    Char.chr ((value lsr (8 * (1 - index))) land 0xff))

let public_invocation form source destination =
  let form_code, form_name, tokens =
    match form with
    | Default_output -> (1, "default", [ source ])
    | Explicit_output -> (2, "explicit-output", [ source; "-o"; destination ])
  in
  if List.exists (fun token -> String.length token > 1024) tokens then
    error "scry" "InfrastructureUnavailable" "public-invocation-token-bound";
  let public_argv_bytes =
    List.fold_left (fun total token -> total + String.length token) 0 tokens
  in
  if public_argv_bytes > 4096 then
    error "scry" "InfrastructureUnavailable" "public-invocation-bound";
  let framed = Buffer.create (16 + (2 * List.length tokens) + public_argv_bytes) in
  Buffer.add_string framed "RUNESPI1";
  Buffer.add_string framed (u16be_string 1);
  Buffer.add_char framed '\001';
  Buffer.add_char framed (Char.chr form_code);
  Buffer.add_string framed (u16be_string (List.length tokens));
  Buffer.add_string framed "\000\000";
  List.iter
    (fun token ->
       Buffer.add_string framed (u16be_string (String.length token));
       Buffer.add_string framed token)
    tokens;
  (public_argv_bytes, Finite_input_sha256.hex (Finite_input_sha256.digest (Buffer.contents framed)), form_name)

let run_process executable ~form ~source ~destination =
  let out_fd = Custody.anonymous_temp () in
  let err_fd = Custody.anonymous_temp () in
  let evidence_fd = Custody.anonymous_temp () in
  Unix.clear_close_on_exec evidence_fd;
  let cleanup () =
    (try Unix.close out_fd with _ -> ());
    (try Unix.close err_fd with _ -> ());
    (try Unix.close evidence_fd with _ -> ())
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
        let public_argv_bytes, invocation_digest, form_name =
          public_invocation form source destination
        in
        try Unix.create_process executable
              (Array.of_list
                 [ "scry"; "--kernel-v2"; "--evidence-fd";
                   string_of_int (Obj.magic evidence_fd : int);
                   "--public-argv-bytes"; string_of_int public_argv_bytes;
                   "--public-invocation-sha256"; invocation_digest;
                   "--form"; form_name; "--source"; source;
                   "--destination"; destination ])
              Unix.stdin out_fd err_fd
        with _ -> error "scry" "PhaseRefused" "qualified-scry-unavailable"
      in
      let _, process_status = Unix.waitpid [] pid in
      let stdout_bytes = read_capture out_fd scry_ir_limit in
      let stderr_bytes = read_capture err_fd 65_536 in
      let evidence_bytes = read_capture evidence_fd 284 in
      let status =
        match process_status with
        | Unix.WEXITED value -> value
        | Unix.WSIGNALED _ | Unix.WSTOPPED _ -> 2
      in
      ({ status; stdout_bytes; stderr_bytes }, evidence_bytes))

let derive_ir source = source ^ ".ir"

let derive_object ir =
  String.sub ir 0 (String.length ir - String.length ".ir") ^ ".obj"

let derive_final input kind =
  let suffix =
    match kind with Source -> ".rune" | Typed_ir -> ".rune.ir" | Neutral_object -> ".rune.obj"
  in
  String.sub input 0 (String.length input - String.length suffix)

let u16be_at bytes offset =
  (Char.code bytes.[offset] lsl 8) lor Char.code bytes.[offset + 1]

let u64be_at bytes offset =
  let value = ref 0L in
  for index = 0 to 7 do
    value := Int64.logor (Int64.shift_left !value 8)
      (Int64.of_int (Char.code bytes.[offset + index]))
  done;
  !value

let scry_profile_authority =
  Weave_core.digest_of_hex "c298d494adc621a791169e7c85b626e27d1bb7496dd1e113d1d99776f9563dbd"

let validate_scry_evidence ~scry_path phase evidence =
  if String.length evidence <> 284 || String.sub evidence 0 8 <> "RUNESR03" then
    error "scry" "PhaseRefused" "invalid-private-scry-evidence";
  if u16be_at evidence 8 <> 3 || Char.code evidence.[17] <> 1
     || Char.code evidence.[276] <> 1
     || String.sub evidence 277 7 <> String.make 7 '\000' then
    error "scry" "PhaseRefused" "invalid-private-scry-evidence";
  let result = u16be_at evidence 10 in
  if (phase.status = 0 && result <> 0) || (phase.status <> 0 && result <> 1) then
    error "scry" "PhaseRefused" "private-scry-status-mismatch";
  if u64be_at evidence 68 <> 0L
     || String.sub evidence 212 32 <> Finite_input_sha256.digest ""
     || u64be_at evidence 76 <> Int64.of_int (String.length phase.stderr_bytes)
     || String.sub evidence 244 32 <> Finite_input_sha256.digest phase.stderr_bytes
  then error "scry" "PhaseRefused" "private-scry-stream-mismatch";
  let tool = read "scry" ~maximum:(64 * 1024 * 1024) scry_path in
  if String.sub evidence 148 32 <> Finite_input_sha256.digest tool
     || String.sub evidence 180 32 <> scry_profile_authority
  then error "scry" "PhaseRefused" "private-scry-authority-mismatch";
  if phase.stdout_bytes <> "" then
    error "scry" "PhaseRefused" "private-scry-stdout-leak"

let scry_to_path ~scry_path ~form source destination =
  let phase, evidence =
    run_process scry_path ~form ~source ~destination
  in
  validate_scry_evidence ~scry_path phase evidence;
  if phase.status <> 0 then stop ~stderr_bytes:phase.stderr_bytes phase.status;
  if phase.stderr_bytes <> "" then error "scry" "PhaseRefused" "nonempty-success-stderr";
  let bytes = read "scry" ~maximum:scry_ir_limit destination in
  if Weave_core.canonical_typed_ir bytes <> Ok () then
    error "scry" "PhaseRefused" "noncanonical-scry-result";
  bytes

let ensure_ir ~scry_path input kind =
  match kind with
  | Source ->
      let path = derive_ir input in
      ignore (scry_to_path ~scry_path ~form:Default_output input path);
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

(* the catalogue, receipts and lowering a machine-data-v1 weave resolves its atoms against (rune weave --catalogue C --receipts R
   [--lowering L]); empty for every other weave, and refused by every other profile *)
let weave_atom_arguments : string list ref = ref []

let weave_to_path ~profile ~entry ir destination =
  let scratch = scratch_path destination in
  let cleanup () = try Sys.remove scratch with _ -> () in
  Fun.protect ~finally:cleanup (fun () ->
      let extra = !weave_atom_arguments in
      if extra <> [] && not (String.equal profile Machine_data.profile_id) && not (String.equal profile Machine_compose.profile_id) then
        error "weave" "InvocationMalformed" "atom-inputs-belong-to-machine-data-v1";
      if String.equal profile Machine_compose.profile_id && List.exists (fun a -> a = "--catalogue" || a = "--receipts" || a = "--lowering") extra then
        error "weave" "InvocationMalformed" "stage-objects-belong-to-machine-compose-v1";
      if String.equal profile Machine_data.profile_id && List.mem "--stage" extra then
        error "weave" "InvocationMalformed" "stage-objects-belong-to-machine-compose-v1";
      let arguments = [ "--profile"; profile; "--entry"; entry; "-o"; scratch ] @ extra @ [ ir ] in
      let phase =
        if String.equal profile Machine_kernel.profile_id then Machine_kernel.execute arguments
        else if String.equal profile Machine_data.profile_id then Machine_data.execute arguments
        else if String.equal profile Machine_compose.profile_id then Machine_compose.execute arguments
        else if String.equal profile Domain_native.profile_id then Domain_native.execute arguments
        else Weave_core.execute arguments
      in
      if phase.status <> 0 then
        stop ~stdout_bytes:phase.stdout_bytes ~stderr_bytes:phase.stderr_bytes phase.status;
      let maximum =
        if String.equal profile Machine_kernel.profile_id then Machine_kernel.max_object
        else if String.equal profile Machine_data.profile_id then Machine_data.max_object
        else if String.equal profile Machine_compose.profile_id then Machine_compose.max_object
        else if String.equal profile Domain_native.profile_id then Domain_native.max_object
        else Weave_core.max_object
      in
      let object_bytes = read "weave" ~maximum scratch in
      publish_or_reuse "weave" ~maximum destination object_bytes;
      phase.stderr_bytes)

let parse_scry = function
  | [ source ] -> (source, Some (derive_ir source), Default_output)
  | [ source; "-o"; output ] when source <> "-" && output <> "-" ->
      (source, Some output, Explicit_output)
  | _ -> error "scry" "InvocationMalformed" "use-rune-scry-source-optional-output"

(* `rune scry --format rune SOURCE`: the report of every fault in Rune on standard output, nothing written beside it; the status is Scry's own (0 admitted, 3 refused). *)
let scry_report ~scry_path source =
  if classify source <> Some Source then
    error "scry" "InputSuffixMismatch" "use-dot-rune-source";
  require_regular "scry" source;
  let out_path = Filename.temp_file ".rune-scry-report-" ".rune" in
  Fun.protect
    ~finally:(fun () -> try Sys.remove out_path with _ -> ())
    (fun () ->
      let out = Unix.openfile out_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
      let null = Unix.openfile "/dev/null" [ Unix.O_RDWR ] 0 in
      let pid = Unix.create_process scry_path [| scry_path; "--format"; "rune"; source |] null out null in
      Unix.close null; Unix.close out;
      let status = match snd (Unix.waitpid [] pid) with Unix.WEXITED c -> c | _ -> 255 in
      let bytes = read "scry" ~maximum:scry_ir_limit out_path in
      if bytes = "" then error "scry" "PhaseRefused" "empty-report";
      { status; stdout_bytes = bytes; stderr_bytes = "" })

let run_scry ~scry_path arguments =
  match arguments with
  | [ "--format"; "rune"; source ] -> scry_report ~scry_path source
  | _ ->
  let source, output, form = parse_scry arguments in
  if classify source <> Some Source then
    error "scry" "InputSuffixMismatch" "use-dot-rune-source";
  let path = match output with Some path -> path | None -> assert false in
  if not (ends_with path ".rune.ir") then
    error "scry" "OutputSuffixMismatch" "use-dot-rune-dot-ir-output";
  ignore (scry_to_path ~scry_path ~form source path);
  { status = 0; stdout_bytes = ""; stderr_bytes = "" }

let parse_weave arguments =
  let rec strip acc = function
    | ("--catalogue" | "--receipts" | "--lowering" as flag) :: value :: rest when value <> "" && not (List.mem_assoc flag acc) ->
        strip ((flag, value) :: acc) rest
    | "--stage" :: value :: rest when value <> "" -> strip (("--stage", value) :: acc) rest
    | x :: rest -> let found, others = strip acc rest in (found, x :: others)
    | [] -> (acc, [])
  in
  let found, others = strip [] arguments in
  weave_atom_arguments := List.concat_map (fun (f, v) -> [ f; v ]) (List.sort compare found);
  match others with
  | [ "--profile"; profile; "--entry"; entry; input ]
    when profile <> "" && entry <> "" ->
      (profile, entry, input, None)
  | [ "--profile"; profile; "--entry"; entry; input; "-o"; output ]
    when profile <> "" && entry <> "" ->
      (profile, entry, input, Some output)
  | _ -> error "weave" "InvocationMalformed" "provide-profile-entry-and-input"

let parse_project = function
  | [ "--target"; target; "--out-dir"; directory; input ]
    when target <> "" && directory <> "" -> (target, directory, input)
  | _ -> error "weave" "InvocationMalformed" "provide-target-out-dir-and-input"

let ensure_out_dir path =
  match Unix.lstat path with
  | { Unix.st_kind = Unix.S_DIR; _ } -> ()
  | _ -> error "weave" "OutputConflict" "out-dir-must-be-a-directory"
  | exception Unix.Unix_error (Unix.ENOENT, _, _) ->
      (try Unix.mkdir path 0o755
       with Unix.Unix_error _ -> error "weave" "CustodyFailure" "out-dir-creation-failed")
  | exception Unix.Unix_error _ -> error "weave" "CustodyFailure" "out-dir-unavailable"

(* A domain-test names its subject relative to itself. Verify the subject's source digest
   before running Scry on it, then project both together. *)
let project_domain_test ~scry_path ~input ~test_ir =
  match Rust_domain_projection.subject_binding ~test_ir with
  | Error reason -> Error reason
  | Ok (relative, bound_digest) ->
      let subject_path = Filename.concat (Filename.dirname input) relative in
      if classify subject_path <> Some Source then
        error "weave" "InputSuffixMismatch" "subject-must-be-dot-rune";
      let subject_bytes = read "weave" ~maximum:262_144 subject_path in
      let subject_sha256 = Finite_input_sha256.hex (Finite_input_sha256.digest subject_bytes) in
      if not (String.equal bound_digest ("sha256:" ^ subject_sha256)) then
        Error Rust_machine_projection.Subject_mismatch
      else
        let subject_ir_path = ensure_ir ~scry_path subject_path Source in
        let subject_ir = read "weave" ~maximum:262_144 subject_ir_path in
        Rust_domain_projection.project_test ~test_ir ~subject_ir ~subject_sha256

(* Language projection leaves the lifecycle at canonical .rune.ir. The target
   names a closed profile, so neither --profile nor --entry is accepted. *)
let run_weave_project ~scry_path arguments =
  let target, directory, input = parse_project arguments in
  (match Weave_target.resolve target with
   | Ok _ -> ()
   | Error Weave_target.Unknown_target -> error "weave" "UnknownWeaveTarget" "use-rune-weave---list-targets"
   | Error Weave_target.Missing_implementation ->
       error "weave" "MissingTargetImplementation" "target-is-designed-not-implemented");
  Observation.advance "target-resolved";
  if directory = "-" || String.length directory > 4096 then
    error "weave" "OutputSuffixMismatch" "use-output-directory";
  let kind =
    match classify input with
    | Some (Source | Typed_ir as kind) -> kind
    | _ -> error "weave" "InputSuffixMismatch" "use-rune-or-rune-dot-ir-input"
  in
  let ir_path = ensure_ir ~scry_path input kind in
  let ir = read "weave" ~maximum:262_144 ir_path in
  Observation.lineage
    ~typed_ir_sha256:(Finite_input_sha256.hex (Finite_input_sha256.digest ir));
  if Weave_core.canonical_typed_ir ir <> Ok () then
    error "weave" "IrInvalid" "provide-canonical-actor-ir";
  let projected =
    match Rust_machine_projection.head_of ir with
    | Some "domain" -> Rust_domain_projection.project ~ir
    | Some "domain-test" -> project_domain_test ~scry_path ~input ~test_ir:ir
    | _ -> Rust_machine_projection.project ~ir
  in
  match projected with
  | Error reason ->
      let code, orientation = Rust_machine_projection.refusal_code reason in
      error "weave" code orientation
  | Ok projection ->
      Observation.advance "emitted";
      ensure_out_dir directory;
      publish_or_reuse "weave" ~maximum:Rust_machine_projection.max_module_bytes
        (Filename.concat directory projection.Rust_machine_projection.module_file)
        projection.Rust_machine_projection.module_bytes;
      (* The receipt is published last: its presence marks a complete projection. *)
      publish_or_reuse "weave" ~maximum:4096
        (Filename.concat directory projection.Rust_machine_projection.receipt_file)
        projection.Rust_machine_projection.receipt_bytes;
      Observation.advance "projected";
      { status = 0; stdout_bytes = ""; stderr_bytes = "" }

let run_weave_neutral ~scry_path arguments =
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

let run_weave ~scry_path arguments =
  match arguments with
  | [ "--list-targets" ] -> { status = 0; stdout_bytes = Weave_target.list_targets (); stderr_bytes = "" }
  | "--target" :: _ -> run_weave_project ~scry_path arguments
  | _ -> run_weave_neutral ~scry_path arguments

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

let run_engrave_legacy ~scry_path arguments =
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

type invoke_command = {
  invoke_kind : kind;
  invoke_input : string;
  invoke_profile : string option;
  invoke_entry : string option;
  invoke_binding_hex : string option;
}

let add_u8 buffer value = Buffer.add_char buffer (Char.chr value)

let add_u16 buffer value =
  add_u8 buffer ((value lsr 8) land 0xff);
  add_u8 buffer (value land 0xff)

let add_u32 buffer value =
  for shift = 3 downto 0 do
    add_u8 buffer
      (Int32.to_int
         (Int32.logand (Int32.shift_right_logical value (8 * shift)) 0xffl))
  done

let add_u64 buffer value =
  for shift = 7 downto 0 do
    add_u8 buffer
      (Int64.to_int
         (Int64.logand (Int64.shift_right_logical value (8 * shift)) 0xffL))
  done

let zero32 = String.make 32 '\000'
let profile_authority = Weave_core.profile_digest
let invoke_work_ceiling = 304_298L
let invoke_memory_ceiling = 304_281L

let invoke_argv_bytes arguments =
  List.fold_left
    (fun total token -> total + 2 + String.length token)
    2 arguments

let parse_invoke arguments =
  let binding, core =
    match List.rev arguments with
    | hex :: "--binding-hex" :: rest -> (Some hex, List.rev rest)
    | _ -> (None, arguments)
  in
  match core with
  | [ "--profile"; profile; "--entry"; entry; input ]
    when profile <> "" && entry <> "" ->
      (match classify input with
      | Some (Source | Typed_ir as kind) ->
          Ok
            { invoke_kind = kind; invoke_input = input;
              invoke_profile = Some profile; invoke_entry = Some entry;
              invoke_binding_hex = binding }
      | Some Neutral_object | None -> Error (3, 1))
  | [ input ] ->
      (match classify input with
      | Some Neutral_object ->
          Ok
            { invoke_kind = Neutral_object; invoke_input = input;
              invoke_profile = None; invoke_entry = None;
              invoke_binding_hex = binding }
      | Some (Source | Typed_ir) | None -> Error (3, 1))
  | _ -> Error (2, 1)

let seal_private_receipt receipt =
  let fd = Custody.anonymous_temp () in
  Fun.protect
    ~finally:(fun () -> try Unix.close fd with _ -> ())
    (fun () ->
      let bytes = Bytes.of_string receipt in
      if not (Custody.write_once_at_zero fd bytes (Bytes.length bytes)) then
        error "invoke" "ReceiptCustodyFailure" "private-receipt-write";
      ignore (Unix.lseek fd 0 Unix.SEEK_SET);
      let observed = Bytes.create (Bytes.length bytes) in
      let rec read_all offset =
        if offset < Bytes.length observed then
          let count = Unix.read fd observed offset (Bytes.length observed - offset) in
          if count = 0 then error "invoke" "ReceiptCustodyFailure" "private-receipt-read"
          else read_all (offset + count)
      in
      read_all 0;
      if observed <> bytes then
        error "invoke" "ReceiptCustodyFailure" "private-receipt-mismatch";
      Bytes.unsafe_to_string observed)

let encode_invoke_receipt ~tool_sha ~object_sha ~binding_sha ~observation_sha
    ~work ~memory ~result ~ordinal ~detail ~status ~stdout ~pre_stderr =
  let buffer = Buffer.create 306 in
  Buffer.add_string buffer "RUNEIV02";
  add_u16 buffer 2;
  add_u8 buffer 0;
  Buffer.add_string buffer tool_sha;
  Buffer.add_string buffer object_sha;
  Buffer.add_string buffer binding_sha;
  Buffer.add_string buffer observation_sha;
  Buffer.add_string buffer profile_authority;
  Buffer.add_string buffer profile_authority;
  add_u64 buffer work;
  add_u64 buffer memory;
  add_u8 buffer result;
  add_u16 buffer ordinal;
  add_u16 buffer detail;
  add_u16 buffer status;
  add_u64 buffer (Int64.of_int (String.length stdout));
  Buffer.add_string buffer (Finite_input_sha256.digest stdout);
  add_u64 buffer (Int64.of_int (String.length pre_stderr));
  Buffer.add_string buffer (Finite_input_sha256.digest pre_stderr);
  let receipt = Buffer.contents buffer in
  if String.length receipt <> 306 then
    error "invoke" "ReceiptCustodyFailure" "receipt-size";
  seal_private_receipt receipt

let encode_observation ~object_sha ~entry result =
  let rc4 = result.Byte_chunk_materialize_v4.receipt in
  let metrics = result.Byte_chunk_materialize_v4.metrics in
  let buffer = Buffer.create (152 + String.length entry + String.length rc4) in
  Buffer.add_string buffer "RUNEBO01";
  add_u16 buffer 1;
  Buffer.add_string buffer object_sha;
  Buffer.add_string buffer profile_authority;
  Buffer.add_string buffer profile_authority;
  add_u16 buffer (String.length entry);
  Buffer.add_string buffer entry;
  add_u32 buffer (Int32.of_int (String.length rc4));
  Buffer.add_string buffer rc4;
  add_u32 buffer 0l;
  add_u16 buffer 0;
  add_u16 buffer 0;
  add_u32 buffer 0l;
  add_u8 buffer metrics.structural_phase_steps;
  add_u64 buffer metrics.payload_work;
  add_u64 buffer (Int64.of_int metrics.output_memory);
  add_u8 buffer metrics.phase_remaining;
  add_u64 buffer metrics.payload_remaining;
  add_u8 buffer metrics.result_field_remaining;
  add_u8 buffer metrics.terminal_count;
  Buffer.contents buffer

type object_evaluation = {
  request : string;
  result : Byte_chunk_materialize_v4.result;
  observation : string;
  receipt : string;
}

let evaluate_typed_ir ~object_sha ~entry typed_ir ~binding =
  let request = Byte_chunk_materialize_v4.encode_request typed_ir in
  let result = Byte_chunk_materialize_v4.invoke ~request ~binding in
  let observation = encode_observation ~object_sha ~entry result in
  { request; result; observation; receipt = result.Byte_chunk_materialize_v4.receipt }

(* Invoke over a machine-kernel-v1 object: one atomic attempt of the Actor Profile v1
   law with the Maybe answers supplied as the compact answer stream (Kernel_native). The
   canonical reply bytes are printed as one hex line, then a decoded description; the
   exit status is the reply class. Invoke never judges the answers. *)
let run_invoke_machine arguments =
  let number text =
    if text <> "" && String.length text <= 5 && String.for_all (fun c -> c >= '0' && c <= '9') text
    then int_of_string text
    else error "invoke" "InvocationMalformed" "state-is-a-decimal-number"
  in
  let answers_of text =
    let n = String.length text in
    if n mod 2 <> 0 || n > 16384 then error "invoke" "InvocationMalformed" "answers-are-even-length-hex";
    match Byte_chunk_materialize_v4.of_hex text with
    | Ok bytes -> bytes
    | Error _ -> error "invoke" "InvocationMalformed" "answers-are-lowercase-hex"
  in
  match arguments with
  | [ "machine-kernel-v1"; object_path; "--plan" ] when classify object_path = Some Neutral_object ->
      (* the sealed question plan and step certificate: everything the machine can ask,
         request, and do, readable before any attempt *)
      let bytes = read "invoke" ~maximum:Machine_kernel.max_object object_path in
      let table, source_sha =
        match
          Machine_kernel.inspect_object ~profile_digest:Machine_kernel.profile_digest bytes
        with
        | Ok value -> value
        | Error _ -> error "invoke" "PhaseRefused" "invalid-machine-kernel-object"
      in
      Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
      { status = 0; stdout_bytes = Machine_kernel.plan_text table; stderr_bytes = "" }
  | [ "machine-kernel-v1"; object_path; "--state"; state; "--answers"; answers ]
    when classify object_path = Some Neutral_object ->
      let state = number state and answers = answers_of answers in
      let bytes = read "invoke" ~maximum:Machine_kernel.max_object object_path in
      let table, source_sha =
        match
          Machine_kernel.inspect_object ~profile_digest:Machine_kernel.profile_digest bytes
        with
        | Ok value -> value
        | Error _ -> error "invoke" "PhaseRefused" "invalid-machine-kernel-object"
      in
      Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
      (* USE against a pre-known bound: the answer bytes an attempt can ever consume *)
      Observation.use ~name:"answer_bytes" ~used:(String.length answers)
        ~maximum:(Machine_kernel.certificate table).Machine_kernel.c_max_answer_bytes;
      let reply = Kernel_native.run table ~state answers in
      { status = Char.code reply.[0];
        stdout_bytes = Kernel_native.hex reply ^ "\n" ^ Kernel_native.describe table reply ^ "\n";
        stderr_bytes = "" }
  | _ -> error "invoke" "InvocationMalformed" "provide-object-and-state-and-answers-or-plan"

let run_invoke ~scry_path arguments =
  let argv_bytes = invoke_argv_bytes arguments in
  let executable =
    try Unix.realpath Sys.executable_name
    with _ -> error "invoke" "InfrastructureUnavailable" "running-tool-identity"
  in
  let tool_bytes = read "invoke" ~maximum:(64 * 1024 * 1024) executable in
  let tool_sha = Finite_input_sha256.digest tool_bytes in
  let refuse ?(object_sha = zero32) ?(binding_sha = zero32) ?(pre_stderr = "")
      ?(work = Int64.of_int argv_bytes) ?(memory = Int64.of_int (argv_bytes + 4096))
      ordinal detail =
    let receipt =
      encode_invoke_receipt ~tool_sha ~object_sha ~binding_sha
        ~observation_sha:zero32 ~work ~memory ~result:1 ~ordinal ~detail
        ~status:2 ~stdout:"" ~pre_stderr
    in
    stop ~stderr_bytes:(pre_stderr ^ receipt) 2
  in
  if argv_bytes > 16_384 then refuse 2 2;
  let command =
    match parse_invoke arguments with Ok command -> command | Error (ordinal, detail) -> refuse ordinal detail
  in
  let profile, explicit_entry =
    match (command.invoke_profile, command.invoke_entry) with
    | Some profile, Some entry ->
        if profile <> "byte-chunk-materialize-v4" then refuse 2 3;
        (profile, Some entry)
    | None, None -> ("byte-chunk-materialize-v4", None)
    | _ -> refuse 2 1
  in
  let object_path, pre_stderr =
    match command.invoke_kind with
    | Source | Typed_ir as kind ->
        (try
           let ir = ensure_ir ~scry_path command.invoke_input kind in
           let destination = derive_object ir in
           let receipt =
             weave_to_path ~profile
               ~entry:(match explicit_entry with Some value -> value | None -> assert false)
               ir destination
           in
           (destination, receipt)
         with Stop child -> refuse ~pre_stderr:child.stderr_bytes 6 1)
    | Neutral_object -> (command.invoke_input, "")
  in
  let object_bytes =
    try read "invoke" ~maximum:Weave_core.max_object object_path
    with Stop child -> refuse ~pre_stderr:child.stderr_bytes 4 1
  in
  let object_sha = Finite_input_sha256.digest object_bytes in
  let entry, ir4, typed_ir =
    match Weave_core.inspect_object object_bytes with
    | Ok value -> value
    | Error ordinal -> refuse ~object_sha 8 ordinal
  in
  (match explicit_entry with Some expected when expected <> entry -> refuse ~object_sha 8 8 | _ -> ());
  let binding =
    match command.invoke_binding_hex with
    | None -> None
    | Some encoded when String.length encoded > 8_334 -> refuse ~object_sha 9 1
    | Some encoded ->
        (match Byte_chunk_materialize_v4.of_hex encoded with
        | Ok bytes when String.length bytes <= 4_167 -> Some bytes
        | _ -> refuse ~object_sha 9 2)
  in
  let binding_sha =
    match binding with None -> zero32 | Some bytes -> Finite_input_sha256.digest bytes
  in
  (match (typed_ir, binding) with
  | Byte_chunk_materialize_v4.ByteChunkMaterializeV4
      (Byte_chunk_materialize_v4.Literal _), Some _ ->
      refuse ~object_sha ~binding_sha 10 1
  | _ -> ());
  let evaluation = evaluate_typed_ir ~object_sha ~entry typed_ir ~binding in
  let rq4 = evaluation.request in
  let result = evaluation.result in
  let observation = evaluation.observation in
  let rc4 = evaluation.receipt in
  let binding_length = match binding with None -> 0 | Some bytes -> String.length bytes in
  let work =
    Int64.of_int
      (argv_bytes + String.length object_bytes + 14 + binding_length
       + String.length ir4 + String.length rq4 + String.length rc4
       + String.length observation + 306 + 1)
    |> Int64.add result.metrics.payload_work
  in
  let memory =
    Int64.of_int
      (argv_bytes + String.length object_bytes + binding_length + String.length ir4
       + String.length rq4 + String.length rc4 + String.length observation + 306 + 4096)
  in
  if Int64.compare work invoke_work_ceiling > 0 then
    refuse ~object_sha ~binding_sha ~work:invoke_work_ceiling ~memory 13 1;
  if Int64.compare memory invoke_memory_ceiling > 0 then
    refuse ~object_sha ~binding_sha ~work ~memory:invoke_memory_ceiling 14 1;
  let receipt =
    encode_invoke_receipt ~tool_sha ~object_sha ~binding_sha
      ~observation_sha:(Finite_input_sha256.digest observation) ~work ~memory
      ~result:0 ~ordinal:0 ~detail:0 ~status:0 ~stdout:observation ~pre_stderr
  in
  { status = 0; stdout_bytes = observation; stderr_bytes = pre_stderr ^ receipt }

type native_engrave_command = {
  native_target : string;
  native_profile : string option;
  native_entry : string option;
  native_input : string;
  native_output : string option;
}

let parse_native_engrave = function
  | [ "--target"; target; "--profile"; profile; "--entry"; entry; input ]
    when target <> "" && profile <> "" && entry <> "" ->
      { native_target = target; native_profile = Some profile;
        native_entry = Some entry; native_input = input; native_output = None }
  | [ "--target"; target; "--profile"; profile; "--entry"; entry; input;
      "-o"; output ]
    when target <> "" && profile <> "" && entry <> "" && output <> "" ->
      { native_target = target; native_profile = Some profile;
        native_entry = Some entry; native_input = input; native_output = Some output }
  | [ "--target"; target; input ] when target <> "" ->
      { native_target = target; native_profile = None; native_entry = None;
        native_input = input; native_output = None }
  | [ "--target"; target; input; "-o"; output ]
    when target <> "" && output <> "" ->
      { native_target = target; native_profile = None; native_entry = None;
        native_input = input; native_output = Some output }
  | _ -> error "engrave" "InvocationMalformed" "use-explicit-native-target-form"

(* the catalogue and the receipts an Engrave of a machine-data-v1 object with atoms verifies the lowerings against
   (rune engrave --catalogue C --receipts R ...); empty otherwise *)
let engrave_atom_files : (string * string) option ref = ref None

(* the stage objects an Engrave of a machine-compose-v1 object links (rune engrave COMP --stage LOCAL=OBJECT ...) *)
let engrave_stage_files : string list ref = ref []

let native_target = "aarch64-apple-darwin-bcm4-literal-v1"

(* Engrave over a machine-kernel-v1 object (fsm/rune-engrave-machine-kernel-v1). The
   object is verified by the single inspector; the executable is a pure function of
   its table. No external tool runs and nothing falls back. *)
let run_native_machine_engrave ~scry_path command =
  let kind =
    match classify command.native_input with
    | Some kind -> kind
    | None -> error "engrave" "InputSuffixMismatch" "use-rune-ir-or-object-input"
  in
  let object_path, pre_stderr =
    match (kind, command.native_profile, command.native_entry) with
    | (Source | Typed_ir as input_kind), Some profile, Some entry ->
        if profile <> Machine_kernel.profile_id then
          error "engrave" "UnsupportedProfileOrEntry" "use-machine-kernel-v1";
        let ir = ensure_ir ~scry_path command.native_input input_kind in
        let object_path = derive_object ir in
        (object_path, weave_to_path ~profile ~entry ir object_path)
    | Neutral_object, None, None -> (command.native_input, "")
    | (Source | Typed_ir), _, _ ->
        error "engrave" "InvocationMalformed" "provide-profile-and-entry"
    | Neutral_object, _, _ ->
        error "engrave" "InvocationMalformed" "object-is-self-bound"
  in
  let destination =
    match command.native_output with
    | Some path -> path
    | None -> derive_final command.native_input kind
  in
  if destination = "" || destination = "-" || String.length destination > 4096 then
    error "engrave" "OutputSuffixMismatch" "use-file-output";
  let bytes = read "engrave" ~maximum:Machine_kernel.max_object object_path in
  let table, source_sha =
    match Machine_kernel.inspect_object ~profile_digest:Machine_kernel.profile_digest bytes with
    | Ok value -> value
    | Error _ -> error "engrave" "NeutralObjectRefused" "invalid-machine-kernel-object"
  in
  Observation.advance "object-verified";
  Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
  Observation.use ~name:"edges" ~used:(Array.length table.Machine_kernel.edges)
    ~maximum:Machine_kernel.max_edges;
  let image =
    Native_machine_image.encode ~table ~object_sha:(Finite_input_sha256.digest bytes)
      ~fsm_digest:(Weave_core.digest_of_hex Native_machine_image.fsm_digest_hex)
  in
  Observation.advance "image-built";
  publish_executable_or_reuse "engrave" ~maximum:Native_machine_image.max_image destination image;
  Observation.advance "image-settled";
  { status = 0; stdout_bytes = ""; stderr_bytes = pre_stderr }

(* Engrave over a domain-native-v1 object (fsm/rune-engrave-domain-native-v1). The
   object is inspected, which re-admits the domain; the executable is compiled from the
   admitted domain alone. *)
let run_native_domain_engrave ~scry_path command =
  let kind =
    match classify command.native_input with
    | Some kind -> kind
    | None -> error "engrave" "InputSuffixMismatch" "use-rune-ir-or-object-input"
  in
  let object_path, pre_stderr =
    match (kind, command.native_profile, command.native_entry) with
    | (Source | Typed_ir as input_kind), Some profile, Some entry ->
        if profile <> Domain_native.profile_id then
          error "engrave" "UnsupportedProfileOrEntry" "use-domain-native-v1";
        let ir = ensure_ir ~scry_path command.native_input input_kind in
        let object_path = derive_object ir in
        (object_path, weave_to_path ~profile ~entry ir object_path)
    | Neutral_object, None, None -> (command.native_input, "")
    | (Source | Typed_ir), _, _ ->
        error "engrave" "InvocationMalformed" "provide-profile-and-entry"
    | Neutral_object, _, _ ->
        error "engrave" "InvocationMalformed" "object-is-self-bound"
  in
  let destination =
    match command.native_output with
    | Some path -> path
    | None -> derive_final command.native_input kind
  in
  if destination = "" || destination = "-" || String.length destination > 4096 then
    error "engrave" "OutputSuffixMismatch" "use-file-output";
  let bytes = read "engrave" ~maximum:Domain_native.max_object object_path in
  let domain, ir =
    match Domain_native.inspect_object bytes with
    | Ok value -> value
    | Error _ -> error "engrave" "NeutralObjectRefused" "invalid-domain-native-object"
  in
  Observation.advance "object-verified";
  Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex (Finite_input_sha256.digest ir));
  Observation.use ~name:"functions" ~used:(List.length domain.Rust_domain_projection.funcs)
    ~maximum:Domain_native.max_functions;
  let image =
    try
      Domain_native.image ~domain ~object_sha:(Finite_input_sha256.digest bytes)
        ~fsm_digest:Domain_native.engrave_digest
    with Rust_machine_projection.Refuse reason ->
      let code, orientation = Rust_machine_projection.refusal_code reason in
      error "engrave" code orientation
  in
  Observation.advance "image-built";
  publish_executable_or_reuse "engrave" ~maximum:Domain_native.max_image destination image;
  Observation.advance "image-settled";
  { status = 0; stdout_bytes = ""; stderr_bytes = pre_stderr }

(* Engrave over a machine-data-v1 object (fsm/rune-engrave-machine-data-v1). The object is verified by the one inspector; the
   executable is a pure function of its table, and answers what `rune invoke` answers. An object with an atom refuses until the
   atom has a native lowering with a valid receipt. *)
let run_native_data_engrave ?(fixed = false) ~scry_path command =
  let kind =
    match classify command.native_input with
    | Some kind -> kind
    | None -> error "engrave" "InputSuffixMismatch" "use-rune-ir-or-object-input"
  in
  let object_path, pre_stderr =
    match (kind, command.native_profile, command.native_entry) with
    | (Source | Typed_ir as input_kind), Some profile, Some entry ->
        if profile <> Machine_data.profile_id then
          error "engrave" "UnsupportedProfileOrEntry" "use-machine-data-v1";
        let ir = ensure_ir ~scry_path command.native_input input_kind in
        let object_path = derive_object ir in
        (object_path, weave_to_path ~profile ~entry ir object_path)
    | Neutral_object, None, None -> (command.native_input, "")
    | (Source | Typed_ir), _, _ ->
        error "engrave" "InvocationMalformed" "provide-profile-and-entry"
    | Neutral_object, _, _ ->
        error "engrave" "InvocationMalformed" "object-is-self-bound"
  in
  let destination =
    match command.native_output with
    | Some path -> path
    | None -> derive_final command.native_input kind
  in
  if destination = "" || destination = "-" || String.length destination > 4096 then
    error "engrave" "OutputSuffixMismatch" "use-file-output";
  let bytes = read "engrave" ~maximum:Machine_data.max_object object_path in
  let table, source_sha =
    let why = ref "" in
    match Machine_data.inspect_object ~reason:why ~profile_digest:Machine_data.profile_digest bytes with
    | Ok value -> value
    | Error _ ->
        (* the shared admission rule that refused the object, as Weave and Scry name it, when a rule did *)
        error "engrave" "NeutralObjectRefused" (machine_data_object_orientation !why)
  in
  Observation.advance "object-verified";
  Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
  Observation.use ~name:"edges" ~used:(Array.length table.Machine_data.edges) ~maximum:Machine_data.max_edges;
  (match Native_data_image.eligible table with
   | Some Native_data_image.Atoms -> error "engrave" "MissingLoweringImplementation" "atom-has-no-native-lowering"
   | Some Native_data_image.Stream_frame -> error "engrave" "BoundExceeded" "stream-exceeds-the-image-frame"
   | Some Native_data_image.Symbol_bounds -> error "engrave" "BoundExceeded" "symbol-exceeds-the-compiled-maximum"
   | Some Native_data_image.Too_wide | Some Native_data_image.Too_many_components ->
       error "engrave" "BoundExceeded" "product-exceeds-the-image-frame"
   | None -> ());
  (* an object with atoms is engraved only against the catalogue and receipts it binds, resolved now on aarch64 *)
  if Native_data_image.has_atoms table then begin
    match !engrave_atom_files with
    | None -> error "engrave" "MissingLoweringImplementation" "atoms-need-catalogue-and-receipts"
    | Some (c, r) ->
        let read_file path = match Weave_core.read_file ~maximum:Machine_data.max_ir path with Ok b -> b | Error _ | exception _ ->
          error "engrave" "InvocationMalformed" "atom-input-unreadable" in
        (match Machine_data.verify_atoms table { Machine_data.catalogue = read_file c; receipts = read_file r; lowering = "aarch64" } with
         | Ok () -> ()
         | Error _ -> error "engrave" "MissingLoweringImplementation" "atom-lowering-is-stale-or-unqualified")
  end;
  let image =
    (if fixed then Native_data_image.encode_fixed else Native_data_image.encode) table ~object_sha:(Finite_input_sha256.digest bytes)
      ~fsm_digest:(Weave_core.digest_of_hex (if fixed then Native_data_image.fsm_digest_fixed_hex else Native_data_image.fsm_digest_hex))
  in
  Observation.advance "image-built";
  if String.length image > Native_data_image.max_image then error "engrave" "BoundExceeded" "image-exceeds-the-bound";
  publish_executable_or_reuse "engrave" ~maximum:Native_data_image.max_image destination image;
  Observation.advance "image-settled";
  { status = 0; stdout_bytes = ""; stderr_bytes = pre_stderr }

(* Engrave over a machine-compose-v1 object (fsm/rune-engrave-machine-compose-v1): the stage objects named by --stage must be the objects whose digests the composition
   sealed; the executable is a pure function of the composition and the tables of its stages, and answers what `rune invoke COMP` answers. *)
let run_native_compose_engrave command =
  if command.native_profile <> None || command.native_entry <> None then error "engrave" "InvocationMalformed" "object-is-self-bound";
  let destination = match command.native_output with Some path -> path | None -> error "engrave" "OutputSuffixMismatch" "use-file-output" in
  if destination = "" || destination = "-" || String.length destination > 4096 then error "engrave" "OutputSuffixMismatch" "use-file-output";
  let bytes = read "engrave" ~maximum:Machine_compose.max_object command.native_input in
  let t, c, source_sha =
    match Machine_compose.inspect_object bytes with
    | Ok v -> v
    | Error _ -> error "engrave" "NeutralObjectRefused" "invalid-machine-compose-object"
  in
  Observation.advance "object-verified";
  Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
  let pair spec =
    match String.index_opt spec '=' with
    | Some i when i > 0 && i < String.length spec - 1 -> (String.sub spec 0 i, String.sub spec (i + 1) (String.length spec - i - 1))
    | _ -> error "engrave" "InvocationMalformed" "stage-is-name-equals-path"
  in
  let supplied = List.map pair !engrave_stage_files in
  if List.length supplied <> Array.length t.Machine_compose.stages then error "engrave" "InvocationMalformed" "every-stage-is-supplied-once-and-no-other";
  let tables =
    Array.map
      (fun (s : Machine_compose.stage) ->
        match List.filter (fun (l, _) -> l = s.Machine_compose.local) supplied with
        | [ (_, p) ] ->
            let b = read "engrave" ~maximum:Machine_data.max_object p in
            if not (String.equal (Machine_compose.digest b) s.Machine_compose.object_digest) then error "engrave" "NeutralObjectRefused" "stage-object-is-not-the-sealed-one";
            let table =
              let why = ref "" in
              match Machine_data.inspect_object ~reason:why ~profile_digest:Machine_data.profile_digest b with
              | Ok (table, _) -> table
              | Error _ -> error "engrave" "NeutralObjectRefused" (machine_data_object_orientation !why)
            in
            if Native_data_image.has_atoms table then begin
              match !engrave_atom_files with
              | None -> error "engrave" "MissingLoweringImplementation" "atoms-need-catalogue-and-receipts"
              | Some (cat, rec_) ->
                  let read_file path = match Weave_core.read_file ~maximum:Machine_data.max_ir path with Ok b -> b | Error _ | exception _ ->
                    error "engrave" "InvocationMalformed" "atom-input-unreadable" in
                  (match Machine_data.verify_atoms table { Machine_data.catalogue = read_file cat; receipts = read_file rec_; lowering = "aarch64" } with
                   | Ok () -> ()
                   | Error _ -> error "engrave" "MissingLoweringImplementation" "atom-lowering-is-stale-or-unqualified")
            end;
            table
        | _ -> error "engrave" "InvocationMalformed" "every-stage-is-supplied-once-and-no-other")
      t.Machine_compose.stages
  in
  Observation.advance "stages-verified";
  let image =
    try Native_compose_image.encode t c tables ~object_sha:(Finite_input_sha256.digest bytes) ~fsm_digest:(Weave_core.digest_of_hex Native_compose_image.fsm_digest_hex)
    with Native_compose_image.Refused reason -> error "engrave" "BoundExceeded" (String.map (fun ch -> if ch = ' ' then '-' else ch) reason)
  in
  Observation.advance "image-built";
  if String.length image > Native_compose_image.max_image then error "engrave" "BoundExceeded" "image-exceeds-the-bound";
  publish_executable_or_reuse "engrave" ~maximum:Native_compose_image.max_image destination image;
  Observation.advance "image-settled";
  { status = 0; stdout_bytes = ""; stderr_bytes = "" }

let run_native_engrave ~scry_path arguments =
  let command = parse_native_engrave arguments in
  if command.native_target = Native_compose_image.target then run_native_compose_engrave command else
  if command.native_target = Native_data_image.target then run_native_data_engrave ~scry_path command else
  if command.native_target = Native_data_image.target_fixed then run_native_data_engrave ~fixed:true ~scry_path command else
  if command.native_target = Native_machine_image.target then
    run_native_machine_engrave ~scry_path command
  else if command.native_target = Domain_native.target then
    run_native_domain_engrave ~scry_path command
  else
  let kind =
    match classify command.native_input with
    | Some kind -> kind
    | None -> error "engrave" "InputSuffixMismatch" "use-rune-ir-or-object-input"
  in
  let profile, expected_entry =
    match (kind, command.native_profile, command.native_entry) with
    | (Source | Typed_ir), Some profile, Some entry -> (profile, Some entry)
    | Neutral_object, None, None -> (Weave_core.profile_id, None)
    | (Source | Typed_ir), _, _ ->
        error "engrave" "InvocationMalformed" "provide-profile-and-entry"
    | Neutral_object, _, _ ->
        error "engrave" "InvocationMalformed" "object-is-self-bound"
  in
  if profile <> Weave_core.profile_id then
    error "engrave" "UnsupportedProfileOrEntry" "use-byte-chunk-materialize-v4";
  let destination =
    match command.native_output with
    | None -> derive_final command.native_input kind
    | Some path -> path
  in
  if destination = "" || destination = "-" || String.length destination > 4096 then
    error "engrave" "OutputSuffixMismatch" "use-file-output";
  let object_path, pre_stderr =
    match kind with
    | Source | Typed_ir as input_kind ->
        let ir = ensure_ir ~scry_path command.native_input input_kind in
        let object_path = derive_object ir in
        let receipt =
          weave_to_path ~profile
            ~entry:(match expected_entry with Some entry -> entry | None -> assert false)
            ir object_path
        in
        (object_path, receipt)
    | Neutral_object -> (command.native_input, "")
  in
  let object_bytes = read "engrave" ~maximum:Weave_core.max_object object_path in
  let object_sha = Finite_input_sha256.digest object_bytes in
  let entry, ir4, typed_ir =
    match Weave_core.inspect_object object_bytes with
    | Ok value -> value
    | Error _ -> error "engrave" "NeutralObjectRefused" "invalid-neutral-object"
  in
  (match expected_entry with
  | Some expected when expected <> entry ->
      error "engrave" "UnsupportedProfileOrEntry" "entry-mismatch"
  | _ -> ());
  if command.native_target <> native_target then
    error "engrave" "UnsupportedTarget" "use-aarch64-apple-darwin-bcm4-literal-v1";
  (match typed_ir with
  | Byte_chunk_materialize_v4.ByteChunkMaterializeV4
      (Byte_chunk_materialize_v4.Resource_slice _) ->
      error "engrave" "MissingRuneOwnedBoundedSha256Projection" "resource-dynamic"
  | Byte_chunk_materialize_v4.ByteChunkMaterializeV4
      (Byte_chunk_materialize_v4.Literal _) -> ());
  (* DEV H4 ignition profile.  The frozen RUNERT01 layout owns the exact
     seven-byte entry `literal`; wider literal entry names are deliberately
     unavailable here and must never select the Rust bootstrap or a fallback.
     Mandatory replacement debt: post-ignition-rune-owned-native-encoding-authority. *)
  if entry <> "literal" then
    error "engrave" "MissingRustH4BootstrapEntryProfile" "use-entry-literal";
  let evaluation =
    evaluate_typed_ir ~object_sha ~entry typed_ir ~binding:None
  in
  let plan =
    Native_literal_core.encode_plan ~object_sha
      ~ir4_sha:(Finite_input_sha256.digest ir4) ~entry
      ~observation:evaluation.observation
  in
  let plan_work =
    Int64.of_int
      (String.length object_bytes + String.length evaluation.request
       + String.length evaluation.observation + String.length plan + 16)
    |> Int64.add evaluation.result.Byte_chunk_materialize_v4.metrics.payload_work
  in
  let plan_memory =
    Int64.of_int
      (String.length object_bytes + String.length evaluation.request
       + String.length evaluation.receipt + String.length evaluation.observation
       + String.length plan + 4096)
  in
  if Int64.compare plan_work 279_883L > 0 then
    error "engrave" "WorkExceeded" "literal-plan";
  if Int64.compare plan_memory 284_061L > 0 then
    error "engrave" "MemoryExceeded" "literal-plan";
  let plan_receipt =
    Native_literal_core.residual_receipt ~object_sha
      ~observation:evaluation.observation ~plan ~work:plan_work ~memory:plan_memory
  in
  let program_resource, program_resource_receipt =
    match Program_resource_constructor.construct () with
    | Program_resource_constructor.Admitted capability ->
        (capability, Program_resource_constructor.receipt capability)
    | Program_resource_constructor.Refused receipt ->
        stop ~stderr_bytes:(pre_stderr ^ plan_receipt ^ receipt) 2
    | Program_resource_constructor.Evidence_unavailable ->
        stop ~stderr_bytes:(pre_stderr ^ plan_receipt) 2
  in
  let program_capability =
    try
      Program_resource_constructor.instantiate program_resource ~plan ~object_sha
        ~observation:evaluation.observation ~entry
    with Invalid_argument _ ->
      stop ~stderr_bytes:(pre_stderr ^ plan_receipt ^ program_resource_receipt) 2
  in
  match
    Rust_h4_evaluator.execute ~plan
      ~constructor_receipt:
        (Program_resource_constructor.Internal.constructor_receipt program_capability)
      ~object_bytes:(Program_resource_constructor.Internal.object_bytes program_capability)
      ~input:evaluation.observation
  with
  | Rust_h4_evaluator.Success execution ->
      publish_executable_or_reuse "engrave"
        ~maximum:Native_literal_core.maximum_image destination execution.image;
      { status = 0; stdout_bytes = "";
        stderr_bytes =
          pre_stderr ^ plan_receipt ^ program_resource_receipt
          ^ execution.runexe ^ execution.runetc }
  | Rust_h4_evaluator.Refused evidence ->
      stop ~stderr_bytes:
        (pre_stderr ^ plan_receipt ^ program_resource_receipt ^ evidence) 2
  | Rust_h4_evaluator.Infrastructure_unavailable ->
      stop ~stderr_bytes:(pre_stderr ^ plan_receipt ^ program_resource_receipt) 2

(* [--os OS] [--arch ARCH] OBJECT.rune.obj [-o OUTPUT]: the target is an (os, arch) pair, the host by
   default, and the object's own profile selects the native image (Engrave_target). *)
let parse_host_engrave arguments =
  let rec flags os arch = function
    | "--os" :: value :: rest when os = None && value <> "" -> flags (Some value) arch rest
    | "--arch" :: value :: rest when arch = None && value <> "" -> flags os (Some value) rest
    | [ input ] when Filename.check_suffix input ".rune.obj" -> Some (os, arch, input, None)
    | [ input; "-o"; output ] when Filename.check_suffix input ".rune.obj" && output <> "" ->
        Some (os, arch, input, Some output)
    | _ -> None
  in
  flags None None arguments

let run_host_engrave ~scry_path ~legacy (os, arch, input, output) =
  let explicit = os <> None || arch <> None in
  let host_os, host_arch = Engrave_target.host () in
  let os = Option.value os ~default:host_os and arch = Option.value arch ~default:host_arch in
  let bytes = read "engrave" ~maximum:Weave_core.max_object input in
  let target_arguments name =
    "--target" :: name :: input :: (match output with None -> [] | Some path -> [ "-o"; path ])
  in
  match Engrave_target.object_profile bytes with
  | None when not explicit -> legacy ()
  | None -> error "engrave" "NeutralObjectRefused" "not-a-self-bound-object"
  | Some profile -> (
      match Engrave_target.resolve ~os ~arch ~profile with
      | Ok name -> run_native_engrave ~scry_path (target_arguments name)
      | Error Engrave_target.Unknown_target ->
          error "engrave" "UnknownEngraveTarget" "use-rune-engrave---list-targets"
      | Error Engrave_target.Missing_implementation ->
          error "engrave" "MissingTargetImplementation" "target-is-designed-not-implemented"
      | Error Engrave_target.Unsupported_profile ->
          if explicit then error "engrave" "UnsupportedProfileOrEntry" "profile-has-no-native-image-for-target"
          else legacy ())

(* rune scribe: the canonical layout of .rune source (req/scribe-and-augur-v0.md). Every file is read and
   proven first; nothing is written unless every file passed. *)
let scribe_refuse file reason =
  stop ~stderr_bytes:(Printf.sprintf "rune: scribe: SourceRefused: %s: %s\n" file reason) 2

let scribe_collect paths =
  let rec walk path acc =
    match (Unix.lstat path).Unix.st_kind with
    | Unix.S_DIR ->
        let entries = Array.to_list (Sys.readdir path) in
        List.fold_left (fun acc entry -> walk (Filename.concat path entry) acc) acc (List.sort compare entries)
    | Unix.S_REG -> if ends_with path ".rune" then path :: acc else acc
    | _ -> acc
    | exception Unix.Unix_error _ -> error "scribe" "InputUnavailableOrBound" "provide-readable-input"
  in
  List.concat_map
    (fun path ->
      if (try (Unix.lstat path).Unix.st_kind = Unix.S_DIR with _ -> false) then List.rev (walk path [])
      else if classify path = Some Source then (require_regular "scribe" path; [ path ])
      else error "scribe" "InputSuffixMismatch" "use-dot-rune-source-or-directory")
    paths

(* Scry's IR of a machine embeds the parsed source (rune-source). Reordering sections reorders only that;
   everything else in the IR must be identical, and the embedded sections must be the same forms in
   disclosure order. Any other IR must be identical. *)
let scribe_ir_agree old_ir new_ir =
  let module Sexp = Sexplib0.Sexp in
  let parse text = match Parsexp.Single.parse_string text with Ok s -> Some s | Error _ -> None in
  match (parse old_ir, parse new_ir) with
  | Some (Sexp.List (Sexp.Atom "actor" :: name :: old_items)), Some (Sexp.List (Sexp.Atom "actor" :: name' :: new_items)) ->
      let split items =
        List.partition (function Sexp.List (Sexp.Atom "rune-source" :: _) -> true | _ -> false) items
      in
      let old_src, old_rest = split old_items and new_src, new_rest = split new_items in
      let head = function Sexp.List (Sexp.Atom h :: _) -> Scribe.rank_of_head h | _ -> Scribe.rank_of_head "" in
      (* the printer sorts the sections of every machine, nested ones included, so the same sort is applied at every depth *)
      let rec disclosure = function
        | Sexp.List (Sexp.Atom "machine" :: n :: children) ->
            Sexp.List (Sexp.Atom "machine" :: n :: List.stable_sort (fun a b -> compare (head a) (head b)) (List.map disclosure children))
        | x -> x
      in
      let sections = function
        | [ Sexp.List [ Sexp.Atom "rune-source"; Sexp.List (Sexp.Atom "machine" :: n :: children) ] ] -> Some (n, children)
        | _ -> None
      in
      Sexp.equal name name' && List.equal Sexp.equal old_rest new_rest
      && (match (sections old_src, sections new_src) with
          | Some (n, old_children), Some (n', new_children) ->
              Sexp.equal n n' && List.equal Sexp.equal (List.stable_sort (fun a b -> compare (head a) (head b)) (List.map disclosure old_children)) new_children
          | None, None -> old_src = [] && new_src = []
          | _ -> false)
  | Some old, Some new_ -> Sexp.equal old new_
  | _ -> false

(* The whole scribe pipeline over text: layout, then Scry's proof of the input and of the output, the IR law
   and idempotence. Shared by the verb and by the language server, so their formatting cannot differ. *)
let scribe_text ~scry_path ~file original =
  let formatted =
    match Scribe.format_source original with
    | Ok text -> text
    | Error reason -> scribe_refuse file reason
  in
  let dir = Filename.temp_file ".rune-scribe-" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o700;
  let cleanup () = try Array.iter (fun f -> Sys.remove (Filename.concat dir f)) (Sys.readdir dir); Unix.rmdir dir with _ -> () in
  Fun.protect ~finally:cleanup (fun () ->
      let prove name text =
        let source = Filename.concat dir name in
        let out = open_out_bin source in
        output_string out text;
        close_out out;
        try scry_to_path ~scry_path ~form:Explicit_output source (source ^ ".ir")
        with Stop r -> scribe_refuse file (String.trim r.stderr_bytes)
      in
      let base = Filename.basename file in
      let old_ir = prove ("a-" ^ base) original in
      let new_ir = prove ("b-" ^ base) formatted in
      if not (scribe_ir_agree old_ir new_ir) then
        scribe_refuse file "formatted-source-changes-the-typed-ir";
      (* the layout must be a fixed point *)
      (match Scribe.format_source formatted with
       | Ok again when String.equal again formatted -> ()
       | _ -> scribe_refuse file "layout-is-not-idempotent");
      (original, formatted))

let scribe_prepare ~scry_path file =
  scribe_text ~scry_path ~file (read "scribe" ~maximum:scry_source_limit file)

let replace_atomically path bytes =
  let dir = Filename.dirname path in
  let temp = Filename.temp_file ~temp_dir:dir ".rune-scribe-" ".tmp" in
  (try
     let mode = (Unix.stat path).Unix.st_perm in
     let out = open_out_bin temp in
     output_string out bytes;
     close_out out;
     Unix.chmod temp mode;
     Unix.rename temp path
   with e -> (try Sys.remove temp with _ -> ()); raise e)

(* The edit sentences (req/scribe-edit-v1.md): `rune scribe [--dry] SENTENCE [then SENTENCE]... in FILE`. Every sentence is applied to
   the tree of the file, the result is laid out by the one printer and admitted by Scry once, and only an admitted result is written:
   a refused edit leaves the file as it was and prints Scry's whole report. *)
let scribe_edit_refuse file reason = stop ~stderr_bytes:(Printf.sprintf "rune: scribe: EditRefused: %s: %s\n" file reason) 2

let scribe_edit_verbs = [ "new"; "add"; "remove"; "set"; "rename"; "within" ]

let run_scribe_edit ~scry_path ~dry words =
  let rec split_in acc = function
    | [ "in"; file ] -> (List.rev acc, file)
    | [] | [ _ ] -> error "scribe" "InvocationMalformed" "end-the-sentence-with-in-FILE"
    | w :: rest -> split_in (w :: acc) rest
  in
  let sentence_words, file = split_in [] words in
  if file = "" || classify file <> Some Source then error "scribe" "InputSuffixMismatch" "use-dot-rune-source";
  let sentences = match Scribe_edit.parse sentence_words with Ok s -> s | Error m -> scribe_edit_refuse file m in
  let exists = Sys.file_exists file in
  let node =
    if not exists then None
    else begin
      require_regular "scribe" file;
      match Scribe.read (read "scribe" ~maximum:scry_source_limit file) with
      | Ok n -> Some n
      | Error reason -> scribe_edit_refuse file ("the file does not read: " ^ reason)
    end
  in
  let edited = match Scribe_edit.apply node sentences with Ok n -> n | Error m -> scribe_edit_refuse file m in
  let text = Scribe.render edited in
  (match Scribe.format_source text with
   | Ok again when String.equal again text -> ()
   | _ -> scribe_edit_refuse file "the layout is not a fixed point");
  let dir = Filename.temp_file ".rune-scribe-" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o700;
  let cleanup () = try Array.iter (fun f -> Sys.remove (Filename.concat dir f)) (Sys.readdir dir); Unix.rmdir dir with _ -> () in
  Fun.protect ~finally:cleanup (fun () ->
      let source = Filename.concat dir ("b-" ^ Filename.basename file) in
      let out = open_out_bin source in
      output_string out text;
      close_out out;
      try ignore (scry_to_path ~scry_path ~form:Explicit_output source (source ^ ".ir"))
      with Stop r -> scribe_edit_refuse file ("the result is not admitted by scry, so nothing was written:\n" ^ String.trim r.stderr_bytes));
  if dry then { status = 0; stdout_bytes = text; stderr_bytes = "" }
  else begin
    (if exists then replace_atomically file text
     else begin
       let temp = Filename.temp_file ~temp_dir:(Filename.dirname file) ".rune-scribe-" ".tmp" in
       (try
          let o = open_out_bin temp in
          output_string o text;
          close_out o;
          Unix.chmod temp 0o644;
          Unix.rename temp file
        with e -> (try Sys.remove temp with _ -> ()); raise e)
     end);
    { status = 0; stdout_bytes = ""; stderr_bytes = "" }
  end

let run_scribe_format ~scry_path arguments =
  let check, output, paths =
    match arguments with
    | "--check" :: rest when rest <> [] -> (true, None, rest)
    | [ "-o"; out; file ] when out <> "" -> (false, Some out, [ file ])
    | [] -> error "scribe" "InvocationMalformed" "provide-files-or-directories"
    | rest when not (List.exists (fun a -> a <> "" && a.[0] = '-') rest) -> (false, None, rest)
    | _ -> error "scribe" "InvocationMalformed" "use-scribe-check-or-o-out-file"
  in
  let files = scribe_collect paths in
  let proven =
    List.map
      (fun file ->
        try (file, scribe_prepare ~scry_path file)
        with Stop r when r.stderr_bytes = "" || not (starts_with r.stderr_bytes "rune: scribe:") ->
          raise (Stop { r with stderr_bytes = Printf.sprintf "rune: scribe: %s: %s" file r.stderr_bytes }))
      files
  in
  let differing = List.filter (fun (_, (o, f)) -> not (String.equal o f)) proven in
  match (check, output) with
  | true, _ ->
      let listing = String.concat "" (List.map (fun (file, _) -> file ^ "\n") differing) in
      { status = (if differing = [] then 0 else 2); stdout_bytes = listing; stderr_bytes = "" }
  | false, Some out ->
      (match proven with
       | [ (_, (_, formatted)) ] -> publish_or_reuse "scribe" ~maximum:scry_ir_limit out formatted
       | _ -> error "scribe" "InvocationMalformed" "use-scribe-check-or-o-out-file");
      { status = 0; stdout_bytes = ""; stderr_bytes = "" }
  | false, None ->
      List.iter (fun (file, (_, formatted)) -> replace_atomically file formatted) differing;
      { status = 0; stdout_bytes = ""; stderr_bytes = "" }

(* the engrave flags --catalogue C --receipts R are removed from the arguments and recorded for the machine-data atoms check *)
let strip_engrave_atom_files arguments =
  let rec stages acc = function
    | "--stage" :: v :: rest when v <> "" -> let found, others = stages (v :: acc) rest in (found, others)
    | x :: rest -> let found, others = stages acc rest in (found, x :: others)
    | [] -> (List.rev acc, [])
  in
  let stage_found, arguments = stages [] arguments in
  engrave_stage_files := stage_found;
  let rec strip acc = function
    | ("--catalogue" | "--receipts" as flag) :: value :: rest when value <> "" && not (List.mem_assoc flag acc) -> strip ((flag, value) :: acc) rest
    | x :: rest -> let found, others = strip acc rest in (found, x :: others)
    | [] -> (acc, [])
  in
  let found, others = strip [] arguments in
  engrave_atom_files :=
    (match List.assoc_opt "--catalogue" found, List.assoc_opt "--receipts" found with
     | Some c, Some r -> Some (c, r)
     | None, None -> None
     | _ -> error "engrave" "InvocationMalformed" "give-both-catalogue-and-receipts");
  others

let run_engrave ~scry_path arguments =
  let arguments = strip_engrave_atom_files arguments in
  match arguments with
  | "--target" :: _ -> run_native_engrave ~scry_path arguments
  | [ "--list-targets" ] ->
      { status = 0; stdout_bytes = Engrave_target.list_targets (); stderr_bytes = "" }
  | _ -> (
      let legacy () = run_engrave_legacy ~scry_path arguments in
      match parse_host_engrave arguments with
      | Some parsed when Sys.file_exists (let _, _, input, _ = parsed in input) ->
          run_host_engrave ~scry_path ~legacy parsed
      | _ -> legacy ())

let render result =
  output_string stdout result.stdout_bytes;
  output_string stderr result.stderr_bytes;
  flush stdout;
  flush stderr;
  result.status

let invoke action =
  try action () with Stop result -> result

(* Every phase settles through here exactly once: observe it (Oracle L16), then
   render the unchanged result. Observation can never alter the result. *)
let observed phase arguments action =
  Observation.begin_ ~phase ~arguments;
  let status = render (invoke action) in
  Observation.finish ~status;
  status

let run_scry ~scry_path arguments = observed "scry" arguments (fun () -> run_scry ~scry_path arguments)
let run_weave ~scry_path arguments = observed "weave" arguments (fun () -> run_weave ~scry_path arguments)
(* Invoke over a machine-data-v1 object. The object names its own profile in its header, so no profile word is given:
     rune invoke OBJ --plan
     rune invoke OBJ --state N --instance HEX [--symbol HEX | --end]
   One attempt: the reply bytes (Machine_data.attempt) as one hex line, then a decoded description; the exit status is the
   reply class. Invoke never judges the object beyond the one inspector, and it never keeps an instance. *)
(* an object of machine-compose-v1 (slice 3): the certificate it carries, printed; running it is the next slice *)
let run_invoke_compose arguments =
  match arguments with
  | [ path; "--plan" ] ->
      let bytes = read "invoke" ~maximum:Machine_compose.max_object path in
      (match Machine_compose.inspect_object bytes with
       | Ok (t, c, _) -> { status = 0; stdout_bytes = Machine_compose.plan_text t c; stderr_bytes = "" }
       | Error _ -> error "invoke" "PhaseRefused" "invalid-machine-compose-object")
  | path :: rest ->
      (* rune invoke COMP [--stage LOCAL=OBJECT]... [--input NAME=FILE]... -o OUT: the run, every statement held against the sealed certificate *)
      let rec split stages inputs out = function
        | "--stage" :: v :: tl -> split (v :: stages) inputs out tl
        | "--input" :: v :: tl -> split stages (v :: inputs) out tl
        | "-o" :: v :: tl when out = None && v <> "" && v <> "-" -> split stages inputs (Some v) tl
        | [] -> (List.rev stages, List.rev inputs, out)
        | _ -> error "invoke" "InvocationMalformed" "provide-plan-or-stages-inputs-and-an-output"
      in
      let stage_specs, input_specs, out = split [] [] None rest in
      let destination = match out with Some d -> d | None -> error "invoke" "InvocationMalformed" "a-run-needs-an-output-file" in
      let bytes = read "invoke" ~maximum:Machine_compose.max_object path in
      let t, c, source_sha =
        match Machine_compose.inspect_object bytes with
        | Ok v -> v
        | Error _ -> error "invoke" "PhaseRefused" "invalid-machine-compose-object"
      in
      Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
      let pair what spec =
        match String.index_opt spec '=' with
        | Some i when i > 0 && i < String.length spec - 1 -> (String.sub spec 0 i, String.sub spec (i + 1) (String.length spec - i - 1))
        | _ -> error "invoke" "InvocationMalformed" (what ^ "-is-name-equals-path")
      in
      let supplied = List.map (pair "stage") stage_specs in
      let tables =
        Array.map
          (fun (s : Machine_compose.stage) ->
            match List.filter (fun (l, _) -> l = s.Machine_compose.local) supplied with
            | [ (_, p) ] ->
                let b = read "invoke" ~maximum:Machine_data.max_object p in
                if not (String.equal (Machine_compose.digest b) s.Machine_compose.object_digest) then error "invoke" "PhaseRefused" "stage-object-is-not-the-sealed-one";
                (let why = ref "" in
                 match Machine_data.inspect_object ~reason:why ~profile_digest:Machine_data.profile_digest b with
                 | Ok (table, _) -> table
                 | Error _ -> error "invoke" "PhaseRefused" (machine_data_object_orientation !why))
            | _ -> error "invoke" "InvocationMalformed" "every-stage-is-supplied-once")
          t.Machine_compose.stages
      in
      if List.length supplied <> Array.length tables then error "invoke" "InvocationMalformed" "a-stage-that-is-not-declared";
      let given = List.map (pair "input") input_specs in
      let inputs =
        Array.map
          (fun (n, mx) ->
            match List.filter (fun (l, _) -> l = n) given with
            | [ (_, p) ] -> read "invoke" ~maximum:mx p
            | _ -> error "invoke" "InvocationMalformed" "every-input-is-supplied-once")
          t.Machine_compose.inputs
      in
      if List.length given <> Array.length inputs then error "invoke" "InvocationMalformed" "an-input-that-is-not-declared";
      (match Weave_core.preflight_destination destination with Ok () -> () | _ -> error "invoke" "InvocationMalformed" "output-destination-is-refused");
      (match Machine_compose.run t c ~tables ~inputs with
       | exception Machine_compose.Run_refused reason -> error "invoke" "PhaseRefused" ("composition-run-refused-" ^ String.map (fun ch -> if ch = ' ' then '-' else ch) reason)
       | result, trace ->
           (try Weave_core.atomic_publish destination result with _ -> error "invoke" "PhaseRefused" "output-not-published");
           let b = Buffer.create 256 in
           Buffer.add_string b (Printf.sprintf "composition %s output=%d steps=%d\n" t.Machine_compose.name (String.length result) (Array.fold_left (fun a (_, s) -> a + s) 0 trace));
           Array.iteri (fun j (n, _) -> let l, s = trace.(j) in Buffer.add_string b (Printf.sprintf "let %s bytes=%d steps=%d\n" n l s)) t.Machine_compose.lets;
           { status = 0; stdout_bytes = Buffer.contents b; stderr_bytes = "" })
  | _ -> error "invoke" "InvocationMalformed" "provide-an-object"

let run_invoke_data arguments =
  let hex_bytes what text =
    let n = String.length text in
    if n mod 2 <> 0 || n > 16384 then error "invoke" "InvocationMalformed" (what ^ "-is-even-length-hex-within-the-argument-bound");
    if n = 0 then ""
    else
      match Byte_chunk_materialize_v4.of_hex text with
      | Ok bytes -> bytes
      | Error _ -> error "invoke" "InvocationMalformed" (what ^ "-is-lowercase-hex")
  in
  let number text =
    if text <> "" && String.length text <= 5 && String.for_all (fun c -> c >= '0' && c <= '9') text then int_of_string text
    else error "invoke" "InvocationMalformed" "state-is-a-decimal-number"
  in
  match arguments with
  | object_path :: rest ->
      let bytes = read "invoke" ~maximum:Machine_data.max_object object_path in
      let table, source_sha =
        let why = ref "" in
        match Machine_data.inspect_object ~reason:why ~profile_digest:Machine_data.profile_digest bytes with
        | Ok value -> value
        | Error _ -> error "invoke" "PhaseRefused" (machine_data_object_orientation !why)
      in
      Observation.lineage ~typed_ir_sha256:(Finite_input_sha256.hex source_sha);
      (match rest with
       | [ "--plan" ] -> { status = 0; stdout_bytes = Machine_data.plan_text table; stderr_bytes = "" }
       | "--state" :: state :: "--instance" :: instance :: input ->
           let state = number state and instance = hex_bytes "instance" instance in
           let input =
             match input with
             | [] -> Machine_data.Nothing
             | [ "--end" ] -> Machine_data.End
             | [ "--symbol"; symbol ] -> Machine_data.Symbol_bytes (hex_bytes "symbol" symbol)
             | _ -> error "invoke" "InvocationMalformed" "input-is-symbol-hex-or-end"
           in
           let reply = Machine_data.attempt table ~state ~instance ~input in
           let hex = String.concat "" (List.init (String.length reply) (fun i -> Printf.sprintf "%02x" (Char.code reply.[i]))) in
           { status = Char.code reply.[0];
             stdout_bytes = hex ^ "\n" ^ Machine_data.describe_reply table reply ^ "\n";
             stderr_bytes = "" }
       | [ "--stream" ] ->
           (* the request on standard input: state u16, count u16, end flag u8, the instance, then count symbols; the reply is one hex line
              (class u8, state u16, consumed u16, the instance, emitted length u32, the emitted bytes) and a description *)
           let width = Machine_data.bytes_of_bits (Machine_data.width_bits table) in
           let sw = match table.Machine_data.symbol_width with Some w -> w | None -> 0 in
           let limit = 5 + width + (Machine_data.max_chunk * sw) in
           let request = In_channel.input_all stdin in
           if String.length request > limit then error "invoke" "BoundExceeded" "stream-request-exceeds-the-chunk-bound";
           if String.length request < 5 + width then error "invoke" "InvocationMalformed" "stream-request-is-truncated";
           let u16 i = (Char.code request.[i] lsl 8) lor Char.code request.[i + 1] in
           let state = u16 0 and count = u16 2 and ended = request.[4] = '\001' in
           if request.[4] <> '\000' && request.[4] <> '\001' then error "invoke" "InvocationMalformed" "stream-end-flag-is-zero-or-one";
           if count > Machine_data.max_chunk || count > table.Machine_data.stream_max then error "invoke" "BoundExceeded" "stream-count-exceeds-the-bound";
           if String.length request <> 5 + width + (count * sw) then error "invoke" "InvocationMalformed" "stream-request-length-is-not-its-count";
           let instance = String.sub request 5 width and symbols = String.sub request (5 + width) (count * sw) in
           let r = Machine_data.stream table ~state ~instance ~symbols ~ended in
           let b = Buffer.create 64 in
           Buffer.add_char b (Char.chr (match r.Machine_data.cls with Waiting -> 0 | Halted -> 1 | Unmatched -> 2 | Malformed_stream -> 3));
           Buffer.add_char b (Char.chr (r.sstate lsr 8)); Buffer.add_char b (Char.chr (r.sstate land 255));
           Buffer.add_char b (Char.chr (r.consumed lsr 8)); Buffer.add_char b (Char.chr (r.consumed land 255));
           Buffer.add_string b r.sinstance;
           let e = String.length r.emitted in
           List.iter (fun sh -> Buffer.add_char b (Char.chr ((e lsr sh) land 255))) [ 24; 16; 8; 0 ];
           Buffer.add_string b r.emitted;
           let reply = Buffer.contents b in
           let hex = String.concat "" (List.init (String.length reply) (fun i -> Printf.sprintf "%02x" (Char.code reply.[i]))) in
           let name = match r.cls with Waiting -> "waiting" | Halted -> "halted" | Unmatched -> "refused NoEligibleTransition" | Malformed_stream -> "transcript-refused MalformedCodec" in
           { status = Char.code reply.[0];
             stdout_bytes = Printf.sprintf "%s\n%s state=%d name=%s consumed=%d emitted=%d steps=%d\n" hex name r.sstate (if r.sstate >= 0 && r.sstate < Array.length table.Machine_data.states then table.Machine_data.states.(r.sstate) else "-") r.consumed e r.steps;
             stderr_bytes = "" }
       | _ -> error "invoke" "InvocationMalformed" "provide-plan-stream-or-state-and-instance")
  | [] -> error "invoke" "InvocationMalformed" "provide-an-object"

(* the profile a given object path names in its own header, when it is a readable object *)
let object_profile path =
  match classify path with
  | Some Neutral_object -> (
      match read "invoke" ~maximum:Machine_data.max_object path with
      | bytes -> Machine_data.header_profile bytes
      | exception _ -> None)
  | _ -> None

let run_invoke ~scry_path arguments =
  observed "invoke" arguments (fun () ->
      match arguments with
      | "machine-kernel-v1" :: _ -> run_invoke_machine arguments
      | path :: _ :: _ when object_profile path = Some Machine_data.profile_id -> run_invoke_data arguments
      | path :: _ :: _ when object_profile path = Some Machine_compose.profile_id -> run_invoke_compose arguments
      | _ -> run_invoke ~scry_path arguments)
let run_engrave ~scry_path arguments = observed "engrave" arguments (fun () -> run_engrave ~scry_path arguments)
let run_scribe ~scry_path arguments =
  match arguments with
  | "--dry" :: (verb :: _ as rest) when List.mem verb scribe_edit_verbs -> run_scribe_edit ~scry_path ~dry:true rest
  | verb :: _ when List.mem verb scribe_edit_verbs -> run_scribe_edit ~scry_path ~dry:false arguments
  | "format" :: rest -> run_scribe_format ~scry_path rest
  | _ -> run_scribe_format ~scry_path arguments

let run_scribe ~scry_path arguments = observed "scribe" arguments (fun () -> run_scribe ~scry_path arguments)
