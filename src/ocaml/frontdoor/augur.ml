(* rune augur: the Rune language server (req/scribe-and-augur-v0.md). It relays; it never judges.
   - diagnostics are Scry's verdict on the document's current text, with Scry's own message and position;
   - formatting is `rune scribe` on the same text (Composition_core.scribe_text), byte for byte;
   - nothing else is served: any other request is MethodNotFound.
   Read-only on every user path: the only files written are copies inside a private scratch directory it
   creates and removes. State is the open documents, bounded in count and size. *)

module J = Mini_json

let max_message = 8 * 1024 * 1024
let max_document = 1024 * 1024
let max_documents = 64

type state = {
  documents : (string, string) Hashtbl.t;   (* uri -> current text *)
  stale : (string, unit) Hashtbl.t;         (* uris whose text could not be kept in step *)
  mutable initialized : bool;
  mutable shutdown : bool;
}

let write_message value =
  let body = J.to_string value in
  Printf.printf "Content-Length: %d\r\n\r\n%s" (String.length body) body;
  flush stdout

let respond id result = write_message (J.Obj [ ("jsonrpc", J.Str "2.0"); ("id", id); ("result", result) ])
let respond_error id code message =
  write_message
    (J.Obj [ ("jsonrpc", J.Str "2.0"); ("id", id);
             ("error", J.Obj [ ("code", J.Num (float_of_int code)); ("message", J.Str message) ]) ])
let notify meth params = write_message (J.Obj [ ("jsonrpc", J.Str "2.0"); ("method", J.Str meth); ("params", params) ])

let read_message () =
  let rec headers length =
    match input_line stdin with
    | exception End_of_file -> None
    | line ->
        let line = if String.length line > 0 && line.[String.length line - 1] = '\r' then String.sub line 0 (String.length line - 1) else line in
        if line = "" then length
        else
          let l = String.lowercase_ascii line in
          if String.length l > 15 && String.sub l 0 15 = "content-length:" then
            headers (int_of_string_opt (String.trim (String.sub line 15 (String.length line - 15))))
          else headers length
  in
  match headers None with
  | None -> None
  | Some n when n < 0 || n > max_message -> raise (J.Bad "message too large")
  | Some n -> (try Some (really_input_string stdin n) with End_of_file -> None)

(* ---- positions: Scry counts bytes (1-based); LSP counts UTF-16 code units (0-based) ---- *)

let utf16_length s =
  let units = ref 0 in
  String.iter (fun c -> let b = Char.code c in if b land 0xC0 <> 0x80 then units := !units + (if b >= 0xF0 then 2 else 1)) s;
  !units

let lines_of text = String.split_on_char '\n' text

let position text ~line ~byte_col =
  let lines = lines_of text in
  let line = max 0 (min line (List.length lines - 1)) in
  let l = List.nth lines line in
  let byte_col = max 0 (min byte_col (String.length l)) in
  (line, utf16_length (String.sub l 0 byte_col), utf16_length l)

let pos_json line character = J.Obj [ ("line", J.Num (float_of_int line)); ("character", J.Num (float_of_int character)) ]

let diagnostic ?(severity = 1.) text ~line ~byte_col message =
  let l, c, end_c = position text ~line ~byte_col in
  J.Obj [ ("range", J.Obj [ ("start", pos_json l c); ("end", pos_json l end_c) ]);
          ("severity", J.Num severity); ("source", J.Str "rune scry"); ("message", J.Str message) ]

