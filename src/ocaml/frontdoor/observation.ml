(* Content-free terminal observation (Oracle L16, fsm/rune-observation-v1).

   One JSONL record per settled phase, appended best effort to the sink named by
   RUNE_OBSERVATIONS. Every label is a closed name or an integer; no path, argument
   value, input, or output ever enters a record. Nothing here may change a phase
   result: every entry point swallows its own failure. *)

let schema_version = 1
let max_edges = 32
let max_resources = 8
let max_line = 4096

type resource = { name : string; used : int; maximum : int }

type state = {
  mutable phase : string;
  mutable route : string;
  mutable started : float;
  mutable stage : string;
  mutable stage_started : float;
  mutable edges : (string * int) list;  (* reversed: edge, duration_micros *)
  mutable resources : resource list;    (* reversed *)
  mutable category : string;
  mutable typed_ir_sha256 : string option;
}

let current =
  { phase = ""; route = "other"; started = 0.; stage = "request-received";
    stage_started = 0.; edges = []; resources = []; category = "none";
    typed_ir_sha256 = None }

let micros since = max 0 (int_of_float ((Unix.gettimeofday () -. since) *. 1e6))

let safe_char c =
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
  || c = '-' || c = '_' || c = '.'

let label ?(limit = 64) value =
  let value = if String.length value > limit then String.sub value 0 limit else value in
  String.map (fun c -> if safe_char c then c else '_') value

(* Closed route table: only these names ever appear; anything else is "other". *)
let route_of phase arguments =
  let value_after flag =
    let rec find = function
      | f :: v :: _ when String.equal f flag -> Some v
      | _ :: rest -> find rest
      | [] -> None
    in
    find arguments
  in
  match phase with
  | "weave" ->
      (match value_after "--target", value_after "--profile" with
       | Some "rust", _ -> "target-rust"
       | _, Some "byte-chunk-materialize-v4" -> "profile-byte-chunk-materialize-v4"
       | _, Some "machine-kernel-v1" -> "profile-machine-kernel-v1"
       | _, Some "domain-native-v1" -> "profile-domain-native-v1"
       | _ -> "other")
  | "engrave" ->
      (match value_after "--target" with
       | Some "aarch64-apple-darwin-bcm4-literal-v1" -> "target-aarch64-apple-darwin-bcm4-literal-v1"
       | Some "aarch64-apple-darwin-machine-kernel-v1" -> "target-aarch64-apple-darwin-machine-kernel-v1"
       | Some "aarch64-apple-darwin-domain-native-v1" -> "target-aarch64-apple-darwin-domain-native-v1"
       | Some _ -> "other"
       | None -> "untargeted")
  | "scry" -> "file"
  | "invoke" ->
      (match arguments with
       | ("actor" | "byte-chunk-materialize-v4" | "machine-kernel-v1" | "decode" | "run-word" | "step"
         | "decode-result-class" | "decode-phase" as name) :: _ -> name
       | _ -> "object")
  | _ -> "other"

let begin_ ~phase ~arguments =
  let now = Unix.gettimeofday () in
  current.phase <- phase;
  current.route <- route_of phase arguments;
  current.started <- now;
  current.stage <- "request-received";
  current.stage_started <- now;
  current.edges <- [];
  current.resources <- [];
  current.category <- "none";
  current.typed_ir_sha256 <- None

(* Record one FSM edge from the current state to [next]. *)
let advance next =
  (try
     if List.length current.edges < max_edges then begin
       let edge = label current.stage ^ "__" ^ label next in
       current.edges <- (edge, micros current.stage_started) :: current.edges
     end;
     current.stage <- label next;
     current.stage_started <- Unix.gettimeofday ()
   with _ -> ())

let category code = try current.category <- label ~limit:40 code with _ -> ()
let lineage ~typed_ir_sha256 = try current.typed_ir_sha256 <- Some typed_ir_sha256 with _ -> ()

let use ~name ~used ~maximum =
  try
    if List.length current.resources < max_resources && maximum > 0 && used >= 0 then
      current.resources <- { name = label name; used; maximum } :: current.resources
  with _ -> ()

