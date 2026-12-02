(* Build-time generator of atom_bindings.ml: the digests of the sources a receipt of the lowering catalogue is bound to,
   computed from the very files this binary is built from (the same functions as test/atom_receipts.py, so that the two
   readings of "stale" are one). argv: BUILTIN NATIVE NATIVE NATIVE ORACLE ORACLE ORACLE ORACLE ORACLE *)

let read path = let ic = open_in_bin path in let s = really_input_string ic (in_channel_length ic) in close_in ic; s
let hex s = Finite_input_sha256.hex (Finite_input_sha256.digest s)
let file_sha p = hex (read p)

let () =
  let a = Array.sub Sys.argv 1 (Array.length Sys.argv - 1) in
  if Array.length a <> 9 then (prerr_endline "atom_bindings_gen: expected 9 files"; exit 2);
  let concat l = hex (String.concat "" (List.map file_sha l)) in
  let l = Array.to_list a in
  let take i n = List.filteri (fun k _ -> k >= i && k < i + n) l in
  Printf.printf "let builtin_digest = %S\nlet native_digest = %S\nlet oracle_digest = %S\n"
    (file_sha a.(0)) (concat (take 1 3)) (concat (take 4 5))
