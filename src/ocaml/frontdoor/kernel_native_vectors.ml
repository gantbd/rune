(* Prints "state stream-hex reply-hex" for every answer assignment the kernel can be
   asked in each state of the given machine-kernel-v1 objects, plus mutated streams
   (truncated, surplus, malformed, invalid state). The reply is the reference
   Kernel_native.run result; a test compares Invoke and the engraved image with it.
   usage: kernel_native_vectors OBJECT... *)
module K = Machine_kernel

exception Need of int

let explore table state ~limit =
  let queue = Queue.create () and out = ref [] and runs = ref 0 in
  Queue.add [] queue;
  while (not (Queue.is_empty queue)) && !runs < limit do
    let prefix = Queue.pop queue in
    let remaining = ref prefix and bytes = Buffer.create 16 in
    let take n = match !remaining with [] -> raise (Need n) | x :: r -> remaining := r; x in
    let oracle =
      { K.evaluate =
          (fun ~edge:_ ~post:_ ~digest:_ ->
            let a = take 2 in Buffer.add_char bytes (Char.chr a); a = 1);
        literal =
          (fun ~digest:_ ->
            let a = take 2 in Buffer.add_char bytes (Char.chr a); a = 1);
        settle =
          (fun ~edge:_ ~digest:_ ->
            let v = take 3 in
            Buffer.add_char bytes (Char.chr v);
            (match v with 0 -> K.Settled_ok | 1 -> K.Settled_refused | _ -> K.Settled_unknown));
        choose =
          (fun ~edges ->
            let v = take (List.length edges + 2) in
            Buffer.add_char bytes (Char.chr (v lsr 8)); Buffer.add_char bytes (Char.chr (v land 0xff));
            if v = 0 then K.Declined else K.Selected (v - 1)) }
    in
    match K.attempt table ~state ~oracle with
    | _ -> incr runs; out := Buffer.contents bytes :: !out
    | exception Need n -> for i = 0 to n - 1 do Queue.add (prefix @ [ i ]) queue done
  done;
  List.rev !out

(* --canonical IN OUT writes the canonical rendering of one typed IR, so a test can
   hand-author actor IR that Scry would not emit (for example a compelled state with
   several edges) and still present it to Weave in canonical form. *)
let canonical_mode () =
  let ic = open_in_bin Sys.argv.(2) in
  let text = really_input_string ic (in_channel_length ic) in
  close_in ic;
  match Parsexp.Single.parse_string text with
  | Error _ -> prerr_endline "not an s-expression"; exit 2
  | Ok v ->
      let oc = open_out_bin Sys.argv.(3) in
      output_string oc (Sexplib0.Sexp.to_string_hum v ^ "\n");
      close_out oc;
      exit 0

let () =
  if Array.length Sys.argv = 4 && Sys.argv.(1) = "--canonical" then canonical_mode ();
  for i = 1 to Array.length Sys.argv - 1 do
    let ic = open_in_bin Sys.argv.(i) in
    let bytes = really_input_string ic (in_channel_length ic) in
    close_in ic;
    match K.inspect_object ~profile_digest:K.profile_digest bytes with
    | Error _ -> prerr_endline ("not a machine-kernel-v1 object: " ^ Sys.argv.(i)); exit 2
    | Ok (table, _) ->
        let line state stream =
          Printf.printf "%d %s %s\n" state (Kernel_native.hex stream)
            (Kernel_native.hex (Kernel_native.run table ~state stream))
        in
        let n = Array.length table.K.states in
        for state = 0 to n - 1 do
          List.iteri
            (fun k stream ->
              line state stream;
              if k < 40 then begin
                let l = String.length stream in
                if l > 0 then line state (String.sub stream 0 (l - 1));
                if l > 1 then line state (String.sub stream 0 (l - 2));
                line state (stream ^ "\000");
                if l > 0 then line state ("\002" ^ String.sub stream 1 (l - 1))
              end)
            (explore table state ~limit:40)
        done;
        line n "";
        line (n + 1) "\000"
  done
