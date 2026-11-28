type admitted

type outcome =
  | Admitted of admitted
  | Refused of string
  | Evidence_unavailable

val construct : unit -> outcome
val program_sha256 : admitted -> string
val receipt : admitted -> string
val program_length : admitted -> int
val chunk_count : admitted -> int

module For_test : sig
  type mutation =
    | Authority_missing | Authority_mismatch | Bad_version | Trailing | Too_few | Too_many | Reorder
    | Short_chunk | Bad_total | Bad_chunk_digest | Bad_chunk_byte | Bad_magic | Bad_program_digest
    | Work_exceeded | Memory_exceeded | Evidence_failure

  val check_incremental_sha256 : unit -> unit
  val construct_with_mutation : mutation -> outcome
  val receipt_for_refusal : int -> int -> string option
  val chunk_bytes : admitted -> int -> string
end
