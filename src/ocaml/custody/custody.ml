external read_regular : string -> int -> string = "caml_rune_custody_read_regular"
external publish_or_reuse : string -> string -> int -> unit
  = "caml_rune_custody_publish_or_reuse"
external anonymous_temp : unit -> Unix.file_descr = "caml_rune_custody_anonymous_temp"
