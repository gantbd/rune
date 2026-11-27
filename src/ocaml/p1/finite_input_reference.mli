type refusal = NoTransition | AmbiguousTransition | ArithmeticOverflow | BoundExceeded
  | CostExceeded | CodecMalformed | RequestMismatch | UnsupportedSemantic
  | TypeMismatch | MissingRequiredEntry | UnexpectedEntry
val refusal_name : refusal -> string
val refusal_tag : refusal -> int

type phase = Running | Ended | Refused of refusal
type symbol = { symbol_type : string; payload : string }
type event = OnSymbol of symbol | OnEnd
type machine
type snapshot = { state:string; phase:phase; cursor:int; stream:symbol array; outputs:string list;
  cost:int64; budget:int64 }
type step_kind = Continue | Accept | Refuse of refusal
type step_result = { kind:step_kind; snapshot:snapshot; selected_ordinal:int option; charged:int64 }
type decode_result = Decoded of symbol array * int64 | DecodeRefused of refusal * int64
type run_result = Advanced of snapshot * int64 * step_result list
  | RunRefused of refusal * snapshot * int64 * step_result list

module U64 : sig
  type t = int64
  val of_string : string -> t option
  val to_string : t -> string
end

val verify_stage0_law : stage0_law:string -> (unit,string) result
val machine_of_ir : stage0_law:string -> string -> (machine,string) result
val machine_symbol_type : machine -> string
val decode_stream : stage0_law:string -> symbol_type:string -> width:int -> max_count:int -> string -> decode_result
val step : stage0_law:string -> machine -> snapshot -> event -> (step_result,string) result
val run_word : stage0_law:string -> machine -> budget:int64 -> string -> (run_result,string) result
val decode_result_class : stage0_law:string -> string -> ([ `Advanced | `Refused of refusal ],string) result
val decode_phase : stage0_law:string -> string -> (phase,string) result
