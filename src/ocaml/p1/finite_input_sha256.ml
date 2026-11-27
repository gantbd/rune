(* Small dependency-free SHA-256 used only to bind every P1 public entry to the
   exact sponsor-authorized G1 bytes. *)

let rotr x n = Int32.logor (Int32.shift_right_logical x n) (Int32.shift_left x (32 - n))
let ( +! ) = Int32.add
let ch x y z = Int32.logxor (Int32.logand x y) (Int32.logand (Int32.lognot x) z)
let maj x y z = Int32.logxor (Int32.logxor (Int32.logand x y) (Int32.logand x z)) (Int32.logand y z)
let big0 x = Int32.logxor (Int32.logxor (rotr x 2) (rotr x 13)) (rotr x 22)
let big1 x = Int32.logxor (Int32.logxor (rotr x 6) (rotr x 11)) (rotr x 25)
let small0 x = Int32.logxor (Int32.logxor (rotr x 7) (rotr x 18)) (Int32.shift_right_logical x 3)
let small1 x = Int32.logxor (Int32.logxor (rotr x 17) (rotr x 19)) (Int32.shift_right_logical x 10)

let k = [|
  0x428a2f98l;0x71374491l;0xb5c0fbcfl;0xe9b5dba5l;0x3956c25bl;0x59f111f1l;0x923f82a4l;0xab1c5ed5l;
  0xd807aa98l;0x12835b01l;0x243185bel;0x550c7dc3l;0x72be5d74l;0x80deb1fel;0x9bdc06a7l;0xc19bf174l;
  0xe49b69c1l;0xefbe4786l;0x0fc19dc6l;0x240ca1ccl;0x2de92c6fl;0x4a7484aal;0x5cb0a9dcl;0x76f988dal;
  0x983e5152l;0xa831c66dl;0xb00327c8l;0xbf597fc7l;0xc6e00bf3l;0xd5a79147l;0x06ca6351l;0x14292967l;
  0x27b70a85l;0x2e1b2138l;0x4d2c6dfcl;0x53380d13l;0x650a7354l;0x766a0abbl;0x81c2c92el;0x92722c85l;
  0xa2bfe8a1l;0xa81a664bl;0xc24b8b70l;0xc76c51a3l;0xd192e819l;0xd6990624l;0xf40e3585l;0x106aa070l;
  0x19a4c116l;0x1e376c08l;0x2748774cl;0x34b0bcb5l;0x391c0cb3l;0x4ed8aa4al;0x5b9cca4fl;0x682e6ff3l;
  0x748f82eel;0x78a5636fl;0x84c87814l;0x8cc70208l;0x90befffal;0xa4506cebl;0xbef9a3f7l;0xc67178f2l |]

let digest bytes =
  let n = String.length bytes in
  let padded_len = ((n + 9 + 63) / 64) * 64 in
  let msg = Bytes.make padded_len '\000' in
  Bytes.blit_string bytes 0 msg 0 n;
  Bytes.set msg n '\128';
  let bit_len = Int64.mul (Int64.of_int n) 8L in
  for i = 0 to 7 do
    Bytes.set msg (padded_len - 1 - i)
      (Char.chr (Int64.to_int (Int64.logand (Int64.shift_right_logical bit_len (8 * i)) 0xffL)))
  done;
  let h = [|0x6a09e667l;0xbb67ae85l;0x3c6ef372l;0xa54ff53al;0x510e527fl;0x9b05688cl;0x1f83d9abl;0x5be0cd19l|] in
  let w = Array.make 64 0l in
  for block = 0 to (padded_len / 64) - 1 do
    let base = block * 64 in
    for i = 0 to 15 do
      let p = base + (4 * i) in
      w.(i) <- Int32.logor (Int32.shift_left (Int32.of_int (Char.code (Bytes.get msg p))) 24)
        (Int32.logor (Int32.shift_left (Int32.of_int (Char.code (Bytes.get msg (p+1)))) 16)
          (Int32.logor (Int32.shift_left (Int32.of_int (Char.code (Bytes.get msg (p+2)))) 8)
            (Int32.of_int (Char.code (Bytes.get msg (p+3))))))
    done;
    for i = 16 to 63 do w.(i) <- small1 w.(i-2) +! w.(i-7) +! small0 w.(i-15) +! w.(i-16) done;
    let a = ref h.(0) and b = ref h.(1) and c = ref h.(2) and d = ref h.(3)
    and e = ref h.(4) and f = ref h.(5) and g = ref h.(6) and hh = ref h.(7) in
    for i = 0 to 63 do
      let t1 = !hh +! big1 !e +! ch !e !f !g +! k.(i) +! w.(i) in
      let t2 = big0 !a +! maj !a !b !c in
      hh := !g; g := !f; f := !e; e := !d +! t1; d := !c; c := !b; b := !a; a := t1 +! t2
    done;
    let v = [|!a;!b;!c;!d;!e;!f;!g;!hh|] in
    for i = 0 to 7 do h.(i) <- h.(i) +! v.(i) done
  done;
  let out = Bytes.create 32 in
  Array.iteri (fun i x -> for j = 0 to 3 do Bytes.set out (4*i+j)
    (Char.chr (Int32.to_int (Int32.logand (Int32.shift_right_logical x (24-8*j)) 0xffl))) done) h;
  Bytes.unsafe_to_string out

let hex bytes =
  let chars = "0123456789abcdef" in
  String.init (2 * String.length bytes) (fun i ->
    let b = Char.code bytes.[i/2] in chars.[if i mod 2 = 0 then b lsr 4 else b land 15])
