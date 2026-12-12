(* The test tool of the machine-data-v1 profile (never linked into rune). It shows what the Weave decides and what the step
   law returns, so an independent oracle can compare them:

     machine_data_oracle admit ENTRY TYPED.rune.ir [CAT REC LOWERING]  the plan of the admitted table, or  refused ordinal=N reason=TEXT
     machine_data_oracle plan OBJECT.rune.obj               the plan the inspector recomputes from an object, or  refused ordinal=N
     machine_data_oracle step OBJECT STATE TUPLEHEX [S HEX|end]   one step of the reference step law, or its refusal
     machine_data_oracle pack OBJECT V0 V1 ...              the packed instance of a tuple of decimal values, as hex
   The tuple is the packed instance in hex. *)

let die fmt = Printf.ksprintf (fun s -> prerr_endline ("machine_data_oracle: " ^ s); exit 2) fmt

let read_file path =
  let ic = open_in_bin path in
  let s = really_input_string ic (in_channel_length ic) in
  close_in ic;
  s

let hex s = if s = "" then "-" else String.concat "" (List.init (String.length s) (fun i -> Printf.sprintf "%02x" (Char.code s.[i])))
let unhex h =
  if h = "-" then ""
  else begin
    if String.length h mod 2 <> 0 then die "odd hex";
    String.init (String.length h / 2) (fun i -> Char.chr (int_of_string ("0x" ^ String.sub h (2 * i) 2)))
  end

let load path =
  match Machine_data.inspect_object ~profile_digest:Machine_data.profile_digest (read_file path) with
  | Ok (table, _) -> table
  | Error ordinal -> Printf.printf "refused ordinal=%d\n" ordinal; exit 3

