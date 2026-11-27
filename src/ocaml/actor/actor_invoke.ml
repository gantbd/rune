let refuse message = prerr_endline ("invoke actor: " ^ message); exit 2

let sibling name = Filename.concat (Filename.dirname (Unix.realpath Sys.executable_name)) name

let () =
  try
    if Array.length Sys.argv<>4 || Sys.argv.(2)<>"--transcript" then
      refuse "usage: rune invoke actor SOURCE --transcript RAET";
    let classifier=Actor_profile.load_classifier () in
    let source=Actor_profile.read_bounded_file "source" Sys.argv.(1) in
    let ir=Actor_profile.run_scry_captured (sibling "../scry.exe") source in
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
    else let transcript_bytes=Actor_profile.read_bounded_file "transcript" transcript_path in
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
    let result_state=if List.mem tr.state actor.states then tr.state else actor.initial in
    output_string stdout (Actor_profile.encode_result source_id ir_id tr result_state result);
    flush stdout
  with Actor_profile.Refused message -> refuse message
