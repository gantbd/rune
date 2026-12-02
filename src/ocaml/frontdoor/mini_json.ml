(* The JSON subset the language server speaks: no dependency, bounded depth, UTF-8 passthrough. *)
type t = Null | Bool of bool | Num of float | Str of string | Arr of t list | Obj of (string * t) list

exception Bad of string

let parse text =
  let n = String.length text in
  let pos = ref 0 in
  let bad m = raise (Bad m) in
  let peek () = if !pos < n then text.[!pos] else '\000' in
  let rec ws () = if !pos < n && (match text.[!pos] with ' ' | '\t' | '\n' | '\r' -> true | _ -> false) then (incr pos; ws ()) in
  let expect c = if peek () = c then incr pos else bad (Printf.sprintf "expected %c" c) in
  let utf8 b cp =
    if cp < 0x80 then Buffer.add_char b (Char.chr cp)
    else if cp < 0x800 then (Buffer.add_char b (Char.chr (0xC0 lor (cp lsr 6))); Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F))))
    else if cp < 0x10000 then (
      Buffer.add_char b (Char.chr (0xE0 lor (cp lsr 12)));
      Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 6) land 0x3F)));
      Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F))))
    else (
      Buffer.add_char b (Char.chr (0xF0 lor (cp lsr 18)));
      Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 12) land 0x3F)));
      Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 6) land 0x3F)));
      Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F))))
  in
  let hex4 () =
    if !pos + 4 > n then bad "short unicode escape";
    let v = int_of_string_opt ("0x" ^ String.sub text !pos 4) in
    pos := !pos + 4;
    match v with Some v -> v | None -> bad "bad unicode escape"
  in
  let string () =
    expect '"';
    let b = Buffer.create 16 in
    let rec go () =
      if !pos >= n then bad "unclosed string"
      else
        match text.[!pos] with
        | '"' -> incr pos
        | '\\' ->
            incr pos;
            (match peek () with
             | '"' -> Buffer.add_char b '"' | '\\' -> Buffer.add_char b '\\' | '/' -> Buffer.add_char b '/'
             | 'b' -> Buffer.add_char b '\b' | 'f' -> Buffer.add_char b '\012' | 'n' -> Buffer.add_char b '\n'
             | 'r' -> Buffer.add_char b '\r' | 't' -> Buffer.add_char b '\t'
             | 'u' ->
                 incr pos;
                 let hi = hex4 () in
                 let cp =
                   if hi >= 0xD800 && hi < 0xDC00 then (
                     if !pos + 2 <= n && text.[!pos] = '\\' && text.[!pos + 1] = 'u' then (
                       pos := !pos + 2;
                       let lo = hex4 () in
                       0x10000 + ((hi - 0xD800) lsl 10) + (lo - 0xDC00))
                     else bad "lone surrogate")
                   else hi
                 in
                 utf8 b cp;
                 decr pos
             | _ -> bad "bad escape");
            incr pos;
            go ()
        | c -> Buffer.add_char b c; incr pos; go ()
    in
    go ();
    Buffer.contents b
  in
  let rec value depth =
    if depth > 64 then bad "too deep";
    ws ();
    match peek () with
    | '{' ->
        incr pos; ws ();
        if peek () = '}' then (incr pos; Obj [])
        else
          let rec members acc =
            ws ();
            let k = string () in
            ws (); expect ':';
            let v = value (depth + 1) in
            ws ();
            if peek () = ',' then (incr pos; members ((k, v) :: acc))
            else (expect '}'; Obj (List.rev ((k, v) :: acc)))
          in
          members []
    | '[' ->
        incr pos; ws ();
        if peek () = ']' then (incr pos; Arr [])
        else
          let rec items acc =
            let v = value (depth + 1) in
            ws ();
            if peek () = ',' then (incr pos; items (v :: acc)) else (expect ']'; Arr (List.rev (v :: acc)))
          in
          items []
    | '"' -> Str (string ())
    | 't' when !pos + 4 <= n && String.sub text !pos 4 = "true" -> pos := !pos + 4; Bool true
    | 'f' when !pos + 5 <= n && String.sub text !pos 5 = "false" -> pos := !pos + 5; Bool false
    | 'n' when !pos + 4 <= n && String.sub text !pos 4 = "null" -> pos := !pos + 4; Null
    | c when c = '-' || (c >= '0' && c <= '9') ->
        let start = !pos in
        while !pos < n && (match text.[!pos] with '0' .. '9' | '-' | '+' | '.' | 'e' | 'E' -> true | _ -> false) do incr pos done;
        (match float_of_string_opt (String.sub text start (!pos - start)) with Some f -> Num f | None -> bad "bad number")
    | _ -> bad "unexpected character"
  in
  let v = value 0 in
  ws ();
  if !pos <> n then bad "trailing text";
  v

let escape s =
  let b = Buffer.create (String.length s + 8) in
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\"" | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n" | '\r' -> Buffer.add_string b "\\r" | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 0x20 -> Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let rec to_string = function
  | Null -> "null" | Bool true -> "true" | Bool false -> "false"
  | Num f -> if Float.is_integer f && Float.abs f < 1e15 then Printf.sprintf "%.0f" f else Printf.sprintf "%.17g" f
  | Str s -> "\"" ^ escape s ^ "\""
  | Arr l -> "[" ^ String.concat "," (List.map to_string l) ^ "]"
  | Obj l -> "{" ^ String.concat "," (List.map (fun (k, v) -> "\"" ^ escape k ^ "\":" ^ to_string v) l) ^ "}"

let member key = function Obj l -> List.assoc_opt key l | _ -> None
