open Actor_profile

let check condition message = if not condition then failwith message

let classifier () = load_classifier ()

let transcript source_id ir_id state exchanges =
  let b=Buffer.create 256 in Buffer.add_string b "RAET";put_u8 b 1;
  Buffer.add_string b classifier_identity;Buffer.add_string b source_id;Buffer.add_string b ir_id;
  put_text b state;put_u32 b (List.length exchanges);List.iter (Buffer.add_string b) exchanges;
  decode_transcript (Buffer.contents b)

let eval_exchange ordinal o answer =
  let b=Buffer.create 128 in put_u32 b ordinal;put_u8 b 0;
  List.iter (put_text b) [o.machine;o.from_s;o.to_s;o.signal];
  put_text b (match o.kind with Pre->"precondition"|Post->"postcondition");
  put_text b o.expression;Buffer.add_string b o.odigest;put_u8 b (if answer then 1 else 0);
  Buffer.contents b

let () =
  check (run_scry_captured "/bin/cat" "captured immutable bytes"="captured immutable bytes")
    "Scry transport must consume the captured source buffer, not reopen a path";
  let captured_path=Filename.temp_file "actor-captured" ".bin" in
  let captured_out=open_out_bin captured_path in output_string captured_out "prefix";flush captured_out;
  output_string captured_out "-appended";close_out captured_out;
  check (read_bounded_file "test" captured_path="prefix-appended")
    "bounded file transport must capture through EOF";
  let immutable=read_bounded_file "test" captured_path in
  let replaced=open_out_bin captured_path in output_string replaced "replacement";close_out replaced;
  Sys.remove captured_path;
  check (run_scry_captured "/bin/cat" immutable="prefix-appended")
    "mutation or removal after capture must not change Scry input";
  let source_boundary=Filename.temp_file "actor-source-boundary" ".rune" in
  let write_boundary n =
    let oc=open_out_bin source_boundary in
    output_string oc (String.make n ' ');close_out oc in
  write_boundary max_bytes;
  check (String.length (read_bounded_file "source" source_boundary)=max_bytes)
    "source accepts exactly the 2 MiB profile boundary";
  write_boundary (max_bytes+1);
  (try ignore(read_bounded_file "source" source_boundary);failwith "source +1 byte admitted"
   with Refused message->check (message="source BoundExceeded") "source boundary refusal");
  Sys.remove source_boundary;
  List.iter (fun n->let s=String.init n(fun i->Char.chr((i*37)land 0xff)) in
    check (Actor_sha256.digest s=digest s) (Printf.sprintf "stream SHA boundary %d" n);
    let path=Filename.temp_file "actor-sha" ".bin" in let oc=open_out_bin path in
    output_string oc s;close_out oc;
    check (Actor_sha256.framed_file "actor-transcript-v1" path (Int64.of_int n)
           =d "actor-transcript-v1" [s]) (Printf.sprintf "framed file SHA boundary %d" n);
    Sys.remove path)
    [0;1;55;56;63;64;65;127;128;129;4096];
  let ir="(actor gate (states ready done) (initial ready) (events (event advance)) " ^
    "(transitions (transition (from ready) (to done) (on advance) (precondition allowed))) " ^
    "(rungs (rung ready compelled)) (postconditions))" in
  let a=parse_actor (classifier()) ir in
  let ir_padding=max_bytes-String.length ir in
  check (ir_padding>=0) "typed IR boundary fixture exceeds profile bound";
  let exact_ir=ir ^ String.make ir_padding ' ' in
  ignore(parse_actor (classifier()) exact_ir);
  (try ignore(parse_actor (classifier()) (exact_ir ^ " "));failwith "typed IR +1 byte admitted"
   with Refused message->check (message="typed IR BoundExceeded") "typed IR boundary refusal");
  let source_id=digest "source" and ir_id=digest ir in
  let o0={machine="gate";from_s="ready";to_s="done";signal="advance";kind=Pre;
          expression="allowed";odigest=""} in
  let o={o0 with odigest=obligation_digest o0} in
  let tr=transcript source_id ir_id "ready" [eval_exchange 0 o true] in
  let outcome,c=execute a source_id ir_id tr in
  check (outcome=Advanced("done","advance")) "compelled singleton must advance";
  check (c.inspected=1L && c.evaluated=1L && c.eligible=1L && c.consumed=1L)
    "deterministic counters";
  let result=encode_result source_id ir_id tr a.initial (outcome,c) in
  check (String.sub result 0 5="RAER\001") "canonical RAER prefix";
  let result_fixed_bytes=194 in
  let exact_result=encode_result source_id ir_id tr ""
      (Advanced(String.make (max_bytes-result_fixed_bytes) 'x',""),
       {inspected=0L;evaluated=0L;children=0L;eligible=0L;chooser=0L;consumed=0L}) in
  check (String.length exact_result=max_bytes) "result accepts exactly the 2 MiB profile boundary";
  (try ignore(encode_result source_id ir_id tr ""
       (Advanced(String.make (max_bytes-result_fixed_bytes+1) 'x',""),
        {inspected=0L;evaluated=0L;children=0L;eligible=0L;chooser=0L;consumed=0L}));
       failwith "result +1 byte admitted"
   with Refused message->check (message="result BoundExceeded") "result boundary refusal");
  let hostile="(actor x (states a) (initial a) (events) (transitions) (rungs) (ambient world))" in
  (try ignore(parse_actor (classifier()) hostile);failwith "ambient must refuse"
   with Refused message->check (String.contains message 'a') "typed refusal");
  let ordered_hostile="(actor hostile (states ready done) (initial ready) " ^
    "(events (event advance)) (ambient world) (guards (guard guarded)) " ^
    "(zeta x) (alpha x) (transitions (transition (from ready) (to done) " ^
    "(on advance) (do mutate) (when guarded) (omega x) (beta x))) " ^
    "(rungs (rung ready compelled)) (postconditions))" in
  (try ignore(parse_actor (classifier()) ordered_hostile);failwith "ordered hostile IR admitted"
   with Refused message->check
     (message="unsupported populated fields: transitions.guard,guards,transitions.effects,ambient,unknown:alpha,unknown:beta,unknown:omega,unknown:zeta")
     "Invoke hostile-field diagnostic order");
  let terminal=transcript source_id ir_id "done" [] in
  let terminal_outcome,terminal_counts=execute a source_id ir_id terminal in
  check (terminal_outcome=MachineRefused NoEligible) "non-initial terminal state is admitted";
  check (terminal_counts.consumed=0L) "terminal state consumes no transcript";
  let unknown=transcript source_id ir_id "invented" [] in
  let unknown_outcome,unknown_counts=execute a source_id ir_id unknown in
  (match unknown_outcome with TranscriptRefused(9,_,_,_)->()|_->failwith "unknown state");
  check (unknown_counts.consumed=0L) "unknown state consumes no transcript";
  let two_ir="(actor fork (states ready a b) (initial ready) (events (event left) (event right)) " ^
    "(transitions (transition (from ready) (to a) (on left) (precondition one)) " ^
    "(transition (from ready) (to b) (on right) (precondition two))) " ^
    "(rungs (rung ready choose)) (postconditions))" in
  let two=parse_actor (classifier()) two_ir and two_id=digest two_ir in
  let wrong0={machine="fork";from_s="ready";to_s="a";signal="left";kind=Pre;
              expression="WRONG";odigest=""} in
  let wrong={wrong0 with odigest=obligation_digest wrong0} in
  let sticky=transcript source_id two_id "ready" [eval_exchange 0 wrong true] in
  let sticky_outcome,sticky_counts=execute two source_id two_id sticky in
  (match sticky_outcome with TranscriptRefused(10,0,Some _,Some _)->()|_->failwith "descriptor fault");
  check (sticky_counts.consumed=0L && sticky_counts.evaluated=2L)
    "first fault is sticky; later callback does not consume";
  let compelled_ir="(actor compelled (states ready a b) (initial ready) " ^
    "(events (event left) (event right)) (transitions " ^
    "(transition (from ready) (to a) (on left)) " ^
    "(transition (from ready) (to b) (on right))) " ^
    "(rungs (rung ready compelled)) (postconditions))" in
  let compelled=parse_actor(classifier()) compelled_ir and compelled_id=digest compelled_ir in
  let compelled_tr=transcript source_id compelled_id "ready" [] in
  let compelled_outcome,compelled_counts=execute compelled source_id compelled_id compelled_tr in
  check (compelled_outcome=MachineRefused(Compelled 2)) "typed IR compelled cardinality";
  check (compelled_counts.inspected=2L && compelled_counts.eligible=2L &&
         compelled_counts.chooser=0L && compelled_counts.consumed=0L)
    "compelled cardinality counters";
  let malformed=Buffer.create 128 in Buffer.add_string malformed "RAET";put_u8 malformed 1;
  Buffer.add_string malformed classifier_identity;Buffer.add_string malformed source_id;
  Buffer.add_string malformed ir_id;put_u32 malformed 1;put_u8 malformed 0xff;put_u32 malformed 0;
  (try ignore(decode_transcript(Buffer.contents malformed));failwith "invalid UTF-8 admitted"
   with Codec_fault(5,_,_,_)->()|Codec_fault(tag,_,_,_)->failwith(Printf.sprintf "unexpected codec refusal: %d" tag));
  (try ignore(decode_transcript(String.make max_bytes '\000'));failwith "zero transcript admitted"
   with Codec_fault(tag,_,_,_)->check (tag<>8) "exact transcript ceiling enters codec classification");
  (try ignore(decode_transcript(String.make (max_bytes+1) '\000'));failwith "over-bound transcript admitted"
   with Codec_fault(tag,_,_,_)->check (tag=8) "transcript +1 byte is BoundExceeded");
  let zero_counts={inspected=0L;evaluated=0L;children=0L;eligible=0L;chooser=0L;consumed=0L} in
  let invalid_edge=encode_result source_id ir_id tr "" (MachineRefused InvalidEdge,zero_counts) in
  let outcome_offset=5+(32*4)+4+(6*8) in
  check (Char.code invalid_edge.[outcome_offset]=1 && Char.code invalid_edge.[outcome_offset+1]=8)
    "RAER InvalidGeneratedEdge tag";
  let overflow=encode_result source_id ir_id tr ""
      (TranscriptRefused(13,7,None,None),zero_counts) in
  check (Char.code overflow.[outcome_offset]=2 && Char.code overflow.[outcome_offset+1]=13)
    "RAER CounterOverflow transcript-fault tag"
