type source =
  | Literal of string
  | Resource_slice of {
      slice_digest : string;
      resource_length : int64;
      offset : int64;
      requested_n : int64;
    }

type typed_ir = ByteChunkMaterializeV4 of source

type channel = Success | Identity | Range | Refusal

type metrics = {
  structural_phase_steps : int;
  payload_work : int64;
  output_memory : int;
  phase_remaining : int;
  payload_remaining : int64;
  result_field_remaining : int;
  terminal_count : int;
}

type result = {
  receipt : string;
  channel : channel;
  code : int;
  fact0 : int64;
  fact1 : int64;
  output : string;
  metrics : metrics;
}

val typed_ir_tag : int32
val parse : string -> (typed_ir, string) Stdlib.result
val encode_request : typed_ir -> string
val encode_binding :
  slice_digest:string -> resource_length:int64 -> offset:int64 ->
  requested_n:int64 -> observed_slice:string -> string
val invoke : request:string -> binding:string option -> result
val hex : string -> string
val of_hex : string -> (string, string) Stdlib.result
