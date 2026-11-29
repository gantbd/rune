type success = { image : string; runexe : string; runetc : string }
type outcome = Success of success | Refused of string | Infrastructure_unavailable

val execute : plan:string -> constructor_receipt:string -> object_bytes:string ->
  input:string -> outcome
