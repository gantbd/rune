(* Engrave target resolution (req/native-targets-v1.md; data: fsm/rune-target-table-v1.config.rune).
   Like Go's GOOS and GOARCH: a target is an (os, arch) pair, the default is the host the toolchain
   was built for, and the supported pairs are a closed list. A pair or profile outside the list
   refuses; nothing falls back. The pair is explicit input (flags), never read from the environment.
   The list below must equal the target table; run_engrave_targets_v1_tests.sh checks it. *)

type readiness = Implemented | Designed

type row = {
  os : string;
  arch : string;
  triple : string;
  readiness : readiness;
  profiles : (string * string) list;  (* object profile, native target name *)
}

let rows =
  [ { os = "darwin"; arch = "arm64"; triple = "aarch64-apple-darwin"; readiness = Implemented;
      profiles =
        [ ("domain-native-v1", "aarch64-apple-darwin-domain-native-v1");
          ("machine-kernel-v1", "aarch64-apple-darwin-machine-kernel-v1");
          ("machine-data-v1", "aarch64-apple-darwin-machine-data-v1");
          ("machine-compose-v1", "aarch64-apple-darwin-machine-compose-v1") ] };
    { os = "darwin"; arch = "amd64"; triple = "x86-64-apple-darwin"; readiness = Designed;
      profiles = [ ("machine-kernel-v1", "") ] };
    { os = "linux"; arch = "amd64"; triple = "x86-64-unknown-linux"; readiness = Designed;
      profiles = [ ("machine-kernel-v1", "") ] };
    { os = "linux"; arch = "arm64"; triple = "aarch64-unknown-linux"; readiness = Designed;
      profiles = [ ("machine-kernel-v1", "") ] };
    { os = "windows"; arch = "amd64"; triple = "x86-64-pc-windows"; readiness = Designed;
      profiles = [ ("machine-kernel-v1", "") ] } ]

(* the host the toolchain was built for, in Go's names *)
let host_os = function "macosx" -> "darwin" | other -> other
let host_arch = function "arm64" -> "arm64" | "amd64" -> "amd64" | other -> other
let host () = (host_os Host_platform.system, host_arch Host_platform.architecture)

type refusal = Unknown_target | Missing_implementation | Unsupported_profile

let resolve ~os ~arch ~profile =
  match List.find_opt (fun r -> r.os = os && r.arch = arch) rows with
  | None -> Error Unknown_target
  | Some { readiness = Designed; _ } -> Error Missing_implementation
  | Some r -> (
      match List.assoc_opt profile r.profiles with
      | Some name -> Ok name
      | None -> Error Unsupported_profile)

let list_targets () =
  String.concat ""
    (List.map
       (fun r ->
         Printf.sprintf "%s/%s\t%s\t%s\t%s\n" r.os r.arch r.triple
           (match r.readiness with Implemented -> "implemented" | Designed -> "designed")
           (String.concat "," (List.map fst r.profiles)))
       rows)

(* The profile identifier of a self-bound object: magic, u16 version 1, the language identifier,
   u16 1, then the profile identifier. Only these identifiers are read; the target's own inspector
   validates the rest. *)
let object_profile bytes =
  let length = String.length bytes in
  let u16 o = (Char.code bytes.[o] lsl 8) lor Char.code bytes.[o + 1] in
  let identifier o =
    if o + 2 > length then None
    else
      let n = u16 o in
      if n < 1 || o + 2 + n > length then None else Some (String.sub bytes (o + 2) n, o + 2 + n)
  in
  if length < 10 || String.sub bytes 0 8 <> "RUNEFAB1" || u16 8 <> 1 then None
  else
    match identifier 10 with
    | Some ("rune", o) when o + 2 <= length && u16 o = 1 -> Option.map fst (identifier (o + 2))
    | _ -> None