let () =
  match List.tl (Array.to_list Sys.argv) with
  | "admit" :: entry :: ir :: atom_args -> (
      let atoms =
        match atom_args with
        | [] -> None
        | [ cat; rec_; lowering ] -> Some { Machine_data.catalogue = read_file cat; receipts = read_file rec_; lowering }
        | _ -> die "usage: admit ENTRY IR [CATALOGUE RECEIPTS LOWERING]"
      in
      match Machine_data.admit ?atoms ~entry (read_file ir) with
      | table -> print_string (Machine_data.plan_text table)
      | exception Machine_data.Refuse (ordinal, reason) -> Printf.printf "refused ordinal=%d reason=%s\n" ordinal reason; exit 3)
  | [ "phases"; cat; rec_ ] ->
      let rows, valid = Atom_catalogue.phases ~catalogue:(read_file cat) ~receipts:(read_file rec_) in
      List.iter (fun (n, l, p, d) -> Printf.printf "phase %s %s %s %s\n" n l p d) rows;
      List.iter (fun r -> Printf.printf "valid %s\n" r) valid
  | "resolve" :: cat :: rec_ :: lowering :: names -> (
      match Atom_catalogue.resolve ~catalogue:(read_file cat) ~receipts:(read_file rec_) ~lowering names with
      | rs ->
          List.iter
            (fun (r : Atom_catalogue.resolved) ->
              Printf.printf "resolved %s %s %s %s cost=%d in=%s out=%d\n" r.atom r.entry_digest r.receipt r.lowering r.cost
                (String.concat "," (List.map string_of_int r.in_widths)) r.out_width)
            rs
      | exception Atom_catalogue.Refuse (kind, reason) -> Printf.printf "refused %s %s\n" kind reason; exit 3)
  | [ "plan"; obj ] -> print_string (Machine_data.plan_text (load obj))
  | [ "plan"; obj; cat; rec_ ] -> (
      let table = load obj in
      match Machine_data.verify_atoms table { Machine_data.catalogue = read_file cat; receipts = read_file rec_; lowering = "vm" } with
      | Ok () -> print_string (Machine_data.plan_text table)
      | Error ordinal -> Printf.printf "refused ordinal=%d\n" ordinal; exit 3)
  | [ "pack"; obj; ] -> ignore (load obj); print_endline ""
  | "pack" :: obj :: values ->
      let table = load obj in
      print_endline (hex (Machine_data.pack table (Array.of_list (List.map (fun v -> Int64.of_string ("0u" ^ v)) values))))
  | "step" :: obj :: state :: tuple :: rest -> (
      let table = load obj in
      let tuple_bytes = unhex tuple in
      match Machine_data.unpack table tuple_bytes with
      | Error m -> Printf.printf "refused reason=%s\n" m
      | Ok values -> (
          let input =
            match rest with
            | [] -> Machine_data.No_input
            | [ "end" ] -> Machine_data.End_of_input
            | [ "S"; v ] -> Machine_data.Symbol_value (Int64.of_string ("0u" ^ v))
            | _ -> die "bad input"
          in
          match Machine_data.step table ~state:(int_of_string state) ~tuple:values ~input with
          | Machine_data.Advanced { edge; dest; tuple; output } ->
              Printf.printf "advanced edge=%d dest=%d tuple=%s%s\n" edge dest (hex (Machine_data.pack table tuple)) (if output = "" then "" else " output=" ^ hex output)
          | Machine_data.Missing_symbol -> print_endline "missing-symbol"
          | Machine_data.No_edge -> print_endline "no-edge"
          | Machine_data.Refused m -> Printf.printf "refused reason=%s\n" m))
  | "forge" :: kind :: entry :: ir :: out :: atom_args ->
      (* an object whose payload digest is right but which lies: the inspector must refuse it *)
      let atoms =
        match atom_args with
        | [ cat; rec_; lowering ] -> Some { Machine_data.catalogue = read_file cat; receipts = read_file rec_; lowering }
        | _ -> None
      in
      let table = Machine_data.admit ?atoms ~entry (read_file ir) in
      let source_sha = Machine_data.digest (read_file ir) in
      let bytes =
        match kind with
        | "seal" -> Machine_data.encode_object ~seal:(String.make 32 '\000') ~profile_digest:Machine_data.profile_digest ~source_sha ~table ()
        | "stale" ->
            (* sealed correctly, but resolved against other built-ins than this binary runs *)
            let table = { table with Machine_data.binding = (match table.Machine_data.binding with Some (c, r, _) -> Some (c, r, String.make 64 '0') | None -> None) } in
            Machine_data.encode_object ~profile_digest:Machine_data.profile_digest ~source_sha ~table ()
        | "cost" ->
            (* an atom whose declared cost is changed after resolution: the certificate no longer matches *)
            let atoms = Array.map (fun (a : Atom_catalogue.resolved) -> { a with Atom_catalogue.cost = a.Atom_catalogue.cost + 1 }) table.Machine_data.atoms in
            Machine_data.encode_object ~profile_digest:Machine_data.profile_digest ~source_sha ~table:{ table with Machine_data.atoms } ()
        | "clauses" ->
            (* the clauses of an atom are changed and its entry digest is not: the object does not describe what it names *)
            let atoms = Array.map (fun (a : Atom_catalogue.resolved) -> { a with Atom_catalogue.clauses = a.Atom_catalogue.clauses ^ " " }) table.Machine_data.atoms in
            Machine_data.encode_object ~profile_digest:Machine_data.profile_digest ~source_sha ~table:{ table with Machine_data.atoms } ()
        | "run" ->
            (* the certificate says one more step than the table allows, with a payload digest and a plan seal that are right *)
            let c = Machine_data.certificate table in
            Machine_data.encode_object ~run:(c.Machine_data.c_run_bound + 1) ~profile_digest:Machine_data.profile_digest ~source_sha ~table ()
        | "gap" ->
            (* a table whose last case is one value short, with a payload digest and a seal that are right: a rule of the shared table refuses it *)
            let last = ref (-1) in
            Array.iteri (fun i (e : Machine_data.edge) -> if e.Machine_data.intervals <> [] then last := i) table.Machine_data.edges;
            let edges = Array.mapi (fun i (e : Machine_data.edge) ->
              if i <> !last then e
              else { e with Machine_data.intervals = List.rev (match List.rev e.Machine_data.intervals with (a, b) :: r when b > a -> (a, Int64.pred b) :: r | l -> l) }) table.Machine_data.edges in
            Machine_data.encode_object ~profile_digest:Machine_data.profile_digest ~source_sha ~table:{ table with Machine_data.edges } ()
        | _ -> die "forge: seal | stale | cost | clauses | run | gap"
      in
      let oc = open_out_bin out in output_string oc bytes; close_out oc
  | [ "steps"; obj ] ->
      (* a batch: one request per line on stdin, STATE TUPLEHEX [S N|end], one answer per line *)
      let table = load obj in
      (try
         while true do
           let line = input_line stdin in
           match String.split_on_char ' ' (String.trim line) with
           | state :: tuple :: rest -> (
               match Machine_data.unpack table (unhex tuple) with
               | Error m -> Printf.printf "refused reason=%s\n" m
               | Ok values -> (
                   let input =
                     match rest with
                     | [] -> Machine_data.No_input
                     | [ "end" ] -> Machine_data.End_of_input
                     | [ "S"; v ] -> Machine_data.Symbol_value (Int64.of_string ("0u" ^ v))
                     | _ -> die "bad input"
                   in
                   match Machine_data.step table ~state:(int_of_string state) ~tuple:values ~input with
                   | Machine_data.Advanced { edge; dest; tuple; output } ->
                       Printf.printf "advanced edge=%d dest=%d tuple=%s%s\n" edge dest (hex (Machine_data.pack table tuple)) (if output = "" then "" else " output=" ^ hex output)
                   | Machine_data.Missing_symbol -> print_endline "missing-symbol"
                   | Machine_data.No_edge -> print_endline "no-edge"
                   | Machine_data.Refused m -> Printf.printf "refused reason=%s\n" m))
           | _ -> die "bad line"
         done
       with End_of_file -> ())
  | _ -> die "usage: machine_data_oracle admit ENTRY IR | plan OBJ | pack OBJ V... | step OBJ STATE TUPLEHEX [S N|end]"
