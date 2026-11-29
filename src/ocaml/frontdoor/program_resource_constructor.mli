type admitted
type instantiated

type outcome =
  | Admitted of admitted
  | Refused of string
  | Evidence_unavailable

val construct : unit -> outcome
val program_sha256 : admitted -> string
val receipt : admitted -> string
val program_length : admitted -> int
val chunk_count : admitted -> int

val instantiate : admitted -> plan:string -> object_sha:string ->
  observation:string -> entry:string -> instantiated

module Internal : sig
  val object_bytes : instantiated -> string
  val constructor_receipt : instantiated -> string
end

module For_test : sig
  type mutation =
    | Authority_missing | Authority_mismatch | Bad_framing | Bad_version | Trailing
    | Too_few | Too_many | Missing_index | Duplicate_index | Reorder | Bad_index
    | Short_chunk | Literal_refusal | Bad_total | Total_overflow | Total_ceiling
    | Bad_chunk_digest | Bad_chunk_byte
    | Program_magic | Program_version | Program_length | Program_section
    | Program_reserved | Program_count | Bad_program_digest
    | Work_exceeded | Memory_exceeded | Evidence_substrate | Evidence_seal

  type delivery = Delivered of string | Delivery_failed of string

  val check_incremental_sha256 : unit -> unit
  val construct_with_mutation : mutation -> outcome
  val construct_with_delivery_failure : unit -> delivery
  val chunk_bytes : admitted -> int -> string
  val instantiated_bytes : instantiated -> string
  val mutate_instantiated_byte : instantiated -> plan:string -> object_sha:string ->
    observation:string -> entry:string -> offset:int -> instantiated
end