let valid_operation_id value =
  let length = String.length value in
  length >= 1 && length <= 64 && String.for_all safe_char value

let operation_id () =
  match Sys.getenv_opt "RUNE_OPERATION_ID" with
  | Some value when valid_operation_id value -> value
  | _ ->
      Printf.sprintf "rune-%d-%x" (Unix.getpid ()) (int_of_float (Unix.gettimeofday () *. 1e6))

let permille used maximum =
  if used >= maximum then 1000
  else if used > max_int / 1000 then 1000
  else used * 1000 / maximum

let render ~status =
  let duration = micros current.started in
  let refused = status <> 0 in
  let stage = if refused then "held" else current.stage in
  let edges =
    if refused && List.length current.edges < max_edges then
      (label current.stage ^ "__held", micros current.stage_started) :: current.edges
    else current.edges
  in
  let saturated = List.filter (fun r -> r.used >= r.maximum) current.resources in
  let json_edges =
    String.concat ","
      (List.rev_map
         (fun (edge, d) -> Printf.sprintf "{\"edge\":\"%s\",\"duration_micros\":%d}" edge d)
         edges)
  in
  let json_resources =
    String.concat ","
      (List.rev_map
         (fun r ->
           Printf.sprintf
             "{\"name\":\"%s\",\"used\":%d,\"maximum\":%d,\"utilization_permille\":%d,\"saturated\":%b}"
             r.name r.used r.maximum (permille r.used r.maximum) (r.used >= r.maximum))
         current.resources)
  in
  let errors = if refused then 1 else 0 in
  let saturation = List.length saturated in
  Printf.sprintf
    "{\"schema_version\":%d,\"tool\":\"rune\",\"operation_id\":\"%s\",\"phase\":\"%s\",\"route\":\"%s\",\"stage\":\"%s\",\"outcome\":\"%s\",\"category\":\"%s\",\"exit_code\":%d,\"duration_micros\":%d,\"typed_ir_sha256\":%s,\"edges\":[%s],\"red\":{\"requests\":1,\"errors\":%d,\"duration_micros\":%d},\"use\":{\"resources\":[%s],\"errors\":%d},\"golden\":{\"latency_micros\":%d,\"traffic\":1,\"errors\":%d,\"saturation\":%d}}\n"
    schema_version (operation_id ()) current.phase current.route stage
    (if refused then "refused" else "success")
    (if refused then current.category else "none")
    status duration
    (match current.typed_ir_sha256 with Some s -> "\"" ^ label ~limit:64 s ^ "\"" | None -> "null")
    json_edges errors duration json_resources saturation duration errors saturation

let safe_sink path =
  match Unix.lstat path with
  | { Unix.st_kind = Unix.S_REG; _ } -> true
  | _ -> false
  | exception Unix.Unix_error (Unix.ENOENT, _, _) -> true
  | exception _ -> false

(* Settle once. Never raises, never retries, never alters the phase result. *)
let finish ~status =
  try
    match Sys.getenv_opt "RUNE_OBSERVATIONS" with
    | None | Some "" -> ()
    | Some path ->
        if safe_sink path then begin
          let line = render ~status in
          if String.length line <= max_line then begin
            let fd =
              Unix.openfile path [ Unix.O_WRONLY; Unix.O_APPEND; Unix.O_CREAT ] 0o600
            in
            Fun.protect
              ~finally:(fun () -> try Unix.close fd with _ -> ())
              (fun () ->
                (* Close the lstat/open race: write only if the opened file is the
                   same regular file the path names now (no symlink swap). *)
                let opened = Unix.fstat fd and named = Unix.lstat path in
                if opened.Unix.st_kind = Unix.S_REG
                   && named.Unix.st_kind = Unix.S_REG
                   && opened.Unix.st_dev = named.Unix.st_dev
                   && opened.Unix.st_ino = named.Unix.st_ino
                then ignore (Unix.write_substring fd line 0 (String.length line)))
          end
        end
  with _ -> ()
