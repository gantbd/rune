type success = { image : string; runexe : string; runetc : string }
type outcome = Success of success | Refused of string | Infrastructure_unavailable

let digest = Finite_input_sha256.digest
let put_u16 bytes offset value =
  Bytes.set bytes offset (Char.chr ((value lsr 8) land 0xff));
  Bytes.set bytes (offset + 1) (Char.chr (value land 0xff))
let put_u32 bytes offset value =
  for index = 0 to 3 do
    Bytes.set bytes (offset + index)
      (Char.chr ((value lsr (8 * (3 - index))) land 0xff))
  done
let copy bytes offset value = Bytes.blit_string value 0 bytes offset (String.length value)

let raw_of_hex text =
  match Byte_chunk_materialize_v4.of_hex text with
  | Ok value when String.length value = 32 -> value
  | _ -> failwith "invalid-bootstrap-authority"

let program_sha = raw_of_hex "c55066e48239f1726dde74f88e305df05c358ff4705675219e3869606a523170"
let constructor_sha = raw_of_hex "8f37b7f48719cae125dd3cc37cc34af096f4662f62d3bd77b0fd97cf45c95c00"
let semantic_sha = raw_of_hex "b5bf042a1d3a18b957d21de0bce7a212e32f76cbbe63acd680fd8ae67ec32cf2"
let evaluator_sha = digest ("RUNERUSTH4BOOTSTRAP1" ^ semantic_sha ^ program_sha)

let fd_number fd : int = Obj.magic fd

let read_at_zero fd maximum =
  let stat = Unix.fstat fd in
  if stat.Unix.st_kind <> Unix.S_REG || stat.Unix.st_size < 0 || stat.Unix.st_size > maximum
  then None
  else
    try
      ignore (Unix.lseek fd 0 Unix.SEEK_SET);
      let bytes = Bytes.create stat.Unix.st_size in
      let rec loop offset =
        if offset = Bytes.length bytes then true
        else
          let count = Unix.read fd bytes offset (Bytes.length bytes - offset) in
          count > 0 && loop (offset + count)
      in
      if loop 0 then Some (Bytes.unsafe_to_string bytes) else None
    with Unix.Unix_error _ -> None

let execute ~plan ~constructor_receipt ~object_bytes ~input =
  if String.length constructor_receipt <> 274 || String.length object_bytes <> 38_612
     || String.length input < 253 || String.length input > 4_412
  then Refused "bootstrap-input-bound"
  else
    let total = 286 + String.length plan + 274 + 38_612 + String.length input + 32 in
    let tuple = Bytes.make total '\000' in
    copy tuple 0 "RUNERT01"; put_u16 tuple 8 1; put_u32 tuple 10 total;
    copy tuple 14 evaluator_sha; copy tuple 46 program_sha; copy tuple 78 constructor_sha;
    copy tuple 110 semantic_sha; put_u32 tuple 142 (String.length plan); copy tuple 146 (digest plan);
    put_u32 tuple 178 274; copy tuple 182 (digest constructor_receipt);
    put_u32 tuple 214 38_612; copy tuple 218 (digest object_bytes);
    put_u32 tuple 250 (String.length input); copy tuple 254 (digest input);
    let cursor = ref 286 in
    List.iter (fun section -> copy tuple !cursor section; cursor := !cursor + String.length section)
      [ plan; constructor_receipt; object_bytes; input ];
    copy tuple (total - 32) (digest (Bytes.sub_string tuple 0 (total - 32)));
    let evaluator =
      Filename.concat (Filename.dirname (Unix.realpath Sys.executable_name))
        "rune-h4-evaluator-bootstrap"
    in
    if not (Sys.file_exists evaluator) then Infrastructure_unavailable
    else
      let stdin_read, stdin_write = Custody.anonymous_channel ()
      and stdout_read, stdout_write = Custody.anonymous_channel ()
      and stderr_read, stderr_write = Custody.anonymous_channel ()
      and tuple_read, tuple_write = Custody.anonymous_channel ()
      and artifact_read, artifact_write = Custody.anonymous_channel ()
      and evidence_read, evidence_write = Custody.anonymous_channel () in
      let all = [ stdin_read; stdin_write; stdout_read; stdout_write; stderr_read; stderr_write;
                  tuple_read; tuple_write; artifact_read; artifact_write; evidence_read; evidence_write ] in
      let close fd = try Unix.close fd with _ -> () in
      let cleanup () = List.iter close all in
      Fun.protect ~finally:cleanup (fun () ->
          if not (Custody.write_once_at_zero tuple_write tuple total) then Infrastructure_unavailable
          else begin
            close tuple_write; close stdin_write;
            List.iter Unix.clear_close_on_exec [ tuple_read; artifact_write; evidence_write ];
            let argv = [| evaluator; "--execute-transducer-v2-native-v1"; "--tuple-fd";
              string_of_int (fd_number tuple_read); "--artifact-fd";
              string_of_int (fd_number artifact_write); "--evidence-fd";
              string_of_int (fd_number evidence_write) |] in
            let pid =
              try Some (Unix.create_process_env evaluator argv [||] stdin_read stdout_write stderr_write)
              with Unix.Unix_error _ -> None
            in
            close tuple_read; close artifact_write; close evidence_write; close stdin_read;
            close stdout_write; close stderr_write;
            match pid with
            | None -> Infrastructure_unavailable
            | Some child ->
                let _, status = Unix.waitpid [] child in
                let stdout_bytes = read_at_zero stdout_read 1
                and stderr_bytes = read_at_zero stderr_read 1
                and artifact = read_at_zero artifact_read 33_025
                and evidence = read_at_zero evidence_read 541 in
                match status, stdout_bytes, stderr_bytes, artifact, evidence with
                | Unix.WEXITED 0, Some "", Some "", Some image, Some bytes
                  when String.length image = 33_025 && String.length bytes = 541
                       && String.sub bytes 0 8 = "RUNEXE01"
                       && String.sub bytes 224 8 = "RUNETC02"
                       && String.sub bytes 353 8 = "RUNENX01" ->
                    Success { image; runexe = String.sub bytes 0 224;
                              runetc = String.sub bytes 224 129 }
                | Unix.WEXITED 2, Some "", Some "", _, Some bytes -> Refused bytes
                | _ -> Infrastructure_unavailable
          end)
