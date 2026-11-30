(* The compact answer-stream protocol of the machine kernel: the form in which one
   complete ordered set of Maybe answers reaches Invoke and an engraved image, and the
   one canonical reply both return. It is the transcript adapter stripped of descriptors:
   the question plan of the object already names every question, so the stream carries
   only the answers, in the exact order the attempt law consults them.

   Request:  u16be state, then the answers consumed in law order. An Evaluate answer
             (a precondition, a gate literal, or an outcome) is one byte, 0 or 1. A Settle answer is one byte: 0 Succeeded, 1 Refused, 2 Unknown.
             A Choose answer is a u16be: 0 declined, k+1 selects k.
   Reply:    u8 class then a payload.
               0 Advanced           u16 edge, u16 destination, u16 event
               1 MachineRefused     u8 tag then
                                      0 NoEligibleTransition
                                      1 PreconditionDenied  u16 edge
                                      9 GateDenied          u16 edge (a guard's DNF is false)
                                      2 InvokedMachineRefused u16 edge
                                      3 InvokedMachineUnknown u16 edge
                                      4 PostconditionDenied u16 edge, u8 outcome index
                                      5 CompelledCardinality u16 eligible count
                                      6 ChoiceDeclined
                                      7 ChoiceOutOfRange    u16 index, u16 eligible count
               2 TranscriptRefused  u8 fault tag: 0 Missing, 1 Surplus, 5 Malformed, 9 Lineage
   The exit status of an engraved image equals the class. Faults are sticky and the first
   one wins, as in the Actor Profile v1 adapter. *)

module K = Machine_kernel

let u16 n = String.init 2 (fun i -> Char.chr ((n lsr (8 * (1 - i))) land 0xff))
let u8 n = String.make 1 (Char.chr n)

let run (table : K.table) ~state answers =
  if state < 0 || state >= Array.length table.K.states then u8 2 ^ u8 9
  else begin
    let pos = ref 0 and fault = ref None in
    let length = String.length answers in
    let set_fault tag = if !fault = None then fault := Some tag in
    let evaluate () =
      if !fault <> None then false
      else if !pos >= length then (set_fault 0; false)
      else begin
        let b = Char.code answers.[!pos] in
        incr pos;
        if b > 1 then (set_fault 5; false) else b = 1
      end
    in
    let oracle =
      { K.evaluate = (fun ~edge:_ ~post:_ ~digest:_ -> evaluate ());
        literal = (fun ~digest:_ -> evaluate ());
        settle =
          (fun ~edge:_ ~digest:_ ->
            if !fault <> None then K.Settled_unknown
            else if !pos >= length then (set_fault 0; K.Settled_unknown)
            else begin
              let b = Char.code answers.[!pos] in
              incr pos;
              match b with
              | 0 -> K.Settled_ok
              | 1 -> K.Settled_refused
              | 2 -> K.Settled_unknown
              | _ -> set_fault 5; K.Settled_unknown
            end);
        choose =
          (fun ~edges:_ ->
            if !fault <> None then K.Declined
            else if length - !pos < 2 then (set_fault 0; K.Declined)
            else begin
              let v = (Char.code answers.[!pos] lsl 8) lor Char.code answers.[!pos + 1] in
              pos := !pos + 2;
              if v = 0 then K.Declined else K.Selected (v - 1)
            end) }
    in
    let outcome, _ = K.attempt table ~state ~oracle in
    match !fault with
    | Some tag -> u8 2 ^ u8 tag
    | None when !pos <> length -> u8 2 ^ u8 1
    | None ->
        (match outcome with
         | K.Advanced edge ->
             let e = table.K.edges.(edge) in
             u8 0 ^ u16 edge ^ u16 e.K.destination ^ u16 e.K.event
         | K.Refused r ->
             u8 1
             ^ (match r with
                | K.No_eligible -> u8 0
                | K.Pre_denied (edge, _) -> u8 1 ^ u16 edge
                | K.Gate_denied (edge, _) -> u8 9 ^ u16 edge
                | K.Child_denied (edge, _) -> u8 2 ^ u16 edge
                | K.Child_unknown (edge, _) -> u8 3 ^ u16 edge
                | K.Post_denied (edge, index, _) -> u8 4 ^ u16 edge ^ u8 index
                | K.Compelled n -> u8 5 ^ u16 n
                | K.Choice_declined -> u8 6
                | K.Choice_range (i, n) -> u8 7 ^ u16 i ^ u16 n))
  end

let hex s = String.concat "" (List.init (String.length s) (fun i -> Printf.sprintf "%02x" (Char.code s.[i])))

let describe (table : K.table) reply =
  let b i = Char.code reply.[i] in
  let w i = (b i lsl 8) lor b (i + 1) in
  match b 0 with
  | 0 ->
      (* the effects an edge bears are pre-known table data, never performed here *)
      let bears = table.K.edges.(w 1).K.bears in
      Printf.sprintf "advanced edge=%d state=%d name=%s signal=%s%s" (w 1) (w 3)
        table.K.states.(w 3) table.K.events.(w 5)
        (if bears = [] then ""
         else " effects=" ^ String.concat "," (List.map (fun k -> table.K.effects.(k).K.ename) bears))
  | 1 ->
      (match b 1 with
       | 0 -> "refused NoEligibleTransition"
       | 1 -> Printf.sprintf "refused PreconditionDenied edge=%d" (w 2)
       | 9 -> Printf.sprintf "refused GateDenied edge=%d" (w 2)
       | 2 -> Printf.sprintf "refused InvokedMachineRefused edge=%d" (w 2)
       | 3 -> Printf.sprintf "refused InvokedMachineUnknown edge=%d" (w 2)
       | 4 -> Printf.sprintf "refused PostconditionDenied edge=%d outcome=%d" (w 2) (b 4)
       | 5 -> Printf.sprintf "refused CompelledCardinality eligible=%d" (w 2)
       | 6 -> "refused ChoiceDeclined"
       | _ -> Printf.sprintf "refused ChoiceOutOfRange index=%d eligible=%d" (w 2) (w 4))
  | _ ->
      (match b 1 with
       | 0 -> "transcript-refused MissingExchange"
       | 1 -> "transcript-refused SurplusExchange"
       | 5 -> "transcript-refused MalformedCodec"
       | _ -> "transcript-refused LineageMismatch")
