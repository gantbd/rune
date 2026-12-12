(* The catalogue of this toolchain, pinned. A signature is read from it and from nothing else, so the verdict of Scry on an atom is a
   function of the source and of this text (fsm/rune-data-admission-shared-v1, state atoms-signed). Changing the catalogue is a growth
   step: a named need, a bound, a profile version and an oracle, and a new pin here. *)

let digest = "2c554cdb4a0562fb06199123458fc735c715f53ee4c21a98cbee607615464601"

(* the text, checked against its pin once per process: a toolchain whose text and pin disagree admits nothing *)
let text =
  lazy
    (if not (String.equal (Atom_entries.sha Catalogue_source.v1) digest) then
       raise (Atom_entries.Refuse ("InvalidCatalogue", "the catalogue this toolchain carries is not the one it pins"))
     else Catalogue_source.v1)

let catalogue = lazy (Atom_entries.read_catalogue (Lazy.force text))

let entry name = List.find_opt (fun (e : Atom_entries.entry) -> String.equal e.Atom_entries.name name) (Lazy.force catalogue).Atom_entries.entries

(* the digest of the entry of a name in the pinned catalogue: what an object's own copy of the entry must equal *)
let entry_digest name = Option.map (fun (e : Atom_entries.entry) -> e.Atom_entries.digest) (entry name)

let width ty =
  if String.length ty >= 2 && ty.[0] = 'u' then int_of_string_opt (String.sub ty 1 (String.length ty - 1)) else None

(* the signature of a name, as the shared admission reads it *)
let signature name : Data_admission.asig =
  match entry name with
  | None -> Data_admission.Unknown
  | Some e ->
      let ins = List.map width e.Atom_entries.ins and outs = List.map width e.Atom_entries.outs in
      if e.Atom_entries.family then Data_admission.No_fixed_signature 0
      else
        (match outs, List.for_all (fun w -> w <> None) ins with
         | [ Some o ], true -> Data_admission.Sig (List.filter_map (fun w -> w) ins, o)
         | _ -> Data_admission.No_fixed_signature (List.length outs))
