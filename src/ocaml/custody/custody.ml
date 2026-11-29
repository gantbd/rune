external read_regular : string -> int -> string = "caml_rune_custody_read_regular"
external publish_or_reuse : string -> string -> int -> unit
  = "caml_rune_custody_publish_or_reuse"
external publish_executable_or_reuse : string -> string -> int -> unit
  = "caml_rune_custody_publish_executable_or_reuse"
external anonymous_temp : unit -> Unix.file_descr = "caml_rune_custody_anonymous_temp"
external anonymous_channel : unit -> Unix.file_descr * Unix.file_descr
  = "caml_rune_custody_anonymous_channel"
external write_once_at_zero : Unix.file_descr -> bytes -> int -> bool
  = "caml_rune_custody_write_once_at_zero"
external evidence_fd_admitted : Unix.file_descr -> bool
  = "caml_rune_custody_evidence_fd_admitted"

type scry_destination = Unix.file_descr * string * int
external prepare_scry_destination : string -> int -> scry_destination
  = "caml_rune_custody_prepare_scry_destination"
external settle_scry_destination : Unix.file_descr -> string -> int -> string -> int
  = "caml_rune_custody_settle_scry_destination"
external rewrite_scry_custody_receipt : bytes -> int -> unit
  = "caml_rune_custody_rewrite_scry_receipt"