(* ---- Scry's verdict on a text ---- *)

let file_name uri =
  let base = match String.rindex_opt uri '/' with Some i -> String.sub uri (i + 1) (String.length uri - i - 1) | None -> uri in
  let b = Buffer.create 16 in
  let n = String.length base in
  let i = ref 0 in
  while !i < n do
    (if base.[!i] = '%' && !i + 2 < n then
       match int_of_string_opt ("0x" ^ String.sub base (!i + 1) 2) with
       | Some v -> Buffer.add_char b (Char.chr v); i := !i + 2
       | None -> Buffer.add_char b '%'
     else Buffer.add_char b base.[!i]);
    incr i
  done;
  Buffer.contents b

let with_scratch f =
  let dir = Filename.temp_file ".rune-augur-" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o700;
  Fun.protect
    ~finally:(fun () -> try Array.iter (fun x -> Sys.remove (Filename.concat dir x)) (Sys.readdir dir); Unix.rmdir dir with _ -> ())
    (fun () -> f dir)

(* Scry's own executable, on a scratch copy named like the document: exit 0 accepts. *)
let scry_diagnostics ~scry_path uri text =
  let name = file_name uri in
  if not (Composition_core.ends_with name ".rune") then []
  else
    with_scratch (fun dir ->
        let source = Filename.concat dir name in
        let out = open_out_bin source in
        output_string out text;
        close_out out;
        let err_path = Filename.concat dir "scry.err" in
        let null = Unix.openfile "/dev/null" [ Unix.O_RDWR ] 0 in
        let err = Unix.openfile err_path [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] 0o600 in
        let pid = Unix.create_process scry_path [| scry_path; source |] null null err in
        Unix.close null; Unix.close err;
        let status = match snd (Unix.waitpid [] pid) with Unix.WEXITED c -> c | _ -> 255 in
        if status = 0 then []
        else begin
          let message = try String.trim (In_channel.with_open_bin err_path In_channel.input_all) with _ -> "" in
          let message = if message = "" then "scry refused the document" else message in
          (* "scry: LINE:COL: text [rule=R;...]" is one fault with a position: the report of Scry is total, so each fault of the document is one diagnostic, in
             Scry's order, with its rule as the code; a refusal without a position anchors to the first line *)
          let positioned line =
            let prefix = "scry: " in
            if String.length line > 6 && String.sub line 0 6 = prefix then
              let rest = String.sub line 6 (String.length line - 6) in
              (match String.split_on_char ':' rest with
               | l :: c :: tail when int_of_string_opt l <> None && int_of_string_opt (String.trim c) <> None ->
                   Some (int_of_string l - 1, int_of_string (String.trim c) - 1, String.trim (String.concat ":" tail))
               | _ -> None)
            else None
          in
          let with_code rule d = match d with J.Obj fields -> J.Obj (fields @ [ ("code", J.Str rule) ]) | d -> d in
          (* a cascade, a fault that follows from others the document also holds, is a hint that names its causes: the roots are the errors *)
          let after_of t =
            match String.rindex_opt t ';' with
            | Some j when String.length t > j + 7 && String.sub t (j + 1) 6 = "after=" -> Some (String.sub t (j + 7) (String.length t - j - 8))
            | _ -> None
          in
          let rule_of t =
            match String.rindex_opt t '[' with
            | Some i when String.length t > i + 6 && String.sub t i 6 = "[rule=" ->
                (match String.index_from_opt t i ';' with
                 | Some j -> Some (String.sub t (i + 6) (j - i - 6), String.trim (String.sub t 0 i))
                 | None -> None)
            | _ -> None
          in
          let one line =
            match positioned line with
            | Some (l, c, t) ->
                (match rule_of t with
                 | Some (rule, plain) ->
                     (match after_of t with
                      | Some causes -> with_code rule (diagnostic ~severity:4. text ~line:l ~byte_col:c (plain ^ " (follows from " ^ causes ^ ")"))
                      | None -> with_code rule (diagnostic text ~line:l ~byte_col:c plain))
                 | None -> diagnostic text ~line:l ~byte_col:c t)
            | None -> diagnostic text ~line:0 ~byte_col:0 line
          in
          (match List.filter (fun l -> String.trim l <> "") (String.split_on_char '\n' message) with
           | [] -> [ diagnostic text ~line:0 ~byte_col:0 message ]
           | lines -> List.map one lines)
        end)

let publish ~scry_path uri text version =
  let diagnostics = scry_diagnostics ~scry_path uri text in
  notify "textDocument/publishDiagnostics"
    (J.Obj ([ ("uri", J.Str uri); ("diagnostics", J.Arr diagnostics) ]
            @ (match version with Some v -> [ ("version", v) ] | None -> [])))

let publish_refusal uri text message =
  notify "textDocument/publishDiagnostics"
    (J.Obj [ ("uri", J.Str uri); ("diagnostics", J.Arr [ diagnostic text ~line:0 ~byte_col:0 message ]) ])

(* ---- the server ---- *)

let str_member key v = match J.member key v with Some (J.Str s) -> Some s | _ -> None

let handle ~scry_path state message =
  let id = J.member "id" message in
  let meth = match str_member "method" message with Some m -> m | None -> "" in
  let params = match J.member "params" message with Some p -> p | None -> J.Obj [] in
  let doc = match J.member "textDocument" params with Some d -> d | None -> J.Obj [] in
  match id with
  | Some id -> (
      (* a request *)
      match meth with
      | "initialize" ->
          state.initialized <- true;
          respond id
            (J.Obj [ ("capabilities",
                      J.Obj [ ("textDocumentSync", J.Num 1.); ("documentFormattingProvider", J.Bool true);
                              ("positionEncoding", J.Str "utf-16") ]);
                     ("serverInfo", J.Obj [ ("name", J.Str "rune augur") ]) ])
      | _ when not state.initialized -> respond_error id (-32002) "server not initialized"
      | "shutdown" -> state.shutdown <- true; respond id J.Null
      | "textDocument/formatting" -> (
          match str_member "uri" doc with
          | None -> respond_error id (-32602) "textDocument.uri is required"
          | Some uri -> (
              match Hashtbl.find_opt state.documents uri with
              | None -> respond_error id (-32803) "document is not open"
              | Some _ when Hashtbl.mem state.stale uri -> respond_error id (-32803) "document text is not in step with the editor"
              | Some text -> (
                  match Composition_core.scribe_text ~scry_path ~file:(file_name uri) text with
                  | _, formatted ->
                      if String.equal formatted text then respond id (J.Arr [])
                      else begin
                        let lines = lines_of text in
                        let last = List.length lines - 1 in
                        let end_char = utf16_length (List.nth lines last) in
                        respond id
                          (J.Arr [ J.Obj [ ("range", J.Obj [ ("start", pos_json 0 0); ("end", pos_json last end_char) ]);
                                           ("newText", J.Str formatted) ] ])
                      end
                  | exception Composition_core.Stop r ->
                      respond_error id (-32803) (String.trim r.Composition_core.stderr_bytes))))
      | _ -> respond_error id (-32601) ("method not found: " ^ meth))
  | None -> (
      (* a notification: unknown ones are ignored, as the protocol says *)
      match meth with
      | "exit" -> raise Exit
      | _ when not state.initialized -> ()
      | "textDocument/didOpen" -> (
          match (str_member "uri" doc, str_member "text" doc) with
          | Some uri, Some text ->
              if String.length text > max_document then publish_refusal uri "" "document exceeds the 1 MiB bound; not served"
              else if (not (Hashtbl.mem state.documents uri)) && Hashtbl.length state.documents >= max_documents then
                publish_refusal uri "" "too many open documents; not served"
              else begin
                Hashtbl.replace state.documents uri text;
                Hashtbl.remove state.stale uri;
                publish ~scry_path uri text (J.member "version" doc)
              end
          | _ -> ())
      | "textDocument/didChange" -> (
          match (str_member "uri" doc, J.member "contentChanges" params) with
          | Some uri, Some (J.Arr changes) when Hashtbl.mem state.documents uri -> (
              match List.rev changes with
              | last :: _ -> (
                  match (J.member "range" last, str_member "text" last) with
                  | None, Some text when String.length text <= max_document ->
                      Hashtbl.replace state.documents uri text;
                      Hashtbl.remove state.stale uri;
                      publish ~scry_path uri text (J.member "version" doc)
                  | _ ->
                      (* a ranged change or an oversized text: the server's copy can no longer be trusted *)
                      Hashtbl.replace state.stale uri ();
                      publish_refusal uri (Hashtbl.find state.documents uri) "change not applied (sync is Full and the bound is 1 MiB); document is stale")
              | [] -> ())
          | _ -> ())
      | "textDocument/didClose" -> (
          match str_member "uri" doc with
          | Some uri ->
              Hashtbl.remove state.documents uri;
              Hashtbl.remove state.stale uri;
              notify "textDocument/publishDiagnostics" (J.Obj [ ("uri", J.Str uri); ("diagnostics", J.Arr []) ])
          | None -> ())
      | _ -> ())

let serve ~scry_path =
  let state = { documents = Hashtbl.create 8; stale = Hashtbl.create 8; initialized = false; shutdown = false } in
  set_binary_mode_in stdin true;
  set_binary_mode_out stdout true;
  let code = ref 1 in
  (try
     let rec loop () =
       match read_message () with
       | None -> ()
       | Some body ->
           (match J.parse body with
            | message -> handle ~scry_path state message
            | exception J.Bad reason -> respond_error J.Null (-32700) ("parse error: " ^ reason));
           loop ()
     in
     loop ()
   with Exit -> code := if state.shutdown then 0 else 1 | J.Bad _ -> ());
  { Composition_core.status = !code; stdout_bytes = ""; stderr_bytes = "" }

let run ~scry_path arguments =
  match arguments with
  | [] -> Composition_core.observed "augur" arguments (fun () -> serve ~scry_path)
  | _ -> prerr_endline "rune: augur: InvocationMalformed: takes-no-arguments"; 2
