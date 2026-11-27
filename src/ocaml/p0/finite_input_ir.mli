val validate : Sexplib0.Sexp.t -> (unit, string) result
val decode : string -> (Sexplib0.Sexp.t, string) result
