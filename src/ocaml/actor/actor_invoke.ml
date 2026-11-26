let refuse message = prerr_endline ("invoke actor: " ^ message); exit 2

let read_bounded path =
  let ic=open_in_bin path in
  let n=in_channel_length ic in
  if n>Actor_profile.max_bytes then (close_in_noerr ic; refuse "BoundExceeded");
  let s=really_input_string ic n in close_in ic;s

let sibling name = Filename.concat (Filename.dirname (Unix.realpath Sys.executable_name)) name

let run_scry source =
  let exe=sibling "../scry.exe" in
  let ic=Unix.open_process_args_in exe [|exe;source|] in
  let b=Buffer.create 4096 and chunk=Bytes.create 8192 in
  let rec loop total = match input ic chunk 0 8192 with
    | 0 -> () | n -> if total+n>Actor_profile.max_bytes then refuse "typed IR BoundExceeded";
      Buffer.add_subbytes b chunk 0 n;loop(total+n) in
  loop 0; match Unix.close_process_in ic with Unix.WEXITED 0->Buffer.contents b|_->refuse "scry refused source"

let () =
  try
    if Array.length Sys.argv<>4 || Sys.argv.(2)<>"--transcript" then
      refuse "usage: rune invoke actor SOURCE --transcript RAET";
    let classifier=Actor_profile.load_classifier () in
    let source=read_bounded Sys.argv.(1) in
    let ir=run_scry Sys.argv.(1) in
    let actor=Actor_profile.parse_actor classifier ir in
    let source_id=Actor_profile.digest source and ir_id=Actor_profile.digest ir in
    let transcript_path=Sys.argv.(3) in
    let transcript_size=(Unix.LargeFile.stat transcript_path).Unix.LargeFile.st_size in
    let tr,result = if transcript_size>Int64.of_int Actor_profile.max_bytes then
      let tr:Actor_profile.transcript={classifier=Actor_profile.classifier_identity;
        source_id;ir_id;state=actor.initial;exchanges=[||];bytes="";
        tdigest=Actor_sha256.framed_file "actor-transcript-v1" transcript_path transcript_size} in
      let counters:Actor_profile.counters={inspected=0L;evaluated=0L;children=0L;
        eligible=0L;chooser=0L;consumed=0L} in
      tr,(Actor_profile.TranscriptRefused(8,max_int,None,None),counters)
    else let transcript_bytes=read_bounded transcript_path in
      try
        let tr=Actor_profile.decode_transcript transcript_bytes in
        tr,Actor_profile.execute actor source_id ir_id tr
      with Actor_profile.Codec_fault(tag,ordinal,expected,actual) ->
        let tr:Actor_profile.transcript={classifier=Actor_profile.classifier_identity;
          source_id;ir_id;state=actor.initial;exchanges=[||];bytes=transcript_bytes;
          tdigest=Actor_profile.d "actor-transcript-v1" [transcript_bytes]} in
        let counters:Actor_profile.counters={inspected=0L;evaluated=0L;children=0L;
          eligible=0L;chooser=0L;consumed=0L} in
        tr,(Actor_profile.TranscriptRefused(tag,ordinal,expected,actual),counters)
    in
    output_string stdout (Actor_profile.encode_result source_id ir_id tr actor.initial result);
    flush stdout
  with Actor_profile.Refused message -> refuse message
