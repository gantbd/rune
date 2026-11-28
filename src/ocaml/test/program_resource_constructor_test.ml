let hex bytes =
  let alphabet = "0123456789abcdef" in
  String.init (2 * String.length bytes) (fun index ->
    let value = Char.code bytes.[index / 2] in
    alphabet.[if index mod 2 = 0 then value lsr 4 else value land 15])

let require label actual expected =
  if actual <> expected then failwith (label ^ ": " ^ actual ^ " <> " ^ expected)

let () =
  List.iter (fun length ->
    let value = String.init length (fun index -> Char.chr ((index * 37 + 11) land 255)) in
    let state = Program_resource_constructor.Incremental_sha256.create () in
    let split = length / 3 in
    Program_resource_constructor.Incremental_sha256.update_substring state value 0 split;
    Program_resource_constructor.Incremental_sha256.update_substring state value split (length - split);
    if Program_resource_constructor.Incremental_sha256.finalize state <>
       Finite_input_sha256.digest value then failwith "incremental SHA differential")
    [0;1;63;64;65;4096;38650];
  let first = Program_resource_constructor.construct () in
  let second = Program_resource_constructor.construct () in
  if first.program <> second.program then failwith "nondeterministic RUNETP03";
  if first.receipt <> second.receipt then failwith "nondeterministic RUNEPCR1";
  require "length" (string_of_int (String.length first.program)) "38650";
  require "program" (hex (Finite_input_sha256.digest first.program))
    "13846b0ae68bc74160c0feeda3ad9a7f9211a5deee37ad0af5520dc12cd063a8";
  require "prefix" (hex (Finite_input_sha256.digest (String.sub first.program 0 38618)))
    "8c486490de689e06e2fb3910546a561bc24eeb1884560a5ce3d2c65d0bc11a1e";
  let expected = [|
    "b77c1bd200e925746c4a9ab184bb1696055f9a1105119fabc7a80b4d7c85497a";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "ad7facb2586fc6e966c004d7d1d16b024f5805ff7cb47c7a85dabd8b48892ca7";
    "7d92e011db49c1e873ad945731ba05ef73c68dc5ef2798594e91462cecb1af7e";
    "e8cc6a80620f9eca67e2ea39b560e10ef4393388ac34cf9482ea6004bc82ad67";
    "e11e7823e0b9ce93a916d0b2114e3dd1212cd5c455ba2d2efe3f9a57d711370b" |] in
  Array.iteri (fun index chunk ->
    require ("chunk" ^ string_of_int index) (hex (Finite_input_sha256.digest chunk)) expected.(index)) first.chunks;
  require "chunk table" (hex (Program_resource_constructor.chunk_table_digest first.chunks))
    "d6bc2b79210015eb389b17876c5ba70013a35abb771a1e03b82ca3744ca83fdc";
  let reordered = Array.copy first.chunks in
  let saved = reordered.(0) in reordered.(0) <- reordered.(1); reordered.(1) <- saved;
  if Program_resource_constructor.chunk_table_digest reordered =
     Program_resource_constructor.chunk_table_digest first.chunks then
    failwith "chunk reorder mutant survived";
  let changed = Array.copy first.chunks in
  let bytes = Bytes.of_string changed.(9) in
  Bytes.set bytes 0 (Char.chr (Char.code (Bytes.get bytes 0) lxor 1));
  changed.(9) <- Bytes.unsafe_to_string bytes;
  if Program_resource_constructor.chunk_table_digest changed =
     Program_resource_constructor.chunk_table_digest first.chunks then
    failwith "chunk byte mutant survived";
  if String.length first.receipt <> 171 || String.sub first.receipt 0 8 <> "RUNEPCR1" then
    failwith "RUNEPCR1 framing";
  print_endline "PASS RUNETP03 row encoder and ProgramResourceConstructorV1"
